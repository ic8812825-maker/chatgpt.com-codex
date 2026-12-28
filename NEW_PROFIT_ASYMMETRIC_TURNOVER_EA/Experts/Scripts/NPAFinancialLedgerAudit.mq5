#property strict
#property script_show_inputs
#property version "0.10"
#property description "Сверка инкрементального финансового кэша с полной историей MT5."

#include "..\\Include\\NPA\\NPAFinancialLedger.mqh"

input string   InpAuditSymbol = "";       // Пусто = символ текущего графика.
input ulong    InpAuditMagic = 26012201;   // Magic Number проверяемого EA.
input datetime InpAuditSeedTime = 0;      // Момент начальной сборки кэша.
input datetime InpAuditEndTime = 0;       // 0 = текущее серверное время.
input bool     InpReplayReverseOrder = true;
input bool     InpReplayDuplicateEvents = true;

bool SameDouble(const double a,const double b)
{
   return MathAbs(a-b) <= 0.0000001;
}

bool SameLedgers(const NPARealizedPosition &a_positions[],
                 const NPARealizedLedger &a_ledger,
                 const NPARealizedPosition &b_positions[],
                 const NPARealizedLedger &b_ledger,
                 string &reason)
{
   if(a_ledger.deal_count != b_ledger.deal_count ||
      a_ledger.position_count != b_ledger.position_count ||
      a_ledger.positions_opened_before_window !=
         b_ledger.positions_opened_before_window ||
      a_ledger.history_coverage_complete !=
         b_ledger.history_coverage_complete)
   {
      reason = "Различаются счётчики или признак полноты истории";
      return false;
   }

   if(!SameDouble(a_ledger.profit,b_ledger.profit) ||
      !SameDouble(a_ledger.commission,b_ledger.commission) ||
      !SameDouble(a_ledger.swap,b_ledger.swap) ||
      !SameDouble(a_ledger.fee,b_ledger.fee) ||
      !SameDouble(a_ledger.net,b_ledger.net))
   {
      reason = "Различаются агрегированные финансовые суммы";
      return false;
   }

   if(ArraySize(a_positions) != ArraySize(b_positions))
   {
      reason = "Различается число POSITION_ID";
      return false;
   }

   for(int i=0;i<ArraySize(a_positions);i++)
   {
      if(a_positions[i].position_id != b_positions[i].position_id)
      {
         reason = "Различается POSITION_ID в отсортированном массиве";
         return false;
      }
      if(a_positions[i].opening_time != b_positions[i].opening_time ||
         a_positions[i].opening_deal_found != b_positions[i].opening_deal_found ||
         a_positions[i].lifecycle_starts_before_window !=
            b_positions[i].lifecycle_starts_before_window ||
         a_positions[i].deal_count != b_positions[i].deal_count ||
         !SameDouble(a_positions[i].profit,b_positions[i].profit) ||
         !SameDouble(a_positions[i].commission,b_positions[i].commission) ||
         !SameDouble(a_positions[i].swap,b_positions[i].swap) ||
         !SameDouble(a_positions[i].fee,b_positions[i].fee) ||
         !SameDouble(a_positions[i].net,b_positions[i].net))
      {
         reason = StringFormat("Расхождение строки POSITION_ID=%I64u",
                               a_positions[i].position_id);
         return false;
      }
   }
   return true;
}

