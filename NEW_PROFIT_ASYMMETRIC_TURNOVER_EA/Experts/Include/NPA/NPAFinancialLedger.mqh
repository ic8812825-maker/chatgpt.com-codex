#ifndef NPA_FINANCIAL_LEDGER_MQH
#define NPA_FINANCIAL_LEDGER_MQH

// История сделок агрегируется по устойчивому DEAL_POSITION_ID.
// Все суммы хранятся в валюте депозита счёта.

struct NPARealizedPosition
{
   ulong    position_id;
   datetime opening_time;
   bool     opening_deal_found;
   bool     lifecycle_starts_before_window;
   int      deal_count;
   double   profit;
   double   commission;
   double   swap;
   double   fee;
   double   net;
};

struct NPARealizedLedger
{
   datetime history_window_from;
   datetime history_window_to;
   bool     history_selection_succeeded;
   bool     history_window_starts_at_zero;
   // Completeness of discovered POSITION_ID lifecycles only.
   // This does NOT certify account-level/unlinked commissions, fees,
   // balance adjustments, or history unavailable from the broker.
   bool     history_coverage_complete;
   int      positions_opened_before_window;
   int      deal_count;
   int      position_count;
   double   profit;
   double   commission;
   double   swap;
   double   fee;
   double   net;
   int      swap_deal_count;
   int      swap_non_exit_deal_count;
   double   swap_non_exit_amount;
};

