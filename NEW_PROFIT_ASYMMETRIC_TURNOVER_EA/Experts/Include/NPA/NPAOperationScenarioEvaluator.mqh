#ifndef NPA_OPERATION_SCENARIO_EVALUATOR_MQH
#define NPA_OPERATION_SCENARIO_EVALUATOR_MQH

#include "NPAOperationPlanner.mqh"
#include "NPAExecutionCostModel.mqh"
#include "NPASwapForecast.mqh"

struct NPAOperationScenarioResult
{
   double price_shift;
   double base_bid;
   double base_ask;
   long   snapshot_time_msc;
   double scenario_bid;
   double scenario_ask;
   double liquidation_bid;
   double liquidation_ask;
   double closed_estimated_profit;
   double closed_estimated_swap;
   double closed_slippage_cost;
   double closed_commission_estimate;
   double remaining_projected_profit;
   double remaining_swap_estimate;
   double future_swap_estimate;
   double future_swap_buy_estimate;
   double future_swap_sell_estimate;
   double full_liquidation_estimated_profit;
   double full_liquidation_estimated_swap;
   double full_liquidation_estimated_result;
   double full_liquidation_spread_cost;
   double full_liquidation_slippage_cost;
   double full_liquidation_commission_estimate;
   double prior_realized_net;
   bool   prior_history_coverage_complete;
   double terminal_estimated_result;
   double full_basket_terminal_net_estimated_result;
   double terminal_commission_estimate;
   double terminal_net_estimated_result;
   int    full_liquidation_position_count;
   double projected_position_result;
   double remaining_buy_volume;
   double remaining_sell_volume;
   double remaining_net_volume;
   double remaining_gross_volume;
   int    remaining_position_count;
};

