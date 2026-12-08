#property strict
#include "../Experts/ChannelTurnoverEA/Include/CT_Types.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_Channel.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_PointPlanner.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_Invariants.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_StateMachine.mqh"
int OnStart()
{
 int passed=0,failed=0;
 double expected[4][6]={{100,110,100,110,100,110},{100,110,120,110,120,110},
                        {100,90,100,90,100,90},{100,90,80,90,80,90}};
 int dirs[4]={1,1,-1,-1};
 CT_Branch branches[4]={CT_BRANCH_REVERSAL,CT_BRANCH_CONTINUATION,CT_BRANCH_REVERSAL,CT_BRANCH_CONTINUATION};
 for(int c=0;c<4;c++)
 {
  CT_Point p[]; bool ok=CT_PlanInitialPoints(100.0,10.0,dirs[c],branches[c],p);
  if(!ok||p[0].price!=expected[c][0]||p[1].price!=expected[c][1]||p[2].price!=expected[c][2]) {failed++;continue;}
  CT_Point prev=p[1],last=p[2];
  for(int n=3;n<6;n++)
  {
   CT_Point next;
   if(!CT_PlanNextPoint(last,prev,10.0,next)||next.price!=expected[c][n]) {ok=false;break;}
   prev=last;last=next;
  }
  if(ok) passed++; else failed++;
 }
 CT_T2Evidence e;
 e.branch_selected=true;e.selected_stop_filled=true;e.selected_limit_filled=false;
 e.initial_loser_closed=true;e.opposite_pair_cancelled=true;e.initial_survivor_present=true;
 CT_State next_state;
 if(!CT_TryTransition(CT_STATE_T2_RESOLUTION,CT_STATE_T2_READY,e,3,0,false,next_state)) passed++; else failed++;
 e.selected_limit_filled=true;
 if(CT_TryTransition(CT_STATE_T2_RESOLUTION,CT_STATE_T2_READY,e,3,0,false,next_state)) passed++; else failed++;
 e.initial_survivor_present=false;
 if(!CT_TryTransition(CT_STATE_T3_EXECUTING,CT_STATE_T3_THREE_OPEN,e,3,2,false,next_state)) passed++; else failed++;
 PrintFormat("CT_PointPlanner_SelfTest: PASSED=%d FAILED=%d",passed,failed);
 return (failed==0?0:1);
}