// Массив positions[] поддерживается отсортированным по position_id.
// Бинарный поиск снижает стоимость повторных обращений к индексу.
int NPAFindPosition(const NPARealizedPosition &items[],
                    const ulong position_id)
{
   int left = 0;
   int right = ArraySize(items) - 1;

   while(left <= right)
   {
      const int middle = left + (right - left) / 2;
      if(items[middle].position_id == position_id)
         return middle;
      if(items[middle].position_id < position_id)
         left = middle + 1;
      else
         right = middle - 1;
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
   ledger.history_coverage_complete = false;
   ledger.positions_opened_before_window = 0;
   ledger.deal_count = 0;
   ledger.position_count = 0;
   ledger.profit = 0.0;
   ledger.commission = 0.0;
   ledger.swap = 0.0;
   ledger.fee = 0.0;
   ledger.net = 0.0;
   ledger.swap_deal_count = 0;
   ledger.swap_non_exit_deal_count = 0;
   ledger.swap_non_exit_amount = 0.0;

   if(to_time < from_time)
      return false;

   // Select from zero to identify EA position IDs whose opening deal may
   // precede the requested accounting window. Aggregation below still
   // respects from_time, so the configured ledger window is not widened.
   if(!HistorySelect(0, to_time))
      return false;

   ledger.history_selection_succeeded = true;
   const int total = HistoryDealsTotal();

   // Pass 1A: collect IDs touched by this EA. Sort and deduplicate them
   // before creating position rows; subsequent lookups are binary searches.
   ulong position_ids[];
   if(ArrayResize(position_ids, total) != total)
      return false;
   int collected_ids = 0;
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

      position_ids[collected_ids] = position_id;
      collected_ids++;
   }

   if(ArrayResize(position_ids, collected_ids) != collected_ids)
      return false;
   ArraySort(position_ids);
   int unique_count = 0;
   for(int i = 0; i < ArraySize(position_ids); ++i)
   {
      if(unique_count == 0 ||
         position_ids[i] != position_ids[unique_count - 1])
      {
         position_ids[unique_count] = position_ids[i];
         unique_count++;
      }
   }
   if(ArrayResize(position_ids, unique_count) != unique_count)
      return false;

   if(ArrayResize(positions, unique_count) != unique_count)
      return false;
   for(int i = 0; i < unique_count; ++i)
   {
      positions[i].position_id = position_ids[i];
      positions[i].opening_time = 0;
      positions[i].opening_deal_found = false;
      positions[i].lifecycle_starts_before_window = false;
      positions[i].deal_count = 0;
      positions[i].profit = 0.0;
      positions[i].commission = 0.0;
      positions[i].swap = 0.0;
      positions[i].fee = 0.0;
      positions[i].net = 0.0;
   }

   // Pass 1B: find the earliest opening deal for every seeded position ID.
   for(int i = 0; i < total; ++i)
   {
      const ulong deal_ticket = HistoryDealGetTicket(i);
      if(deal_ticket == 0)
         continue;
      if(HistoryDealGetString(deal_ticket, DEAL_SYMBOL) != symbol)
         continue;

      // Once a POSITION_ID is seeded by at least one EA deal, inspect its
      // complete available lifecycle, including earlier/manual opening deals.
      const ulong position_id =
         (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
      const int index = NPAFindPosition(positions, position_id);
      if(index < 0)
         continue;

      const ENUM_DEAL_ENTRY entry =
         (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal_ticket, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT)
      {
         const datetime deal_time =
            (datetime)HistoryDealGetInteger(deal_ticket, DEAL_TIME);
         if(!positions[index].opening_deal_found ||
            deal_time < positions[index].opening_time)
         {
            positions[index].opening_time = deal_time;
            positions[index].opening_deal_found = true;
         }
      }
   }

   // Determine whether a seeded position's lifecycle began before the
   // requested ledger window. Such rows cannot represent full lifecycle P/L.
   for(int i = 0; i < ArraySize(positions); ++i)
   {
      if(!positions[i].opening_deal_found)
      {
         positions[i].lifecycle_starts_before_window = true;
         ledger.positions_opened_before_window++;
      }
      else if(from_time > 0 && positions[i].opening_time < from_time)
      {
         positions[i].lifecycle_starts_before_window = true;
         ledger.positions_opened_before_window++;
      }
   }
   // This flag describes lifecycle coverage for seeded position IDs only.
   // It is not a statement that every account-level cash flow is included.
   ledger.history_coverage_complete =
      (ledger.positions_opened_before_window == 0);

   // Pass 2: aggregate only deals inside the requested time window, for all
   // seeded position IDs. This includes manual/other-magic partial and final
   // closes even when their opening deal predates from_time.
   for(int i = 0; i < total; ++i)
   {
      const ulong deal_ticket = HistoryDealGetTicket(i);
      if(deal_ticket == 0)
         continue;
      if(HistoryDealGetString(deal_ticket, DEAL_SYMBOL) != symbol)
         continue;

      const datetime deal_time =
         (datetime)HistoryDealGetInteger(deal_ticket, DEAL_TIME);
      if(deal_time < from_time || deal_time > to_time)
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
      const ENUM_DEAL_ENTRY deal_entry =
         (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal_ticket, DEAL_ENTRY);
      const double deal_fee =
         HistoryDealGetDouble(deal_ticket, DEAL_FEE);

      positions[index].deal_count++;
      positions[index].profit += deal_profit;
      positions[index].commission += deal_commission;
      positions[index].swap += deal_swap;
      positions[index].fee += deal_fee;
      if(MathAbs(deal_swap) > 0.00000001)
      {
         ledger.swap_deal_count++;
         if(deal_entry != DEAL_ENTRY_OUT && deal_entry != DEAL_ENTRY_OUT_BY)
         {
            ledger.swap_non_exit_deal_count++;
            ledger.swap_non_exit_amount += deal_swap;
         }
      }
      positions[index].net += deal_profit + deal_commission +
                              deal_swap + deal_fee;

      ledger.deal_count++;
      ledger.profit += deal_profit;
      ledger.commission += deal_commission;
      ledger.swap += deal_swap;
      ledger.fee += deal_fee;
      ledger.net += deal_profit + deal_commission + deal_swap + deal_fee;
   }

   ledger.position_count = ArraySize(positions);
   return true;
}


// Runtime cache is intentionally rebuilt from full available history on
// initialization. processed_tickets[] is sorted for deterministic deduplication.
// The cache is not persisted: terminal restart always performs reconciliation.
bool NPADealTicketWasProcessed(const ulong &processed_tickets[],
                               const ulong ticket)
{
   int left = 0;
   int right = ArraySize(processed_tickets) - 1;
   while(left <= right)
   {
      const int middle = left + (right - left) / 2;
      if(processed_tickets[middle] == ticket)
         return true;
      if(processed_tickets[middle] < ticket)
         left = middle + 1;
      else
         right = middle - 1;
   }
   return false;
}

bool NPAInsertProcessedDealTicket(ulong &processed_tickets[],
                                  const ulong ticket)
{
   const int count = ArraySize(processed_tickets);
   int insert_at = 0;
   while(insert_at < count && processed_tickets[insert_at] < ticket)
      insert_at++;
   if(insert_at < count && processed_tickets[insert_at] == ticket)
      return true;
   if(ArrayResize(processed_tickets, count + 1) != count + 1)
      return false;
   for(int i = count; i > insert_at; --i)
      processed_tickets[i] = processed_tickets[i - 1];
   processed_tickets[insert_at] = ticket;
   return true;
}

// Full reconciliation: rebuild the position ledger and the deduplication set.
// Must be called at EA startup and whenever an unknown EA-owned position ID
// appears in the transaction stream.
bool NPARebuildRealizedLedgerCache(const string symbol,
                                   const ulong magic,
                                   const datetime from_time,
                                   const datetime to_time,
                                   NPARealizedPosition &positions[],
                                   NPARealizedLedger &ledger,
                                   ulong &processed_tickets[])
{
   ArrayResize(processed_tickets, 0);
   if(!NPACollectRealizedLedger(symbol, magic, from_time, to_time,
                                positions, ledger))
      return false;

   if(!HistorySelect(0, to_time))
      return false;
   const int total = HistoryDealsTotal();
   for(int i = 0; i < total; ++i)
   {
      const ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;
      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != symbol)
         continue;
      const ulong position_id =
         (ulong)HistoryDealGetInteger(ticket, DEAL_POSITION_ID);
      if(NPAFindPosition(positions, position_id) < 0)
         continue;
      if(!NPAInsertProcessedDealTicket(processed_tickets, ticket))
         return false;
   }
   return true;
}

