#ifndef NPA_OPERATION_SCENARIO_EVALUATOR_MQH
#define NPA_OPERATION_SCENARIO_EVALUATOR_MQH

#include "NPAOperationPlanner.mqh"

struct NPAOperationScenarioResult
{
   double price_shift;
   double base_bid;
   double base_ask;
   long   snapshot_time_msc;
   double scenario_bid;
   double scenario_ask;
   double closed_estimated_profit;
   double closed_estimated_swap;
   double remaining_projected_profit;
   double remaining_swap_estimate;
   double full_liquidation_estimated_profit;
   double full_liquidation_estimated_swap;
   double full_liquidation_estimated_result;
   // Итог: закрываемая часть по базовой котировке + ликвидация остатка по сценарию.
   double terminal_estimated_result;
   int    full_liquidation_position_count;
   double projected_position_result;
   double remaining_buy_volume;
   double remaining_sell_volume;
   double remaining_net_volume;
   double remaining_gross_volume;
   int    remaining_position_count;
};

// Закрываемая часть оценивается по исполнимой стороне базового снимка:
// BUY закрывается по Bid, SELL закрывается по Ask.
// Оставшаяся часть переоценивается по будущим сценарным Bid/Ask.
bool NPAEvaluateOperationAtPriceShiftFromQuote(
   const string symbol,
   const NPAPositionRecord &positions[],
   const NPAOperationCandidate &candidate,
   const double base_bid,
   const double base_ask,
   const long snapshot_time_msc,
   const double price_shift,
   NPAOperationScenarioResult &result)
{
   result.price_shift = price_shift;
   result.base_bid = base_bid;
   result.base_ask = base_ask;
   result.snapshot_time_msc = snapshot_time_msc;
   result.scenario_bid = 0.0;
   result.scenario_ask = 0.0;
   result.closed_estimated_profit = 0.0;
   result.closed_estimated_swap = 0.0;
   result.remaining_projected_profit = 0.0;
   result.remaining_swap_estimate = 0.0;
   result.full_liquidation_estimated_profit = 0.0;
   result.full_liquidation_estimated_swap = 0.0;
   result.full_liquidation_estimated_result = 0.0;
   result.terminal_estimated_result = 0.0;
   result.full_liquidation_position_count = 0;
   result.projected_position_result = 0.0;
   result.remaining_buy_volume = 0.0;
   result.remaining_sell_volume = 0.0;
   result.remaining_net_volume = 0.0;
   result.remaining_gross_volume = 0.0;
   result.remaining_position_count = 0;

   if(base_bid <= 0.0 || base_ask <= 0.0 || base_ask < base_bid)
      return false;

   const double future_bid = base_bid + price_shift;
   const double future_ask = base_ask + price_shift;
   if(future_bid <= 0.0 || future_ask <= 0.0 || future_ask < future_bid)
      return false;

   result.scenario_bid = future_bid;
   result.scenario_ask = future_ask;

   bool target_found = (candidate.kind == NPA_OPERATION_NO_ACTION);
   for(int i = 0; i < ArraySize(positions); ++i)
   {
      double remaining_volume = positions[i].volume;
      double remaining_swap = positions[i].floating_swap;

      if(candidate.kind == NPA_OPERATION_CLOSE_POSITION &&
         positions[i].ticket == candidate.target_ticket)
      {
         if(target_found || candidate.normalized_close_volume <= 0.0 ||
            candidate.normalized_close_volume > positions[i].volume)
            return false;

         target_found = true;
         const double close_volume = candidate.normalized_close_volume;
         const double remaining_ratio =
            (positions[i].volume - close_volume) / positions[i].volume;

         ENUM_ORDER_TYPE close_order_type = ORDER_TYPE_BUY;
         double executable_close_price = base_bid;
         if(positions[i].side == POSITION_TYPE_SELL)
         {
            close_order_type = ORDER_TYPE_SELL;
            executable_close_price = base_ask;
         }

         double closed_profit = 0.0;
         if(!OrderCalcProfit(close_order_type, symbol, close_volume,
                             positions[i].price_open,
                             executable_close_price, closed_profit))
            return false;

         result.closed_estimated_profit = closed_profit;
         result.closed_estimated_swap =
            positions[i].floating_swap * (1.0 - remaining_ratio);

         remaining_volume = positions[i].volume - close_volume;
         remaining_swap = positions[i].floating_swap * remaining_ratio;
      }

      if(remaining_volume <= 0.000000001)
         continue;

      ENUM_ORDER_TYPE remaining_order_type = ORDER_TYPE_BUY;
      double future_close_price = future_bid;
      if(positions[i].side == POSITION_TYPE_SELL)
      {
         remaining_order_type = ORDER_TYPE_SELL;
         future_close_price = future_ask;
         result.remaining_sell_volume += remaining_volume;
      }
      else
      {
         result.remaining_buy_volume += remaining_volume;
      }

      double projected_profit = 0.0;
      if(!OrderCalcProfit(remaining_order_type, symbol, remaining_volume,
                          positions[i].price_open, future_close_price,
                          projected_profit))
         return false;

      result.remaining_projected_profit += projected_profit;
      result.remaining_swap_estimate += remaining_swap;
      // Полная ликвидация означает закрытие каждой оставшейся позиции
      // по сценарной исполнимой стороне: BUY по future Bid, SELL по future Ask.
      result.full_liquidation_estimated_profit += projected_profit;
      result.full_liquidation_estimated_swap += remaining_swap;
      result.full_liquidation_position_count++;
      result.remaining_position_count++;
   }

   if(!target_found)
      return false;

   result.remaining_net_volume =
      result.remaining_buy_volume - result.remaining_sell_volume;
   result.remaining_gross_volume =
      result.remaining_buy_volume + result.remaining_sell_volume;
   result.full_liquidation_estimated_result =
      result.full_liquidation_estimated_profit +
      result.full_liquidation_estimated_swap;
   result.terminal_estimated_result =
      result.closed_estimated_profit + result.closed_estimated_swap +
      result.full_liquidation_estimated_result;
   result.projected_position_result = result.terminal_estimated_result;
   return true;
}

// Совместимый интерфейс одиночной оценки: один снимок на один вызов.
bool NPAEvaluateOperationAtPriceShift(const string symbol,
                                      const NPAPositionRecord &positions[],
                                      const NPAOperationCandidate &candidate,
                                      const double price_shift,
                                      NPAOperationScenarioResult &result)
{
   MqlTick tick;
   if(!SymbolInfoTick(symbol, tick))
      return false;

   return NPAEvaluateOperationAtPriceShiftFromQuote(
      symbol, positions, candidate, tick.bid, tick.ask,
      (long)tick.time_msc, price_shift, result);
}

#endif // NPA_OPERATION_SCENARIO_EVALUATOR_MQH
