#property strict
#property version   "1.00"
#property description "LOCK TURNOVER EA: trade-event identity capture; order execution remains risk-gated."

#include "Include/LTE/LTETradeTransactionBridge.mqh"
#include "Include/LTE/LTEGeometry.mqh"
#include "Include/LTE/LTEPathModel.mqh"
#include "Include/LTE/LTEAdaptiveLadder.mqh"
#include "Include/LTE/LTETradeExecutor.mqh"
#include "Include/LTE/LTEInitialLock.mqh"
#include "Include/LTE/LTEInitialLockJournal.mqh"
#include "Include/LTE/LTECycleSnapshot.mqh"
#include "Include/LTE/LTEAdaptivePlanStore.mqh"

// -----------------------------------------------------------------------------
// LOCK TURNOVER EA — trade-event integration scaffold
// Broker ORDER/DEAL/POSITION_IDENTIFIER events are captured by the transaction bridge.
// Order placement and position-closing remain blocked pending approved risk rules.
// -----------------------------------------------------------------------------

input bool   EnableTrading       = false;
input bool   REAL_TRADING_ALLOWED = false;
input ulong  StrategyMagic       = 16122026;
input string CycleId             = ""; // Required to capture this cycle's broker object IDs.
input double InitialBuyLots      = 1.00;
input double InitialSellLots     = 1.00;
input double ProfitSideCloseLots = 0.80;
input double LossSideCloseLots   = 0.50;
input double InitialTriggerPoints = 300.0;
input double ReentryImpulsePoints = 300.0;
input double ReentryRetracementPoints = 150.0;
input double ReentryConfirmationPoints = 100.0;
input bool   EnableRangeTrading  = false;
input double EstimatedCloseCostPerLot = 0.0; // Account-currency estimate; 0 means costs are not modelled.

// Read-only adaptive-plan configuration. All values are explicit and the
// planner remains disabled until the user supplies approved bounds.
input bool   EnableAdaptivePlanning = false;
input double AlternatingLowerPrice = 0.0;
input double AlternatingUpperPrice = 0.0;
input int    AdaptiveLevelCount = 50;
input double AdaptiveFlipMinLots = 0.0;
input double AdaptiveFlipMaxLots = 0.0;
input int    AdaptiveMaxJointCandidatesPerStage = 0;

enum ENUM_LTE_STATE
{
   LTE_IDLE = 0,
   LTE_LOCK_BUILDING,
   LTE_LOCK_ACTIVE,
   LTE_PARTIAL_CLOSE,
   LTE_PARTIAL_VERIFY,
   LTE_FLIP_BUILDING,
   LTE_FLIP_ACTIVE,
   LTE_PROTECTION,
   LTE_TREND_MANAGEMENT,
   LTE_FLAT_WAIT,
   LTE_REENTRY_WAIT,
   LTE_ENTRY_BUILDING,
   LTE_ENTRY_ACTIVE,
   LTE_LOCKED,
   LTE_RECOVERY
};

ENUM_LTE_STATE g_state = LTE_IDLE;
bool g_warning_printed = false;
LTE_CycleIdentity g_cycle_identity;
bool g_cycle_identity_ready = false;
bool g_initial_lock_preflight_done = false;
bool g_adaptive_plan_attempted = false;
bool g_adaptive_snapshot_wait_logged = false;
LTE_InitialLockPlan g_initial_lock_plan;

// Validate only static configuration here. Broker-specific volume-step,
// tick-value, margin and execution checks belong to the execution layer.
bool ValidateInputs()
{
   if(StrategyMagic == 0)
   {
      Print("LTE CONFIG ERROR: StrategyMagic must be non-zero.");
      return false;
   }

   if(InitialBuyLots <= 0.0 || InitialSellLots <= 0.0)
   {
      Print("LTE CONFIG ERROR: initial volumes must be positive.");
      return false;
   }

   if(ProfitSideCloseLots <= 0.0 || LossSideCloseLots <= 0.0)
   {
      Print("LTE CONFIG ERROR: partial-close volumes must be positive.");
      return false;
   }

   if(InitialTriggerPoints <= 0.0 ||
      ReentryImpulsePoints <= 0.0 ||
      ReentryRetracementPoints <= 0.0 ||
      ReentryConfirmationPoints <= 0.0)
   {
      Print("LTE CONFIG ERROR: all point distances must be positive.");
      return false;
   }

   if(ProfitSideCloseLots >= InitialBuyLots ||
      LossSideCloseLots >= InitialSellLots)
   {
      Print("LTE CONFIG ERROR: partial-close volume must be smaller than its source volume.");
      return false;
   }

   if(EnableAdaptivePlanning &&
      (AlternatingLowerPrice<=0.0 || AlternatingUpperPrice<=AlternatingLowerPrice ||
       AdaptiveLevelCount<2 || AdaptiveLevelCount>50 ||
       AdaptiveFlipMinLots<=0.0 || AdaptiveFlipMaxLots<AdaptiveFlipMinLots ||
       AdaptiveMaxJointCandidatesPerStage<=0))
   {
      Print("LTE CONFIG ERROR: adaptive planning requires explicit price bounds, level count, flip-volume bounds and candidate limit.");
      return false;
   }

   return true;
}

