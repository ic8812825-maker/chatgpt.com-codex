#ifndef CHANNEL_TURNOVER_CT_STRATEGY_CONTROLLER_MQH
#define CHANNEL_TURNOVER_CT_STRATEGY_CONTROLLER_MQH
#include "CT_Types.mqh"
#include "CT_AccountSnapshot.mqh"
#include "CT_Invariants.mqh"
#include "CT_StateMachine.mqh"
#include "CT_StateStore.mqh"
#include "CT_Logger.mqh"

struct CT_Controller {
   CT_State state; int cycle_id; int generation; double t1; double t2; double t3;
   CT_T2Evidence t2_evidence; bool role_decision_approved; bool restored_from_checkpoint;
};
void CT_ControllerInit(CT_Controller &c,const string symbol,const long magic)
{
   c.state=CT_STATE_IDLE; c.cycle_id=0; c.generation=0; c.t1=0.0; c.t2=0.0; c.t3=0.0;
   c.t2_evidence.branch_selected=false; c.t2_evidence.selected_stop_filled=false;
   c.t2_evidence.selected_limit_filled=false; c.t2_evidence.initial_loser_closed=false;
   c.t2_evidence.opposite_pair_cancelled=false; c.t2_evidence.initial_survivor_present=false;
   c.role_decision_approved=false; c.restored_from_checkpoint=false;
   CT_State restored; int cycle=0,gen=0; double p1=0,p2=0,p3=0;
   if(CT_LoadCycleState(symbol,magic,restored,cycle,gen,p1,p2,p3))
   {
      c.state=restored; c.cycle_id=cycle; c.generation=gen; c.t1=p1; c.t2=p2; c.t3=p3;
      c.restored_from_checkpoint=true;
      CT_LogState("Controller",c.state,"Checkpoint loaded; T1 will not be restarted. Read-only book reconciliation is required.");
   }
}
bool CT_ControllerReconcileRestored(CT_Controller &c,const CT_AccountSnapshot &s)
{
   if(!c.restored_from_checkpoint) return true;
   if(!s.valid || !s.hedging_account || s.unmanaged_positions>0 || s.unmanaged_pending>0) return false;
   bool match=false;
   if(c.state==CT_STATE_IDLE) match=(s.matching_positions==0 && s.matching_pending==0);
   else if(c.state==CT_STATE_T1_READY) match=CT_CheckInitialBook(s.matching_positions,s.matching_pending);
   else if(c.state==CT_STATE_T2_READY) match=(s.matching_positions==3 && s.matching_pending==0);
   else if(c.state==CT_STATE_T3_PENDING || c.state==CT_STATE_T3_THREE_OPEN ||
           c.state==CT_STATE_NEXT_POINT_PENDING || c.state==CT_STATE_REBUILT)
      match=CT_CheckCompletedBook(s.matching_positions,s.matching_pending);
   // Any saved intermediate state is ambiguous and remains fail-closed.
   if(!match) {c.state=CT_STATE_ERROR_RECOVERY;return false;}
   c.restored_from_checkpoint=false;
   return true;
}
bool CT_ControllerTransition(CT_Controller &c,const CT_State requested,
                             const int open_count,const int pending_count)
{
   CT_State next;
   if(!CT_TryTransition(c.state,requested,c.t2_evidence,open_count,pending_count,
                        c.role_decision_approved,next))
   { CT_LogBlock("StateMachine","Transition rejected by invariant or unresolved owner decision."); return false; }
   c.state=next;
   return true;
}
#endif
