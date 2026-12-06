#ifndef CHANNEL_TURNOVER_CT_MATH_MQH
#define CHANNEL_TURNOVER_CT_MATH_MQH

#include "CT_Types.mqh"

// Pure analytical PnL helpers. No terminal/account queries and no trade operations.
// money_per_price_unit_per_lot is supplied by the caller and must be > 0.
// commission and swap are signed money amounts (normally costs are negative).

struct CT_MathPosition
{
   CT_Direction direction;
   double volume;
   double open_price;
   double commission;
   double swap;
};

struct CT_MathLedger
{
   double realized_net;
   double floating_net;
   double total_net;
   double signed_exposure;
};

// Validate one analytical position record.
bool CT_MathIsValidPosition(const CT_MathPosition &position)
{
   if(position.direction != CT_DIRECTION_BUY &&
      position.direction != CT_DIRECTION_SELL)
      return false;

   if(!MathIsValidNumber(position.volume) || position.volume <= 0.0)
      return false;
   if(!MathIsValidNumber(position.open_price))
      return false;
   if(!MathIsValidNumber(position.commission) ||
      !MathIsValidNumber(position.swap))
      return false;

   return true;
}

// Signed lot exposure: BUY is positive, SELL is negative.
bool CT_MathTryGetSignedExposure(const CT_MathPosition &positions[],
                                 const int count,
                                 double &signed_exposure)
{
   signed_exposure = 0.0;
   if(count < 0 || ArraySize(positions) < count)
      return false;

   for(int i = 0; i < count; i++)
   {
      if(!CT_MathIsValidPosition(positions[i]))
         return false;

      const double sign = (positions[i].direction == CT_DIRECTION_BUY ? 1.0 : -1.0);
      signed_exposure += sign * positions[i].volume;
      if(!MathIsValidNumber(signed_exposure))
         return false;
   }
   return true;
}

// Gross PnL for one position at mark_price.
// The caller supplies the symbol/account-specific linear money coefficient.
bool CT_MathTryGetGrossPnL(const CT_MathPosition &position,
                           const double mark_price,
                           const double money_per_price_unit_per_lot,
                           double &gross_pnl)
{
   gross_pnl = 0.0;
   if(!CT_MathIsValidPosition(position) ||
      !MathIsValidNumber(mark_price) ||
      !MathIsValidNumber(money_per_price_unit_per_lot) ||
      money_per_price_unit_per_lot <= 0.0)
      return false;

   const double sign = (position.direction == CT_DIRECTION_BUY ? 1.0 : -1.0);
   gross_pnl = sign * position.volume * (mark_price - position.open_price)
               * money_per_price_unit_per_lot;
   return MathIsValidNumber(gross_pnl);
}

// Net mark-to-market result for one open position.
// Signed commission and swap are included exactly once in this position value.
bool CT_MathTryGetNetPnL(const CT_MathPosition &position,
                         const double mark_price,
                         const double money_per_price_unit_per_lot,
                         double &net_pnl)
{
   double gross = 0.0;
   if(!CT_MathTryGetGrossPnL(position, mark_price,
                             money_per_price_unit_per_lot, gross))
      return false;

   net_pnl = gross + position.commission + position.swap;
   return MathIsValidNumber(net_pnl);
}

// Sum current open positions. Closed positions must not be passed here.
bool CT_MathTryGetFloatingNet(const CT_MathPosition &open_positions[],
                              const int count,
                              const double mark_price,
                              const double money_per_price_unit_per_lot,
                              double &floating_net)
{
   floating_net = 0.0;
   if(count < 0 || ArraySize(open_positions) < count)
      return false;

   for(int i = 0; i < count; i++)
   {
      double position_net = 0.0;
      if(!CT_MathTryGetNetPnL(open_positions[i], mark_price,
                              money_per_price_unit_per_lot, position_net))
         return false;

      floating_net += position_net;
      if(!MathIsValidNumber(floating_net))
         return false;
   }
   return true;
}

// A closed position contributes its realized result once, at its actual close price.
// Do not also include it in the open_positions array.
bool CT_MathTryGetRealizedNet(const CT_MathPosition &closed_positions[],
                              const double &close_prices[],
                              const int count,
                              const double money_per_price_unit_per_lot,
                              double &realized_net)
{
   realized_net = 0.0;
   if(count < 0 ||
      ArraySize(closed_positions) < count ||
      ArraySize(close_prices) != count)
      return false;

   for(int i = 0; i < count; i++)
   {
      double position_net = 0.0;
      if(!CT_MathTryGetNetPnL(closed_positions[i], close_prices[i],
                              money_per_price_unit_per_lot, position_net))
         return false;

      realized_net += position_net;
      if(!MathIsValidNumber(realized_net))
         return false;
   }
   return true;
}

// Build the analytical ledger from disjoint closed/open sets.
// realized_net is supplied from the closed-deal ledger; it must not contain
// any position that is still present in open_positions.
bool CT_MathTryBuildLedger(const double realized_net,
                           const CT_MathPosition &open_positions[],
                           const int open_count,
                           const double mark_price,
                           const double money_per_price_unit_per_lot,
                           CT_MathLedger &ledger)
{
   ledger.realized_net = 0.0;
   ledger.floating_net = 0.0;
   ledger.total_net = 0.0;
   ledger.signed_exposure = 0.0;

   if(!MathIsValidNumber(realized_net))
      return false;

   if(!CT_MathTryGetFloatingNet(open_positions, open_count, mark_price,
                                money_per_price_unit_per_lot,
                                ledger.floating_net))
      return false;

   if(!CT_MathTryGetSignedExposure(open_positions, open_count,
                                   ledger.signed_exposure))
      return false;

   ledger.realized_net = realized_net;
   ledger.total_net = ledger.realized_net + ledger.floating_net;
   return MathIsValidNumber(ledger.total_net);
}

#endif // CHANNEL_TURNOVER_CT_MATH_MQH