// Rebuild operation-journal outcomes from broker history after restart.
// Ticket arrays are snapshotted before reconciliation because history selectors
// used by the reconciliation helpers may change the terminal's current selection.
bool LTE_ReconcileInitialLockHistory(const LTE_CycleIdentity &identity,
                                     int &orders_checked,
                                     string &error_message)
{
   orders_checked = 0;
   error_message = "";
   datetime history_end = TimeCurrent();
   if(history_end <= 0 || !HistorySelect((datetime)0, history_end))
   {
      error_message = "Cannot select full broker history for initial-lock journal recovery.";
      return false;
   }

   int history_count = HistoryOrdersTotal();
   ulong history_tickets[];
   if(ArrayResize(history_tickets, history_count) != history_count)
   {
      error_message = "Cannot allocate historical order list for initial-lock recovery.";
      return false;
   }
   for(int i = 0; i < history_count; i++)
   {
      history_tickets[i] = HistoryOrderGetTicket(i);
      if(history_tickets[i] == 0)
      {
         error_message = "Cannot read historical order ticket during initial-lock recovery.";
         return false;
      }
   }

   for(int i = 0; i < history_count; i++)
   {
      string reconcile_error = "";
      if(!LTE_InitialLockReconcileBrokerOrder(identity, history_tickets[i], reconcile_error))
      {
         error_message = "Historical order " + (string)history_tickets[i] + ": " + reconcile_error;
         return false;
      }
      orders_checked++;
   }

   int active_count = OrdersTotal();
   ulong active_tickets[];
   if(ArrayResize(active_tickets, active_count) != active_count)
   {
      error_message = "Cannot allocate active order list for initial-lock recovery.";
      return false;
   }
   for(int i = 0; i < active_count; i++)
   {
      active_tickets[i] = OrderGetTicket(i);
      if(active_tickets[i] == 0)
      {
         error_message = "Cannot read active order ticket during initial-lock recovery.";
         return false;
      }
   }

   for(int i = 0; i < active_count; i++)
   {
      string reconcile_error = "";
      if(!LTE_InitialLockReconcileBrokerOrder(identity, active_tickets[i], reconcile_error))
      {
         error_message = "Active order " + (string)active_tickets[i] + ": " + reconcile_error;
         return false;
      }
      orders_checked++;
   }
   return true;
}

// Research-only geometry diagnostic. Existing input values are not approved
// trade settings; this calculates the return break-even flip volume and the
// continuation slope without submitting or modifying any broker request.
bool LTE_LogGeometryBaseline()
{
   LTE_MarketSnapshot market;
   string market_error = "";
   if(!LTE_LoadMarketSnapshot(_Symbol, market, market_error))
   {
      Print("LTE GEOMETRY: calculation unavailable: ", market_error);
      return false;
   }

   double buy_money_per_point =
      market.tick_value_profit * market.point / market.tick_size;
   double buy_loss_per_point =
      market.tick_value_loss * market.point / market.tick_size;
   double sell_money_per_point =
      market.tick_value_loss * market.point / market.tick_size;

   LTE_GeometryResult model;
   string geometry_error = "";
   if(!LTE_CalculatePartialFlipGeometry(
         InitialBuyLots, InitialSellLots,
         ProfitSideCloseLots, LossSideCloseLots,
         InitialTriggerPoints, 0.0,
         buy_money_per_point, buy_loss_per_point, sell_money_per_point,
         model, geometry_error))
   {
      Print("LTE GEOMETRY: calculation rejected: ", geometry_error);
      return false;
   }

   double sell_profit_per_point =
      market.tick_value_profit * market.point / market.tick_size;
   double sell_loss_per_point =
      market.tick_value_loss * market.point / market.tick_size;

   double realized_close_result = 0.0;
   double break_even_flip_volume = 0.0;
   string flip_solver_error = "";
   if(!LTE_CalculateReturnBreakEvenFlip(
         ProfitSideCloseLots, LossSideCloseLots,
         InitialTriggerPoints, 1,
         buy_money_per_point, buy_loss_per_point,
         sell_profit_per_point, sell_loss_per_point,
         realized_close_result, break_even_flip_volume,
         flip_solver_error))
   {
      Print("LTE GEOMETRY: no positive break-even flip candidate: ",
            flip_solver_error);
      return false;
   }

   Print("LTE GEOMETRY RESEARCH ONLY: realized partial-close result=",
         DoubleToString(realized_close_result, 2),
         "; residual BUY=", DoubleToString(model.remaining_buy_volume, 8),
         "; residual SELL=", DoubleToString(model.remaining_sell_volume, 8),
         "; direction-aware return break-even flip BUY volume=",
         DoubleToString(break_even_flip_volume, 8),
         ". Scenario path results follow; all are gross estimates before costs.");

   double scenario_displacements[5];
   scenario_displacements[0] = 0.0;
   scenario_displacements[1] = InitialTriggerPoints * 0.5;
   scenario_displacements[2] = InitialTriggerPoints;
   scenario_displacements[3] = InitialTriggerPoints * 2.0;
   scenario_displacements[4] = InitialTriggerPoints * 3.0;

   for(int i = 0; i < ArraySize(scenario_displacements); i++)
   {
      LTE_PathScenario scenario;
      string scenario_error = "";
      if(!LTE_EvaluateFlipPathScenario(
            InitialBuyLots, InitialSellLots,
            ProfitSideCloseLots, LossSideCloseLots,
            InitialTriggerPoints, 1,
            break_even_flip_volume,
            scenario_displacements[i],
            buy_money_per_point, buy_loss_per_point,
            sell_profit_per_point, sell_loss_per_point,
            scenario, scenario_error))
      {
         Print("LTE PATH MODEL ERROR at displacement ",
               DoubleToString(scenario_displacements[i], 1),
               ": ", scenario_error);
         return false;
      }

      Print("LTE PATH SCENARIO: displacement=",
            DoubleToString(scenario.displacement_points, 1),
            " points; realized=", DoubleToString(scenario.realized_result, 2),
            "; floating=", DoubleToString(scenario.floating_result, 2),
            "; total gross=", DoubleToString(scenario.total_result, 2),
            "; net BUY volume=", DoubleToString(scenario.net_buy_volume, 8),
            "; net SELL volume=", DoubleToString(scenario.net_sell_volume, 8));
   }

   Print("LTE PATH MODEL NOTE: theoretical flip volume is not rounded to broker volume step; ",
         "spread, commission, swap, slippage, gaps and margin are not included. ",
         "No parameter is approved and no trade was sent.");
   return true;
}



