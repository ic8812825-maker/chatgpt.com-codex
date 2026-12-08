#ifndef CHANNEL_TURNOVER_CT_TRADE_GATEWAY_MQH
#define CHANNEL_TURNOVER_CT_TRADE_GATEWAY_MQH
#include "CT_Types.mqh"
#include "CT_PositionRegistry.mqh"
// Pure plan builders only. No request submission exists in this gateway.
void CT_SetPlan(CT_OrderPlan &p,const CT_PlanAction action,const CT_Direction direction,
                const CT_PendingKind kind,const double volume,const double price,
                const int point,const CT_Branch branch,const CT_PositionRole role,
                const ulong ticket,const string reason)
{
 p.action=action;p.direction=direction;p.pending_kind=kind;p.volume=volume;p.price=price;
 p.target_point=point;p.branch=branch;p.intended_role=role;p.target_ticket=ticket;p.reason=reason;
}
bool CT_BuildT1StartupPlan(const double buy_lot,const double sell_lot,const double stop_lot,
                           const double limit_lot,const double upper,const double lower,CT_OrderPlan &p[])
{
 if(buy_lot<=0.0||sell_lot<=0.0||stop_lot<=0.0||limit_lot<=0.0||
    !MathIsValidNumber(upper)||!MathIsValidNumber(lower)||upper<=lower) return false;
 if(ArrayResize(p,6)!=6) return false;
 CT_SetPlan(p[0],CT_PLAN_OPEN_MARKET,CT_DIRECTION_BUY,CT_PENDING_NONE,buy_lot,0,1,CT_BRANCH_UNSELECTED,CT_ROLE_INITIAL_BUY,0,"T1 initial BUY");
 CT_SetPlan(p[1],CT_PLAN_OPEN_MARKET,CT_DIRECTION_SELL,CT_PENDING_NONE,sell_lot,0,1,CT_BRANCH_UNSELECTED,CT_ROLE_INITIAL_SELL,0,"T1 initial SELL");
 CT_SetPlan(p[2],CT_PLAN_PLACE_PENDING,CT_DIRECTION_BUY,CT_PENDING_STOP,stop_lot,upper,2,CT_BRANCH_CONTINUATION,CT_ROLE_NEW_SMALL,0,"Upper BUY STOP continuation");
 CT_SetPlan(p[3],CT_PLAN_PLACE_PENDING,CT_DIRECTION_SELL,CT_PENDING_LIMIT,limit_lot,upper,2,CT_BRANCH_REVERSAL,CT_ROLE_NEW_MAIN,0,"Upper SELL LIMIT reversal");
 CT_SetPlan(p[4],CT_PLAN_PLACE_PENDING,CT_DIRECTION_SELL,CT_PENDING_STOP,stop_lot,lower,2,CT_BRANCH_CONTINUATION,CT_ROLE_NEW_SMALL,0,"Lower SELL STOP continuation");
 CT_SetPlan(p[5],CT_PLAN_PLACE_PENDING,CT_DIRECTION_BUY,CT_PENDING_LIMIT,limit_lot,lower,2,CT_BRANCH_REVERSAL,CT_ROLE_NEW_MAIN,0,"Lower BUY LIMIT reversal");
 return true;
}
// Produces the required T2 action intent only. Caller must supply the original position ticket
// by stable role/identifier and both opposite pending tickets from authoritative reconciliation.
bool CT_BuildT2ResolutionPlan(const int first_direction,const ulong initial_loser_ticket,
                             const ulong opposite_stop_ticket,const ulong opposite_limit_ticket,
                             CT_OrderPlan &p[])
{
 if((first_direction!=-1&&first_direction!=1)||initial_loser_ticket==0||
    opposite_stop_ticket==0||opposite_limit_ticket==0) return false;
 if(ArrayResize(p,3)!=3) return false;
 CT_SetPlan(p[0],CT_PLAN_CLOSE_POSITION,CT_DIRECTION_NONE,CT_PENDING_NONE,0,0,2,
            CT_BRANCH_UNSELECTED,CT_ROLE_UNASSIGNED,initial_loser_ticket,"Close original losing T1 lock leg");
 CT_SetPlan(p[1],CT_PLAN_CANCEL_PENDING,CT_DIRECTION_NONE,CT_PENDING_NONE,0,0,2,
            CT_BRANCH_UNSELECTED,CT_ROLE_UNASSIGNED,opposite_stop_ticket,"Cancel opposite STOP");
 CT_SetPlan(p[2],CT_PLAN_CANCEL_PENDING,CT_DIRECTION_NONE,CT_PENDING_NONE,0,0,2,
            CT_BRANCH_UNSELECTED,CT_ROLE_UNASSIGNED,opposite_limit_ticket,"Cancel opposite LIMIT");
 return true;
}
bool CT_BuildNextPairPlan(const int direction,const double stop_lot,const double limit_lot,
                          const double level,const int target_point,CT_OrderPlan &p[])
{
 if((direction!=-1&&direction!=1)||stop_lot<=0.0||limit_lot<=0.0||
    !MathIsValidNumber(level)||target_point<3) return false;
 if(ArrayResize(p,2)!=2) return false;
 if(direction>0)
 {
  CT_SetPlan(p[0],CT_PLAN_PLACE_PENDING,CT_DIRECTION_BUY,CT_PENDING_STOP,stop_lot,level,target_point,
             CT_BRANCH_CONTINUATION,CT_ROLE_NEW_SMALL,0,"Next-level BUY STOP continuation");
  CT_SetPlan(p[1],CT_PLAN_PLACE_PENDING,CT_DIRECTION_SELL,CT_PENDING_LIMIT,limit_lot,level,target_point,
             CT_BRANCH_REVERSAL,CT_ROLE_NEW_MAIN,0,"Next-level SELL LIMIT reversal");
 }
 else
 {
  CT_SetPlan(p[0],CT_PLAN_PLACE_PENDING,CT_DIRECTION_SELL,CT_PENDING_STOP,stop_lot,level,target_point,
             CT_BRANCH_CONTINUATION,CT_ROLE_NEW_SMALL,0,"Next-level SELL STOP continuation");
  CT_SetPlan(p[1],CT_PLAN_PLACE_PENDING,CT_DIRECTION_BUY,CT_PENDING_LIMIT,limit_lot,level,target_point,
             CT_BRANCH_REVERSAL,CT_ROLE_NEW_MAIN,0,"Next-level BUY LIMIT reversal");
 }
 return true;
}
 
