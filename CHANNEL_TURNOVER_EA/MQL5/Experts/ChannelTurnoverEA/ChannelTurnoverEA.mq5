#property strict
#property version "1.10"
#property description "Channel Turnover EA - non-trading implementation scaffold."
#define REAL_TRADING_ALLOWED 0
input bool EnableTrading=false;
input double InitialLotBuy=1.00;
input double InitialLotSell=1.00;
input double StopLot=0.70;
input double LimitLot=1.00;
input double ChannelStep=0.0;
input long ExpertMagic=26012026;
#include "Include/CT_Types.mqh"
#include "Include/CT_PositionRegistry.mqh"
#include "Include/CT_RegistryStore.mqh"
#include "Include/CT_HistoryReconciler.mqh"
#include "Include/CT_ExecutionTracker.mqh"
#include "Include/CT_RebuildProtocol.mqh"
#include "Include/CT_PriceNormalizer.mqh"
#include "Include/CT_Channel.mqh"
#include "Include/CT_PointPlanner.mqh"
#include "Include/CT_Invariants.mqh"
#include "Include/CT_AccountSnapshot.mqh"
#include "Include/CT_Ledger.mqh"
#include "Include/CT_EventJournal.mqh"
#include "Include/CT_StateMachine.mqh"
#include "Include/CT_StateStore.mqh"
#include "Include/CT_TradeGateway.mqh"
#include "Include/CT_Logger.mqh"
#include "Include/CT_StrategyController.mqh"\n#include "Include/CT_SystemCheckpoint.mqh"
CT_Controller g_controller;
CT_AccountSnapshot g_snapshot;
CT_PositionRecord g_positions[];
CT_PendingRecord g_pending[];
CT_LogicalPosition g_registry[];
CT_RegistryTicketHistory g_ticket_history[];
CT_RegistryConflict g_registry_conflicts[];
bool g_registry_session_valid=false;
int OnInit()
{
 if(EnableTrading) CT_LogBlock("Safety","EnableTrading=true is ignored; REAL_TRADING_ALLOWED=NO.");
 CT_ControllerInit(g_controller,_Symbol,ExpertMagic);
 if(!CT_RegistryStoreLoad(_Symbol,ExpertMagic,g_registry,g_ticket_history))
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("Init","Registry slots are missing, corrupt, or inconsistent; automatic role reconstruction is prohibited.");
  return INIT_SUCCEEDED;
 }
 if(!CT_ReadAccountSnapshot(_Symbol,ExpertMagic,g_snapshot,g_positions,g_pending)||
    !g_snapshot.hedging_account||g_snapshot.unmanaged_positions>0||g_snapshot.unmanaged_pending>0)
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("Init","Hedging/account-book preflight failed or unmanaged same-symbol records exist.");
  return INIT_SUCCEEDED;
 }
 if(!g_controller.restored_from_checkpoint &&
    (g_snapshot.matching_positions>0||g_snapshot.matching_pending>0))
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("Init","Existing matching book without a saved cycle checkpoint; automatic T1 restart prohibited.");
  return INIT_SUCCEEDED;
 }
 if(!CT_ControllerReconcileRestored(g_controller,g_snapshot))
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("Init","Checkpoint/book mismatch or ambiguous intermediate checkpoint; T1 restart prohibited.");
  return INIT_SUCCEEDED;
 }
 if(g_snapshot.matching_positions>0 && ArraySize(g_registry)==0)
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("Init","Live positions exist but no persisted logical registry is available; roles cannot be inferred.");
  return INIT_SUCCEEDED;
 }
 if(ArraySize(g_registry)>0)
 {
  bool history_changed=false;
  double volume_tolerance=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)*0.5;
  if(!CT_HistoryReconcileRegistry(_Symbol,ExpertMagic,g_registry,g_positions,
                                  g_ticket_history,g_registry_conflicts,
                                  history_changed,volume_tolerance))
  {
   g_controller.state=CT_STATE_ERROR_RECOVERY;
   CT_LogBlock("Init","Position history cannot prove logical identity/volume; no role inference permitted.");
   return INIT_SUCCEEDED;
  }
  if(!CT_RegistryReconcileSnapshot(g_registry,g_positions,g_ticket_history,g_registry_conflicts,
                                   volume_tolerance))
  {
   g_controller.state=CT_STATE_ERROR_RECOVERY;
   CT_LogBlock("Init","Logical registry and live position snapshot conflict; no role inference permitted.");
   return INIT_SUCCEEDED;
  }
  if(history_changed && !CT_RegistryStoreSave(_Symbol,ExpertMagic,g_registry,g_ticket_history))
  {
   g_controller.state=CT_STATE_ERROR_RECOVERY;
   CT_LogBlock("Init","History reconciliation changed Registry but durable checkpoint failed.");
   return INIT_SUCCEEDED;
  }
 }
 g_registry_session_valid=true;
 CT_LogState("Init",g_controller.state,"Research-only controller initialized; no trade operations are available.");
 return INIT_SUCCEEDED;
}
void OnDeinit(const int reason)
{
 if(g_registry_session_valid &&
    !CT_RegistryStoreSave(_Symbol,ExpertMagic,g_registry,g_ticket_history))
  CT_LogBlock("Deinit","Logical Registry persistence failed; previous active slot must be treated as authoritative.");
 CT_SaveCycleState(_Symbol,ExpertMagic,g_controller.state,g_controller.cycle_id,
                   g_controller.generation,g_controller.t1,g_controller.t2,g_controller.t3);
 PrintFormat("[CTEA] Deinitialized, reason=%d",reason);
}
void OnTick()
{
 if(g_controller.state==CT_STATE_ERROR_RECOVERY) return;
 if(!CT_ReadAccountSnapshot(_Symbol,ExpertMagic,g_snapshot,g_positions,g_pending)||
    !g_snapshot.hedging_account||g_snapshot.unmanaged_positions>0||g_snapshot.unmanaged_pending>0)
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("OnTick","Read-only book/account preflight failed; fail-closed.");
  return;
 }
 if(ArraySize(g_registry)>0)
 {
  bool history_changed=false;
  double volume_tolerance=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)*0.5;
  if(!CT_HistoryReconcileRegistry(_Symbol,ExpertMagic,g_registry,g_positions,
                                  g_ticket_history,g_registry_conflicts,
                                  history_changed,volume_tolerance) ||
     !CT_RegistryReconcileSnapshot(g_registry,g_positions,g_ticket_history,g_registry_conflicts,
                                   volume_tolerance))
  {
   g_controller.state=CT_STATE_ERROR_RECOVERY;
   CT_LogBlock("OnTick","History/Registry identity reconciliation failed; fail-closed.");
   return;
  }
  if(history_changed && !CT_RegistryStoreSave(_Symbol,ExpertMagic,g_registry,g_ticket_history))
  {
   g_controller.state=CT_STATE_ERROR_RECOVERY;
   CT_LogBlock("OnTick","History reconciliation changed Registry but durable checkpoint failed.");
   return;
  }
 }
 else if(g_snapshot.matching_positions>0)
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("OnTick","Live positions exist without persisted logical identities; fail-closed.");
  return;
 }
 // Observation and deterministic planning only. No trading action is possible.
}
void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
 CT_EventRecord event;
 if(CT_RegisterServerEvent(trans,_Symbol,ExpertMagic,event))
 {
  // Until unified checkpoint commit is integrated, an accepted event is volatile
  // and must not be represented as durable or allow further strategy transitions.
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogEvent("TradeTransaction",event.key,event.kind,
              "Owned event queued in volatile journal; unified durable checkpoint is not integrated. Fail-closed.");
 }
 if(!CT_EventJournalHealthy())
 {
  g_controller.state=CT_STATE_ERROR_RECOVERY;
  CT_LogBlock("TradeTransaction","Event journal capacity exceeded; controller forced into recovery.");
 }
 // Transaction arrival order is not assumed; this handler never submits another trade request.
}