// Builds a complete virtual T2..Tn plan from a verified cycle snapshot.
// This is calculation-only: no broker request is created or submitted.
bool LTE_RunAlternatingAdaptivePlan(const LTE_CycleLadderSnapshot &snapshot)
{
   string error_message="";

   LTE_LadderState initial_state;
   if(!LTE_BuildBrokerLadderState(_Symbol,snapshot,EstimatedCloseCostPerLot,
                                  initial_state,error_message))
   {
      Print("LTE ADAPTIVE PLAN BLOCKED: broker valuation unavailable: ",error_message);
      return false;
   }

   LTE_MarketSnapshot market;
   if(!LTE_LoadMarketSnapshot(_Symbol,market,error_message))
   {
      Print("LTE ADAPTIVE PLAN BLOCKED: broker volume constraints unavailable: ",error_message);
      return false;
   }

   double triggers[];
   double steps[];
   ENUM_POSITION_TYPE flip_sides[];
   if(!LTE_BuildAlternatingLevelScenarios(AlternatingLowerPrice,
                                          AlternatingUpperPrice,
                                          AdaptiveLevelCount,
                                          triggers,steps,flip_sides,error_message))
   {
      Print("LTE ADAPTIVE PLAN BLOCKED: alternating T1-T50 geometry invalid: ",error_message);
      return false;
   }

   int stage_count=AdaptiveLevelCount-1;
   double scenario_grid[];
   if(!LTE_LadderBuildAlternatingScenarioGrid(triggers,steps,flip_sides,
                                               stage_count,scenario_grid))
   {
      Print("LTE ADAPTIVE PLAN BLOCKED: cannot build reversal/continuation scenario grid.");
      return false;
   }

   double flip_min[];
   double flip_max[];
   if(ArrayResize(flip_min,stage_count)!=stage_count ||
      ArrayResize(flip_max,stage_count)!=stage_count)
   {
      Print("LTE ADAPTIVE PLAN BLOCKED: cannot allocate stage volume bounds.");
      return false;
   }
   for(int stage=0;stage<stage_count;stage++)
   {
      flip_min[stage]=AdaptiveFlipMinLots;
      flip_max[stage]=AdaptiveFlipMaxLots;
   }

   if(AdaptiveFlipMinLots<market.volume_min-1e-10 ||
      AdaptiveFlipMaxLots>market.volume_max+1e-10)
   {
      Print("LTE ADAPTIVE PLAN BLOCKED: configured flip-volume bounds exceed broker minimum/maximum.");
      return false;
   }

   double close_volumes[];
   int close_offsets[];
   int position_counts[];
   double flip_volumes[];
   LTE_LadderStageScore scores[];
   LTE_LadderSelection selections[];
   LTE_LadderPosition final_positions[];
   int final_position_count=0;
   LTE_LadderState final_state;

   if(!LTE_LadderRunAdaptiveSequence(snapshot.positions,
                                     snapshot.position_count,
                                     initial_state,
                                     stage_count,
                                     AdaptiveMaxJointCandidatesPerStage,
                                     market.volume_step,
                                     market.volume_min,
                                     triggers,
                                     flip_sides,
                                     flip_min,
                                     flip_max,
                                     scenario_grid,
                                     2,0,1,
                                     close_volumes,
                                     close_offsets,
                                     position_counts,
                                     flip_volumes,
                                     scores,
                                     selections,
                                     final_positions,
                                     final_position_count,
                                     final_state))
   {
      Print("LTE ADAPTIVE PLAN NOT FOUND: at least one stage has no feasible full-search candidate, or the complete search exceeds the configured candidate limit. No partial sequence was accepted.");
      return false;
   }

   string snapshot_fingerprint=LTE_AdaptiveSnapshotFingerprint(snapshot);
   if(snapshot_fingerprint=="")
   {
      Print("LTE ADAPTIVE PLAN BLOCKED: cannot build a stable fingerprint of the verified cycle inventory.");
      return false;
   }

   string persist_error="";
   if(!LTE_SaveAdaptivePlan(g_cycle_identity,
                            _Symbol,
                            AlternatingLowerPrice,
                            AlternatingUpperPrice,
                            AdaptiveLevelCount,
                            EstimatedCloseCostPerLot,
                            market.volume_step,
                            market.ask-market.bid,
                            snapshot_fingerprint,
                            triggers,
                            scenario_grid,
                            close_volumes,
                            close_offsets,
                            position_counts,
                            flip_volumes,
                            scores,
                            selections,
                            stage_count,
                            persist_error))
   {
      Print("LTE ADAPTIVE PLAN PERSISTENCE WARNING: calculation succeeded, but archive write failed: ",
            persist_error);
   }
   else
   {
      Print("LTE ADAPTIVE PLAN ARCHIVED in FILE_COMMON. Archive is informational only; it is not an execution queue.");
   }

   Print("LTE ADAPTIVE PLAN READY (VIRTUAL ONLY). Stages=",stage_count,
         "; initial positions=",snapshot.position_count,
         "; registered deals=",snapshot.registered_deals,
         "; broker volume step=",DoubleToString(market.volume_step,8),
         "; min volume=",DoubleToString(market.volume_min,8),
         "; candidates limit/stage=",AdaptiveMaxJointCandidatesPerStage);

   for(int stage=0;stage<stage_count;stage++)
   {
      Print("LTE ADAPTIVE T",stage+2,
            ": trigger=",DoubleToString(triggers[stage],_Digits),
            "; reversal=",DoubleToString(scenario_grid[stage*2],_Digits),
            "; continuation=",DoubleToString(scenario_grid[stage*2+1],_Digits),
            "; flip=",DoubleToString(flip_volumes[stage],8),
            "; profitable close lots=",DoubleToString(scores[stage].profitable_close_volume,8),
            "; losing close lots=",DoubleToString(scores[stage].losing_close_volume,8),
            "; realized close net=",DoubleToString(scores[stage].realized_close_net,2),
            "; reversal equity=",DoubleToString(scores[stage].reversal_equity,2),
            "; continuation equity=",DoubleToString(scores[stage].continuation_equity,2),
            "; candidates examined=",selections[stage].candidates_examined,
            "; feasible=",selections[stage].feasible_candidates);
   }

   Print("LTE ADAPTIVE PLAN COMPLETE. Final virtual positions=",final_position_count,
         "; final realized net=",DoubleToString(final_state.realized_net,2),
         ". No orders or position modifications were sent.");
   return true;
}

