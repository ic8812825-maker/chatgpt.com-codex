#property strict
#property script_show_inputs
#property version   "1.00"
#property description "Диагностика POSITION_SWAP и DEAL_SWAP без торговых операций."

input string InpAuditSymbol = "";       // Пусто = символ текущего графика
input ulong  InpAuditMagic = 0;         // 0 = все Magic Number
input int    InpHistoryDays = 30;       // Глубина истории в днях

// Скрипт ничего не открывает и не закрывает. Он снимает один согласованный
// диагностический снимок текущих позиций и доступной истории сделок.
void OnStart()
{
   const string symbol = (InpAuditSymbol == "" ? _Symbol : InpAuditSymbol);
   if(!SymbolSelect(symbol, true))
   {
      Print("NPA_SWAP_AUDIT ERROR: не удалось выбрать символ ", symbol);
      return;
   }

   const datetime to_time = TimeCurrent();
   const int days = (InpHistoryDays < 1 ? 1 : InpHistoryDays);
   const datetime from_time = to_time - (datetime)(days * 86400);

   Print("========== NPA SWAP ACCOUNTING AUDIT BEGIN ==========");
   PrintFormat("symbol=%s magic_filter=%I64u from=%s to=%s",
               symbol, InpAuditMagic,
               TimeToString(from_time, TIME_DATE|TIME_SECONDS),
               TimeToString(to_time, TIME_DATE|TIME_SECONDS));
   PrintFormat("ACCOUNT balance=%.2f equity=%.2f profit=%.2f margin=%.2f free_margin=%.2f currency=%s",
               AccountInfoDouble(ACCOUNT_BALANCE),
               AccountInfoDouble(ACCOUNT_EQUITY),
               AccountInfoDouble(ACCOUNT_PROFIT),
               AccountInfoDouble(ACCOUNT_MARGIN),
               AccountInfoDouble(ACCOUNT_MARGIN_FREE),
               AccountInfoString(ACCOUNT_CURRENCY));

   ulong position_ids[];
   int matched_positions = 0;
   for(int i = 0; i < PositionsTotal(); ++i)
   {
      const ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != symbol)
         continue;

      const ulong magic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(InpAuditMagic != 0 && magic != InpAuditMagic)
         continue;

      const ulong position_id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      const int n = ArraySize(position_ids);
      if(ArrayResize(position_ids, n + 1) != n + 1)
      {
         Print("NPA_SWAP_AUDIT ERROR: allocation failed");
         return;
      }
      position_ids[n] = position_id;
      matched_positions++;

      PrintFormat("POSITION ticket=%I64u id=%I64u magic=%I64u type=%s volume=%.8f open=%.10f current=%.10f profit=%.2f swap=%.2f",
                  ticket, position_id, magic,
                  ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL"),
                  PositionGetDouble(POSITION_VOLUME),
                  PositionGetDouble(POSITION_PRICE_OPEN),
                  PositionGetDouble(POSITION_PRICE_CURRENT),
                  PositionGetDouble(POSITION_PROFIT),
                  PositionGetDouble(POSITION_SWAP));
   }

   if(!HistorySelect(from_time, to_time))
   {
      Print("NPA_SWAP_AUDIT ERROR: HistorySelect failed");
      return;
   }

   double sum_profit = 0.0;
   double sum_commission = 0.0;
   double sum_swap = 0.0;
   double sum_fee = 0.0;
   int matching_deals = 0;
   int swap_deals = 0;
   const int total = HistoryDealsTotal();

   for(int i = 0; i < total; ++i)
   {
      const ulong deal = HistoryDealGetTicket(i);
      if(deal == 0 || HistoryDealGetString(deal, DEAL_SYMBOL) != symbol)
         continue;

      const ulong magic = (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC);
      const ulong position_id = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      const double profit = HistoryDealGetDouble(deal, DEAL_PROFIT);
      const double commission = HistoryDealGetDouble(deal, DEAL_COMMISSION);
      const double swap = HistoryDealGetDouble(deal, DEAL_SWAP);
      const double fee = HistoryDealGetDouble(deal, DEAL_FEE);

      bool linked_to_open_position = false;
      for(int p = 0; p < ArraySize(position_ids); ++p)
      {
         if(position_ids[p] == position_id)
         {
            linked_to_open_position = true;
            break;
         }
      }

      if(InpAuditMagic != 0 && magic != InpAuditMagic &&
         !linked_to_open_position)
         continue;

      matching_deals++;
      sum_profit += profit;
      sum_commission += commission;
      sum_swap += swap;
      sum_fee += fee;
      if(MathAbs(swap) > 0.00000001)
         swap_deals++;

      // Выводим все сделки выбранного фильтра; отдельно помечаем связи
      // с текущими открытыми позициями. Это позволяет увидеть и rollover,
      // и сделки частичного/полного закрытия в пределах окна истории.
      PrintFormat("DEAL ticket=%I64u position_id=%I64u linked_open=%s time=%s type=%s entry=%s magic=%I64u volume=%.8f profit=%.2f commission=%.2f swap=%.2f fee=%.2f",
                  deal, position_id,
                  (linked_to_open_position ? "true" : "false"),
                  TimeToString((datetime)HistoryDealGetInteger(deal, DEAL_TIME),
                               TIME_DATE|TIME_SECONDS),
                  EnumToString((ENUM_DEAL_TYPE)HistoryDealGetInteger(deal, DEAL_TYPE)),
                  EnumToString((ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY)),
                  magic,
                  HistoryDealGetDouble(deal, DEAL_VOLUME),
                  profit, commission, swap, fee);
   }

   PrintFormat("HISTORY deals=%d nonzero_swap_deals=%d profit=%.2f commission=%.2f swap=%.2f fee=%.2f net=%.2f",
               matching_deals, swap_deals, sum_profit, sum_commission,
               sum_swap, sum_fee,
               sum_profit + sum_commission + sum_swap + sum_fee);
   PrintFormat("SUMMARY open_positions=%d position_swap_is_current_snapshot=true history_window_days=%d",
               matched_positions, days);
   Print("NOTE: POSITION_SWAP is a current open-position snapshot; DEAL_SWAP is a historical cash-flow field. Do not add them together for the same lifecycle until broker postings are reconciled.");
   Print("========== NPA SWAP ACCOUNTING AUDIT END ==========");
}
