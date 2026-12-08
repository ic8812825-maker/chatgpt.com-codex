#ifndef CHANNEL_TURNOVER_CT_EXECUTION_TRACKER_MQH
#define CHANNEL_TURNOVER_CT_EXECUTION_TRACKER_MQH
#include "CT_Types.mqh"

enum CT_ExecutionStatus {
   CT_EXEC_UNKNOWN=0, CT_EXEC_WAITING, CT_EXEC_PARTIAL, CT_EXEC_FILLED,
   CT_EXEC_CANCELLED, CT_EXEC_REJECTED, CT_EXEC_CONFLICT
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
   leg.remaining_volume=requested_volume; leg.status=CT_EXEC_WAITING; leg.deals_count=0;
   return true;
}

// Feed cumulative server-confirmed fill volume. Repeated/out-of-order updates are idempotent.
bool CT_ExecutionApplyCumulativeFill(CT_TrackedLeg &leg,const double cumulative_filled,
                                     const double volume_step,const double tolerance)
{
   if(leg.order_ticket==0 || !MathIsValidNumber(cumulative_filled) ||
      !MathIsValidNumber(volume_step) || !MathIsValidNumber(tolerance) ||
      cumulative_filled<0.0 || volume_step<=0.0 || tolerance<0.0 ||
      cumulative_filled>leg.requested_volume+tolerance) return false;
   if(cumulative_filled+tolerance<leg.filled_volume) return false;
   if((leg.status==CT_EXEC_CANCELLED || leg.status==CT_EXEC_REJECTED) &&
      cumulative_filled>leg.filled_volume+tolerance)
   {
      leg.status=CT_EXEC_CONFLICT;
      return false;
   }
   double bounded=MathMin(cumulative_filled,leg.requested_volume);
   double steps=bounded/volume_step;
   if(MathAbs(steps-MathRound(steps))*volume_step>tolerance) return false;
   leg.filled_volume=bounded;
   leg.remaining_volume=MathMax(0.0,leg.requested_volume-bounded);
   if(leg.remaining_volume<=tolerance) {leg.remaining_volume=0.0;leg.status=CT_EXEC_FILLED;}
   else if(leg.filled_volume>tolerance) leg.status=CT_EXEC_PARTIAL;
   else leg.status=CT_EXEC_WAITING;
   return true;
}

bool CT_ExecutionSetTerminalStatus(CT_TrackedLeg &leg,const CT_ExecutionStatus status)
{
   if(status!=CT_EXEC_CANCELLED && status!=CT_EXEC_REJECTED && status!=CT_EXEC_CONFLICT)
      return false;
   if(leg.status==CT_EXEC_FILLED) return false;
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
      pair.stop_leg.status==CT_EXEC_CONFLICT || pair.limit_leg.status==CT_EXEC_REJECTED ||
      pair.limit_leg.status==CT_EXEC_CANCELLED || pair.limit_leg.status==CT_EXEC_CONFLICT)
      return true;
   // Any asymmetric fill is an unresolved state; never infer that the pair is complete.
   if(pair.stop_leg.filled_volume>0.0 || pair.limit_leg.filled_volume>0.0)
      return !CT_ExecutionPairFullyFilled(pair);
   return false;
}
#endif
