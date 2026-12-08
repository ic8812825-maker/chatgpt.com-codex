#ifndef CHANNEL_TURNOVER_CT_POINT_PLANNER_MQH
#define CHANNEL_TURNOVER_CT_POINT_PLANNER_MQH
#include "CT_Types.mqh"
#include "CT_Channel.mqh"

// Builds geometry only. It never rounds prices to Tick Size.
bool CT_PlanInitialPoints(const double t1,const double step,const int first_direction,
                          const CT_Branch branch,CT_Point &points[])
{
   if(!MathIsValidNumber(t1) || !MathIsValidNumber(step) || step<=0.0 ||
      (first_direction!=-1 && first_direction!=1) ||
      (branch!=CT_BRANCH_CONTINUATION && branch!=CT_BRANCH_REVERSAL)) return false;
   if(ArrayResize(points,3)!=3) return false;
   const double t2=t1+(double)first_direction*step;
   const double t3=(branch==CT_BRANCH_REVERSAL ? t1 : t1+(double)first_direction*2.0*step);
   points[0].number=1; points[0].price=t1; points[0].step_from_previous=0.0;
   points[0].direction_from_previous=CT_DIRECTION_NONE; points[0].generation=1;
   points[1].number=2; points[1].price=t2; points[1].step_from_previous=step;
   points[1].direction_from_previous=(first_direction>0 ? CT_DIRECTION_BUY : CT_DIRECTION_SELL);
   points[1].generation=1;
   points[2].number=3; points[2].price=t3; points[2].step_from_previous=step;
   const double d3=t3-t2;
   points[2].direction_from_previous=(d3>0.0 ? CT_DIRECTION_BUY : CT_DIRECTION_SELL);
   points[2].generation=1;
   return CT_ValidatePointSequence(points,3,step,0.000000001);
}

// After T3, working boundaries are T2 and T3: T4=T2, T5=T3, etc.
bool CT_PlanNextPoint(const CT_Point &last,const CT_Point &previous,
                      const double step,CT_Point &next)
{
   if(last.number<3 || previous.number!=last.number-1 ||
      !MathIsValidNumber(step) || step<=0.0) return false;
   next.number=last.number+1;
   next.price=previous.price;
   next.step_from_previous=step;
   const double delta=next.price-last.price;
   if(MathAbs(MathAbs(delta)-step)>0.000000001) return false;
   next.direction_from_previous=(delta>0.0 ? CT_DIRECTION_BUY : CT_DIRECTION_SELL);
   next.generation=last.generation;
   return true;
}
#endif