// Apply one newly arrived deal. Returns false only when a full reconciliation
// is required or the cache cannot be updated safely. A new EA-magic ID is
// deliberately not guessed: it may have earlier manual history, so rebuild.
bool NPAApplyDealToRealizedLedgerCache(const ulong deal_ticket,
                                       const string symbol,
                                       const ulong magic,
                                       const datetime from_time,
                                       const datetime to_time,
                                       NPARealizedPosition &positions[],
                                       NPARealizedLedger &ledger,
                                       ulong &processed_tickets[])
{
   ledger.history_window_to = to_time;
   if(deal_ticket == 0)
      return true;
   if(NPADealTicketWasProcessed(processed_tickets, deal_ticket))
      return true;
   if(!HistoryDealSelect(deal_ticket))
      return false;

   const string deal_symbol = HistoryDealGetString(deal_ticket, DEAL_SYMBOL);
   if(deal_symbol != symbol)
      return true;

   const ulong position_id =
      (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
   if(position_id == 0)
      return true;

   const ulong deal_magic =
      (ulong)HistoryDealGetInteger(deal_ticket, DEAL_MAGIC);
   int index = NPAFindPosition(positions, position_id);
   if(index < 0)
   {
      if(deal_magic == magic)
         return false; // Unknown EA ID: full backfill is mandatory.
      return true;     // Unrelated position; not part of this ledger.
   }

   const datetime deal_time =
      (datetime)HistoryDealGetInteger(deal_ticket, DEAL_TIME);

   // A future-dated event is not eligible for this snapshot yet. Do not mark
   // it processed: a later transaction/reconciliation must be able to apply it.
   if(deal_time > to_time)
      return true;

   if(!NPAInsertProcessedDealTicket(processed_tickets, deal_ticket))
      return false;

   // Lifecycle metadata is wider than the financial aggregation window.
   // A delayed opening deal before from_time must still invalidate coverage.
   const ENUM_DEAL_ENTRY entry =
      (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal_ticket, DEAL_ENTRY);
   if(entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT)
   {
      if(!positions[index].opening_deal_found ||
         deal_time < positions[index].opening_time)
      {
         const bool was_incomplete =
            positions[index].lifecycle_starts_before_window;

         positions[index].opening_time = deal_time;
         positions[index].opening_deal_found = true;
         positions[index].lifecycle_starts_before_window =
            (from_time > 0 && deal_time < from_time);

         const bool is_incomplete =
            positions[index].lifecycle_starts_before_window;
         if(was_incomplete && !is_incomplete)
            ledger.positions_opened_before_window--;
         else if(!was_incomplete && is_incomplete)
            ledger.positions_opened_before_window++;

         if(ledger.positions_opened_before_window < 0)
            ledger.positions_opened_before_window = 0;
         ledger.history_coverage_complete =
            (ledger.positions_opened_before_window == 0);
      }
   }

   // Deal cash flows are aggregated only inside the configured time window.
   if(deal_time < from_time)
      return true;

   const double deal_profit =
      HistoryDealGetDouble(deal_ticket, DEAL_PROFIT);
   const double deal_commission =
      HistoryDealGetDouble(deal_ticket, DEAL_COMMISSION);
   const double deal_swap =
      HistoryDealGetDouble(deal_ticket, DEAL_SWAP);
   const double deal_fee =
      HistoryDealGetDouble(deal_ticket, DEAL_FEE);

   positions[index].deal_count++;
   positions[index].profit += deal_profit;
   positions[index].commission += deal_commission;
   positions[index].swap += deal_swap;
   positions[index].fee += deal_fee;
   if(MathAbs(deal_swap) > 0.00000001)
   {
      ledger.swap_deal_count++;
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY)
      {
         ledger.swap_non_exit_deal_count++;
         ledger.swap_non_exit_amount += deal_swap;
      }
   }
   positions[index].net += deal_profit + deal_commission +
                           deal_swap + deal_fee;

   ledger.deal_count++;
   ledger.profit += deal_profit;
   ledger.commission += deal_commission;
   ledger.swap += deal_swap;
   ledger.fee += deal_fee;
   ledger.net += deal_profit + deal_commission + deal_swap + deal_fee;

   return true;
}

#endif // NPA_FINANCIAL_LEDGER_MQH
