#ifndef CHANNEL_TURNOVER_CT_EXECUTION_TRACKER_MQH
#define CHANNEL_TURNOVER_CT_EXECUTION_TRACKER_MQH
#include "CT_Types.mqh"

enum CT_ExecutionStatus {
   CT_EXEC_UNKNOWN=0, CT_EXEC_CREATED, CT_EXEC_REQUESTED, CT_EXEC_WORKING,
   CT_EXEC_PARTIALLY_FILLED, CT_EXEC_FILLED, CT_EXEC_CANCEL_REQUESTED,
   CT_EXEC_CANCELLED, CT_EXEC_REJECTED, CT_EXEC_EXPIRED, CT_EXEC_CONFLICT,
   CT_EXEC_RECONCILIATION_REQUIRED
};

struct CT_TrackedDeal {
   ulong deal_ticket;
   ulong order_ticket;
   ulong position_identifier;
   double volume;
};

struct CT_TrackedLeg {
   ulong order_ticket;
   CT_Direction direction;
   CT_PendingKind kind;
   double requested_volume;
   double filled_volume;
   double remaining_volume;
   CT_ExecutionStatus status;
   int deals_count;
};

struct CT_TrackedPair {
   string pair_id;
   CT_TrackedLeg stop_leg;
   CT_TrackedLeg limit_leg;
   bool recovery_required;
};

bool CT_ExecutionInitLeg(CT_TrackedLeg &leg,const ulong ticket,const CT_Direction direction,
                         const CT_PendingKind kind,const double requested_volume)
{
   if(ticket==0 || direction==CT_DIRECTION_NONE || kind==CT_PENDING_NONE ||
      !MathIsValidNumber(requested_volume) || requested_volume<=0.0) return false;
   leg.order_ticket=ticket; leg.direction=direction; leg.kind=kind;
   leg.requested_volume=requested_volume; leg.filled_volume=0.0;
   leg.remaining_volume=requested_volume; leg.status=CT_EXEC_CREATED; leg.deals_count=0;
   return true;
}

bool CT_ExecutionMarkRequested(CT_TrackedLeg &leg)
{
   if(leg.order_ticket==0 || leg.status!=CT_EXEC_CREATED) return false;
   leg.status=CT_EXEC_REQUESTED;
   return true;
}

bool CT_ExecutionMarkWorking(CT_TrackedLeg &leg)
{
   if(leg.order_ticket==0 ||
      (leg.status!=CT_EXEC_CREATED && leg.status!=CT_EXEC_REQUESTED &&
       leg.status!=CT_EXEC_WORKING)) return false;
   leg.status=CT_EXEC_WORKING;
   return true;
}

bool CT_ExecutionMarkCancelRequested(CT_TrackedLeg &leg)
{
   if(leg.order_ticket==0 || leg.status==CT_EXEC_FILLED ||
      leg.status==CT_EXEC_CANCELLED || leg.status==CT_EXEC_REJECTED ||
      leg.status==CT_EXEC_EXPIRED || leg.status==CT_EXEC_CONFLICT ||
      leg.status==CT_EXEC_RECONCILIATION_REQUIRED) return false;
   leg.status=CT_EXEC_CANCEL_REQUESTED;
   return true;
}

// Feed cumulative server-confirmed fill volume. Repeated values are no-ops; older values are rejected.
bool CT_ExecutionApplyCumulativeFill(CT_TrackedLeg &leg,const double cumulative_filled,
                                     const double volume_step,const double tolerance)
{
   if(leg.order_ticket==0 || !MathIsValidNumber(cumulative_filled) ||
      !MathIsValidNumber(volume_step) || !MathIsValidNumber(tolerance) ||
      cumulative_filled<0.0 || volume_step<=0.0 || tolerance<0.0 ||
      cumulative_filled>leg.requested_volume+tolerance) return false;
   if(cumulative_filled+tolerance<leg.filled_volume) return false;
   if(leg.status==CT_EXEC_CANCELLED || leg.status==CT_EXEC_REJECTED ||
      leg.status==CT_EXEC_EXPIRED || leg.status==CT_EXEC_CONFLICT ||
      leg.status==CT_EXEC_RECONCILIATION_REQUIRED)
   {
      if(cumulative_filled>leg.filled_volume+tolerance)
      {
         if(leg.status!=CT_EXEC_CONFLICT &&
            leg.status!=CT_EXEC_RECONCILIATION_REQUIRED) leg.status=CT_EXEC_CONFLICT;
         return false;
      }
      return true; // same cumulative volume is an idempotent terminal no-op
   }
   double bounded=MathMin(cumulative_filled,leg.requested_volume);
   double steps=bounded/volume_step;
   if(MathAbs(steps-MathRound(steps))*volume_step>tolerance) return false;
   leg.filled_volume=bounded;
   leg.remaining_volume=MathMax(0.0,leg.requested_volume-bounded);
   if(leg.remaining_volume<=tolerance) {leg.remaining_volume=0.0;leg.status=CT_EXEC_FILLED;}
   else if(leg.filled_volume>tolerance)
   {
      if(leg.status!=CT_EXEC_CANCEL_REQUESTED) leg.status=CT_EXEC_PARTIALLY_FILLED;
   }
   else if(leg.status==CT_EXEC_CREATED || leg.status==CT_EXEC_REQUESTED) { /* retain request phase */ }
   else if(leg.status!=CT_EXEC_CANCEL_REQUESTED) leg.status=CT_EXEC_WORKING;
   return true;
}