// T3 is the first single working pair placed after T2 has been fully reconciled.
bool CT_BuildT3PairPlan(const int direction,const double stop_lot,const double limit_lot,
                        const double t3_level,CT_OrderPlan &p[])
{
 return CT_BuildNextPairPlan(direction,stop_lot,limit_lot,t3_level,3,p);
}

// T4+ rebuild order: place the new STOP/LIMIT pair first, then close the two
// registry-resolved outgoing roles. The survivor is deliberately not targeted.
bool CT_BuildRotationPlan(const int direction,const double stop_lot,const double limit_lot,
                          const double next_level,const int target_point,
                          const ulong far_big_ticket,const ulong near_small_ticket,
                          CT_OrderPlan &p[])
{
 if(target_point<4 || far_big_ticket==0 || near_small_ticket==0 ||
    far_big_ticket==near_small_ticket) return false;

 CT_OrderPlan pair[];
 if(!CT_BuildNextPairPlan(direction,stop_lot,limit_lot,next_level,target_point,pair) ||
    ArraySize(pair)!=2) return false;
 if(ArrayResize(p,4)!=4) return false;

 p[0]=pair[0];
 p[1]=pair[1];
 CT_SetPlan(p[2],CT_PLAN_CLOSE_POSITION,CT_DIRECTION_NONE,CT_PENDING_NONE,0.0,0.0,
            target_point,CT_BRANCH_UNSELECTED,CT_ROLE_FAR_BIG_TO_CLOSE,far_big_ticket,
            "T4+ close registry-resolved FAR_BIG_TO_CLOSE after new pair fills");
 CT_SetPlan(p[3],CT_PLAN_CLOSE_POSITION,CT_DIRECTION_NONE,CT_PENDING_NONE,0.0,0.0,
            target_point,CT_BRANCH_UNSELECTED,CT_ROLE_NEAR_SMALL_TO_CLOSE,near_small_ticket,
            "T4+ close registry-resolved NEAR_SMALL_TO_CLOSE after FAR_BIG close");
 return true;
}

 
// Resolve outgoing broker tickets from the logical Registry; callers cannot select
// replacement positions by PnL, array order, or a guessed ticket.
bool CT_BuildRegistryRotationPlan(const CT_LogicalPosition &registry[],
                                 const int cycle_id,const int generation,
                                 const string survivor_logical_id,
                                 const int direction,const double stop_lot,
                                 const double limit_lot,const double next_level,
                                 const int target_point,CT_OrderPlan &p[])
{
 string far_big_id="",near_small_id="";
 if(!CT_RegistryResolveRoles(registry,cycle_id,generation,survivor_logical_id,
                             far_big_id,near_small_id)) return false;

 int far_index=CT_RegistryFindByLogicalId(registry,far_big_id);
 int small_index=CT_RegistryFindByLogicalId(registry,near_small_id);
 if(far_index<0 || small_index<0) return false;
 if(!registry[far_index].active || !registry[small_index].active ||
    !registry[far_index].identity_confirmed || !registry[small_index].identity_confirmed ||
    registry[far_index].cycle_id!=cycle_id || registry[small_index].cycle_id!=cycle_id ||
    registry[far_index].generation!=generation || registry[small_index].generation!=generation ||
    registry[far_index].role!=CT_ROLE_FAR_BIG_TO_CLOSE ||
    registry[small_index].role!=CT_ROLE_NEAR_SMALL_TO_CLOSE ||
    registry[far_index].current_ticket==0 || registry[small_index].current_ticket==0 ||
    registry[far_index].current_ticket==registry[small_index].current_ticket)
    return false;

 return CT_BuildRotationPlan(direction,stop_lot,limit_lot,next_level,target_point,
                             registry[far_index].current_ticket,
                             registry[small_index].current_ticket,p);
}

 
// Build T2 resolution from the authoritative logical position and pending-order books.
// first_direction is +1 for T1->T2 up and -1 for T1->T2 down.
bool CT_BuildT2ResolutionPlanFromBook(const int first_direction,
                                      const CT_LogicalPosition &registry[],
                                      const int cycle_id,
                                      const CT_PendingRecord &pending[],
                                      CT_OrderPlan &p[])
{
 if(first_direction!=1 && first_direction!=-1) return false;

 const CT_PositionRole loser_role=(first_direction>0 ? CT_ROLE_INITIAL_SELL
                                                      : CT_ROLE_INITIAL_BUY);
 ulong loser_ticket=0;
 int loser_count=0;
 for(int i=0;i<ArraySize(registry);i++)
 {
  if(registry[i].cycle_id!=cycle_id || !registry[i].active ||
     !registry[i].identity_confirmed || registry[i].role!=loser_role) continue;
  if(registry[i].current_ticket==0) return false;
  loser_ticket=registry[i].current_ticket;
  loser_count++;
 }
 if(loser_count!=1 || loser_ticket==0) return false;

 // The opposite pair is the pair on the level not reached first.
 const CT_Direction opposite_stop_direction=(first_direction>0 ? CT_DIRECTION_SELL
                                                                 : CT_DIRECTION_BUY);
 const CT_Direction opposite_limit_direction=(first_direction>0 ? CT_DIRECTION_BUY
                                                                  : CT_DIRECTION_SELL);
 ulong opposite_stop_ticket=0,opposite_limit_ticket=0;
 int stop_count=0,limit_count=0;
 for(int j=0;j<ArraySize(pending);j++)
 {
  if(pending[j].target_point!=2) continue;
  if(pending[j].kind==CT_PENDING_STOP &&
     pending[j].direction==opposite_stop_direction)
  {
   opposite_stop_ticket=pending[j].ticket;
   stop_count++;
  }
  if(pending[j].kind==CT_PENDING_LIMIT &&
     pending[j].direction==opposite_limit_direction)
  {
   opposite_limit_ticket=pending[j].ticket;
   limit_count++;
  }
 }
 if(stop_count!=1 || limit_count!=1 ||
    opposite_stop_ticket==0 || opposite_limit_ticket==0 ||
    opposite_stop_ticket==opposite_limit_ticket) return false;

 return CT_BuildT2ResolutionPlan(first_direction,loser_ticket,
                                 opposite_stop_ticket,opposite_limit_ticket,p);
}

#endif
