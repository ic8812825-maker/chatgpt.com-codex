#property strict
#property script_show_inputs
#property version "1.00"
#property description "Non-trading geometry self-tests for CT_Channel.mqh"

#include "../Experts/ChannelTurnoverEA/Include/CT_Channel.mqh"

int g_passed = 0;
int g_failed = 0;

void CT_GeoAssert(const string name, const bool condition)
{
   if(condition)
   {
      g_passed++;
      Print("PASS ", name);
   }
   else
   {
      g_failed++;
      Print("FAIL ", name);
   }
}

void CT_SetPoint(CT_Point &p, const int number, const double price,
                 const CT_Direction direction)
{
   p.number = number;
   p.price = price;
   p.step_from_previous = 10.0;
   p.direction_from_previous = direction;
}

void OnStart()
{
   const double A = 10.0;
   const double eps = 0.000001;
   CT_Point p[5];

   // Trajectory 1: rise, reversal, then alternating movement.
   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 110.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[2], 3, 100.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[3], 4, 110.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[4], 5, 100.0, CT_DIRECTION_SELL);
   CT_GeoAssert("G01 trajectory 1 equal adjacent steps",
                CT_ValidatePointSequence(p, 5, A, eps));

   // Trajectory 2: rise, continuation beyond the initial two-level interval.
   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 110.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[2], 3, 120.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[3], 4, 110.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[4], 5, 120.0, CT_DIRECTION_BUY);
   CT_GeoAssert("G02 trajectory 2 equal adjacent steps",
                CT_ValidatePointSequence(p, 5, A, eps));

   // Trajectory 3: fall, reversal, then alternating movement.
   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 90.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[2], 3, 100.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[3], 4, 90.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[4], 5, 100.0, CT_DIRECTION_BUY);
   CT_GeoAssert("G03 trajectory 3 equal adjacent steps",
                CT_ValidatePointSequence(p, 5, A, eps));

   // Trajectory 4: fall, continuation beyond the initial two-level interval.
   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 90.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[2], 3, 80.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[3], 4, 90.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[4], 5, 80.0, CT_DIRECTION_SELL);
   CT_GeoAssert("G04 trajectory 4 equal adjacent steps",
                CT_ValidatePointSequence(p, 5, A, eps));

   CT_GeoAssert("G05 zero step rejected", !CT_IsValidChannelStep(0.0));
   CT_GeoAssert("G06 negative step rejected", !CT_IsValidChannelStep(-1.0));
   CT_GeoAssert("G07 NaN step rejected", !CT_IsValidChannelStep(MathSqrt(-1.0)));

   double next = 0.0;
   CT_GeoAssert("G08 valid next point",
                CT_TryCalculateNextPoint(100.0, 1, A, next) &&
                MathAbs(next - 110.0) <= eps);
   CT_GeoAssert("G09 invalid direction rejected",
                !CT_TryCalculateNextPoint(100.0, 0, A, next));
   CT_GeoAssert("G10 non-finite current price rejected",
                !CT_TryCalculateNextPoint(MathSqrt(-1.0), 1, A, next));

   CT_GeoAssert("G11 count beyond array rejected",
                !CT_ValidatePointSequence(p, 6, A, eps));

   // Full channel rule: after T3, the active boundaries are T2 and T3.
   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 110.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[2], 3, 100.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[3], 4, 110.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[4], 5, 100.0, CT_DIRECTION_SELL);
   CT_GeoAssert("G12 reversal channel alternates T2/T3",
                CT_ValidateChannelSequence(p, 5, A, eps));

   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 110.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[2], 3, 120.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[3], 4, 110.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[4], 5, 120.0, CT_DIRECTION_BUY);
   CT_GeoAssert("G13 continuation-up channel shifts and alternates",
                CT_ValidateChannelSequence(p, 5, A, eps));

   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 90.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[2], 3, 100.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[3], 4, 90.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[4], 5, 100.0, CT_DIRECTION_BUY);
   CT_GeoAssert("G14 reversal-down channel alternates T2/T3",
                CT_ValidateChannelSequence(p, 5, A, eps));

   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 90.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[2], 3, 80.0, CT_DIRECTION_SELL);
   CT_SetPoint(p[3], 4, 90.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[4], 5, 80.0, CT_DIRECTION_SELL);
   CT_GeoAssert("G15 continuation-down channel shifts and alternates",
                CT_ValidateChannelSequence(p, 5, A, eps));

   // Equal adjacent steps alone are insufficient: a second continuation
   // after T3 violates the rule that subsequent points alternate T2/T3.
   CT_SetPoint(p[0], 1, 100.0, CT_DIRECTION_NONE);
   CT_SetPoint(p[1], 2, 110.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[2], 3, 120.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[3], 4, 130.0, CT_DIRECTION_BUY);
   CT_SetPoint(p[4], 5, 120.0, CT_DIRECTION_SELL);
   CT_GeoAssert("G16 repeated continuation after T3 rejected",
                !CT_ValidateChannelSequence(p, 5, A, eps));

   PrintFormat("CT_Channel self-test complete: passed=%d failed=%d",
               g_passed, g_failed);
}
