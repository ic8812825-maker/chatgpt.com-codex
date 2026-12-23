#ifndef NPA_FINANCIAL_LEDGER_MQH
#define NPA_FINANCIAL_LEDGER_MQH

// История сделок агрегируется по устойчивому DEAL_POSITION_ID.
// Все суммы хранятся в валюте депозита счёта.

struct NPARealizedPosition
{
   ulong  position_id;
   int    deal_count;
   double profit;
   double commission;
   double swap;
   double fee;
   double net;
};

struct NPARealizedLedger
{
   datetime history_window_from;
   datetime history_window_to;
   bool     history_selection_succeeded;
   bool     history_window_starts_at_zero;
   int    deal_count;
   int    position_count;
   double profit;
   double commission;
   double swap;
   double fee;
   double net;
};

int NPAFindPosition(const NPARealizedPosition &items[],
                    const ulong position_id)
{
   for(int i = 0; i < ArraySize(items); ++i)
   {
      if(items[i].position_id == position_id)
         return i;
   }
   return -1;
}

bool NPACollectRealizedLedger(const string symbol,
                             const ulong magic,
                             const datetime from_time,
                             const datetime to_time,
                             NPARealizedPosition &positions[],
                             NPARealizedLedger &ledger)
{
   ArrayResize(positions, 0);

   ledger.history_window_from = from_time;
   ledger.history_window_to = to_time;
   ledger.history_selection_succeeded = false;
   ledger.history_window_starts_at_zero = (from_time <= 0);
   ledger.deal_count     = 0;
   ledger.position_count = 0;
   ledger.profit         = 0.0;
   ledger.commission     = 0.0;
   ledger.swap           = 0.0;
   ledger.fee             = 0.0;
   ledger.net             = 0.0;

   if(to_time < from_time || !HistorySelect(from_time, to_time))
      return false;

   ledger.history_selection_succeeded = true;
   const int total = HistoryDealsTotal();

   // Pass 1: identify positions opened/managed under this EA's Magic Number.
   // Their subsequent deals are linked by POSITION_ID even if a closing deal
   // was executed manually and therefore carries a different deal Magic.
   for(int i = 0; i < total; ++i)
   {
      const ulong deal_ticket = HistoryDealGetTicket(i);
      if(deal_ticket == 0)
         continue;

      if(HistoryDealGetString(deal_ticket, DEAL_SYMBOL) != symbol)
         continue;

      if((ulong)HistoryDealGetInteger(deal_ticket, DEAL_MAGIC) != magic)
         continue;

      const ulong position_id =
         (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
      if(position_id == 0 || NPAFindPosition(positions, position_id) >= 0)
         continue;

      const int index = ArraySize(positions);
      if(ArrayResize(positions, index + 1) != index + 1)
         return false;

      positions[index].position_id = position_id;
      positions[index].deal_count = 0;
      positions[index].profit = 0.0;
      positions[index].commission = 0.0;
      positions[index].swap = 0.0;
      positions[index].fee = 0.0;
      positions[index].net = 0.0;
   }

   // Pass 2: include every deal belonging to the selected position IDs.
   // This captures manual/other-magic partial or final closes of EA positions.
   for(int i = 0; i < total; ++i)
   {
      const ulong deal_ticket = HistoryDealGetTicket(i);
      if(deal_ticket == 0)
         continue;

      if(HistoryDealGetString(deal_ticket, DEAL_SYMBOL) != symbol)
         continue;

      const ulong position_id =
         (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
      const int index = NPAFindPosition(positions, position_id);
      if(index < 0)
         continue;

      const double deal_profit =
         HistoryDealGetDouble(deal_ticket, DEAL_PROFIT);
      const double deal_commission =
         HistoryDealGetDouble(deal_ticket, DEAL_COMMISSION);
      const double deal_swap =
         HistoryDealGetDouble(deal_ticket, DEAL_SWAP);
      const double deal_fee =
         HistoryDealGetDouble(deal_ticket, DEAL_FEE);

      positions[index].deal_count++;
      positions[index].profit     += deal_profit;
      positions[index].commission += deal_commission;
      positions[index].swap       += deal_swap;
      positions[index].fee        += deal_fee;
      positions[index].net        += deal_profit
                                   + deal_commission
                                   + deal_swap
                                   + deal_fee;

      ledger.deal_count++;
      ledger.profit     += deal_profit;
      ledger.commission += deal_commission;
      ledger.swap       += deal_swap;
      ledger.fee        += deal_fee;
      ledger.net        += deal_profit
                         + deal_commission
                         + deal_swap
                         + deal_fee;
   }

   ledger.position_count = ArraySize(positions);
   return true;
}

#endif // NPA_FINANCIAL_LEDGER_MQH
