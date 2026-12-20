#ifndef NPA_OPERATION_SCENARIO_EVALUATOR_MQH
#define NPA_OPERATION_SCENARIO_EVALUATOR_MQH

#include "NPAOperationPlanner.mqh"

struct NPAOperationScenarioResult
{
   double price_shift;
   double scenario_bid;
   double scenario_ask;
   double closed_estimated_profit;
   double closed_estimated_swap;
   double remaining_projected_profit;
   double remaining_swap_estimate;
   double projected_position_result;
   double remaining_buy_volume;
   double remaining_sell_volume;
   double remaining_net_volume;
   double remaining_gross_volume;
   int    remaining_position_count;
};

// Переоценивает остаток корзины при явно заданном параллельном сдвиге
// Bid и Ask. Цена исполнения закрываемой части предполагается текущей
// котировкой и отражена отдельно в closed_estimated_profit.
// OrderCalcProfit рассчитывает ценовой P/L остатка в валюте счёта.
// Комиссии, проскальзывание, будущий swap и маржа не моделируются.
bool NPAEvaluateOperationAtPriceShift(const string symbol,
                                      const NPAPositionRecord &positions[],
                                      const NPAOperationCandidate &candidate,
                                      const double price_shift,
                                      NPAOperationScenarioResult &result)
{
   result.price_shift = price_shift;
   result.scenario_bid = 0.0;
   result.scenario_ask = 0.0;
   result.closed_estimated_profit = candidate.closed_estimated_profit;
   result.closed_estimated_swap = candidate.closed_estimated_swap;
   result.remaining_projected_profit = 0.0;
   result.remaining_swap_estimate = 0.0;
   result.projected_position_result = 0.0;
   result.remaining_buy_volume = 0.0;
   result.remaining_sell_volume = 0.0;
   result.remaining_net_volume = 0.0;
   result.remaining_gross_volume = 0.0;
   result.remaining_position_count = 0;

   MqlTick tick;
   if(!SymbolInfoTick(symbol, tick) || tick.bid <= 0.0 || tick.ask <= 0.0)
      return false;

   const double future_bid = tick.bid + price_shift;
   const double future_ask = tick.ask + price_shift;
   if(future_bid <= 0.0 || future_ask <= 0.0 || future_ask < future_bid)
      return false;

   result.scenario_bid = future_bid;
   result.scenario_ask = future_ask;

   for(int i = 0; i < ArraySize(positions); ++i)
   {
      double remaining_volume = positions[i].volume;
      double remaining_swap = positions[i].floating_swap;

      if(candidate.kind == NPA_OPERATION_CLOSE_POSITION &&
         positions[i].ticket == candidate.target_ticket)
      {
         if(candidate.normalized_close_volume <= 0.0 ||
            candidate.normalized_close_volume > positions[i].volume)
            return false;

         remaining_volume = positions[i].volume -
                            candidate.normalized_close_volume;
         const double remaining_ratio = remaining_volume / positions[i].volume;
         remaining_swap *= remaining_ratio;
      }

      if(remaining_volume <= 0.000000001)
         continue;

      ENUM_ORDER_TYPE order_type = ORDER_TYPE_BUY;
      double close_price = future_bid;
      if(positions[i].side == POSITION_TYPE_SELL)
      {
         order_type = ORDER_TYPE_SELL;
         close_price = future_ask;
         result.remaining_sell_volume += remaining_volume;
      }
      else
      {
         result.remaining_buy_volume += remaining_volume;
      }

      double projected_profit = 0.0;
      if(!OrderCalcProfit(order_type, symbol, remaining_volume,
                          positions[i].price_open, close_price,
                          projected_profit))
         return false;

      result.remaining_projected_profit += projected_profit;
      result.remaining_swap_estimate += remaining_swap;
      result.remaining_position_count++;
   }

   result.remaining_net_volume =
      result.remaining_buy_volume - result.remaining_sell_volume;
   result.remaining_gross_volume =
      result.remaining_buy_volume + result.remaining_sell_volume;

   result.projected_position_result =
      result.closed_estimated_profit +
      result.closed_estimated_swap +
      result.remaining_projected_profit +
      result.remaining_swap_estimate;
   return true;
}

#endif // NPA_OPERATION_SCENARIO_EVALUATOR_MQH
