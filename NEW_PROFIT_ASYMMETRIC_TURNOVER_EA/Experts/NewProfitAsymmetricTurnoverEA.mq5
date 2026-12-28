#property strict
#property version   "0.10"
#property description "Наблюдательный каркас NEW PROFIT ASYMMETRIC TURNOVER EA. Торговые операции не выполняются."

#include "Include\NPA\NPAFinancialLedger.mqh"
#include "Include\NPA\NPAFinancialResultBreakdown.mqh"
#include "Include\NPA\NPAAccountCashFlowLedger.mqh"
#include "Include\NPA\NPAEconomicGenerationManager.mqh"
#include "Include\NPA\NPAEconomicGenerationStateEngine.mqh"
#include "Include\NPA\NPAPositionBook.mqh"
#include "Include\NPA\NPAGenerationManager.mqh"
#include "Include\NPA\NPABasketStateEngine.mqh"
#include "Include\NPA\NPAOperationPlanner.mqh"
#include "Include\NPA\NPAOperationScenarioEvaluator.mqh"
#include "Include\NPA\NPAOperationScenarioMatrix.mqh"
#include "Include\NPA\NPAOperationScenarioComparison.mqh"
#include "Include\NPA\NPABrokerSwapInfo.mqh"

input ulong InpMagicNumber = 26012201;
input int InpMaxOpenAndReservedPositions = 7; // Жёсткий предел NPA: позиции + входящие отложенные ордера.
input bool  InpEnableTrading = false; // Резервный флаг. Торговая логика ещё не реализована.
input bool  InpLogEachTick = false;
input bool  InpLogTradeTransactionSnapshots = false; // Подробный LogSnapshot внутри OnTradeTransaction.
input datetime InpLedgerFrom = 0; // 0 = вся доступная история счёта.
input bool InpEnableBalanceCheckpoint = false; // Включить ручную контрольную точку баланса.
input datetime InpBalanceCheckpointTime = 0; // Время снимка начального баланса; сделки в эту секунду не включаются.
input double InpBalanceCheckpointAmount = 0.0; // Balance на момент контрольной точки, валюта депозита.
input double InpCreditCheckpointAmount = 0.0; // Credit на момент контрольной точки, отдельно от Balance.
input string InpBalanceCheckpointCurrency = ""; // Валюта депозита на момент контрольной точки.
input bool InpConfirmCheckpointHistoryComplete = false; // Ручное подтверждение полноты истории по statement брокера.
input double InpBalanceReconciliationTolerance = 0.01; // Допуск остатка в валюте счёта.
input int InpLedgerReconcileSeconds = 900; // Период полной контрольной сверки кэша, минимум 60 секунд.
input bool  InpLogPositionLedger = false;
input bool  InpLogOperationCandidates = false; // Только расчёт сценариев, без исполнения.
input bool  InpLogScenarioEvaluation = false; // Матрица переоценки при разных сдвигах.
input double InpScenarioDownPoints = 0.0; // Отрицательный сдвиг в пунктах; 0 отключает строку.
input double InpScenarioUpPoints = 0.0; // Положительный сдвиг в пунктах; 0 отключает строку.
input double InpEstimatedCloseCommissionPerLot = 0.0; // Валюта счёта на 1 лот за одну операцию закрытия.
input double InpMinimumCloseCommissionPerOrder = 0.0; // Минимум комиссии одной операции закрытия, валюта счёта.
input double InpCommissionRoundingStep = 0.0; // Денежный шаг округления; 0 = без округления.
input NPACommissionRoundingMode InpCommissionRoundingMode = NPA_COMMISSION_ROUND_NONE; // Правило округления комиссии.
input double InpEstimatedAdverseSlippagePoints = 0.0; // Неблагоприятное проскальзывание каждого закрытия, пункты.
input double InpAdditionalLiquidationSpreadPoints = 0.0; // Дополнительная полная ширина спреда при будущей ликвидации, пункты.
input bool   InpUseSupportedBrokerSwapRates = false; // Автоставки только для поддерживаемых режимов.
input double InpSwapLongPerLotPerRollover = 0.0; // BUY: валюта счёта на 1 лот за обычный перенос.
input double InpSwapShortPerLotPerRollover = 0.0; // SELL: валюта счёта на 1 лот за обычный перенос.
input int    InpSwapForecastCalendarDays = 0; // Горизонт будущего удержания в календарных днях.
input int    InpSwapTripleWeekday = 3; // 0=вс ... 6=сб; день тройного начисления.
input double InpSwapTripleMultiplier = 3.0; // Множитель начисления в указанный день.

struct BasketSnapshot
{
   int      positions;
   int      buy_positions;
   int      sell_positions;
   double   buy_volume;
   double   sell_volume;
   double   net_volume;
   double   floating_profit;
   double   floating_swap;
   double   floating_total;
};

ENUM_ACCOUNT_MARGIN_MODE g_account_mode;
bool g_is_hedging = false;
datetime g_last_log_bar = 0;
NPAGenerationManager g_generation_manager;
NPAEconomicGenerationManager g_economic_generation_manager;
NPARealizedPosition g_realized_positions[];
NPARealizedLedger g_realized_ledger;
ulong g_processed_deal_tickets[];
bool g_realized_cache_ready = false;
ulong g_last_ledger_reconcile_msc = 0;

