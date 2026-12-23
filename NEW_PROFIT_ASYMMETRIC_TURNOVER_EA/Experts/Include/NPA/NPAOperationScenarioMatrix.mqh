#ifndef NPA_OPERATION_SCENARIO_MATRIX_MQH
#define NPA_OPERATION_SCENARIO_MATRIX_MQH

#include "NPAOperationScenarioEvaluator.mqh"

struct NPAOperationScenarioMatrixRow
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
   double closed_estimated_result;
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
   bool   prior_history_scope_starts_at_zero;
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
   bool   evaluation_ok;
};

bool NPABuildOperationScenarioMatrix(
   const string symbol,
   const NPAPositionRecord &positions[],
   const NPAOperationCandidate &candidate,
   const double &price_shifts[],
   const double base_bid,
   const double base_ask,
   const long snapshot_time_msc,
   const NPAExecutionCostAssumptions &costs,
   const NPASwapForecastAssumptions &swap_assumptions,
   const double prior_realized_net,
   const bool prior_history_scope_starts_at_zero,
   NPAOperationScenarioMatrixRow &rows[])
{
   ArrayResize(rows, 0);
   const int count = ArraySize(price_shifts);
   if(count <= 0 || ArrayResize(rows, count) != count)
      return false;

   bool all_ok = true;
   for(int i = 0; i < count; ++i)
   {
      rows[i].price_shift = price_shifts[i];
      rows[i].base_bid = base_bid;
      rows[i].base_ask = base_ask;
      rows[i].snapshot_time_msc = snapshot_time_msc;
      rows[i].scenario_bid = 0.0;
      rows[i].scenario_ask = 0.0;
      rows[i].liquidation_bid = 0.0;
      rows[i].liquidation_ask = 0.0;
      rows[i].closed_estimated_profit = 0.0;
      rows[i].closed_estimated_swap = 0.0;
      rows[i].closed_estimated_result = 0.0;
      rows[i].closed_slippage_cost = 0.0;
      rows[i].closed_commission_estimate = 0.0;
      rows[i].remaining_projected_profit = 0.0;
      rows[i].remaining_swap_estimate = 0.0;
      rows[i].future_swap_estimate = 0.0;
      rows[i].future_swap_buy_estimate = 0.0;
      rows[i].future_swap_sell_estimate = 0.0;
      rows[i].full_liquidation_estimated_profit = 0.0;
      rows[i].full_liquidation_estimated_swap = 0.0;
      rows[i].full_liquidation_estimated_result = 0.0;
      rows[i].full_liquidation_spread_cost = 0.0;
      rows[i].full_liquidation_slippage_cost = 0.0;
      rows[i].full_liquidation_commission_estimate = 0.0;
      rows[i].prior_realized_net = prior_realized_net;
      rows[i].prior_history_scope_starts_at_zero = prior_history_scope_starts_at_zero;
      rows[i].terminal_estimated_result = 0.0;
      rows[i].full_basket_terminal_net_estimated_result = 0.0;
      rows[i].terminal_commission_estimate = 0.0;
      rows[i].terminal_net_estimated_result = 0.0;
      rows[i].full_liquidation_position_count = 0;
      rows[i].projected_position_result = 0.0;
      rows[i].remaining_buy_volume = 0.0;
      rows[i].remaining_sell_volume = 0.0;
      rows[i].remaining_net_volume = 0.0;
      rows[i].remaining_gross_volume = 0.0;
      rows[i].remaining_position_count = 0;
      rows[i].evaluation_ok = false;

      NPAOperationScenarioResult value;
      if(!NPAEvaluateOperationAtPriceShiftFromQuoteWithCosts(
            symbol, positions, candidate, base_bid, base_ask,
            snapshot_time_msc, price_shifts[i], costs, swap_assumptions,
            prior_realized_net, prior_history_scope_starts_at_zero, value))
      {
         all_ok = false;
         continue;
      }

      rows[i].scenario_bid = value.scenario_bid;
      rows[i].scenario_ask = value.scenario_ask;
      rows[i].liquidation_bid = value.liquidation_bid;
      rows[i].liquidation_ask = value.liquidation_ask;
      rows[i].closed_estimated_profit = value.closed_estimated_profit;
      rows[i].closed_estimated_swap = value.closed_estimated_swap;
      rows[i].closed_estimated_result =
         value.closed_estimated_profit + value.closed_estimated_swap;
      rows[i].closed_slippage_cost = value.closed_slippage_cost;
      rows[i].closed_commission_estimate = value.closed_commission_estimate;
      rows[i].remaining_projected_profit = value.remaining_projected_profit;
      rows[i].remaining_swap_estimate = value.remaining_swap_estimate;
      rows[i].future_swap_estimate = value.future_swap_estimate;
      rows[i].future_swap_buy_estimate = value.future_swap_buy_estimate;
      rows[i].future_swap_sell_estimate = value.future_swap_sell_estimate;
      rows[i].full_liquidation_estimated_profit = value.full_liquidation_estimated_profit;
      rows[i].full_liquidation_estimated_swap = value.full_liquidation_estimated_swap;
      rows[i].full_liquidation_estimated_result = value.full_liquidation_estimated_result;
      rows[i].full_liquidation_spread_cost = value.full_liquidation_spread_cost;
      rows[i].full_liquidation_slippage_cost = value.full_liquidation_slippage_cost;
      rows[i].full_liquidation_commission_estimate = value.full_liquidation_commission_estimate;
      rows[i].prior_realized_net = value.prior_realized_net;
      rows[i].prior_history_scope_starts_at_zero = value.prior_history_scope_starts_at_zero;
      rows[i].terminal_estimated_result = value.terminal_estimated_result;
      rows[i].full_basket_terminal_net_estimated_result =
         value.full_basket_terminal_net_estimated_result;
      rows[i].terminal_commission_estimate = value.terminal_commission_estimate;
      rows[i].terminal_net_estimated_result = value.terminal_net_estimated_result;
      rows[i].full_liquidation_position_count = value.full_liquidation_position_count;
      rows[i].projected_position_result = value.projected_position_result;
      rows[i].remaining_buy_volume = value.remaining_buy_volume;
      rows[i].remaining_sell_volume = value.remaining_sell_volume;
      rows[i].remaining_net_volume = value.remaining_net_volume;
      rows[i].remaining_gross_volume = value.remaining_gross_volume;
      rows[i].remaining_position_count = value.remaining_position_count;
      rows[i].evaluation_ok = true;
   }

   return all_ok;
}

#endif // NPA_OPERATION_SCENARIO_MATRIX_MQH