void OnStart()
{
   const string symbol = (InpAuditSymbol == "" ? _Symbol : InpAuditSymbol);
   const datetime end_time =
      (InpAuditEndTime == 0 ? TimeCurrent() : InpAuditEndTime);
   const datetime seed_time = InpAuditSeedTime;

   if(end_time < seed_time)
   {
      Print("NPA LEDGER AUDIT: ERROR — конечное время раньше начального.");
      return;
   }

   NPARealizedPosition full_positions[];
   NPARealizedLedger full_ledger;
   if(!NPACollectRealizedLedger(symbol,InpAuditMagic,0,end_time,
                               full_positions,full_ledger))
   {
      PrintFormat("NPA LEDGER AUDIT: ERROR — полная выборка истории не удалась. symbol=%s",
                  symbol);
      return;
   }

   NPARealizedPosition window_positions[];
   NPARealizedLedger window_ledger;
   if(!NPACollectRealizedLedger(symbol,InpAuditMagic,seed_time,end_time,
                               window_positions,window_ledger))
   {
      Print("NPA LEDGER AUDIT: ERROR — выборка контрольного окна не удалась.");
      return;
   }

   // Создаём стартовый кэш на момент seed_time.
   NPARealizedPosition replay_positions[];
   NPARealizedLedger replay_ledger;
   ulong processed_tickets[];
   if(!NPARebuildRealizedLedgerCache(symbol,InpAuditMagic,seed_time,end_time,
                                     replay_positions,replay_ledger,
                                     processed_tickets))
   {
      Print("NPA LEDGER AUDIT: ERROR — не удалось построить стартовый кэш.");
      return;
   }

   // Сохраняем список ticket до HistoryDealSelect: эта функция меняет
   // выбранный набор истории терминала.
   if(!HistorySelect(0,end_time))
   {
      Print("NPA LEDGER AUDIT: ERROR — HistorySelect(0,end_time) failed.");
      return;
   }

   ulong replay_tickets[];
   const int history_total = HistoryDealsTotal();
   if(ArrayResize(replay_tickets,history_total) != history_total)
   {
      Print("NPA LEDGER AUDIT: ERROR — не удалось выделить массив ticket.");
      return;
   }

   int replay_count = 0;
   for(int i=0;i<history_total;i++)
   {
      const ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;
      const datetime deal_time =
         (datetime)HistoryDealGetInteger(ticket,DEAL_TIME);
      if(deal_time > seed_time && deal_time <= end_time)
      {
         replay_tickets[replay_count] = ticket;
         replay_count++;
      }
   }
   ArrayResize(replay_tickets,replay_count);

   int applied = 0;
   int duplicate_checks = 0;
   int rebuilds = 0;
   for(int n=0;n<replay_count;n++)
   {
      const int index = (InpReplayReverseOrder
                         ? replay_count-1-n : n);
      const ulong ticket = replay_tickets[index];

      if(!NPAApplyDealToRealizedLedgerCache(
            ticket,symbol,InpAuditMagic,seed_time,end_time,
            replay_positions,replay_ledger,processed_tickets))
      {
         // Такой же безопасный fallback, как в основном советнике:
         // неизвестный EA POSITION_ID требует полной сверки.
         if(!NPARebuildRealizedLedgerCache(
               symbol,InpAuditMagic,seed_time,end_time,
               replay_positions,replay_ledger,processed_tickets))
         {
            PrintFormat("NPA LEDGER AUDIT: ERROR — fallback rebuild failed ticket=%I64u",
                        ticket);
            return;
         }
         rebuilds++;
      }
      else
      {
         applied++;
      }

      if(InpReplayDuplicateEvents)
      {
         if(!NPAApplyDealToRealizedLedgerCache(
               ticket,symbol,InpAuditMagic,seed_time,end_time,
               replay_positions,replay_ledger,processed_tickets))
         {
            PrintFormat("NPA LEDGER AUDIT: ERROR — повторное событие вернуло ошибку ticket=%I64u",
                        ticket);
            return;
         }
         duplicate_checks++;
      }
   }

   string mismatch_reason = "";
   if(!SameLedgers(window_positions,window_ledger,
                   replay_positions,replay_ledger,mismatch_reason))
   {
      PrintFormat("NPA LEDGER AUDIT: FAIL — %s",mismatch_reason);
      PrintFormat("FULL window: deals=%d positions=%d net=%.2f coverage=%s",
                  window_ledger.deal_count,window_ledger.position_count,
                  window_ledger.net,
                  window_ledger.history_coverage_complete ? "true":"false");
      PrintFormat("REPLAY: deals=%d positions=%d net=%.2f coverage=%s",
                  replay_ledger.deal_count,replay_ledger.position_count,
                  replay_ledger.net,
                  replay_ledger.history_coverage_complete ? "true":"false");
      return;
   }

   Print("NPA LEDGER AUDIT: PASS");
   PrintFormat("symbol=%s magic=%I64u seed=%s end=%s",
               symbol,InpAuditMagic,
               TimeToString(seed_time,TIME_DATE|TIME_SECONDS),
               TimeToString(end_time,TIME_DATE|TIME_SECONDS));
   PrintFormat("history_deals=%d replay_deals=%d applied=%d duplicate_checks=%d fallbacks=%d",
               history_total,replay_count,applied,duplicate_checks,rebuilds);
   PrintFormat("window_deals=%d positions=%d profit=%.2f commission=%.2f swap=%.2f fee=%.2f net=%.2f coverage_complete=%s",
               window_ledger.deal_count,window_ledger.position_count,
               window_ledger.profit,window_ledger.commission,
               window_ledger.swap,window_ledger.fee,window_ledger.net,
               window_ledger.history_coverage_complete ? "true":"false");
}
