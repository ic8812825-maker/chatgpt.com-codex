#ifndef CHANNEL_TURNOVER_CT_CHANNEL_MQH
#define CHANNEL_TURNOVER_CT_CHANNEL_MQH
#include "CT_Types.mqh"

// Pure geometry only. No tick-size rounding, ATR, market queries or trade calls.
bool CT_IsValidChannelStep(const double step)
{ return (MathIsValidNumber(step) && step>0.0); }

bool CT_TryCalculateNextPoint(const double current_price,const int direction,
                              const double step,double &next_price)
{
   if(!MathIsValidNumber(current_price) || !CT_IsValidChannelStep(step) ||
      (direction!=-1 && direction!=1)) return false;
   next_price=current_price+(double)direction*step;
   return MathIsValidNumber(next_price);
}
bool CT_IsEqualAdjacentDistance(const double previous_price,const double current_price,
                                const double expected_step,const double tolerance)
{
   if(!MathIsValidNumber(previous_price) || !MathIsValidNumber(current_price) ||
      !CT_IsValidChannelStep(expected_step) || !MathIsValidNumber(tolerance) || tolerance<0.0) return false;
   return MathAbs(MathAbs(current_price-previous_price)-expected_step)<=tolerance;
}
bool CT_ValidatePointSequence(const CT_Point &points[],const int count,
                              const double expected_step,const double tolerance)
{
   if(count<2 || ArraySize(points)<count || !CT_IsValidChannelStep(expected_step) ||
      !MathIsValidNumber(tolerance) || tolerance<0.0) return false;
   for(int i=0;i<count;i++) if(!MathIsValidNumber(points[i].price)) return false;
   for(int i=1;i<count;i++)
   {
      if(points[i].number!=points[i-1].number+1 ||
         !CT_IsEqualAdjacentDistance(points[i-1].price,points[i].price,expected_step,tolerance) ||
         MathAbs(points[i].step_from_previous-expected_step)>tolerance) return false;
      int d=(points[i].price>points[i-1].price ? 1 : -1);
      if((int)points[i].direction_from_previous!=d) return false;
   }
   return true;
}
// From T4 onward, the path must alternate between the T2 and T3 boundaries.
bool CT_ValidateChannelSequence(const CT_Point &points[],const int count,
                                const double expected_step,const double tolerance)
{
   if(!CT_ValidatePointSequence(points,count,expected_step,tolerance) || count<3) return false;
   for(int i=3;i<count;i++)
      if(MathAbs(points[i].price-points[i-2].price)>tolerance) return false;
   return true;
}
bool CT_ValidateAdjacentPoint(const CT_Point &previous,const CT_Point &current,
                              const double expected_step,const double tolerance)
{
   if(current.number!=previous.number+1 ||
      !CT_IsEqualAdjacentDistance(previous.price,current.price,expected_step,tolerance)) return false;
   int d=(current.price>previous.price ? 1 : -1);
   return ((int)current.direction_from_previous==d);
}
#endif
