#ifndef CHANNEL_TURNOVER_CT_INVARIANTS_MQH
#define CHANNEL_TURNOVER_CT_INVARIANTS_MQH
#include "CT_Types.mqh"

bool CT_CheckInitialBook(const int positions,const int pending)
{ return (positions==2 && pending==4); }

bool CT_CheckT2Evidence(const CT_T2Evidence &e)
{
   return (e.branch_selected && e.selected_stop_filled && e.selected_limit_filled &&
           e.initial_loser_closed && e.opposite_pair_cancelled && e.initial_survivor_present);
}

bool CT_CheckCompletedBook(const int positions,const int pending)
{ return (positions==3 && pending==2); }

bool CT_CheckStopLimitRoles(const CT_PendingRecord &orders[],const int count,
                            const double stop_lot,const double limit_lot,const double tolerance)
{
   if(count!=2 || ArraySize(orders)<2 || stop_lot<=0.0 || limit_lot<=0.0 || tolerance<0.0) return false;
   int stops=0,limits=0;
   for(int i=0;i<2;i++)
   {
      if(orders[i].kind==CT_PENDING_STOP && MathAbs(orders[i].volume-stop_lot)<=tolerance) stops++;
      else if(orders[i].kind==CT_PENDING_LIMIT && MathAbs(orders[i].volume-limit_lot)<=tolerance) limits++;
      else return false;
   }
   return (stops==1 && limits==1);
}
#endif
