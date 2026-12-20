#ifndef NPA_OPERATION_SCENARIO_COMPARISON_MQH
#define NPA_OPERATION_SCENARIO_COMPARISON_MQH
#include "NPAOperationScenarioMatrix.mqh"
struct NPAOperationScenarioComparisonRow
{
 int candidate_index; ENUM_NPA_OPERATION_KIND operation_kind; ulong target_ticket;
 double close_volume,price_shift,base_bid,base_ask; long snapshot_time_msc;
 double scenario_bid,scenario_ask,closed_estimated_result,remaining_projected_profit,remaining_swap_estimate,projected_position_result;
 double remaining_buy_volume,remaining_sell_volume,remaining_net_volume,remaining_gross_volume;
 int remaining_position_count; bool evaluation_ok;
};
bool NPABuildOperationScenarioComparison(const string symbol,const NPAPositionRecord &positions[],const NPAOperationCandidate &candidates[],const double &price_shifts[],NPAOperationScenarioComparisonRow &rows[])
{
 ArrayResize(rows,0); int nc=ArraySize(candidates), ns=ArraySize(price_shifts);
 if(nc<=0 || ns<=0) return false; int total=nc*ns; if(total<=0 || ArrayResize(rows,total)!=total) return false;
 MqlTick tick; if(!SymbolInfoTick(symbol,tick) || tick.bid<=0 || tick.ask<=0 || tick.ask<tick.bid) return false;
 bool all_ok=true; int out=0;
 for(int c=0;c<nc;++c)
 {
  NPAOperationScenarioMatrixRow m[];
  bool ok=NPABuildOperationScenarioMatrix(symbol,positions,candidates[c],price_shifts,tick.bid,tick.ask,(long)tick.time_msc,m);
  if(!ok) all_ok=false;
  for(int s=0;s<ns;++s)
  {
   int k=out++; rows[k].candidate_index=c; rows[k].operation_kind=candidates[c].kind; rows[k].target_ticket=candidates[c].target_ticket;
   rows[k].close_volume=candidates[c].normalized_close_volume; rows[k].price_shift=price_shifts[s];
   rows[k].base_bid=tick.bid; rows[k].base_ask=tick.ask; rows[k].snapshot_time_msc=(long)tick.time_msc;
   rows[k].scenario_bid=m[s].scenario_bid; rows[k].scenario_ask=m[s].scenario_ask; rows[k].closed_estimated_result=m[s].closed_estimated_result;
   rows[k].remaining_projected_profit=m[s].remaining_projected_profit; rows[k].remaining_swap_estimate=m[s].remaining_swap_estimate; rows[k].projected_position_result=m[s].projected_position_result;
   rows[k].remaining_buy_volume=m[s].remaining_buy_volume; rows[k].remaining_sell_volume=m[s].remaining_sell_volume; rows[k].remaining_net_volume=m[s].remaining_net_volume; rows[k].remaining_gross_volume=m[s].remaining_gross_volume;
   rows[k].remaining_position_count=m[s].remaining_position_count; rows[k].evaluation_ok=m[s].evaluation_ok;
  }
 }
 return all_ok;
}
#endif