int OnInit()
{
   if(!ValidateInputs())
      return INIT_PARAMETERS_INCORRECT;

   LTE_LogGeometryBaseline();

   g_cycle_identity_ready = false;
   g_initial_lock_preflight_done = false;
   LTE_ResetInitialLockPlan(g_initial_lock_plan);

   if(CycleId != "")
   {
      string identity_error = "";
      long identity_created = (long)TimeCurrent();
      if(identity_created <= 0)
         identity_created = (long)TimeLocal();

      if(!LTE_InitCycleIdentity(CycleId, _Symbol, StrategyMagic,
                                identity_created, g_cycle_identity,
                                identity_error))
      {
         Print("LTE IDENTITY ERROR: ", identity_error);
         return INIT_PARAMETERS_INCORRECT;
      }
      g_cycle_identity_ready = true;
      Print("LTE cycle identity capture enabled. Cycle ID=", CycleId,
            "; Symbol=", _Symbol, "; Magic=", StrategyMagic);
   }
   else
   {
      Print("LTE cycle identity capture disabled: set CycleId to an approved 8-24 character token.");
   }

   if(g_cycle_identity_ready)
   {
      int backfilled_orders = 0;
      int backfilled_deals = 0;
      string backfill_error = "";
      bool broker_history_backfill_ok =
         LTE_BackfillTradeHistory(g_cycle_identity,
                                   backfilled_orders,
                                   backfilled_deals,
                                   backfill_error);
      if(!broker_history_backfill_ok)
      {
         g_state = LTE_RECOVERY;
         g_initial_lock_preflight_done = true;
         Print("LTE STARTUP RECOVERY: broker history backfill failed. ",
               backfill_error);
      }
      else
      {
         Print("LTE BROKER HISTORY BACKFILL COMPLETE. Registered ORDER events=",
               backfilled_orders, "; DEAL events=", backfilled_deals,
               ". No trading requests were sent.");
      }

      if(broker_history_backfill_ok)
      {
         int reconciled_orders = 0;
         string operation_recovery_error = "";
         if(!LTE_ReconcileInitialLockHistory(g_cycle_identity,
                                             reconciled_orders,
                                             operation_recovery_error))
         {
            g_state = LTE_RECOVERY;
            g_initial_lock_preflight_done = true;
            Print("LTE STARTUP RECOVERY: initial-lock journal could not be rebuilt from broker history. ",
                  operation_recovery_error);
         }
         else
         {
            Print("LTE INITIAL-LOCK HISTORY RECONCILIATION COMPLETE. Orders checked=",
                  reconciled_orders, ". Journal observations restored; no trade requests sent.");
         }
      }

      LTE_InitialLockJournalSnapshot journal_snapshot;
      string journal_recovery_error = "";
      if(!LTE_InitialLockLoadJournalSnapshot(g_cycle_identity,
                                             journal_snapshot,
                                             journal_recovery_error))
      {
         g_state = LTE_RECOVERY;
         g_initial_lock_preflight_done = true;
         Print("LTE STARTUP RECOVERY: cannot read initial-lock journal. ",
               journal_recovery_error);
      }
      else if(journal_snapshot.state != LTE_ILJ_NONE)
      {
         g_state = LTE_RECOVERY;
         g_initial_lock_preflight_done = true;
         Print("LTE STARTUP RECOVERY REQUIRED. Journal state=",
               (int)journal_snapshot.state,
               "; BUY status=",
               (journal_snapshot.buy_found ?
                LTE_OperationStatusText(journal_snapshot.buy_record.status) : "MISSING"),
               "; SELL status=",
               (journal_snapshot.sell_found ?
                LTE_OperationStatusText(journal_snapshot.sell_record.status) : "MISSING"),
               "; Reason=", journal_snapshot.explanation);

         if(broker_history_backfill_ok &&
            journal_snapshot.buy_found && journal_snapshot.sell_found)
         {
            LTE_InitialLockDealTotals entry_totals;
            string entry_summary_error = "";
            if(!LTE_SummarizeInitialLockEntryDeals(g_cycle_identity,
                                                    entry_totals,
                                                    entry_summary_error))
            {
               g_state = LTE_RECOVERY;
               Print("LTE STARTUP RECOVERY: cannot aggregate initial-lock entry deals. ",
                     entry_summary_error);
            }
            else
            {
               double buy_average = (entry_totals.buy_volume > 0.0 ?
                  entry_totals.buy_volume_price / entry_totals.buy_volume : 0.0);
               double sell_average = (entry_totals.sell_volume > 0.0 ?
                  entry_totals.sell_volume_price / entry_totals.sell_volume : 0.0);
               LTE_MarketSnapshot entry_market;
               string entry_market_error = "";
               if(!LTE_LoadMarketSnapshot(g_cycle_identity.symbol,
                                          entry_market,
                                          entry_market_error))
               {
                  g_state = LTE_RECOVERY;
                  Print("LTE STARTUP RECOVERY: cannot determine broker volume step for initial-lock history. ",
                        entry_market_error);
               }
               else
               {
                  double volume_tolerance =
                     MathMax(1e-8, entry_market.volume_step * 1e-6);
                  bool buy_history_complete =
                     (MathAbs(entry_totals.buy_volume -
                              journal_snapshot.buy_record.requested_volume) <= volume_tolerance);
                  bool sell_history_complete =
                     (MathAbs(entry_totals.sell_volume -
                              journal_snapshot.sell_record.requested_volume) <= volume_tolerance);
                  bool buy_overfilled =
                     (entry_totals.buy_volume >
                      journal_snapshot.buy_record.requested_volume + volume_tolerance);
                  bool sell_overfilled =
                     (entry_totals.sell_volume >
                      journal_snapshot.sell_record.requested_volume + volume_tolerance);
                  string buy_execution_state =
                     (entry_totals.buy_volume <= volume_tolerance ? "NO_ENTRY" :
                     (buy_overfilled ? "OVERFILLED" :
                     (buy_history_complete ? "FULL_ENTRY" : "PARTIAL_ENTRY")));
                  string sell_execution_state =
                     (entry_totals.sell_volume <= volume_tolerance ? "NO_ENTRY" :
                     (sell_overfilled ? "OVERFILLED" :
                     (sell_history_complete ? "FULL_ENTRY" : "PARTIAL_ENTRY")));

                  if(buy_overfilled || sell_overfilled)
                  {
                     g_state = LTE_RECOVERY;
                     Print("LTE CRITICAL RECONCILIATION: initial-lock entry volume exceeds its immutable request. ",
                           "No automatic correction or additional order is permitted.");
                  }

                  Print("LTE INITIAL-LOCK ENTRY HISTORY: BUY state=", buy_execution_state,
                        "; volume=", DoubleToString(entry_totals.buy_volume, 8),
                        "/", DoubleToString(journal_snapshot.buy_record.requested_volume, 8),
                        "; deals=", entry_totals.buy_deal_count,
                        "; VWAP=", DoubleToString(buy_average, 12),
                        "; SELL state=", sell_execution_state,
                        "; volume=", DoubleToString(entry_totals.sell_volume, 8),
                        "/", DoubleToString(journal_snapshot.sell_record.requested_volume, 8),
                        "; deals=", entry_totals.sell_deal_count,
                        "; VWAP=", DoubleToString(sell_average, 12),
                        ". Historical entry totals are distinct from current open inventory.");
               }
            }

            double observed_buy = 0.0;
            double observed_sell = 0.0;
            int observed_buy_positions = 0;
            int observed_sell_positions = 0;
            string broker_reconcile_error = "";

            bool broker_lock_confirmed =
               LTE_VerifyInitialLockRegistry(
                  g_cycle_identity,
                  journal_snapshot.buy_record.requested_volume,
                  journal_snapshot.sell_record.requested_volume,
                  g_initial_lock_plan,
                  observed_buy,
                  observed_sell,
                  observed_buy_positions,
                  observed_sell_positions,
                  broker_reconcile_error);

            Print("LTE STARTUP BROKER RECONCILIATION: confirmed=",
                  (broker_lock_confirmed ? "true" : "false"),
                  "; BUY volume=", DoubleToString(observed_buy, 8),
                  "; SELL volume=", DoubleToString(observed_sell, 8),
                  "; BUY positions=", observed_buy_positions,
                  "; SELL positions=", observed_sell_positions,
                  "; Detail=", broker_reconcile_error,
                  ". EA remains in RECOVERY; no automatic retry or trade is allowed.");
         }
      }
   }
   if(g_cycle_identity_ready)
   {
      LTE_CycleLadderSnapshot cycle_snapshot;
      string cycle_snapshot_error = "";
      if(!LTE_LoadVerifiedCycleLadderSnapshot(g_cycle_identity,
                                              cycle_snapshot,
                                              cycle_snapshot_error))
      {
         Print("LTE ADAPTIVE SNAPSHOT BLOCKED: ", cycle_snapshot_error);
      }
      else
      {
         double snapshot_buy = 0.0;
         double snapshot_sell = 0.0;
         for(int i = 0; i < cycle_snapshot.position_count; i++)
         {
            if(cycle_snapshot.positions[i].side == POSITION_TYPE_BUY)
               snapshot_buy += cycle_snapshot.positions[i].volume;
            else if(cycle_snapshot.positions[i].side == POSITION_TYPE_SELL)
               snapshot_sell += cycle_snapshot.positions[i].volume;
         }

         Print("LTE VERIFIED CYCLE SNAPSHOT: live positions=",
               cycle_snapshot.position_count,
               "; BUY volume=", DoubleToString(snapshot_buy, 8),
               "; SELL volume=", DoubleToString(snapshot_sell, 8),
               "; registered historical deals=", cycle_snapshot.registered_deals,
               "; registered position identifiers=", cycle_snapshot.registered_positions,
               "; realized net from registered deal records=",
               DoubleToString(cycle_snapshot.realized_net, 2),
               ". Read-only snapshot; adaptive selection and trading are not started.");

         LTE_LadderState broker_ladder_state;
         string broker_state_error = "";
         if(!LTE_BuildBrokerLadderState(_Symbol, cycle_snapshot,
                                        EstimatedCloseCostPerLot,
                                        broker_ladder_state,
                                        broker_state_error))
         {
            Print("LTE ADAPTIVE STATE BLOCKED: ", broker_state_error);
         }
         else
         {
            LTE_LadderMetrics current_metrics;
            if(!LTE_LadderEvaluate(cycle_snapshot.positions,
                                   cycle_snapshot.position_count,
                                   broker_ladder_state,
                                   broker_ladder_state.current_price,
                                   current_metrics))
            {
               Print("LTE ADAPTIVE STATE BLOCKED: current basket evaluation failed.");
            }
            else
            {
               Print("LTE CURRENT BASKET VALUATION: realized net=",
                     DoubleToString(broker_ladder_state.realized_net, 2),
                     "; model floating=", DoubleToString(current_metrics.floating_net, 2),
                     "; model cycle result=", DoubleToString(current_metrics.equity_result, 2),
                     "; BUY volume=", DoubleToString(current_metrics.buy_volume, 2),
                     "; SELL volume=", DoubleToString(current_metrics.sell_volume, 2),
                     "; net BUY volume=", DoubleToString(current_metrics.net_buy_volume, 2),
                     "; auxiliary money-per-point sensitivity BUY profit-loss=",
                     DoubleToString(broker_ladder_state.buy_money_per_point_profit, 6), "/",
                     DoubleToString(broker_ladder_state.buy_money_per_point_loss, 6),
                     "; scenario P/L uses OrderCalcProfit in account currency",
                     "; estimated close cost/lot=",
                     DoubleToString(EstimatedCloseCostPerLot, 2),
                     ". This is a midpoint scenario estimate, not executable liquidation.");

               double liquidation_floating = 0.0;
               double liquidation_cost = 0.0;
               double liquidation_net = 0.0;
               string liquidation_error = "";
               if(!LTE_EvaluateBrokerLiquidation(_Symbol, cycle_snapshot,
                                                  broker_ladder_state,
                                                  liquidation_floating,
                                                  liquidation_cost,
                                                  liquidation_net,
                                                  liquidation_error))
               {
                  Print("LTE LIQUIDATION VALUATION BLOCKED: ", liquidation_error);
               }
               else
               {
                  double live_spread_points =
                     (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
                      SymbolInfoDouble(_Symbol, SYMBOL_BID)) /
                     broker_ladder_state.point_size;
                  Print("LTE EXECUTABLE-SIDE LIQUIDATION ESTIMATE: realized net=",
                        DoubleToString(broker_ladder_state.realized_net, 2),
                        "; floating at BUY->Bid / SELL->Ask=",
                        DoubleToString(liquidation_floating, 2),
                        "; estimated close costs=",
                        DoubleToString(liquidation_cost, 2),
                        "; net cycle result after estimated liquidation=",
                        DoubleToString(liquidation_net, 2),
                        "; spread points=", DoubleToString(live_spread_points, 1),
                        ". Estimate excludes unlinked balance commissions and slippage.");
               }
            }
         }
      }
   }


   if(EnableAdaptivePlanning && g_cycle_identity_ready)
   {
      LTE_MarketSnapshot archive_market;
      string archive_market_error="";
      if(!LTE_LoadMarketSnapshot(_Symbol,archive_market,archive_market_error))
      {
         Print("LTE ADAPTIVE ARCHIVE RESTORE BLOCKED: cannot validate broker volume step: ",
               archive_market_error);
      }
      else
      {
         LTE_CycleLadderSnapshot restore_snapshot;
         string restore_snapshot_error="";
         string restore_fingerprint="";
         if(LTE_LoadVerifiedCycleLadderSnapshot(g_cycle_identity,
                                                restore_snapshot,
                                                restore_snapshot_error))
            restore_fingerprint=LTE_AdaptiveSnapshotFingerprint(restore_snapshot);

         string restored_plan_id="";
         datetime restored_plan_time=0;
         int restored_stage_count=0;
         string restore_error="";
         if(restore_fingerprint!="" &&
            LTE_LoadLatestAdaptivePlan(g_cycle_identity,
                                       _Symbol,
                                       AlternatingLowerPrice,
                                       AlternatingUpperPrice,
                                       AdaptiveLevelCount,
                                       EstimatedCloseCostPerLot,
                                       archive_market.volume_step,
                                       archive_market.ask-archive_market.bid,
                                       restore_fingerprint,
                                       restored_plan_id,
                                       restored_plan_time,
                                       restored_stage_count,
                                       restore_error))
         {
            Print("LTE ADAPTIVE ARCHIVE VERIFIED AFTER RESTART: plan=",
                  restored_plan_id,
                  "; saved time=",TimeToString(restored_plan_time,TIME_DATE|TIME_SECONDS),
                  "; stages=",restored_stage_count,
                  ". Informational archive only; it is not loaded as an execution queue.");
         }
         else
         {
            if(restore_fingerprint=="")
               restore_error="Current cycle inventory fingerprint is unavailable; archive freshness cannot be established. "+restore_snapshot_error;
            Print("LTE ADAPTIVE ARCHIVE NOT RESTORED: ",restore_error,
                  ". A new virtual calculation may be performed when a verified live cycle snapshot is available.");
         }
      }
   }

   long margin_mode = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   bool hedging_account = (margin_mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   Print("LOCK TURNOVER EA initialized in SAFE SCAFFOLD mode.");
   Print("Symbol=", _Symbol,
         "; Magic=", StrategyMagic,
         "; HedgingAccount=", (hedging_account ? "true" : "false"),
         "; EnableTrading=", (EnableTrading ? "true" : "false"),
         "; REAL_TRADING_ALLOWED=", (REAL_TRADING_ALLOWED ? "true" : "false"));

   if(!hedging_account)
      Print("LTE WARNING: lock strategy requires a hedging account. Trading is not implemented.");

   Print("LTE EXECUTOR: request builder and OrderCheck preflight are connected; independent authorization gate remains CLOSED.");

   if(EnableTrading || REAL_TRADING_ALLOWED)
      Print("LTE SAFETY: execution authorization is not approved; no trading request can be sent.");

   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   Print("LOCK TURNOVER EA deinitialized. Reason=", reason);
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(!g_cycle_identity_ready)
      return;

   bool captured = false;
   string bridge_error = "";

   if(trans.type == TRADE_TRANSACTION_ORDER_ADD && trans.order != 0)
   {
      if(!LTE_CaptureTradeOrder(trans.order, g_cycle_identity,
                                captured, bridge_error))
      {
         g_state = LTE_RECOVERY;
         Print("LTE RECOVERY REQUIRED: order event could not be registered. Order=",
               trans.order, "; Reason=", bridge_error);
         return;
      }

      if(captured)
         Print("LTE OBJECT REGISTRY: pending/active order registered. Order=",
               trans.order, "; Cycle ID=", CycleId);

      string order_reconcile_error = "";
      if(!LTE_InitialLockReconcileBrokerOrder(g_cycle_identity, trans.order, order_reconcile_error))
      {
         g_state = LTE_RECOVERY;
         Print("LTE RECOVERY REQUIRED: initial-lock order reconciliation failed. Order=",
               trans.order, "; Reason=", order_reconcile_error);
      }
      return;
   }

   if(trans.type == TRADE_TRANSACTION_HISTORY_ADD && trans.order != 0)
   {
      bool history_captured = false;
      string history_capture_error = "";
      if(!LTE_CaptureTradeOrder(trans.order, g_cycle_identity,
                               history_captured, history_capture_error))
      {
         g_state = LTE_RECOVERY;
         Print("LTE RECOVERY REQUIRED: historical order registration failed. Order=",
               trans.order, "; Reason=", history_capture_error);
         return;
      }

      string history_reconcile_error = "";
      if(!LTE_InitialLockReconcileBrokerOrder(g_cycle_identity, trans.order, history_reconcile_error))
      {
         g_state = LTE_RECOVERY;
         Print("LTE RECOVERY REQUIRED: historical order reconciliation failed. Order=",
               trans.order, "; Reason=", history_reconcile_error);
      }
      return;
   }

   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.deal == 0)
      return;

   captured = false;
   bridge_error = "";
   if(!LTE_CaptureTradeDeal(trans.deal, g_cycle_identity,
                            captured, bridge_error))
   {
      g_state = LTE_RECOVERY;
      Print("LTE RECOVERY REQUIRED: trade event could not be registered. Deal=",
            trans.deal, "; Reason=", bridge_error);
      return;
   }

   // Reconcile the source order even when the broker has removed its
   // Cycle ID comment and the object registry therefore cannot claim the deal.
   // An exact journal ticket binding may still identify the initial-lock leg.
   ulong source_order = (ulong)HistoryDealGetInteger(trans.deal, DEAL_ORDER);
   if(source_order != 0)
   {
      string deal_reconcile_error = "";
      if(!LTE_InitialLockReconcileBrokerOrder(g_cycle_identity, source_order, deal_reconcile_error))
      {
         g_state = LTE_RECOVERY;
         Print("LTE RECOVERY REQUIRED: deal-to-operation reconciliation failed. Deal=",
               trans.deal, "; Order=", source_order, "; Reason=", deal_reconcile_error);
         return;
      }
   }

   // A broker may strip the Cycle ID comment. In that case the deal is
   // not claimed by the object registry, but its exact source-order ticket
   // can still match one immutable initial-lock journal leg. Re-run the
   // inventory verifier for that exact binding instead of waiting for restart.
   bool verify_initial_lock = captured;
   if(!verify_initial_lock && source_order != 0)
   {
      bool buy_journal_found = false;
      bool sell_journal_found = false;
      LTE_OperationRecord buy_journal_record;
      LTE_OperationRecord sell_journal_record;
      string binding_error = "";

      if(!LTE_GetLastOperationRecord(g_cycle_identity,
                                     LTE_InitialLockOperationId(g_cycle_identity, true),
                                     buy_journal_found, buy_journal_record, binding_error) ||
         !LTE_GetLastOperationRecord(g_cycle_identity,
                                     LTE_InitialLockOperationId(g_cycle_identity, false),
                                     sell_journal_found, sell_journal_record, binding_error))
      {
         g_state = LTE_RECOVERY;
         Print("LTE RECOVERY REQUIRED: cannot inspect exact initial-lock order binding after deal event. ",
               binding_error);
         return;
      }

      verify_initial_lock =
         (buy_journal_found && buy_journal_record.order_ticket == source_order) ||
         (sell_journal_found && sell_journal_record.order_ticket == source_order);
   }

   if(verify_initial_lock)
   {
      if(captured)
         Print("LTE OBJECT REGISTRY: broker identifiers captured for deal ",
               trans.deal, "; Cycle ID=", CycleId);
      else
         Print("LTE INITIAL-LOCK DEAL: exact journal order ticket matched despite missing broker comment. Order=",
               source_order, "; Deal=", trans.deal);

      double observed_buy = 0.0;
      double observed_sell = 0.0;
      int buy_positions = 0;
      int sell_positions = 0;
      string reconcile_error = "";

      bool lock_confirmed =
         LTE_VerifyInitialLockRegistry(g_cycle_identity,
                                       InitialBuyLots,
                                       InitialSellLots,
                                       g_initial_lock_plan,
                                       observed_buy,
                                       observed_sell,
                                       buy_positions,
                                       sell_positions,
                                       reconcile_error);

      if(lock_confirmed)
      {
         Print("LTE INITIAL LOCK CONFIRMED BY POSITION IDENTIFIERS. BUY=",
               DoubleToString(observed_buy, 8),
               "; SELL=", DoubleToString(observed_sell, 8),
               "; BUY positions=", buy_positions,
               "; SELL positions=", sell_positions);
      }
      else if(g_initial_lock_plan.status == LTE_INITIAL_LOCK_BUY_ONLY ||
              g_initial_lock_plan.status == LTE_INITIAL_LOCK_SELL_ONLY ||
              g_initial_lock_plan.status == LTE_INITIAL_LOCK_BOTH_INCOMPLETE ||
              g_initial_lock_plan.status == LTE_INITIAL_LOCK_WAITING_FOR_BUY_AND_SELL)
      {
         Print("LTE INITIAL LOCK NOT COMPLETE; MANUAL/RECONCILIATION CONTROL REQUIRED. ",
               reconcile_error);
      }
      else
      {
         g_state = LTE_RECOVERY;
         Print("LTE RECOVERY REQUIRED: registry-backed initial lock reconciliation failed. ",
               reconcile_error);
      }
   }
}

