#ifndef NPA_OPERATION_SCENARIO_COMPARISON_MQH
#define NPA_OPERATION_SCENARIO_COMPARISON_MQH

#include "NPAOperationScenarioMatrix.mqh"

struct NPAOperationScenarioComparisonRow
{
   int    candidate_index;
   ENUM_NPA_OPERATION_KIND operation_kind;
   ulong  target_ticket;
   double close_volume;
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

bool NPABuildOperationScenarioComparison(
   const string symbol,
   const NPAPositionRecord &positions[],
   const NPAOperationCandidate &candidates[],
   const double &price_shifts[],
   const NPAExecutionCostAssumptions &costs,
   const NPASwapForecastAssumptions &swap_assumptions,
   const double prior_realized_net,
   const bool prior_history_scope_starts_at_zero,
   NPAOperationScenarioComparisonRow &rows[])
{
   ArrayResize(rows, 0);
   const int candidate_count = ArraySize(candidates);
   const int shift_count = ArraySize(price_shifts);
   if(candidate_count <= 0 || shift_count <= 0)
      return false;

   const int total_rows = candidate_count * shift_count;
   if(total_rows <= 0 || ArrayResize(rows, total_rows) != total_rows)
      return false;

   MqlTick tick;
   if(!SymbolInfoTick(symbol, tick) || tick.bid <= 0.0 ||
      tick.ask <= 0.0 || tick.ask < tick.bid)
      return false;

   bool all_ok = true;
   int output_index = 0;
   for(int c = 0; c < candidate_count; ++c)
   {
      NPAOperationScenarioMatrixRow matrix[];
      const bool matrix_ok = NPABuildOperationScenarioMatrix(
         symbol, positions, candidates[c], price_shifts,
         tick.bid, tick.ask, (long)tick.time_msc, costs, swap_assumptions,
         prior_realized_net, prior_history_scope_starts_at_zero, matrix);
      if(!matrix_ok)
         all_ok = false;

      for(int s = 0; s < shift_count; ++s)
      {
         const int out = output_index++;
         rows[out].candidate_index = c;
         rows[out].operation_kind = candidates[c].kind;
         rows[out].target_ticket = candidates[c].target_ticket;
         rows[out].close_volume = candidates[c].normalized_close_volume;
         rows[out].price_shift = price_shifts[s];
         rows[out].base_bid = tick.bid;
         rows[out].base_ask = tick.ask;
         rows[out].snapshot_time_msc = (long)tick.time_msc;
         rows[out].scenario_bid = matrix[s].scenario_bid;
         rows[out].scenario_ask = matrix[s].scenario_ask;
         rows[out].liquidation_bid = matrix[s].liquidation_bid;
         rows[out].liquidation_ask = matrix[s].liquidation_ask;
         rows[out].closed_estimated_profit = matrix[s].closed_estimated_profit;
         rows[out].closed_estimated_swap = matrix[s].closed_estimated_swap;
         rows[out].closed_estimated_result = matrix[s].closed_estimated_result;
         rows[out].closed_slippage_cost = matrix[s].closed_slippage_cost;
         rows[out].closed_commission_estimate = matrix[s].closed_commission_estimate;
         rows[out].remaining_projected_profit = matrix[s].remaining_projected_profit;
         rows[out].remaining_swap_estimate = matrix[s].remaining_swap_estimate;
         rows[out].future_swap_estimate = matrix[s].future_swap_estimate;
         rows[out].future_swap_buy_estimate = matrix[s].future_swap_buy_estimate;
         rows[out].future_swap_sell_estimate = matrix[s].future_swap_sell_estimate;
         rows[out].full_liquidation_estimated_profit = matrix[s].full_liquidation_estimated_profit;
         rows[out].full_liquidation_estimated_swap = matrix[s].full_liquidation_estimated_swap;
         rows[out].full_liquidation_estimated_result = matrix[s].full_liquidation_estimated_result;
         rows[out].full_liquidation_spread_cost = matrix[s].full_liquidation_spread_cost;
         rows[out].full_liquidation_slippage_cost = matrix[s].full_liquidation_slippage_cost;
         rows[out].full_liquidation_commission_estimate = matrix[s].full_liquidation_commission_estimate;
         rows[out].prior_realized_net = matrix[s].prior_realized_net;
         rows[out].prior_history_scope_starts_at_zero = matrix[s].prior_history_scope_starts_at_zero;
         rows[out].terminal_estimated_result = matrix[s].terminal_estimated_result;
         rows[out].full_basket_terminal_net_estimated_result =
            matrix[s].full_basket_terminal_net_estimated_result;
         rows[out].terminal_commission_estimate = matrix[s].terminal_commission_estimate;
         rows[out].terminal_net_estimated_result = matrix[s].terminal_net_estimated_result;
         rows[out].full_liquidation_position_count = matrix[s].full_liquidation_position_count;
         rows[out].projected_position_result = matrix[s].projected_position_result;
         rows[out].remaining_buy_volume = matrix[s].remaining_buy_volume;
         rows[out].remaining_sell_volume = matrix[s].remaining_sell_volume;
         rows[out].remaining_net_volume = matrix[s].remaining_net_volume;
         rows[out].remaining_gross_volume = matrix[s].remaining_gross_volume;
         rows[out].remaining_position_count = matrix[s].remaining_position_count;
         rows[out].evaluation_ok = matrix[s].evaluation_ok;
      }
   }

   return all_ok;
}

#endif // NPA_OPERATION_SCENARIO_COMPARISON_MQH