// Расчёт с явными допущениями расходов. Торговые операции не выполняются.
bool NPAEvaluateOperationAtPriceShiftFromQuoteWithCosts(
   const string symbol,
   const NPAPositionRecord &positions[],
   const NPAOperationCandidate &candidate,
   const double base_bid,
   const double base_ask,
   const long snapshot_time_msc,
   const double price_shift,
   const NPAExecutionCostAssumptions &costs,
   const NPASwapForecastAssumptions &swap_assumptions,
   const double prior_realized_net,
   const bool prior_history_coverage_complete,
   NPAOperationScenarioResult &result)
{
   result.price_shift = price_shift;
   result.base_bid = base_bid;
   result.base_ask = base_ask;
   result.snapshot_time_msc = snapshot_time_msc;
   result.scenario_bid = 0.0;
   result.scenario_ask = 0.0;
   result.liquidation_bid = 0.0;
   result.liquidation_ask = 0.0;
   result.closed_estimated_profit = 0.0;
   result.closed_estimated_swap = 0.0;
   result.closed_slippage_cost = 0.0;
   result.closed_commission_estimate = 0.0;
   result.remaining_projected_profit = 0.0;
   result.remaining_swap_estimate = 0.0;
   result.future_swap_estimate = 0.0;
   result.future_swap_buy_estimate = 0.0;
   result.future_swap_sell_estimate = 0.0;
   result.full_liquidation_estimated_profit = 0.0;
   result.full_liquidation_estimated_swap = 0.0;
   result.full_liquidation_estimated_result = 0.0;
   result.full_liquidation_spread_cost = 0.0;
   result.full_liquidation_slippage_cost = 0.0;
   result.full_liquidation_commission_estimate = 0.0;
   result.prior_realized_net = prior_realized_net;
   result.prior_history_coverage_complete = prior_history_coverage_complete;
   result.terminal_estimated_result = 0.0;
   result.full_basket_terminal_net_estimated_result = 0.0;
   result.terminal_commission_estimate = 0.0;
   result.terminal_net_estimated_result = 0.0;
   result.full_liquidation_position_count = 0;
   result.projected_position_result = 0.0;
   result.remaining_buy_volume = 0.0;
   result.remaining_sell_volume = 0.0;
   result.remaining_net_volume = 0.0;
   result.remaining_gross_volume = 0.0;
   result.remaining_position_count = 0;

   if((candidate.kind != NPA_OPERATION_NO_ACTION &&
       candidate.kind != NPA_OPERATION_CLOSE_POSITION) ||
      base_bid <= 0.0 || base_ask <= 0.0 || base_ask < base_bid ||
      !NPAValidateExecutionCostAssumptions(costs) ||
      !NPAValidateSwapForecastAssumptions(swap_assumptions) ||
      !MathIsValidNumber(prior_realized_net))
      return false;

   double symbol_point = 0.0;
   if(!SymbolInfoDouble(symbol, SYMBOL_POINT, symbol_point) ||
      !MathIsValidNumber(symbol_point) || symbol_point <= 0.0)
      return false;

   const double future_bid = base_bid + price_shift;
   const double future_ask = base_ask + price_shift;
   if(future_bid <= 0.0 || future_ask <= 0.0 || future_ask < future_bid)
      return false;

   result.scenario_bid = future_bid;
   result.scenario_ask = future_ask;

   // Расширение задано как увеличение полной ширины спреда.
   // Половина добавляется к Ask и половина вычитается из Bid.
   const double half_extra_spread =
      costs.additional_liquidation_spread_points * symbol_point * 0.5;
   const double slippage_price = costs.adverse_slippage_points * symbol_point;
   const double liquidation_bid = future_bid - half_extra_spread;
   const double liquidation_ask = future_ask + half_extra_spread;
   if(liquidation_bid <= 0.0 || liquidation_ask < liquidation_bid)
      return false;

   result.liquidation_bid = liquidation_bid;
   result.liquidation_ask = liquidation_ask;

   bool target_found = (candidate.kind == NPA_OPERATION_NO_ACTION);
   for(int i = 0; i < ArraySize(positions); ++i)
   {
      double remaining_volume = positions[i].volume;
      double remaining_swap = positions[i].floating_swap;

      if(candidate.kind == NPA_OPERATION_CLOSE_POSITION &&
         positions[i].ticket == candidate.target_ticket)
      {
         if(target_found || candidate.normalized_close_volume <= 0.0 ||
            candidate.normalized_close_volume > positions[i].volume ||
            positions[i].position_id != candidate.target_position_id ||
            positions[i].side != candidate.target_side ||
            positions[i].volume <= 0.0)
            return false;

         const double close_volume = candidate.normalized_close_volume;
         const double calculated_remaining =
            positions[i].volume - close_volume;
         const double volume_tolerance =
            MathMax(0.00000001, positions[i].volume * 0.00000001);
         if(calculated_remaining < -volume_tolerance ||
            MathAbs(calculated_remaining -
                    candidate.remaining_position_volume) > volume_tolerance ||
            (candidate.closes_position_completely &&
             calculated_remaining > volume_tolerance) ||
            (!candidate.closes_position_completely &&
             calculated_remaining <= volume_tolerance))
            return false;

         target_found = true;
         const double remaining_ratio =
            calculated_remaining / positions[i].volume;

         ENUM_ORDER_TYPE close_order_type = ORDER_TYPE_BUY;
         double base_close_price = base_bid;
         double adverse_close_price = base_bid - slippage_price;
         if(positions[i].side == POSITION_TYPE_SELL)
         {
            close_order_type = ORDER_TYPE_SELL;
            base_close_price = base_ask;
            adverse_close_price = base_ask + slippage_price;
         }
         if(adverse_close_price <= 0.0)
            return false;

         double base_close_profit = 0.0;
         double adverse_close_profit = 0.0;
         if(!OrderCalcProfit(close_order_type, symbol, close_volume,
                             positions[i].price_open, base_close_price,
                             base_close_profit) ||
            !OrderCalcProfit(close_order_type, symbol, close_volume,
                             positions[i].price_open, adverse_close_price,
                             adverse_close_profit))
            return false;

         result.closed_estimated_profit = adverse_close_profit;
         result.closed_slippage_cost =
            base_close_profit - adverse_close_profit;
         if(!NPAEstimateCloseCommission(
               close_volume, costs, result.closed_commission_estimate))
            return false;
         // До исполнения это только пропорциональная оценка распределения
         // текущего POSITION_SWAP между закрываемой и остающейся долями.
         // После фактического частичного закрытия authoritative realized swap
         // берётся из DEAL_SWAP закрывающего deal, а остаток — из POSITION_SWAP.
         result.closed_estimated_swap =
            positions[i].floating_swap * (1.0 - remaining_ratio);

         remaining_volume = calculated_remaining;
         remaining_swap = positions[i].floating_swap * remaining_ratio;
      }

      if(remaining_volume <= 0.000000001)
         continue;

      ENUM_ORDER_TYPE liquidation_order_type = ORDER_TYPE_BUY;
      double theoretical_close_price = future_bid;
      double spread_adjusted_price = liquidation_bid;
      double final_execution_price = liquidation_bid;
      if(positions[i].side == POSITION_TYPE_SELL)
      {
         liquidation_order_type = ORDER_TYPE_SELL;
         theoretical_close_price = future_ask;
         spread_adjusted_price = liquidation_ask;
         final_execution_price = liquidation_ask;
         result.remaining_sell_volume += remaining_volume;
      }
      else
      {
         result.remaining_buy_volume += remaining_volume;
      }

      // Три последовательные оценки позволяют отделить расширение спреда
      // от проскальзывания, не смешивая их в одну непрозрачную поправку.
      double theoretical_profit = 0.0;
      double spread_adjusted_profit = 0.0;
      double final_execution_profit = 0.0;
      if(!OrderCalcProfit(liquidation_order_type, symbol, remaining_volume,
                          positions[i].price_open, theoretical_close_price,
                          theoretical_profit) ||
         !OrderCalcProfit(liquidation_order_type, symbol, remaining_volume,
                          positions[i].price_open, spread_adjusted_price,
                          spread_adjusted_profit))
         return false;

      if(positions[i].side == POSITION_TYPE_BUY)
         final_execution_price -= slippage_price;
      else
         final_execution_price += slippage_price;
      if(final_execution_price <= 0.0)
         return false;

      if(!OrderCalcProfit(liquidation_order_type, symbol, remaining_volume,
                          positions[i].price_open, final_execution_price,
                          final_execution_profit))
         return false;

      double position_future_swap = 0.0;
      double position_rollover_units = 0.0;
      if(!NPACalculateFutureSwap(
            positions[i].side, remaining_volume,
            (datetime)(snapshot_time_msc / 1000),
            swap_assumptions, position_future_swap,
            position_rollover_units))
         return false;

      result.remaining_projected_profit += theoretical_profit;
      result.remaining_swap_estimate += remaining_swap;
      result.future_swap_estimate += position_future_swap;
      if(positions[i].side == POSITION_TYPE_BUY)
         result.future_swap_buy_estimate += position_future_swap;
      else
         result.future_swap_sell_estimate += position_future_swap;
      result.full_liquidation_estimated_profit += final_execution_profit;
      result.full_liquidation_spread_cost +=
         theoretical_profit - spread_adjusted_profit;
      result.full_liquidation_slippage_cost +=
         spread_adjusted_profit - final_execution_profit;
      double position_close_commission = 0.0;
      if(!NPAEstimateCloseCommission(
            remaining_volume, costs, position_close_commission))
         return false;
      result.full_liquidation_commission_estimate +=
         position_close_commission;
      result.full_liquidation_position_count++;
      result.remaining_position_count++;
   }

   if(!target_found)
      return false;

   result.remaining_net_volume =
      result.remaining_buy_volume - result.remaining_sell_volume;
   result.remaining_gross_volume =
      result.remaining_buy_volume + result.remaining_sell_volume;

   // Итоговый Swap ликвидации включает уже начисленную часть остатка
   // и прогноз будущего начисления. Комиссия вычитается отдельно.
   result.full_liquidation_estimated_swap =
      result.remaining_swap_estimate + result.future_swap_estimate;
   result.full_liquidation_estimated_result =
      result.full_liquidation_estimated_profit +
      result.full_liquidation_estimated_swap;
   result.terminal_estimated_result =
      result.closed_estimated_profit + result.closed_estimated_swap +
      result.full_liquidation_estimated_result;

   result.terminal_commission_estimate =
      result.closed_commission_estimate +
      result.full_liquidation_commission_estimate;
   // Slippage и дополнительный spread уже уменьшили OrderCalcProfit,
   // поэтому здесь они отображаются, но повторно не вычитаются.
   result.terminal_net_estimated_result =
      result.terminal_estimated_result - result.terminal_commission_estimate;
   // Полная оценка добавляет выбранную историческую базу корзины.
   // Её полнота ограничена доступной историей и параметром InpLedgerFrom;
   // исторические расходы уже входят в prior_realized_net и повторно не вычитаются.
   result.full_basket_terminal_net_estimated_result =
      prior_realized_net + result.terminal_net_estimated_result;
   result.projected_position_result =
      result.full_basket_terminal_net_estimated_result;
   return true;
}

// Совместимый интерфейс без cost assumptions: все допущения равны нулю.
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
   NPAExecutionCostAssumptions no_costs;
   NPAResetExecutionCostAssumptions(no_costs);
   NPASwapForecastAssumptions no_swap_forecast;
   NPAResetSwapForecastAssumptions(no_swap_forecast);
   return NPAEvaluateOperationAtPriceShiftFromQuoteWithCosts(
      symbol, positions, candidate, base_bid, base_ask,
      snapshot_time_msc, price_shift, no_costs, no_swap_forecast, 0.0, true, result);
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