void OnTick()
{
   // Read-only planning waits for a verified registered snapshot. A
   // transient startup/backfill delay cannot consume the planning attempt.
   if(EnableAdaptivePlanning && !g_adaptive_plan_attempted &&
      g_cycle_identity_ready && g_state!=LTE_RECOVERY)
   {
      LTE_CycleLadderSnapshot adaptive_snapshot;
      string adaptive_snapshot_error="";
      if(LTE_LoadVerifiedCycleLadderSnapshot(g_cycle_identity,
                                             adaptive_snapshot,
                                             adaptive_snapshot_error) &&
         adaptive_snapshot.verified &&
         adaptive_snapshot.position_count>0 &&
         ArraySize(adaptive_snapshot.positions)>=adaptive_snapshot.position_count)
      {
         if(g_adaptive_snapshot_wait_logged)
            Print("LTE ADAPTIVE PLAN: verified non-empty cycle snapshot became available; starting calculation.");
         g_adaptive_plan_attempted=true;
         g_adaptive_snapshot_wait_logged=false;
         LTE_RunAlternatingAdaptivePlan(adaptive_snapshot);
      }
      else if(!g_adaptive_snapshot_wait_logged)
      {
         if(adaptive_snapshot_error=="")
            adaptive_snapshot_error="Cycle snapshot is verified but contains no open positions for adaptive valuation";
         Print("LTE ADAPTIVE PLAN WAITING: verified non-empty cycle snapshot is not ready yet: ",
               adaptive_snapshot_error,
               ". The EA will retry on a later tick; no trade request is sent.");
         g_adaptive_snapshot_wait_logged=true;
      }
      else if(!g_adaptive_snapshot_wait_logged)
      {
         Print("LTE ADAPTIVE PLAN WAITING: verified cycle snapshot is not ready yet: ",
               adaptive_snapshot_error,
               ". The EA will retry on a later tick; no trade request is sent.");
         g_adaptive_snapshot_wait_logged=true;
      }
   }

   // When both user switches are deliberately enabled, prepare and validate
   // the two-leg initial lock once. This remains preflight-only: no request
   // is submitted while the independent authorization gate is CLOSED.
   if(!g_initial_lock_preflight_done &&
      EnableTrading && REAL_TRADING_ALLOWED &&
      g_cycle_identity_ready)
   {
      g_initial_lock_preflight_done = true;
      string plan_error = "";

      if(LTE_PrepareInitialLock(g_cycle_identity,
                                InitialBuyLots,
                                InitialSellLots,
                                0,
                                g_initial_lock_plan,
                                plan_error))
      {
         Print("LTE INITIAL LOCK PREFLIGHT READY (NO ORDERS SENT). BUY margin=",
               DoubleToString(g_initial_lock_plan.buy_preflight.required_margin, 2),
               "; SELL margin=",
               DoubleToString(g_initial_lock_plan.sell_preflight.required_margin, 2),
               "; conservative combined margin=",
               DoubleToString(g_initial_lock_plan.combined_required_margin, 2),
               "; free margin=",
               DoubleToString(g_initial_lock_plan.free_margin_at_preflight, 2),
               "; quote time msc=", g_initial_lock_plan.quote_time_msc);

         string journal_error = "";
         if(!LTE_InitialLockPrepareJournal(g_cycle_identity,
                                           g_initial_lock_plan,
                                           journal_error))
         {
            g_initial_lock_plan.status = LTE_INITIAL_LOCK_RECOVERY;
            g_initial_lock_plan.last_error = journal_error;
            g_state = LTE_RECOVERY;
            Print("LTE RECOVERY REQUIRED: initial lock intent journal could not be prepared. ",
                  journal_error);
         }
         else
         {
            Print("LTE INITIAL LOCK INTENTS JOURNALED: separate BUY and SELL PREPARED records. ",
                  "This records intent only; no broker request was sent.");
         }
      }
      else
      {
         g_initial_lock_plan.status = LTE_INITIAL_LOCK_BLOCKED;
         Print("LTE INITIAL LOCK PREFLIGHT BLOCKED (NO TRADE WAS SENT): ", plan_error);
      }
   }

   if(!g_warning_printed && (EnableTrading || REAL_TRADING_ALLOWED))
   {
      Print("LTE SAFETY BLOCK: execution authorization is CLOSED. Preflight cannot send orders.");
      g_warning_printed = true;
   }
}
