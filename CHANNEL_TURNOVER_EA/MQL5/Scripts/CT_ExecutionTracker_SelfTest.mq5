#property strict
#include "../Experts/ChannelTurnoverEA/Include/CT_Types.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_ExecutionTracker.mqh"

int g_pass=0,g_fail=0;
void Check(const bool ok,const string label)
{
   if(ok) { g_pass++; Print("[PASS] ",label); }
   else { g_fail++; Print("[FAIL] ",label); }
}

void OnStart()
{
   CT_TrackedLeg leg;
   CT_TrackedDeal deals[];
   Check(CT_ExecutionInitLeg(leg,5001,CT_DIRECTION_BUY,CT_PENDING_STOP,0.50),
         "leg initialized");
   Check(leg.status==CT_EXEC_CREATED,"initial status CREATED");
   Check(CT_ExecutionMarkRequested(leg) && CT_ExecutionMarkWorking(leg),
         "request lifecycle CREATED -> REQUESTED -> WORKING");

   Check(CT_ExecutionApplyDeal(leg,7001,5001,9001,0.25,0.01,0.000001,deals),
         "first partial deal applied");
   Check(leg.status==CT_EXEC_PARTIALLY_FILLED && MathAbs(leg.filled_volume-0.25)<0.000001,
         "partial fill status and volume updated");
   Check(!CT_ExecutionApplyDeal(leg,7001,5001,9001,0.25,0.01,0.000001,deals) &&
         MathAbs(leg.filled_volume-0.25)<0.000001 && ArraySize(deals)==1,
         "duplicate DEAL_TICKET is rejected without double counting");
   Check(CT_ExecutionApplyDeal(leg,7002,5001,9001,0.25,0.01,0.000001,deals),
         "second partial deal applied");
   Check(leg.status==CT_EXEC_FILLED && leg.remaining_volume==0.0 && leg.deals_count==2,
         "multiple fills aggregate to exact requested volume");
   Check(!CT_ExecutionApplyCumulativeFill(leg,0.25,0.01,0.000001),
         "stale cumulative fill cannot roll back a completed leg");

   CT_TrackedLeg cancel_leg;
   CT_TrackedDeal cancel_deals[];
   Check(CT_ExecutionInitLeg(cancel_leg,6001,CT_DIRECTION_SELL,CT_PENDING_LIMIT,1.0),
         "second leg initialized");
   Check(CT_ExecutionMarkRequested(cancel_leg) &&
         CT_ExecutionMarkCancelRequested(cancel_leg),"cancel request state entered");
   Check(CT_ExecutionApplyDeal(cancel_leg,8001,6001,9101,0.10,0.01,0.000001,cancel_deals) &&
         cancel_leg.status==CT_EXEC_CANCEL_REQUESTED,
         "late partial fill does not erase pending cancel state");
   Check(CT_ExecutionSetTerminalStatus(cancel_leg,CT_EXEC_CANCELLED),
         "server-confirmed cancellation recorded");
   Check(!CT_ExecutionApplyDeal(cancel_leg,8002,6001,9101,0.10,0.01,0.000001,cancel_deals),
         "new fill after confirmed cancellation is rejected");

   PrintFormat("CT ExecutionTracker self-test: PASS=%d FAIL=%d",g_pass,g_fail);
}