bool RebuildRealizedCache(const string reason)
{
   g_realized_cache_ready = NPARebuildRealizedLedgerCache(
      _Symbol, InpMagicNumber, InpLedgerFrom, TimeCurrent(),
      g_realized_positions, g_realized_ledger,
      g_processed_deal_tickets);
   PrintFormat("[%s] REALIZED CACHE REBUILD %s | position_ids=%d processed_deals=%d net=%.2f coverage_complete=%s",
               reason, g_realized_cache_ready ? "OK" : "FAILED",
               ArraySize(g_realized_positions),
               ArraySize(g_processed_deal_tickets),
               g_realized_ledger.net,
               g_realized_ledger.history_coverage_complete ? "true" : "false");
   return g_realized_cache_ready;
}

//+------------------------------------------------------------------+
//| Human-readable account margin mode                               |
//+------------------------------------------------------------------+
string AccountModeToString(const ENUM_ACCOUNT_MARGIN_MODE mode)
{
   switch(mode)
   {
      case ACCOUNT_MARGIN_MODE_RETAIL_HEDGING: return "HEDGING";
      case ACCOUNT_MARGIN_MODE_RETAIL_NETTING: return "NETTING";
      case ACCOUNT_MARGIN_MODE_EXCHANGE:       return "EXCHANGE";
   }
   return "UNKNOWN";
}

//+------------------------------------------------------------------+
//| Collect only positions belonging to this chart symbol and magic  |
//+------------------------------------------------------------------+
void CollectBasket(BasketSnapshot &snapshot)
{
   snapshot.positions       = 0;
   snapshot.buy_positions   = 0;
   snapshot.sell_positions  = 0;
   snapshot.buy_volume      = 0.0;
   snapshot.sell_volume     = 0.0;
   snapshot.net_volume      = 0.0;
   snapshot.floating_profit = 0.0;
   snapshot.floating_swap   = 0.0;
   snapshot.floating_total  = 0.0;

   const int total = PositionsTotal();
   for(int i = 0; i < total; ++i)
   {
      const ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
         continue;

      const ENUM_POSITION_TYPE type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      const double volume = PositionGetDouble(POSITION_VOLUME);
      const double profit = PositionGetDouble(POSITION_PROFIT);
      const double swap   = PositionGetDouble(POSITION_SWAP);

      snapshot.positions++;
      snapshot.floating_profit += profit;
      snapshot.floating_swap   += swap;

      if(type == POSITION_TYPE_BUY)
      {
         snapshot.buy_positions++;
         snapshot.buy_volume += volume;
      }
      else if(type == POSITION_TYPE_SELL)
      {
         snapshot.sell_positions++;
         snapshot.sell_volume += volume;
      }
   }

   snapshot.net_volume     = snapshot.buy_volume - snapshot.sell_volume;
   snapshot.floating_total = snapshot.floating_profit + snapshot.floating_swap;
}

