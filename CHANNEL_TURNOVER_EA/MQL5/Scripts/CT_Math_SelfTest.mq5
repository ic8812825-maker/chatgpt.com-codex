#property strict
#property script_show_inputs
#property version "1.00"
#property description "Non-trading self-tests for CT_Math.mqh"

#include "../Experts/ChannelTurnoverEA/Include/CT_Math.mqh"

int g_passed = 0;
int g_failed = 0;

void CT_TestAssert(const string name, const bool condition)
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

bool CT_Near(const double actual, const double expected, const double epsilon=0.0000001)
{
   return (MathAbs(actual - expected) <= epsilon);
}

void OnStart()
{
   CT_MathPosition p;
   double result = 0.0;

   p.direction = CT_DIRECTION_BUY;
   p.volume = 1.00;
   p.open_price = 100.0;
   p.commission = 0.0;
   p.swap = 0.0;
   CT_TestAssert("M01 BUY gross +10",
                 CT_MathTryGetGrossPnL(p, 110.0, 1.0, result) && CT_Near(result, 10.0));

   p.direction = CT_DIRECTION_SELL;
   CT_TestAssert("M02 SELL gross -10",
                 CT_MathTryGetGrossPnL(p, 110.0, 1.0, result) && CT_Near(result, -10.0));

   p.direction = CT_DIRECTION_BUY;
   p.volume = 0.70;
   CT_TestAssert("M03 BUY 0.70 gross -7",
                 CT_MathTryGetGrossPnL(p, 90.0, 1.0, result) && CT_Near(result, -7.0));

   p.direction = CT_DIRECTION_SELL;
   CT_TestAssert("M04 SELL 0.70 gross +7",
                 CT_MathTryGetGrossPnL(p, 90.0, 1.0, result) && CT_Near(result, 7.0));

   CT_MathPosition basket[3];
   basket[0].direction = CT_DIRECTION_SELL;
   basket[0].volume = 1.00;
   basket[0].open_price = 100.0;
   basket[1].direction = CT_DIRECTION_SELL;
   basket[1].volume = 0.70;
   basket[1].open_price = 100.0;
   basket[2].direction = CT_DIRECTION_BUY;
   basket[2].volume = 1.00;
   basket[2].open_price = 100.0;
   for(int i=0; i<3; i++)
   {
      basket[i].commission = 0.0;
      basket[i].swap = 0.0;
   }
   double exposure = 0.0;
   CT_TestAssert("M05 reference SELL basket exposure -0.70",
                 CT_MathTryGetSignedExposure(basket, 3, exposure) && CT_Near(exposure, -0.70));

   basket[0].direction = CT_DIRECTION_BUY;
   basket[1].direction = CT_DIRECTION_BUY;
   basket[2].direction = CT_DIRECTION_SELL;
   CT_TestAssert("M06 mirrored BUY basket exposure +0.70",
                 CT_MathTryGetSignedExposure(basket, 3, exposure) && CT_Near(exposure, 0.70));

   p.direction = CT_DIRECTION_BUY;
   p.volume = 1.00;
   p.open_price = 100.0;
   p.commission = -2.0;
   p.swap = -1.0;
   CT_TestAssert("M07 net includes signed costs once",
                 CT_MathTryGetNetPnL(p, 110.0, 1.0, result) && CT_Near(result, 7.0));

   CT_MathPosition empty_positions[];
   CT_TestAssert("M08 empty exposure is zero",
                 CT_MathTryGetSignedExposure(empty_positions, 0, exposure) && CT_Near(exposure, 0.0));
   CT_TestAssert("M08b empty floating is zero",
                 CT_MathTryGetFloatingNet(empty_positions, 0, 100.0, 1.0, result) && CT_Near(result, 0.0));

   p.volume = 0.0;
   CT_TestAssert("M09 zero volume rejected",
                 !CT_MathTryGetGrossPnL(p, 110.0, 1.0, result));

   p.volume = 1.0;
   p.direction = CT_DIRECTION_NONE;
   CT_TestAssert("M10 NONE direction rejected",
                 !CT_MathTryGetGrossPnL(p, 110.0, 1.0, result));

   p.direction = CT_DIRECTION_BUY;
   CT_TestAssert("M11 zero K rejected",
                 !CT_MathTryGetGrossPnL(p, 110.0, 0.0, result));

   p.open_price = MathSqrt(-1.0);
   CT_TestAssert("M12 NaN open price rejected",
                 !CT_MathTryGetGrossPnL(p, 110.0, 1.0, result));
   p.open_price = 100.0;

   CT_TestAssert("M12b count larger than exposure array rejected",
                 !CT_MathTryGetSignedExposure(basket, 4, exposure));
   CT_TestAssert("M12c count larger than floating array rejected",
                 !CT_MathTryGetFloatingNet(basket, 4, 100.0, 1.0, result));

   CT_MathPosition closed[1];
   closed[0].direction = CT_DIRECTION_BUY;
   closed[0].volume = 1.0;
   closed[0].open_price = 100.0;
   closed[0].commission = 0.0;
   closed[0].swap = 0.0;
   double close_prices[1];
   close_prices[0] = 110.0;
   double realized = 0.0;
   CT_TestAssert("M13 realized close result +10",
                 CT_MathTryGetRealizedNet(closed, close_prices, 1, 1.0, realized) &&
                 CT_Near(realized, 10.0));

   double bad_close_prices[2];
   bad_close_prices[0] = 110.0;
   bad_close_prices[1] = 111.0;
   CT_TestAssert("M13b mismatched close-price count rejected",
                 !CT_MathTryGetRealizedNet(closed, bad_close_prices, 1, 1.0, realized));

   CT_MathPosition open_after_close[];
   CT_MathLedger ledger;
   CT_TestAssert("Ledger transfer: realized 10 + floating 0 = total 10",
                 CT_MathTryBuildLedger(10.0, open_after_close, 0, 110.0, 1.0, ledger) &&
                 CT_Near(ledger.realized_net, 10.0) &&
                 CT_Near(ledger.floating_net, 0.0) &&
                 CT_Near(ledger.total_net, 10.0));

   // Four initial trajectories share the same T1->T2 accounting.
   // T2 up: close losing SELL; keep winning BUY.
   // T2 down: close losing BUY; keep winning SELL.
   CT_MathPosition t2_closed[1];
   CT_MathPosition t2_open[1];
   double t2_close_prices[1];
   CT_MathLedger t2_ledger;

   // Trajectory 1: T1->T2 up, then reversal down.
   t2_closed[0].direction = CT_DIRECTION_SELL;
   t2_closed[0].volume = 1.0;
   t2_closed[0].open_price = 100.0;
   t2_closed[0].commission = 0.0;
   t2_closed[0].swap = 0.0;
   t2_close_prices[0] = 110.0;
   t2_open[0].direction = CT_DIRECTION_BUY;
   t2_open[0].volume = 1.0;
   t2_open[0].open_price = 100.0;
   t2_open[0].commission = 0.0;
   t2_open[0].swap = 0.0;
   CT_TestAssert("T1 trajectory 1 T2: realized -10 + floating +10 = 0",
                 CT_MathTryGetRealizedNet(t2_closed, t2_close_prices, 1, 1.0, realized) &&
                 CT_MathTryBuildLedger(realized, t2_open, 1, 110.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.realized_net, -10.0) &&
                 CT_Near(t2_ledger.floating_net, 10.0) &&
                 CT_Near(t2_ledger.total_net, 0.0));

   // Trajectory 2: T1->T2 up, then continuation up. T2 ledger is identical.
   CT_TestAssert("T1 trajectory 2 T2 ledger invariant",
                 CT_MathTryGetRealizedNet(t2_closed, t2_close_prices, 1, 1.0, realized) &&
                 CT_MathTryBuildLedger(realized, t2_open, 1, 110.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.total_net, 0.0));

   // Trajectory 3: T1->T2 down, then reversal up.
   t2_closed[0].direction = CT_DIRECTION_BUY;
   t2_open[0].direction = CT_DIRECTION_SELL;
   t2_close_prices[0] = 90.0;
   CT_TestAssert("T1 trajectory 3 T2: realized -10 + floating +10 = 0",
                 CT_MathTryGetRealizedNet(t2_closed, t2_close_prices, 1, 1.0, realized) &&
                 CT_MathTryBuildLedger(realized, t2_open, 1, 90.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.realized_net, -10.0) &&
                 CT_Near(t2_ledger.floating_net, 10.0) &&
                 CT_Near(t2_ledger.total_net, 0.0));

   // Trajectory 4: T1->T2 down, then continuation down. T2 ledger is identical.
   CT_TestAssert("T1 trajectory 4 T2 ledger invariant",
                 CT_MathTryGetRealizedNet(t2_closed, t2_close_prices, 1, 1.0, realized) &&
                 CT_MathTryBuildLedger(realized, t2_open, 1, 90.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.total_net, 0.0));

   // At T3 (one further equal step, A=10, K=1), retained T1 hedge
   // position plus realized loser gives -10 on reversal, +10 on continuation.
   t2_open[0].direction = CT_DIRECTION_BUY;
   CT_TestAssert("Trajectory 1 T3 reversal: old hedge subtotal -10",
                 CT_MathTryBuildLedger(-10.0, t2_open, 1, 100.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.total_net, -10.0));
   CT_TestAssert("Trajectory 2 T3 continuation: old hedge subtotal +10",
                 CT_MathTryBuildLedger(-10.0, t2_open, 1, 120.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.total_net, 10.0));

   t2_open[0].direction = CT_DIRECTION_SELL;
   CT_TestAssert("Trajectory 3 T3 reversal: old hedge subtotal -10",
                 CT_MathTryBuildLedger(-10.0, t2_open, 1, 100.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.total_net, -10.0));
   CT_TestAssert("Trajectory 4 T3 continuation: old hedge subtotal +10",
                 CT_MathTryBuildLedger(-10.0, t2_open, 1, 80.0, 1.0, t2_ledger) &&
                 CT_Near(t2_ledger.total_net, 10.0));

   PrintFormat("CT_Math self-test complete: passed=%d failed=%d", g_passed, g_failed);
}
