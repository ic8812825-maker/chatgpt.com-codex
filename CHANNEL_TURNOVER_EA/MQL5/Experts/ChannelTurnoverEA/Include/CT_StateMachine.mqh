#ifndef CHANNEL_TURNOVER_CT_STATE_MACHINE_MQH
#define CHANNEL_TURNOVER_CT_STATE_MACHINE_MQH
#include "CT_Types.mqh"
#include "CT_Invariants.mqh"
// State transitions are gates only. No transition dispatches a trade operation.
bool CT_TryTransition(const CT_State current,const CT_State requested,
                      const CT_T2Evidence &t2,const int open_count,const int pending_count,
                      const bool role_decision_approved,CT_State &next)
{
 next=current;
 if(requested==CT_STATE_ERROR_RECOVERY) {next=requested;return true;}
 switch(current)
 {
  case CT_STATE_IDLE:
   if(requested==CT_STATE_T1_STARTUP_PENDING) {next=requested;return true;} break;
  case CT_STATE_T1_STARTUP_PENDING:
   if(requested==CT_STATE_T1_READY&&CT_CheckInitialBook(open_count,pending_count)) {next=requested;return true;} break;
  case CT_STATE_T1_READY:
   if(requested==CT_STATE_T2_BRANCH_TRIGGERED) {next=requested;return true;} break;
  case CT_STATE_T2_BRANCH_TRIGGERED:
   if(requested==CT_STATE_T2_RESOLUTION) {next=requested;return true;} break;
  case CT_STATE_T2_RESOLUTION:
   if(requested==CT_STATE_T2_READY&&CT_CheckT2Evidence(t2)) {next=requested;return true;} break;
  case CT_STATE_T2_READY:
   if(requested==CT_STATE_T3_PENDING) {next=requested;return true;} break;
  case CT_STATE_T3_PENDING:
   if(requested==CT_STATE_T3_EXECUTING) {next=requested;return true;} break;
  case CT_STATE_T3_EXECUTING:
   // T3 may not be marked complete unless the original T2 survivor is still present.
   if(requested==CT_STATE_T3_THREE_OPEN&&open_count==3&&t2.initial_survivor_present)
   {next=requested;return true;} break;
  case CT_STATE_T3_THREE_OPEN:
   if(requested==CT_STATE_NEXT_POINT_PENDING) {next=requested;return true;} break;
  case CT_STATE_NEXT_POINT_PENDING:
   if(requested==CT_STATE_POINT_EXECUTING) {next=requested;return true;} break;
  case CT_STATE_POINT_EXECUTING:
   if(requested==CT_STATE_REBUILD_READY&&role_decision_approved) {next=requested;return true;} break;
  case CT_STATE_REBUILD_READY:
   if(requested==CT_STATE_VERIFY_BOOK&&role_decision_approved) {next=requested;return true;} break;
  case CT_STATE_VERIFY_BOOK:
   if(requested==CT_STATE_REBUILT&&role_decision_approved&&CT_CheckCompletedBook(open_count,pending_count))
   {next=requested;return true;} break;
  case CT_STATE_REBUILT:
   if(requested==CT_STATE_NEXT_POINT_PENDING) {next=requested;return true;} break;
  default: break;
 }
 return false;
}
#endif
