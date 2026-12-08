#ifndef CHANNEL_TURNOVER_CT_CHANNEL_MQH
#define CHANNEL_TURNOVER_CT_CHANNEL_MQH

#include "CT_Types.mqh"

// Pure geometric helpers. They do not place or modify orders.
// Tick Size rounding is intentionally not implemented before OPEN-07 is resolved.
bool CT_IsValidChannelStep(const double step)
{
   return (MathIsValidNumber(step) && step > 0.0);
}

bool CT_TryCalculateNextPoint(const double current_price,
                              const int direction,
                              const double step,
                              double &next_price)
{
   if(!MathIsValidNumber(current_price) ||
      !MathIsValidNumber(step) || step <= 0.0)
      return false;
   if(direction != -1 && direction != 1)
      return false;
   next_price = current_price + (double)direction * step;
   return MathIsValidNumber(next_price);
}

bool CT_IsEqualAdjacentDistance(const double previous_price,
                                const double current_price,
                                const double expected_step,
                                const double tolerance)
{
   if(!MathIsValidNumber(previous_price) ||
      !MathIsValidNumber(current_price) ||
      !MathIsValidNumber(expected_step) ||
      !MathIsValidNumber(tolerance) ||
      expected_step <= 0.0 || tolerance < 0.0)
      return false;
   return (MathAbs(MathAbs(current_price - previous_price) - expected_step) <= tolerance);
}

// Validate a complete already-calculated point sequence.
// This function does not invent points or select a branch.
bool CT_ValidatePointSequence(const CT_Point &points[],
                              const int count,
                              const double expected_step,
                              const double tolerance)
{
   if(count < 2 || ArraySize(points) < count ||
      !MathIsValidNumber(expected_step) || !MathIsValidNumber(tolerance) ||
      expected_step <= 0.0 || tolerance < 0.0)
      return false;

   for(int i = 0; i < count; i++)
   {
      if(!MathIsValidNumber(points[i].price))
         return false;
   }

   for(int i = 1; i < count; i++)
   {
      if(points[i].number != points[i-1].number + 1 ||
         !MathIsValidNumber(points[i].step_from_previous) ||
         MathAbs(points[i].step_from_previous - expected_step) > tolerance)
         return false;

      const double actual_step = MathAbs(points[i].price - points[i-1].price);
      if(MathAbs(actual_step - expected_step) > tolerance)
         return false;

      const double delta = points[i].price - points[i-1].price;
      if(delta == 0.0)
         return false;

      const int actual_direction = (delta > 0.0 ? 1 : -1);
      if((int)points[i].direction_from_previous != actual_direction)
         return false;
   }
   return true;
}

// Validate the complete channel path under the T1-T3 branch rule.
// The first two points define the initial channel. T3 is one step from T2.
// After T3, the active boundaries are T2 and T3, so every later point
// alternates between those two prices: T4=T2, T5=T3, etc.
bool CT_ValidateChannelSequence(const CT_Point &points[],
                                const int count,
                                const double expected_step,
                                const double tolerance)
{
   if(!CT_ValidatePointSequence(points, count, expected_step, tolerance))
      return false;
   if(count < 3)
      return false;
   for(int i = 3; i < count; i++)
   {
      if(MathAbs(points[i].price - points[i-2].price) > tolerance)
         return false;
   }
   return true;
}

// Validate a single point against its predecessor without changing either.
bool CT_ValidateAdjacentPoint(const CT_Point &previous,
                              const CT_Point &current,
                              const double expected_step,
                              const double tolerance)
{
   if(!MathIsValidNumber(previous.price) ||
      !MathIsValidNumber(current.price) ||
      !MathIsValidNumber(expected_step) ||
      !MathIsValidNumber(tolerance) ||
      expected_step <= 0.0 || tolerance < 0.0)
      return false;

   if(current.number != previous.number + 1 ||
      !MathIsValidNumber(current.step_from_previous) ||
      MathAbs(current.step_from_previous - expected_step) > tolerance)
      return false;

   const double delta = current.price - previous.price;
   if(delta == 0.0)
      return false;

   const double actual_step = MathAbs(delta);
   if(MathAbs(actual_step - expected_step) > tolerance)
      return false;

   const int actual_direction = (delta > 0.0 ? 1 : -1);
   return ((int)current.direction_from_previous == actual_direction);
}

#endif // CHANNEL_TURNOVER_CT_CHANNEL_MQH