//+------------------------------------------------------------------+
//| Print an auditable account/basket snapshot                        |
//+------------------------------------------------------------------+
void LogSnapshot(const string reason)
{
   BasketSnapshot basket;
   CollectBasket(basket);

   MqlTick tick;
   const bool has_tick = SymbolInfoTick(_Symbol, tick);

   string quote = "Bid/Ask unavailable";
   if(has_tick)
      quote = StringFormat("Bid=%.*f Ask=%.*f",
                           (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                           tick.bid,
                           (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                           tick.ask);

   PrintFormat("[%s] %s | mode=%s | magic=%I64u | positions=%d "
               "BUY=%d/%.2f SELL=%d/%.2f net=%.2f "
               "floating_profit=%.2f swap=%.2f floating_total=%.2f | %s",
               reason, _Symbol, AccountModeToString(g_account_mode),
               InpMagicNumber, basket.positions,
               basket.buy_positions, basket.buy_volume,
               basket.sell_positions, basket.sell_volume,
               basket.net_volume, basket.floating_profit,
               basket.floating_swap, basket.floating_total, quote);

   if(!g_realized_cache_ready)
      RebuildRealizedCache(reason);

   g_realized_ledger.history_window_to = TimeCurrent();
   NPARealizedLedger realized = g_realized_ledger;
   const bool history_ok = g_realized_cache_ready;

   NPAAccountCashFlow unlinked_cash_flows[];
   NPAAccountCashFlowLedger account_cash_flow_ledger;
   const bool account_cash_flow_ok = NPACollectUnlinkedAccountCashFlows(
      InpLedgerFrom, TimeCurrent(), unlinked_cash_flows,
      account_cash_flow_ledger);
   if(account_cash_flow_ok)
   {
      PrintFormat("[%s] ACCOUNT UNLINKED CASH FLOWS (NOT ATTRIBUTED TO EA POSITIONS) | deals=%d profit=%.2f commission=%.2f swap=%.2f fee=%.2f net=%.2f",
                  reason, account_cash_flow_ledger.deal_count,
                  account_cash_flow_ledger.profit,
                  account_cash_flow_ledger.commission,
                  account_cash_flow_ledger.swap,
                  account_cash_flow_ledger.fee,
                  account_cash_flow_ledger.net);
   }
   else
      PrintFormat("[%s] WARNING: account-level unlinked cash-flow history selection failed.", reason);

   NPAAccountDealClassification account_deal_classification;
   // Account-wide cash reconciliation is independent from the strategy
   // position ledger. A failed/incomplete NPA cache must not suppress the
   // account deal total; NPA-vs-other position labels remain diagnostic only.
   const bool account_classification_ok =
      NPACollectAccountDealClassification(
         InpLedgerFrom, TimeCurrent(), g_realized_positions,
         account_deal_classification);
   if(account_classification_ok)
   {
      PrintFormat("[%s] ACCOUNT DEAL CLASSIFICATION (DIAGNOSTIC, NOT NPA P/L) | monetary_deals=%d npa_position_deals=%d other_position_deals=%d unlinked_deals=%d total_net=%.2f | npa_net=%.2f other_positions_net=%.2f unlinked_net=%.2f from_zero=%s",
                  reason, account_deal_classification.total_monetary_deals,
                  account_deal_classification.npa_position_deals,
                  account_deal_classification.other_position_deals,
                  account_deal_classification.unlinked_deals,
                  account_deal_classification.total_net,
                  account_deal_classification.npa_position_net,
                  account_deal_classification.other_position_net,
                  account_deal_classification.unlinked_net,
                  account_deal_classification.requested_from_zero ? "true" : "false");
      for(int type_bucket = 0;
          type_bucket < NPA_ACCOUNT_DEAL_TYPE_BUCKETS; ++type_bucket)
      {
         if(account_deal_classification.deal_type_count[type_bucket] > 0)
            PrintFormat("[%s] ACCOUNT DEAL TYPE | bucket=%d deals=%d net=%.2f",
                        reason, type_bucket,
                        account_deal_classification.deal_type_count[type_bucket],
                        account_deal_classification.deal_type_net[type_bucket]);
      }
      if(account_deal_classification.unknown_deal_type_count > 0)
         PrintFormat("[%s] WARNING: unknown monetary deal types=%d net=%.2f; account reconciliation remains INCOMPLETE.",
                     reason,
                     account_deal_classification.unknown_deal_type_count,
                     account_deal_classification.unknown_deal_type_net);
   }
   else
      PrintFormat("[%s] WARNING: account-wide deal classification failed; account reconciliation status remains INCOMPLETE.", reason);

   if(!InpEnableBalanceCheckpoint)
   {
      PrintFormat("[%s] ACCOUNT BALANCE RECONCILIATION | status=DISABLED", reason);
   }
   else
   {
      NPAAccountBalanceCheckpoint checkpoint;
      checkpoint.checkpoint_time = InpBalanceCheckpointTime;
      checkpoint.checkpoint_balance = InpBalanceCheckpointAmount;
      checkpoint.checkpoint_credit = InpCreditCheckpointAmount;
      checkpoint.deposit_currency = InpBalanceCheckpointCurrency;
      checkpoint.operator_confirmed_history_complete =
         InpConfirmCheckpointHistoryComplete;

      NPAAccountBalanceReconciliation balance_reconciliation;
      const datetime checkpoint_deals_from =
         (InpBalanceCheckpointTime > 0 ? InpBalanceCheckpointTime + 1 : 0);
      NPAAccountDealClassification checkpoint_deals;
      const bool checkpoint_history_ok =
         (checkpoint_deals_from > 0 &&
          NPACollectAccountDealClassification(
             checkpoint_deals_from, TimeCurrent(), g_realized_positions,
             checkpoint_deals));
      if(checkpoint_history_ok &&
         NPAReconcileAccountBalance(
            checkpoint, checkpoint_deals,
            AccountInfoDouble(ACCOUNT_BALANCE),
            AccountInfoDouble(ACCOUNT_CREDIT),
            AccountInfoString(ACCOUNT_CURRENCY), TimeCurrent(),
            InpBalanceReconciliationTolerance,
            balance_reconciliation))
      {
         PrintFormat("[%s] ACCOUNT BALANCE RECONCILIATION | status=%s "
                     "checkpoint=%.2f current=%.2f delta=%.2f "
                     "balance_deals=%.2f balance_residual=%.2f "
                     "credit_checkpoint=%.2f credit_current=%.2f credit_delta=%.2f "
                     "credit_deals=%.2f credit_residual=%.2f tolerance=%.2f "
                     "history_confirmed=%s unknown_types_absent=%s currency_match=%s",
                     reason,
                     NPAAccountBalanceStatusToString(balance_reconciliation.status),
                     balance_reconciliation.checkpoint_balance,
                     balance_reconciliation.current_balance,
                     balance_reconciliation.balance_delta,
                     balance_reconciliation.balance_deal_net,
                     balance_reconciliation.balance_residual,
                     balance_reconciliation.checkpoint_credit,
                     balance_reconciliation.current_credit,
                     balance_reconciliation.credit_delta,
                     balance_reconciliation.credit_deal_net,
                     balance_reconciliation.credit_residual,
                     balance_reconciliation.tolerance,
                     balance_reconciliation.history_completeness_confirmed ? "true" : "false",
                     balance_reconciliation.unknown_deal_types_absent ? "true" : "false",
                     balance_reconciliation.currency_matches ? "true" : "false");
      }
      else
      {
         PrintFormat("[%s] ACCOUNT BALANCE RECONCILIATION | status=INCOMPLETE reason=checkpoint_validation_or_history_failure",
                     reason);
      }
   }

   if(history_ok)
   {
      PrintFormat("[%s] REALIZED ledger | deals=%d position_ids=%d "
                  "profit=%.2f commission=%.2f swap=%.2f fee=%.2f net=%.2f "
                  "swap_deals=%d swap_non_exit_deals=%d swap_non_exit_amount=%.8f "
                  "window_from=%s window_to=%s selection_ok=%s starts_at_zero=%s coverage_complete=%s opened_before_window=%d",
                  reason, realized.deal_count, realized.position_count,
                  realized.profit, realized.commission, realized.swap,
                  realized.fee, realized.net,
                  realized.swap_deal_count,
                  realized.swap_non_exit_deal_count,
                  realized.swap_non_exit_amount,
                  TimeToString(realized.history_window_from, TIME_DATE|TIME_SECONDS),
                  TimeToString(realized.history_window_to, TIME_DATE|TIME_SECONDS),
                  realized.history_selection_succeeded ? "true" : "false",
                  realized.history_window_starts_at_zero ? "true" : "false",
                  realized.history_coverage_complete ? "true" : "false",
                  realized.positions_opened_before_window);

      if(!realized.history_coverage_complete)
         PrintFormat("[%s] WARNING: история жизненного цикла неполна: %d position ID открыты до InpLedgerFrom либо opening deal не найден. Их net в текущем окне не является полным lifecycle P/L.",
                     reason, realized.positions_opened_before_window);

      if(realized.swap_non_exit_deal_count > 0)
         PrintFormat("[%s] WARNING: обнаружен DEAL_SWAP не на закрывающих DEAL_ENTRY_OUT/OUT_BY deals: count=%d amount=%.8f. Проверьте историю брокера; автоматическая классификация swap не подтверждена.",
                     reason, realized.swap_non_exit_deal_count,
                     realized.swap_non_exit_amount);

      NPAPositionRecord position_book[];
      NPAPositionBookSummary book_summary;
      const bool book_ok = NPACollectPositionBook(
         _Symbol, InpMagicNumber, g_realized_positions,
         position_book, book_summary);

      if(book_ok)
      {
         for(int i = 0; i < ArraySize(position_book); ++i)
         {
            position_book[i].generation_id =
               NPAResolveGeneration(g_generation_manager,
                                    position_book[i].position_id);
            position_book[i].strategy_generation_id =
               NPAEconomicResolvePosition(g_economic_generation_manager,
                                          position_book[i].position_id);
         }

         NPAEconomicGenerationState economic_states[];
         NPAUnassignedPositionState unassigned_state;
         const bool economic_states_ok =
            NPABuildEconomicGenerationStates(position_book,
                                             economic_states,
                                             unassigned_state);
         const bool economic_reconcile_ok =
            economic_states_ok &&
            NPAEconomicStatesReconcile(position_book, economic_states,
                                       unassigned_state, 0.000001);
         if(economic_reconcile_ok)
         {
            PrintFormat("[%s] ECONOMIC GENERATIONS | assigned_generations=%d assigned_positions=%d unassigned_positions=%d unassigned_buy=%.2f unassigned_sell=%.2f",
                        reason, ArraySize(economic_states),
                        ArraySize(position_book) - unassigned_state.position_count,
                        unassigned_state.position_count,
                        unassigned_state.buy_volume,
                        unassigned_state.sell_volume);
            if(InpLogPositionLedger)
            {
               for(int g = 0; g < ArraySize(economic_states); ++g)
                  PrintFormat("[%s] ECONOMIC GENERATION id=%I64d positions=%d BUY=%.2f SELL=%.2f net=%.2f realized=%.2f floating=%.2f swap=%.2f lifecycle=%.2f",
                              reason,
                              economic_states[g].strategy_generation_id,
                              economic_states[g].position_count,
                              economic_states[g].buy_volume,
                              economic_states[g].sell_volume,
                              economic_states[g].net_volume,
                              economic_states[g].realized_net,
                              economic_states[g].floating_profit,
                              economic_states[g].floating_swap,
                              economic_states[g].lifecycle_net);
            }
         }
         else
            PrintFormat("[%s] ERROR: economic generation projection failed reconciliation.", reason);

         NPABasketState basket_state;
         NPAGenerationState generation_states[];
         const bool state_ok = NPABuildBasketState(
            _Symbol, InpMagicNumber, realized,
            position_book, basket_state, generation_states);

         if(state_ok)
         {
            PrintFormat("[%s] BASKET STATE | open_positions=%d "
                        "open_generations=%d BUY=%.2f SELL=%.2f "
                        "net=%.2f gross=%.2f realized_history=%.2f "
                        "floating_profit=%.2f floating_swap=%.2f "
                        "equity_effect=%.2f history_starts_at_zero=%s coverage_complete=%s opened_before_window=%d",
                        reason, basket_state.open_positions,
                        basket_state.open_generations,
                        basket_state.buy_volume, basket_state.sell_volume,
                        basket_state.net_volume, basket_state.gross_volume,
                        basket_state.realized_net_history,
                        basket_state.floating_profit,
                        basket_state.floating_swap,
                        basket_state.total_equity_effect,
                        basket_state.history_window_starts_at_zero ? "true" : "false",
                        basket_state.history_coverage_complete ? "true" : "false",
                        basket_state.positions_opened_before_window);

            if(InpLogOperationCandidates)
            {
               NPAOperationCandidate operation_candidates[];
               const int npa_reserved_orders =
                  NPAPlannerCountReservedEntryOrders(_Symbol, InpMagicNumber);
               int npa_open_plus_reserved = 0;
               const bool npa_capacity_ok =
                  NPAPlannerValidatePositionCapacity(
                     ArraySize(position_book), npa_reserved_orders,
                     InpMaxOpenAndReservedPositions, npa_open_plus_reserved);
               if(!npa_capacity_ok)
               {
                  PrintFormat("[%s] RISK BLOCK: N_open=%d N_reserved=%d total=%d limit=%d. Candidate evaluation blocked.",
                              reason, ArraySize(position_book), npa_reserved_orders,
                              npa_open_plus_reserved, InpMaxOpenAndReservedPositions);
               }
               else if(NPAPlannerBuildBaseCandidates(_Symbol, position_book,
                                                     operation_candidates))
               {
                  PrintFormat("[%s] POSITION CAPACITY | open=%d reserved=%d total=%d limit=%d",
                              reason, ArraySize(position_book), npa_reserved_orders,
                              npa_open_plus_reserved, InpMaxOpenAndReservedPositions);
                  if(InpLogScenarioEvaluation)
               {
                  double scenario_shifts[];
                  int shift_count = 1;
                  if(InpScenarioDownPoints > 0.0)
                     shift_count++;
                  if(InpScenarioUpPoints > 0.0)
                     shift_count++;
                  ArrayResize(scenario_shifts, shift_count);
                  int shift_index = 0;
                  if(InpScenarioDownPoints > 0.0)
                     scenario_shifts[shift_index++] = -InpScenarioDownPoints * _Point;
                  scenario_shifts[shift_index++] = 0.0;
                  if(InpScenarioUpPoints > 0.0)
                     scenario_shifts[shift_index++] = InpScenarioUpPoints * _Point;

                  NPAExecutionCostAssumptions cost_assumptions;
                  NPAResetExecutionCostAssumptions(cost_assumptions);
                  cost_assumptions.close_commission_per_lot =
                     InpEstimatedCloseCommissionPerLot;
                  cost_assumptions.minimum_close_commission_per_order =
                     InpMinimumCloseCommissionPerOrder;
                  cost_assumptions.commission_rounding_step =
                     InpCommissionRoundingStep;
                  cost_assumptions.commission_rounding_mode =
                     InpCommissionRoundingMode;
                  cost_assumptions.adverse_slippage_points =
                     InpEstimatedAdverseSlippagePoints;
                  cost_assumptions.additional_liquidation_spread_points =
                     InpAdditionalLiquidationSpreadPoints;

                  NPASwapForecastAssumptions swap_assumptions;
                  NPAResetSwapForecastAssumptions(swap_assumptions);
                  swap_assumptions.long_per_lot_per_rollover =
                     InpSwapLongPerLotPerRollover;
                  swap_assumptions.short_per_lot_per_rollover =
                     InpSwapShortPerLotPerRollover;
                  swap_assumptions.triple_swap_weekday =
                     InpSwapTripleWeekday;

                  if(InpUseSupportedBrokerSwapRates)
                  {
                     double broker_buy_swap = 0.0;
                     double broker_sell_swap = 0.0;
                     string broker_swap_reason = "";
                     if(NPAGetBrokerSwapRatesInDepositCurrency(
                           _Symbol, broker_buy_swap, broker_sell_swap,
                           broker_swap_reason))
                     {
                        swap_assumptions.long_per_lot_per_rollover =
                           broker_buy_swap;
                        swap_assumptions.short_per_lot_per_rollover =
                           broker_sell_swap;
                        NPABrokerSwapInfo broker_swap_info;
                        if(NPAReadBrokerSwapInfo(_Symbol, broker_swap_info))
                        {
                           swap_assumptions.triple_swap_weekday =
                              (int)broker_swap_info.triple_rollover_day;
                           PrintFormat("[%s] День тройного свопа взят из спецификации брокера: %s",
                                       _Symbol,
                                       EnumToString(broker_swap_info.triple_rollover_day));
                        }
                        PrintFormat("[%s] Прогноз использует ставки свопа брокера "
                                    "в валюте депозита: BUY=%.8f SELL=%.8f. %s",
                                    _Symbol, broker_buy_swap, broker_sell_swap,
                                    broker_swap_reason);
                     }
                     else
                     {
                        PrintFormat("[%s] WARNING: автоставки брокера не применены; "
                                    "используются ручные входы. Причина: %s",
                                    _Symbol, broker_swap_reason);
                     }
                  }
                  swap_assumptions.forecast_calendar_days =
                     InpSwapForecastCalendarDays;
                  swap_assumptions.triple_swap_multiplier =
                     InpSwapTripleMultiplier;

                  NPAOperationScenarioComparisonRow comparison_rows[];
                  const bool comparison_ok = NPABuildOperationScenarioComparison(
                     _Symbol, position_book, operation_candidates,
                     scenario_shifts, cost_assumptions, swap_assumptions,
                     basket_state.realized_net_history,
                     basket_state.history_coverage_complete, comparison_rows);
                  if(ArraySize(comparison_rows) > 0)
                  {
                     PrintFormat("[%s] COMPARISON QUOTE SNAPSHOT | Bid=%.*f Ask=%.*f time_msc=%I64d "
                                  "close_commission_per_lot=%.2f min_close_commission=%.2f commission_rounding=%s/%.4f "
                                  "slippage_points=%.1f extra_liquidation_spread_points=%.1f "
                                  "swap_long=%.2f swap_short=%.2f swap_days=%d triple_day=%d triple_multiplier=%.2f",
                                 reason,
                                 (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                                 comparison_rows[0].base_bid,
                                 (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                                 comparison_rows[0].base_ask,
                                 comparison_rows[0].snapshot_time_msc,
                                  cost_assumptions.close_commission_per_lot,
                                  cost_assumptions.minimum_close_commission_per_order,
                                  EnumToString(cost_assumptions.commission_rounding_mode),
                                  cost_assumptions.commission_rounding_step,
                                  cost_assumptions.adverse_slippage_points,
                                  cost_assumptions.additional_liquidation_spread_points,
                                  swap_assumptions.long_per_lot_per_rollover,
                                  swap_assumptions.short_per_lot_per_rollover,
                                  swap_assumptions.forecast_calendar_days,
                                  swap_assumptions.triple_swap_weekday,
                                  swap_assumptions.triple_swap_multiplier);
                  }
                  for(int row = 0; row < ArraySize(comparison_rows); ++row)
                  {
                     if(comparison_rows[row].evaluation_ok)
                     {
                        PrintFormat("[%s] OPERATION COMPARISON candidate=%d %s ticket=%I64u "
                                    "close=%.8f shift_points=%.1f full_basket_terminal_net_est=%.2f history_coverage_complete=%s "
                                    "closed_profit=%.2f closed_swap=%.2f remaining_profit=%.2f remaining_accrued_swap=%.2f "
                                    "future_swap=%.2f future_swap_buy=%.2f future_swap_sell=%.2f "
                                    "full_liquidation_profit=%.2f full_liquidation_swap=%.2f "
                                    "liquidation_bid=%.*f liquidation_ask=%.*f "
                                     "full_liquidation_total=%.2f terminal_after_price_impact=%.2f "
                                     "closed_slippage_cost=%.2f closed_commission=%.2f "
                                     "liquidation_spread_cost=%.2f liquidation_slippage_cost=%.2f "
                                     "liquidation_commission=%.2f terminal_commission=%.2f "
                                     "liquidation_positions=%d "
                                    "net=%.8f gross=%.8f positions=%d",
                                    reason,
                                    comparison_rows[row].candidate_index,
                                    NPAOperationKindToString(comparison_rows[row].operation_kind),
                                    comparison_rows[row].target_ticket,
                                    comparison_rows[row].close_volume,
                                    comparison_rows[row].price_shift / _Point,
                                    comparison_rows[row].projected_position_result,
                                    comparison_rows[row].prior_history_coverage_complete ? "true" : "false",
                                    comparison_rows[row].closed_estimated_profit,
                                    comparison_rows[row].closed_estimated_swap,
                                    comparison_rows[row].remaining_projected_profit,
                                    comparison_rows[row].remaining_swap_estimate,
                                    comparison_rows[row].future_swap_estimate,
                                    comparison_rows[row].future_swap_buy_estimate,
                                    comparison_rows[row].future_swap_sell_estimate,
                                    comparison_rows[row].full_liquidation_estimated_profit,
                                    comparison_rows[row].full_liquidation_estimated_swap,
                                    (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                                    comparison_rows[row].liquidation_bid,
                                    (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS),
                                    comparison_rows[row].liquidation_ask,
                                    comparison_rows[row].full_liquidation_estimated_profit,
                                    comparison_rows[row].full_liquidation_estimated_swap,
                                    comparison_rows[row].full_liquidation_estimated_result,
                                    comparison_rows[row].terminal_estimated_result,
                                    comparison_rows[row].closed_slippage_cost,
                                    comparison_rows[row].closed_commission_estimate,
                                    comparison_rows[row].full_liquidation_spread_cost,
                                    comparison_rows[row].full_liquidation_slippage_cost,
                                    comparison_rows[row].full_liquidation_commission_estimate,
                                    comparison_rows[row].terminal_commission_estimate,
                                    comparison_rows[row].full_liquidation_position_count,
                                    comparison_rows[row].remaining_net_volume,
                                    comparison_rows[row].remaining_gross_volume,
                                    comparison_rows[row].remaining_position_count);
                     }
                     else
                     {
                        PrintFormat("[%s] OPERATION COMPARISON ERROR candidate=%d %s ticket=%I64u shift_points=%.1f",
                                    reason,
                                    comparison_rows[row].candidate_index,
                                    NPAOperationKindToString(comparison_rows[row].operation_kind),
                                    comparison_rows[row].target_ticket,
                                    comparison_rows[row].price_shift / _Point);
                     }
                  }
                  if(!comparison_ok)
                     PrintFormat("[%s] WARNING: часть строк сравнительной таблицы не рассчитана.",
                                 reason);
               }

               for(int op = 0; op < ArraySize(operation_candidates); ++op)
               {
                     PrintFormat("[%s] OPERATION CANDIDATE %s ticket=%I64u "
                                 "close=%.8f remaining_positions=%d "
                                 "BUY=%.8f SELL=%.8f net=%.8f gross=%.8f "
                                 "planner_preliminary_float_profit=%.2f planner_preliminary_swap=%.2f "
                                 "remaining_float=%.2f remaining_swap=%.2f",
                                 reason,
                                 NPAOperationKindToString(operation_candidates[op].kind),
                                 operation_candidates[op].target_ticket,
                                 operation_candidates[op].normalized_close_volume,
                                 operation_candidates[op].remaining_position_count,
                                 operation_candidates[op].remaining_buy_volume,
                                 operation_candidates[op].remaining_sell_volume,
                                 operation_candidates[op].remaining_net_volume,
                                 operation_candidates[op].remaining_gross_volume,
                                 operation_candidates[op].closed_estimated_profit,
                                 operation_candidates[op].closed_estimated_swap,
                                 operation_candidates[op].remaining_floating_profit,
                                 operation_candidates[op].remaining_floating_swap);
                  }
               }
               else
               {
                  PrintFormat("[%s] ERROR: не удалось построить Operation Planner candidates.", reason);
               }
            }

            if(InpLogPositionLedger)
            {
               for(int g = 0; g < ArraySize(generation_states); ++g)
               {
                  PrintFormat("[%s] GENERATION STATE id=%I64d positions=%d "
                              "BUY=%.2f SELL=%.2f net=%.2f "
                              "realized_open=%.2f floating=%.2f "
                              "swap=%.2f lifecycle_open=%.2f",
                              reason, generation_states[g].generation_id,
                              generation_states[g].position_count,
                              generation_states[g].buy_volume,
                              generation_states[g].sell_volume,
                              generation_states[g].net_volume,
                              generation_states[g].realized_net_open_positions,
                              generation_states[g].floating_profit,
                              generation_states[g].floating_swap,
                              generation_states[g].lifecycle_net_open_positions);
               }
            }
         }
         else
         {
            PrintFormat("[%s] ERROR: не удалось построить BASKET STATE.", reason);
         }

         PrintFormat("[%s] POSITION BOOK | positions=%d "
                     "BUY=%d/%.2f SELL=%d/%.2f net_volume=%.2f "
                     "realized_net=%.2f floating_profit=%.2f "
                     "floating_swap=%.2f lifecycle_net=%.2f",
                     reason, book_summary.count,
                     book_summary.buy_count, book_summary.buy_volume,
                     book_summary.sell_count, book_summary.sell_volume,
                     book_summary.net_volume, book_summary.realized_net,
                     book_summary.floating_profit, book_summary.floating_swap,
                     book_summary.lifecycle_net);
      }
      else
      {
         PrintFormat("[%s] ERROR: не удалось сформировать Position Book.", reason);
      }

      if(InpLogPositionLedger && book_ok)
      {
         for(int i = 0; i < ArraySize(position_book); ++i)
         {
            PrintFormat("[%s] POSITION BOOK ITEM ticket=%I64u id=%I64u "
                        "technical_generation=%I64d strategy_generation=%I64d side=%s volume=%.2f open=%.5f current=%.5f "
                        "realized_net=%.2f floating_profit=%.2f "
                        "floating_swap=%.2f lifecycle_net=%.2f",
                        reason, position_book[i].ticket,
                        position_book[i].position_id,
                        position_book[i].generation_id,
                        position_book[i].strategy_generation_id,
                        NPAPositionSideToString(position_book[i].side),
                        position_book[i].volume,
                        position_book[i].price_open,
                        position_book[i].price_current,
                        position_book[i].realized_net,
                        position_book[i].floating_profit,
                        position_book[i].floating_swap,
                        position_book[i].lifecycle_net);
         }
      }
   }
   else
   {
      PrintFormat("[%s] WARNING: не удалось выбрать историю сделок "
                  "с %s по %s. Реализованный результат не рассчитан.",
                  reason,
                  TimeToString(InpLedgerFrom, TIME_DATE|TIME_SECONDS),
                  TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS));
   }
}

//+------------------------------------------------------------------+
//| Expert initialization                                             |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpMaxOpenAndReservedPositions < 1 || InpMaxOpenAndReservedPositions > 7 ||
       InpLedgerReconcileSeconds < 60 ||
      !MathIsValidNumber(InpBalanceCheckpointAmount) ||
      !MathIsValidNumber(InpBalanceReconciliationTolerance) ||
      InpBalanceCheckpointAmount < 0.0 ||
      InpBalanceReconciliationTolerance < 0.0 ||
      (InpEnableBalanceCheckpoint &&
       (InpBalanceCheckpointTime <= 0 ||
        InpBalanceCheckpointTime >= TimeCurrent() ||
        InpBalanceCheckpointCurrency == "")) ||
      InpEstimatedCloseCommissionPerLot < 0.0 ||
      InpMinimumCloseCommissionPerOrder < 0.0 ||
      InpCommissionRoundingStep < 0.0 ||
      InpCommissionRoundingMode < NPA_COMMISSION_ROUND_NONE ||
      InpCommissionRoundingMode > NPA_COMMISSION_ROUND_DOWN ||
      (InpCommissionRoundingMode == NPA_COMMISSION_ROUND_NONE &&
       InpCommissionRoundingStep != 0.0) ||
      (InpCommissionRoundingMode != NPA_COMMISSION_ROUND_NONE &&
       InpCommissionRoundingStep <= 0.0) ||
      InpEstimatedAdverseSlippagePoints < 0.0 ||
      InpAdditionalLiquidationSpreadPoints < 0.0 ||
      InpSwapForecastCalendarDays < 0 || InpSwapForecastCalendarDays > 365 ||
      InpSwapTripleWeekday < 0 || InpSwapTripleWeekday > 6 ||
      InpSwapTripleMultiplier < 1.0 ||
      !MathIsValidNumber(InpSwapLongPerLotPerRollover) ||
      !MathIsValidNumber(InpSwapShortPerLotPerRollover) ||
      !MathIsValidNumber(InpSwapTripleMultiplier) ||
      !MathIsValidNumber(InpEstimatedCloseCommissionPerLot) ||
      !MathIsValidNumber(InpMinimumCloseCommissionPerOrder) ||
      !MathIsValidNumber(InpCommissionRoundingStep) ||
      !MathIsValidNumber(InpEstimatedAdverseSlippagePoints) ||
      !MathIsValidNumber(InpAdditionalLiquidationSpreadPoints))
   {
      Print("ОШИБКА: проверьте параметры расходов закрытия и прогнозного Swap.");
      return INIT_PARAMETERS_INCORRECT;
   }

   g_account_mode = (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   g_is_hedging = (g_account_mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   Print("NEW PROFIT ASYMMETRIC TURNOVER EA: наблюдательный каркас запускается.");
   PrintFormat("Режим счёта: %s", AccountModeToString(g_account_mode));
   NPALogBrokerSwapInfo(_Symbol);

   if(!g_is_hedging)
   {
      Print("ОШИБКА: для этой версии требуется счёт Hedging. Инициализация остановлена.");
      return INIT_FAILED;
   }

   if(!NPALoadGenerationManager(g_generation_manager,
                                _Symbol, InpMagicNumber))
   {
      Print("ОШИБКА: не удалось загрузить/создать постоянный реестр поколений.");
      return INIT_FAILED;
   }

   PrintFormat("Реестр поколений загружен: %d связей, следующий ID=%I64d",
               ArraySize(g_generation_manager.links),
               g_generation_manager.next_generation_id);

   if(!NPAEconomicLoad(g_economic_generation_manager,
                       _Symbol, InpMagicNumber))
   {
      Print("ОШИБКА: экономический реестр поколений не прошёл проверку целостности. Работа остановлена.");
      return INIT_FAILED;
   }
   PrintFormat("Экономический реестр поколений загружен: generations=%d position_links=%d next_id=%I64d",
               ArraySize(g_economic_generation_manager.generations),
               ArraySize(g_economic_generation_manager.links),
               g_economic_generation_manager.next_generation_id);

   if(InpEnableTrading)
   {
      Print("БЕЗОПАСНОСТЬ: InpEnableTrading=true, но торговые правила и исполнение "
            "ещё не реализованы. Советник остаётся в режиме наблюдения; "
            "торговые запросы не отправляются.");
   }
   else
   {
      Print("Режим наблюдения: InpEnableTrading=false. Торговые запросы отключены.");
   }

   if(!RebuildRealizedCache("INIT"))
   {
      Print("ОШИБКА: не удалось выполнить начальную сверку финансового реестра.");
      return INIT_FAILED;
   }
   g_last_ledger_reconcile_msc = GetTickCount64();
   if(!EventSetTimer(60))
   {
      PrintFormat("WARNING: не удалось запустить таймер контрольной сверки. Ошибка=%d",
                  GetLastError());
   }

   LogSnapshot("INIT");
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                           |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   LogSnapshot("DEINIT");
   PrintFormat("Советник остановлен. reason=%d", reason);
}

//+------------------------------------------------------------------+
//| Tick handler: monitoring only                                    |
//+------------------------------------------------------------------+
void OnTick()
{
   if(InpLogEachTick)
   {
      LogSnapshot("TICK");
      return;
   }

   const datetime current_bar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(current_bar == 0 || current_bar == g_last_log_bar)
      return;

   g_last_log_bar = current_bar;
   LogSnapshot("BAR");
}

//+------------------------------------------------------------------+
//| Periodic full-history reconciliation                              |
//+------------------------------------------------------------------+
void OnTimer()
{
   if(!g_realized_cache_ready)
   {
      RebuildRealizedCache("TIMER_RECOVERY");
      g_last_ledger_reconcile_msc = GetTickCount64();
      return;
   }

   const ulong now_msc = GetTickCount64();
   const ulong interval_msc = (ulong)InpLedgerReconcileSeconds * 1000;
   if(g_last_ledger_reconcile_msc == 0 ||
      (now_msc - g_last_ledger_reconcile_msc) < interval_msc)
      return;

   // Full reconciliation is intentionally periodic, not per tick.
   // It repairs missed/late broker history updates and validates cache drift.
   if(RebuildRealizedCache("PERIODIC_RECONCILE"))
      g_last_ledger_reconcile_msc = now_msc;
}

//+------------------------------------------------------------------+
//| Trade event: refresh inventory after account trade transactions  |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   // Никаких торговых действий здесь не выполняется.
   // DEAL_ADD можно применять инкрементально: повторный ticket
   // защищён дедупликацией внутри финансового реестра.
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      if(!g_realized_cache_ready)
      {
         RebuildRealizedCache("TRADE_DEAL_ADD_RECOVERY");
      }
      else if(trans.deal != 0 &&
              !NPAApplyDealToRealizedLedgerCache(
                 trans.deal, _Symbol, InpMagicNumber, InpLedgerFrom,
                 TimeCurrent(), g_realized_positions, g_realized_ledger,
                 g_processed_deal_tickets))
      {
         // Новый EA-owned POSITION_ID или временная недоступность сделки:
         // восстанавливаем полный контекст истории.
         RebuildRealizedCache("TRADE_DEAL_ADD_RECONCILE");
      }
   }
   // Изменение/удаление уже учтённой сделки нельзя исправить простой
   // дедупликацией ticket. Перестраиваем суммы из актуальной истории.
   else if(trans.type == TRADE_TRANSACTION_DEAL_UPDATE ||
           trans.type == TRADE_TRANSACTION_DEAL_DELETE)
   {
      RebuildRealizedCache("TRADE_DEAL_HISTORY_MUTATION");
   }
   else if(!g_realized_cache_ready)
   {
      RebuildRealizedCache("TRADE_TRANSACTION_RECOVERY");
   }

   // Подробный снимок может выполнять расчёт Position Book и сценарной матрицы.
   // Не запускаем эту работу на каждое событие по умолчанию, чтобы не задерживать очередь.
   if(InpLogTradeTransactionSnapshots)
      LogSnapshot("TRADE_TRANSACTION");
}
