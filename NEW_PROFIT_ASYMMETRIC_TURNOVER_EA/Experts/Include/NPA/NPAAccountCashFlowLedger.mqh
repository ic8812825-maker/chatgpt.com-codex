#ifndef NPA_ACCOUNT_CASH_FLOW_LEDGER_MQH
#define NPA_ACCOUNT_CASH_FLOW_LEDGER_MQH

// Account-level cash flows without DEAL_POSITION_ID are intentionally kept
// separate from the position lifecycle ledger. They must never be silently
// allocated to an arbitrary strategy position or generation.
struct NPAAccountCashFlow
{
   ulong    deal_ticket;
   datetime deal_time;
   long     deal_type;
   double   profit;
   double   commission;
   double   swap;
   double   fee;
   double   net;
};

struct NPAAccountCashFlowLedger
{
   datetime from_time;
   datetime to_time;
   bool     history_selection_succeeded;
   bool     history_starts_at_zero;
   int      deal_count;
   double   profit;
   double   commission;
   double   swap;
   double   fee;
   double   net;
};

bool NPACollectUnlinkedAccountCashFlows(const datetime from_time,
                                        const datetime to_time,
                                        NPAAccountCashFlow &flows[],
                                        NPAAccountCashFlowLedger &ledger)
{
   ArrayResize(flows, 0);
   ledger.from_time = from_time;
   ledger.to_time = to_time;
   ledger.history_selection_succeeded = false;
   ledger.history_starts_at_zero = (from_time <= 0);
   ledger.deal_count = 0;
   ledger.profit = 0.0;
   ledger.commission = 0.0;
   ledger.swap = 0.0;
   ledger.fee = 0.0;
   ledger.net = 0.0;

   if(to_time < from_time || !HistorySelect(0, to_time))
      return false;

   ledger.history_selection_succeeded = true;
   const int total = HistoryDealsTotal();
   for(int i = 0; i < total; ++i)
   {
      const ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;

      // POSITION_ID == 0 means the cash flow cannot be attached to a
      // particular position lifecycle. Position-linked deals stay in the
      // position ledger and are not copied here.
      if((ulong)HistoryDealGetInteger(ticket, DEAL_POSITION_ID) != 0)
         continue;

      const datetime deal_time =
         (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      if(deal_time < from_time || deal_time > to_time)
         continue;

      const double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
      const double commission = HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      const double swap = HistoryDealGetDouble(ticket, DEAL_SWAP);
      const double fee = HistoryDealGetDouble(ticket, DEAL_FEE);
      const double net = profit + commission + swap + fee;

      // Ignore zero-value administrative records, but preserve any record
      // carrying a monetary component even if its deal type is unfamiliar.
      if(profit == 0.0 && commission == 0.0 && swap == 0.0 && fee == 0.0)
         continue;

      const int n = ArraySize(flows);
      if(ArrayResize(flows, n + 1) != n + 1)
         return false;

      flows[n].deal_ticket = ticket;
      flows[n].deal_time = deal_time;
      flows[n].deal_type = HistoryDealGetInteger(ticket, DEAL_TYPE);
      flows[n].profit = profit;
      flows[n].commission = commission;
      flows[n].swap = swap;
      flows[n].fee = fee;
      flows[n].net = net;

      ledger.deal_count++;
      ledger.profit += profit;
      ledger.commission += commission;
      ledger.swap += swap;
      ledger.fee += fee;
      ledger.net += net;
   }
   return true;
}

#endif // NPA_ACCOUNT_CASH_FLOW_LEDGER_MQH
