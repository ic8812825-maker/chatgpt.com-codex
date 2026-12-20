#ifndef NPA_OPERATION_SCENARIO_MATRIX_MQH
#define NPA_OPERATION_SCENARIO_MATRIX_MQH
#include "NPAOperationScenarioEvaluator.mqh"
struct NPAOperationScenarioMatrixRow
{
 double price_shift,base_bid,base_ask; long snapshot_time_msc;
 double scenario_bid,scenario_ask,closed_estimated_result,remaining_projected_profit,remaining_swap_estimate,projected_position_result;
 double remaining_buy_volume,remaining_sell_volume,remaining_net_volume,remaining_gross_volume;
 int remaining_position_count; bool evaluation_ok;
};
bool NPABuildOperationScenarioMatrix(const string symbol,const NPAPositionRecord &positions[],const NPAOperationCandidate &candidate,const double &price_shifts[],const double base_bid,const double base_ask,const long snapshot_time_msc,NPAOperationScenarioMatrixRow &rows[])
{
 ArrayResize(rows,0); int count=ArraySize(price_shifts); if(count<=0 || ArrayResize(rows,count)!=count) return false;
 bool all_ok=true;
 for(int i=0;i<count;++i)
 {
  rows[i].price_shift=price_shifts[i]; rows[i].base_bid=base_bid; rows[i].base_ask=base_ask; rows[i].snapshot_time_msc=snapshot_time_msc;
  rows[i].scenario_bid=0; rows[i].scenario_ask=0; rows[i].closed_estimated_result=0; rows[i].remaining_projected_profit=0; rows[i].remaining_swap_estimate=0; rows[i].projected_position_result=0;
  rows[i].remaining_buy_volume=0; rows[i].remaining_sell_volume=0; rows[i].remaining_net_volume=0; rows[i].remaining_gross_volume=0; rows[i].remaining_position_count=0; rows[i].evaluation_ok=false;
  NPAOperationScenarioResult v;
  if(!NPAEvaluateOperationAtPriceShiftFromQuote(symbol,positions,candidate,base_bid,base_ask,snapshot_time_msc,price_shifts[i],v)) { all_ok=false; continue; }
  rows[i].scenario_bid=v.scenario_bid; rows[i].scenario_ask=v.scenario_ask;
  rows[i].closed_estimated_result=v.closed_estimated_profit+v.closed_estimated_swap;
  rows[i].remaining_projected_profit=v.remaining_projected_profit; rows[i].remaining_swap_estimate=v.remaining_swap_estimate; rows[i].projected_position_result=v.projected_position_result;
  rows[i].remaining_buy_volume=v.remaining_buy_volume; rows[i].remaining_sell_volume=v.remaining_sell_volume; rows[i].remaining_net_volume=v.remaining_net_volume; rows[i].remaining_gross_volume=v.remaining_gross_volume;
  rows[i].remaining_position_count=v.remaining_position_count; rows[i].evaluation_ok=true;
 }
 return all_ok;
}
#endif