bool CT_ExecutionApplyDeal(CT_TrackedLeg &leg,const ulong deal_ticket,
                            const ulong order_ticket,const ulong position_identifier,
                            const double deal_volume,const double volume_step,
                            const double tolerance,CT_TrackedDeal &seen_deals[])
{
   if(deal_ticket==0 || order_ticket==0 || position_identifier==0 ||
      order_ticket!=leg.order_ticket || !MathIsValidNumber(deal_volume) ||
      deal_volume<=0.0) return false;
   for(int i=0;i<ArraySize(seen_deals);i++)
      if(seen_deals[i].deal_ticket==deal_ticket) return false;
   int n=ArraySize(seen_deals);
   if(ArrayResize(seen_deals,n+1)!=n+1) return false;
   double next_filled=leg.filled_volume+deal_volume;
   if(!CT_ExecutionApplyCumulativeFill(leg,next_filled,volume_step,tolerance))
   {
      ArrayResize(seen_deals,n);
      return false;
   }
   seen_deals[n].deal_ticket=deal_ticket;
   seen_deals[n].order_ticket=order_ticket;
   seen_deals[n].position_identifier=position_identifier;
   seen_deals[n].volume=deal_volume;
   leg.deals_count++;
   return true;
}

bool CT_ExecutionSetTerminalStatus(CT_TrackedLeg &leg,const CT_ExecutionStatus status)
{
   if(status!=CT_EXEC_CANCELLED && status!=CT_EXEC_REJECTED &&
      status!=CT_EXEC_EXPIRED && status!=CT_EXEC_CONFLICT &&
      status!=CT_EXEC_RECONCILIATION_REQUIRED) return false;
   if(leg.status==CT_EXEC_FILLED || leg.status==CT_EXEC_CANCELLED ||
      leg.status==CT_EXEC_REJECTED || leg.status==CT_EXEC_EXPIRED ||
      leg.status==CT_EXEC_CONFLICT || leg.status==CT_EXEC_RECONCILIATION_REQUIRED) return false;
   leg.status=status;
   return true;
}

bool CT_ExecutionPairFullyFilled(const CT_TrackedPair &pair)
{
   return (pair.stop_leg.status==CT_EXEC_FILLED && pair.limit_leg.status==CT_EXEC_FILLED &&
           pair.stop_leg.remaining_volume==0.0 && pair.limit_leg.remaining_volume==0.0 &&
           !pair.recovery_required);
}

bool CT_ExecutionPairNeedsRecovery(const CT_TrackedPair &pair)
{
   if(pair.recovery_required) return true;
   if(pair.stop_leg.status==CT_EXEC_REJECTED || pair.stop_leg.status==CT_EXEC_CANCELLED ||
      pair.stop_leg.status==CT_EXEC_EXPIRED || pair.stop_leg.status==CT_EXEC_CANCEL_REQUESTED ||
      pair.stop_leg.status==CT_EXEC_CONFLICT ||
      pair.stop_leg.status==CT_EXEC_RECONCILIATION_REQUIRED ||
      pair.limit_leg.status==CT_EXEC_REJECTED || pair.limit_leg.status==CT_EXEC_CANCELLED ||
      pair.limit_leg.status==CT_EXEC_EXPIRED || pair.limit_leg.status==CT_EXEC_CANCEL_REQUESTED ||
      pair.limit_leg.status==CT_EXEC_CONFLICT ||
      pair.limit_leg.status==CT_EXEC_RECONCILIATION_REQUIRED)
      return true;
   // Any asymmetric fill is an unresolved state; never infer that the pair is complete.
   if(pair.stop_leg.filled_volume>0.0 || pair.limit_leg.filled_volume>0.0)
      return !CT_ExecutionPairFullyFilled(pair);
   return false;
}
#endif
