#ifndef NPA_OPERATION_SCENARIO_COMPARISON_MQH
#define NPA_OPERATION_SCENARIO_COMPARISON_MQH

#include "NPAOperationScenarioMatrix.mqh"

// Плоская строка общей таблицы: один кандидат на одном ценовом сдвиге.
struct NPAOperationScenarioComparisonRow
{
   int    candidate_index;
   ENUM_NPA_OPERATION_KIND operation_kind;
   ulong  target_ticket;
   double close_volume;
   double price_shift;
   double scenario_bid;
   double scenario_ask;
   double closed_estimated_result;
   double remaining_projected_profit;
   double remaining_swap_estimate;
   double projected_position_result;
   double remaining_buy_volume;
   double remaining_sell_volume;
   double remaining_net_volume;
   double remaining_gross_volume;
   int    remaining_position_count;
   bool   evaluation_ok;
};

// Все кандидаты оцениваются на одном и том же массиве ценовых сдвигов.
// Порядок: сначала кандидаты, затем сдвиги. Автоматического ранжирования нет.
bool NPABuildOperationScenarioComparison(
   const string symbol,
   const NPAPositionRecord &positions[],
   const NPAOperationCandidate &candidates[],
   const double &price_shifts[],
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

   bool all_ok = true;
   int output_index = 0;
   for(int c = 0; c < candidate_count; ++c)
   {
      NPAOperationScenarioMatrixRow matrix[];
      const bool matrix_ok = NPABuildOperationScenarioMatrix(
         symbol, positions, candidates[c], price_shifts, matrix);
      if(!matrix_ok)
         all_ok = false;

      for(int s = 0; s < shift_count; ++s)
      {
         NPAOperationScenarioComparisonRow row;
         row.candidate_index = c;
         row.operation_kind = candidates[c].kind;
         row.target_ticket = candidates[c].target_ticket;
         row.close_volume = candidates[c].normalized_close_volume;
         row.price_shift = price_shifts[s];
         row.scenario_bid = matrix[s].scenario_bid;
         row.scenario_ask = matrix[s].scenario_ask;
         row.closed_estimated_result = matrix[s].closed_estimated_result;
         row.remaining_projected_profit = matrix[s].remaining_projected_profit;
         row.remaining_swap_estimate = matrix[s].remaining_swap_estimate;
         row.projected_position_result = matrix[s].projected_position_result;
         row.remaining_buy_volume = matrix[s].remaining_buy_volume;
         row.remaining_sell_volume = matrix[s].remaining_sell_volume;
         row.remaining_net_volume = matrix[s].remaining_net_volume;
         row.remaining_gross_volume = matrix[s].remaining_gross_volume;
         row.remaining_position_count = matrix[s].remaining_position_count;
         row.evaluation_ok = matrix[s].evaluation_ok;
         rows[output_index++] = row;
      }
   }
   return all_ok;
}

#endif // NPA_OPERATION_SCENARIO_COMPARISON_MQH
