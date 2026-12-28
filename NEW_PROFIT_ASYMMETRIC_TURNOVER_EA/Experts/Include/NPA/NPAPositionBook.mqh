#ifndef NPA_POSITION_BOOK_MQH
#define NPA_POSITION_BOOK_MQH

#include "NPAFinancialLedger.mqh"

// Реестр текущих отдельных позиций. POSITION_IDENTIFIER — ключ связи
// с историей сделок; ticket — текущий торговый ticket.
// generation_id намеренно равен 0, пока правила поколений не утверждены.
struct NPAPositionRecord
{
   ulong              ticket;
   ulong              position_id;
   ulong              magic;
   string             symbol;
   ENUM_POSITION_TYPE side;
   double             volume;
   double             price_open;
   double             price_current;
   double             floating_profit;
   double             floating_swap;
   double             realized_profit;
   double             realized_commission;
   double             realized_swap;
   double             realized_fee;
   double             realized_net;
   double             lifecycle_net;
   long               generation_id; // legacy technical generation ID
   long               strategy_generation_id; // economic generation ID; 0 = unassigned
};

struct NPAPositionBookSummary
{
   int    count;
   int    buy_count;
   int    sell_count;
   double buy_volume;
   double sell_volume;
   double net_volume;
   double floating_profit;
   double floating_swap;
   double realized_profit;
   double realized_commission;
   double realized_swap;
   double realized_fee;
   double realized_net;
   double lifecycle_net;
};

void NPAResetPositionBookSummary(NPAPositionBookSummary &summary)
{
   summary.count           = 0;
   summary.buy_count       = 0;
   summary.sell_count      = 0;
   summary.buy_volume      = 0.0;
   summary.sell_volume     = 0.0;
   summary.net_volume      = 0.0;
   summary.floating_profit = 0.0;
   summary.floating_swap   = 0.0;
   summary.realized_profit = 0.0;
   summary.realized_commission = 0.0;
   summary.realized_swap = 0.0;
   summary.realized_fee = 0.0;
   summary.realized_net    = 0.0;
   summary.lifecycle_net  = 0.0;
}

bool NPACollectPositionBook(const string symbol,
                            const ulong magic,
                            const NPARealizedPosition &realized_positions[],
                            NPAPositionRecord &records[],
                            NPAPositionBookSummary &summary)
{
   ArrayResize(records, 0);
   NPAResetPositionBookSummary(summary);

   const int total = PositionsTotal();
   for(int i = 0; i < total; ++i)
   {
      const ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;

      const ulong position_magic =
         (ulong)PositionGetInteger(POSITION_MAGIC);
      if(position_magic != magic)
         continue;

      const ulong position_id =
         (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      const ENUM_POSITION_TYPE side =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      const double volume = PositionGetDouble(POSITION_VOLUME);
      const double floating_profit =
         PositionGetDouble(POSITION_PROFIT);
      const double floating_swap =
         PositionGetDouble(POSITION_SWAP);

      const int index = ArraySize(records);
      if(ArrayResize(records, index + 1) != index + 1)
         return false;

      double realized_profit = 0.0;
      double realized_commission = 0.0;
      double realized_swap = 0.0;
      double realized_fee = 0.0;
      double realized_net = 0.0;
      const int ledger_index =
         NPAFindPosition(realized_positions, position_id);
      if(ledger_index >= 0)
      {
         realized_profit = realized_positions[ledger_index].profit;
         realized_commission = realized_positions[ledger_index].commission;
         realized_swap = realized_positions[ledger_index].swap;
         realized_fee = realized_positions[ledger_index].fee;
         realized_net = realized_positions[ledger_index].net;
      }
      const double component_net = realized_profit + realized_commission +
                                   realized_swap + realized_fee;
      const double component_tolerance =
         0.0000001 * MathMax(1.0, MathAbs(realized_net));
      if(MathAbs(component_net - realized_net) > component_tolerance)
         return false; // Component ledger must reconcile before PositionBook is trusted.

      records[index].ticket           = ticket;
      records[index].position_id      = position_id;
      records[index].magic            = position_magic;
      records[index].symbol           = symbol;
      records[index].side             = side;
      records[index].volume           = volume;
      records[index].price_open       =
         PositionGetDouble(POSITION_PRICE_OPEN);
      records[index].price_current    =
         PositionGetDouble(POSITION_PRICE_CURRENT);
      records[index].floating_profit  = floating_profit;
      records[index].floating_swap    = floating_swap;
      records[index].realized_profit = realized_profit;
      records[index].realized_commission = realized_commission;
      records[index].realized_swap = realized_swap;
      records[index].realized_fee = realized_fee;
      records[index].realized_net     = realized_net;
      records[index].lifecycle_net    =
         realized_net + floating_profit + floating_swap;
      records[index].generation_id          = 0;
      records[index].strategy_generation_id = 0;

      summary.count++;
      summary.floating_profit += floating_profit;
      summary.floating_swap += floating_swap;
      summary.realized_profit += realized_profit;
      summary.realized_commission += realized_commission;
      summary.realized_swap += realized_swap;
      summary.realized_fee += realized_fee;
      summary.realized_net += realized_net;
      summary.lifecycle_net += records[index].lifecycle_net;

      if(side == POSITION_TYPE_BUY)
      {
         summary.buy_count++;
         summary.buy_volume += volume;
      }
      else if(side == POSITION_TYPE_SELL)
      {
         summary.sell_count++;
         summary.sell_volume += volume;
      }
   }

   summary.net_volume = summary.buy_volume - summary.sell_volume;
   return true;
}

string NPAPositionSideToString(const ENUM_POSITION_TYPE side)
{
   if(side == POSITION_TYPE_BUY)
      return "BUY";
   if(side == POSITION_TYPE_SELL)
      return "SELL";
   return "UNKNOWN";
}

#endif // NPA_POSITION_BOOK_MQH
