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
   int    deal_count;
   int    position_count;
   double profit;
   double commission;
   double swap;
   double fee;
   double net;
};

//+------------------------------------------------------------------+
//| Find a position identifier in the dynamic ledger array           |
//+------------------------------------------------------------------+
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

//+------------------------------------------------------------------+
//| Collect historical deals for one symbol and Magic Number         |
//| from_time is an explicit accounting boundary, not inferred.      |
//+------------------------------------------------------------------+
bool NPACollectRealizedLedger(const string symbol,
                             const ulong magic,
                             const datetime from_time,
                             const datetime to_time,
                             NPARealizedPosition &positions[],
                             NPARealizedLedger &ledger)
{
   ArrayResize(positions, 0);

   ledger.deal_count   = 0;
   ledger.position_count = 0;
   ledger.profit       = 0.0;
   ledger.commission   = 0.0;
   ledger.swap         = 0.0;
   ledger.fee           = 0.0;
   ledger.net           = 0.0;

   if(to_time < from_time)
      return false;

   if(!HistorySelect(from_time, to_time))
      return false;

   const int total = HistoryDealsTotal();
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
      if(position_id == 0)
         continue;

      const double deal_profit =
         HistoryDealGetDouble(deal_ticket, DEAL_PROFIT);
      const double deal_commission =
         HistoryDealGetDouble(deal_ticket, DEAL_COMMISSION);
      const double deal_swap =
         HistoryDealGetDouble(deal_ticket, DEAL_SWAP);
      const double deal_fee =
         HistoryDealGetDouble(deal_ticket, DEAL_FEE);

      int index = NPAFindPosition(positions, position_id);
      if(index < 0)
      {
         index = ArraySize(positions);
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
