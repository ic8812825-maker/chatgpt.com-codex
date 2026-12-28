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


#define NPA_ACCOUNT_DEAL_TYPE_BUCKETS 18

// Stable diagnostic buckets for the documented ENUM_DEAL_TYPE values.
// Unknown future/server-specific values are kept in a separate bucket.
int NPAAccountDealTypeBucket(const long deal_type)
{
   switch((ENUM_DEAL_TYPE)deal_type)
   {
      case DEAL_TYPE_BUY: return 0;
      case DEAL_TYPE_SELL: return 1;
      case DEAL_TYPE_BALANCE: return 2;
      case DEAL_TYPE_CREDIT: return 3;
      case DEAL_TYPE_CHARGE: return 4;
      case DEAL_TYPE_CORRECTION: return 5;
      case DEAL_TYPE_BONUS: return 6;
      case DEAL_TYPE_COMMISSION: return 7;
      case DEAL_TYPE_COMMISSION_DAILY: return 8;
      case DEAL_TYPE_COMMISSION_MONTHLY: return 9;
      case DEAL_TYPE_COMMISSION_AGENT_DAILY: return 10;
      case DEAL_TYPE_COMMISSION_AGENT_MONTHLY: return 11;
      case DEAL_TYPE_INTEREST: return 12;
      case DEAL_TYPE_BUY_CANCELED: return 13;
      case DEAL_TYPE_SELL_CANCELED: return 14;
      case DEAL_DIVIDEND: return 15;
      case DEAL_DIVIDEND_FRANKED: return 16;
      case DEAL_TAX: return 17;
   }
   return -1;
}

struct NPAAccountDealClassification
{
   datetime from_time;
   datetime to_time;
   bool     history_selection_succeeded;
   bool     requested_from_zero;
   int      total_monetary_deals;
   int      npa_position_deals;
   int      other_position_deals;
   int      unlinked_deals;
   double   total_profit;
   double   total_commission;
   double   total_swap;
   double   total_fee;
   double   total_net;
   double   balance_deal_net; // All classified monetary deals except DEAL_TYPE_CREDIT.
   double   credit_deal_net;  // DEAL_TYPE_CREDIT is reconciled against ACCOUNT_CREDIT.
   double   total_absolute_net;
   double   npa_position_net;
   double   other_position_net;
   double   unlinked_net;
   int      deal_type_count[NPA_ACCOUNT_DEAL_TYPE_BUCKETS];
   double   deal_type_net[NPA_ACCOUNT_DEAL_TYPE_BUCKETS];
   int      unknown_deal_type_count;
   double   unknown_deal_type_net;
};

// Account-wide classification is a diagnostic partition, not a strategy
// attribution rule. A position seeded by any EA-magic deal belongs to the
// NPA lifecycle bucket for its entire POSITION_ID history in the window,
// regardless of the magic on later partial/final close deals.
bool NPACollectAccountDealClassification(
   const datetime from_time,
   const datetime to_time,
   const NPARealizedPosition &npa_positions[],
   NPAAccountDealClassification &result)
{
   result.from_time = from_time;
   result.to_time = to_time;
   result.history_selection_succeeded = false;
   result.requested_from_zero = (from_time <= 0);
   result.total_monetary_deals = 0;
   result.npa_position_deals = 0;
   result.other_position_deals = 0;
   result.unlinked_deals = 0;
   result.total_profit = 0.0;
   result.total_commission = 0.0;
   result.total_swap = 0.0;
   result.total_fee = 0.0;
   result.total_net = 0.0;
   result.balance_deal_net = 0.0;
   result.credit_deal_net = 0.0;
   result.total_absolute_net = 0.0;
   result.npa_position_net = 0.0;
   result.other_position_net = 0.0;
   result.unlinked_net = 0.0;
   result.unknown_deal_type_count = 0;
   result.unknown_deal_type_net = 0.0;
   for(int bucket = 0; bucket < NPA_ACCOUNT_DEAL_TYPE_BUCKETS; ++bucket)
   {
      result.deal_type_count[bucket] = 0;
      result.deal_type_net[bucket] = 0.0;
   }

   if(to_time < from_time || !HistorySelect(0, to_time))
      return false;

   result.history_selection_succeeded = true;
   const int total = HistoryDealsTotal();
   for(int i = 0; i < total; ++i)
   {
      const ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;

      const datetime deal_time =
         (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      if(deal_time < from_time || deal_time > to_time)
         continue;

      const double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
      const double commission = HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      const double swap = HistoryDealGetDouble(ticket, DEAL_SWAP);
      const double fee = HistoryDealGetDouble(ticket, DEAL_FEE);
      if(profit == 0.0 && commission == 0.0 &&
         swap == 0.0 && fee == 0.0)
         continue;

      const double net = profit + commission + swap + fee;
      const long deal_type = HistoryDealGetInteger(ticket, DEAL_TYPE);
      const int type_bucket = NPAAccountDealTypeBucket(deal_type);
      if(type_bucket >= 0)
      {
         result.deal_type_count[type_bucket]++;
         result.deal_type_net[type_bucket] += net;
      }
      else
      {
         result.unknown_deal_type_count++;
         result.unknown_deal_type_net += net;
      }

      const ulong position_id =
         (ulong)HistoryDealGetInteger(ticket, DEAL_POSITION_ID);

      result.total_monetary_deals++;
      result.total_profit += profit;
      result.total_commission += commission;
      result.total_swap += swap;
      result.total_fee += fee;
      result.total_net += net;
      if(deal_type == DEAL_TYPE_CREDIT)
         result.credit_deal_net += net;
      else
         result.balance_deal_net += net;
      result.total_absolute_net += MathAbs(net);

      if(position_id == 0)
      {
         result.unlinked_deals++;
         result.unlinked_net += net;
      }
      else if(NPAFindPosition(npa_positions, position_id) >= 0)
      {
         result.npa_position_deals++;
         result.npa_position_net += net;
      }
      else
      {
         result.other_position_deals++;
         result.other_position_net += net;
      }
   }

   // Partition identity: the three disjoint buckets must sum to the
   // account-wide deal cash-flow total. This is an arithmetic check only;
   // it does not prove broker history begins at account inception.
   const double partition_net = result.npa_position_net +
                                result.other_position_net +
                                result.unlinked_net;
   const double tolerance = 0.0000001 *
      MathMax(1.0, result.total_absolute_net);
   if(MathAbs(partition_net - result.total_net) > tolerance)
      return false;

   // Independent second partition: documented deal types plus unknown
   // future/server-specific types must also reconstruct the same account net.
   double type_partition_net = result.unknown_deal_type_net;
   for(int bucket = 0; bucket < NPA_ACCOUNT_DEAL_TYPE_BUCKETS; ++bucket)
      type_partition_net += result.deal_type_net[bucket];

   if(MathAbs(type_partition_net - result.total_net) > tolerance)
      return false;

   return true;
}

#endif // NPA_ACCOUNT_CASH_FLOW_LEDGER_MQH
