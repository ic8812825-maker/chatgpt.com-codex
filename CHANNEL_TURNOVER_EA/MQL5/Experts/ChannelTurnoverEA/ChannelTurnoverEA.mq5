#property strict
#property version "1.20"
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
#include "Include/CT_StrategyController.mqh"
#include "Include/CT_SystemCheckpoint.mqh"
#include "Include/CT_CheckpointWriter.mqh"

CT_Controller g_controller;
CT_AccountSnapshot g_snapshot;
CT_PositionRecord g_positions[];
CT_PendingRecord g_pending[];
CT_LogicalPosition g_registry[];
CT_RegistryTicketHistory g_ticket_history[];
CT_RegistryConflict g_registry_conflicts[];
CT_TrackedPair g_tracker;
CT_TrackedDeal g_tracked_deals[];
CT_RebuildRecord g_rebuild;
bool g_registry_session_valid=false;
bool g_checkpoint_session_valid=false;
bool g_checkpoint_snapshot_busy=false;
ulong g_runtime_revision=0;

void CT_InitIdleTracker()
{
   g_tracker.pair_id="";
   g_tracker.stop_leg.order_ticket=0;
   g_tracker.stop_leg.direction=CT_DIRECTION_NONE;
   g_tracker.stop_leg.kind=CT_PENDING_NONE;
   g_tracker.stop_leg.requested_volume=0.0;
   g_tracker.stop_leg.filled_volume=0.0;
   g_tracker.stop_leg.remaining_volume=0.0;
   g_tracker.stop_leg.status=CT_EXEC_UNKNOWN;
   g_tracker.stop_leg.deals_count=0;
   g_tracker.limit_leg.order_ticket=0;
   g_tracker.limit_leg.direction=CT_DIRECTION_NONE;
   g_tracker.limit_leg.kind=CT_PENDING_NONE;
   g_tracker.limit_leg.requested_volume=0.0;
   g_tracker.limit_leg.filled_volume=0.0;
   g_tracker.limit_leg.remaining_volume=0.0;
   g_tracker.limit_leg.status=CT_EXEC_UNKNOWN;
   g_tracker.limit_leg.deals_count=0;
   g_tracker.recovery_required=false;
   ArrayResize(g_tracked_deals,0);
}
void CT_InitIdleRebuild()
{
   g_rebuild.operation_id="";
   g_rebuild.cycle_id=0;
   g_rebuild.from_generation=0;
   g_rebuild.to_generation=0;
   g_rebuild.stage=CT_REBUILD_IDLE;
   g_rebuild.survivor_logical_id="";
   g_rebuild.first_close_logical_id="";
   g_rebuild.second_close_logical_id="";
   g_rebuild.pair_stop_filled=false;
   g_rebuild.pair_limit_filled=false;
   g_rebuild.first_close_confirmed=false;
   g_rebuild.second_close_confirmed=false;
   g_rebuild.survivor_present=false;
   g_rebuild.target_book_confirmed=false;
}

bool CT_BuildSystemCheckpoint(CT_SystemCheckpoint &cp,string &reason)
{
   if(g_checkpoint_snapshot_busy)
   { reason="Snapshot is already in progress."; return false; }
   g_checkpoint_snapshot_busy=true;
   ulong before=g_runtime_revision;

   cp.schema_version=CT_SYSTEM_CHECKPOINT_SCHEMA;
   cp.sequence=1;
   cp.generation=0;
   cp.checkpoint_id="";
   cp.symbol=_Symbol;
   cp.magic=ExpertMagic;
   cp.account_login=AccountInfoInteger(ACCOUNT_LOGIN);
   cp.account_server=AccountInfoString(ACCOUNT_SERVER);
   cp.account_company=AccountInfoString(ACCOUNT_COMPANY);
   cp.created_at=TimeCurrent();
   cp.controller_state=g_controller.state;
   cp.cycle_id=g_controller.cycle_id;
   cp.t1=g_controller.t1; cp.t2=g_controller.t2; cp.t3=g_controller.t3;
   cp.t2_evidence=g_controller.t2_evidence;
   cp.role_decision_approved=g_controller.role_decision_approved;
   cp.tracker=g_tracker;
   cp.rebuild=g_rebuild;
   cp.event_next_sequence=g_ct_event_next_sequence;
   cp.event_committed_sequence=g_ct_event_committed_sequence;

   bool ok=CT_SystemCheckpointCopyArray(g_registry,cp.registry) &&
           CT_SystemCheckpointCopyTickets(g_ticket_history,cp.ticket_history) &&
           CT_SystemCheckpointCopyDeals(g_tracked_deals,cp.deals) &&
           CT_EventJournalExport(cp.events);
   ulong after=g_runtime_revision;
   g_checkpoint_snapshot_busy=false;
   if(!ok) { reason="A required subsystem could not provide a complete snapshot."; return false; }
   if(before!=after) { reason="Runtime revision changed while snapshot was being assembled."; return false; }
   if(!CT_SystemCheckpointValidate(cp))
   { reason="Staged SystemCheckpoint failed cross-component validation."; return false; }
   reason="Consistent staging snapshot built and validated.";
   return true;
}

bool CT_CommitSystemCheckpoint(string &reason)
{
   CT_SystemCheckpoint cp;
   if(!CT_BuildSystemCheckpoint(cp,reason)) return false;
   if(!CT_CheckpointWrite(cp,reason)) return false;
   return true;
}

bool CT_InstallSystemCheckpoint(const CT_SystemCheckpoint &cp,string &reason)
{
   if(!CT_SystemCheckpointValidate(cp) || ArraySize(cp.events)!=0)
   { reason="Checkpoint is invalid or contains unprocessed pending events; recovery is required."; return false; }

   if(ArrayResize(g_registry,ArraySize(cp.registry))!=ArraySize(cp.registry) ||
      ArrayResize(g_ticket_history,ArraySize(cp.ticket_history))!=ArraySize(cp.ticket_history) ||
      ArrayResize(g_tracked_deals,ArraySize(cp.deals))!=ArraySize(cp.deals))
   { reason="Could not allocate runtime collections."; return false; }
   for(int i=0;i<ArraySize(cp.registry);i++) g_registry[i]=cp.registry[i];
   for(int i=0;i<ArraySize(cp.ticket_history);i++) g_ticket_history[i]=cp.ticket_history[i];
   for(int i=0;i<ArraySize(cp.deals);i++) g_tracked_deals[i]=cp.deals[i];
   g_tracker=cp.tracker;
   g_rebuild=cp.rebuild;
   g_controller.state=cp.controller_state;
   g_controller.cycle_id=cp.cycle_id;
   g_controller.generation=cp.generation;
   g_controller.t1=cp.t1; g_controller.t2=cp.t2; g_controller.t3=cp.t3;
   g_controller.t2_evidence=cp.t2_evidence;
   g_controller.role_decision_approved=cp.role_decision_approved;
   g_controller.restored_from_checkpoint=false;
   if(!CT_EventJournalRestore(cp.events,cp.event_next_sequence,cp.event_committed_sequence))
   { reason="EventJournal staging restore failed."; return false; }
   reason="All checkpoint components installed after complete validation and reconciliation.";
   return true;
}


bool CT_RegistryArraysEqual(const CT_LogicalPosition &a[],const CT_LogicalPosition &b[])
{
   if(ArraySize(a)!=ArraySize(b)) return false;
   for(int i=0;i<ArraySize(a);i++)
   {
      if(a[i].logical_id!=b[i].logical_id || a[i].cycle_id!=b[i].cycle_id ||
         a[i].generation!=b[i].generation || a[i].origin_point!=b[i].origin_point ||
         a[i].open_point!=b[i].open_point || a[i].role!=b[i].role ||
         a[i].direction!=b[i].direction || a[i].initial_volume!=b[i].initial_volume ||
         a[i].current_volume!=b[i].current_volume ||
         a[i].position_identifier!=b[i].position_identifier ||
         a[i].current_ticket!=b[i].current_ticket ||
         a[i].origin_order_ticket!=b[i].origin_order_ticket ||
         a[i].origin_deal_ticket!=b[i].origin_deal_ticket ||
         a[i].created_at!=b[i].created_at ||
         a[i].last_reconciled_at!=b[i].last_reconciled_at ||
         a[i].survivor!=b[i].survivor || a[i].active!=b[i].active ||
         a[i].identity_confirmed!=b[i].identity_confirmed) return false;
   }
   return true;
}
bool CT_TicketArraysEqual(const CT_RegistryTicketHistory &a[],const CT_RegistryTicketHistory &b[])
{
   if(ArraySize(a)!=ArraySize(b)) return false;
   for(int i=0;i<ArraySize(a);i++)
      if(a[i].logical_id!=b[i].logical_id ||
         a[i].position_identifier!=b[i].position_identifier ||
         a[i].previous_ticket!=b[i].previous_ticket ||
         a[i].current_ticket!=b[i].current_ticket ||
         a[i].observed_at!=b[i].observed_at) return false;
   return true;
}

bool CT_ReconcileStagedCheckpoint(CT_SystemCheckpoint &cp,string &reason,bool &changed)
{
   changed=false;
   if(ArraySize(cp.events)>0)
   { reason="Pending transaction events require replay/reconciliation not yet implemented; fail closed."; return false; }
   CT_LogicalPosition original_registry[],staged_registry[];
   CT_RegistryTicketHistory original_history[],staged_history[];
   CT_RegistryConflict staged_conflicts[];
   if(!CT_SystemCheckpointCopyArray(cp.registry,original_registry) ||
      !CT_SystemCheckpointCopyTickets(cp.ticket_history,original_history) ||
      !CT_SystemCheckpointCopyArray(cp.registry,staged_registry) ||
      !CT_SystemCheckpointCopyTickets(cp.ticket_history,staged_history))
   { reason="Unable to allocate isolated reconciliation staging arrays."; return false; }
   bool history_changed=false;
   double tolerance=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)*0.5;
   if(ArraySize(staged_registry)>0 &&
      !CT_HistoryReconcileRegistry(_Symbol,ExpertMagic,staged_registry,g_positions,
                                   staged_history,staged_conflicts,history_changed,tolerance))
   { reason="History cannot prove staged Registry identity or volume."; return false; }
   if(!CT_RegistryReconcileSnapshot(staged_registry,g_positions,staged_history,
                                    staged_conflicts,tolerance))
   { reason="Staged Registry does not match the live broker position book."; return false; }

   CT_Controller staged_controller;
   CT_ControllerInit(staged_controller,_Symbol,ExpertMagic);
   staged_controller.state=cp.controller_state;
   staged_controller.cycle_id=cp.cycle_id;
   staged_controller.generation=cp.generation;
   staged_controller.t1=cp.t1; staged_controller.t2=cp.t2; staged_controller.t3=cp.t3;
   staged_controller.t2_evidence=cp.t2_evidence;
   staged_controller.role_decision_approved=cp.role_decision_approved;
   staged_controller.restored_from_checkpoint=true;
   if(!CT_ControllerReconcileRestored(staged_controller,g_snapshot))
   { reason="Controller state is inconsistent with live account book."; return false; }

   if(!CT_SystemCheckpointCopyArray(staged_registry,cp.registry) ||
      !CT_SystemCheckpointCopyTickets(staged_history,cp.ticket_history))
   { reason="Unable to copy reconciled staging collections into checkpoint."; return false; }
   cp.controller_state=staged_controller.state;
   changed=(history_changed ||
            !CT_RegistryArraysEqual(original_registry,staged_registry) ||
            !CT_TicketArraysEqual(original_history,staged_history));
   if(!CT_SystemCheckpointValidate(cp))
   { reason="Checkpoint became inconsistent after staged reconciliation."; return false; }
   reason="History, live book, and controller state reconcile in staging.";
   return true;
}

bool CT_DetectLegacyState()
{
   CT_LogicalPosition legacy_registry[];
   CT_RegistryTicketHistory legacy_history[];
   bool registry_ok=CT_RegistryStoreLoad(_Symbol,ExpertMagic,legacy_registry,legacy_history);
   CT_State old_state; int old_cycle=0,old_generation=0; double a=0,b=0,c=0;
   bool state_key=GlobalVariableCheck(CT_StateKey(_Symbol,ExpertMagic,"ACTIVE_SLOT"));
   bool legacy_slot1=GlobalVariableCheck(CT_StateSlotKey(_Symbol,ExpertMagic,1,"VER"));
   bool legacy_slot2=GlobalVariableCheck(CT_StateSlotKey(_Symbol,ExpertMagic,2,"VER"));
   bool state_ok=CT_LoadCycleState(_Symbol,ExpertMagic,old_state,old_cycle,old_generation,a,b,c);
   if(!registry_ok || ArraySize(legacy_registry)>0 || ArraySize(legacy_history)>0 ||
      state_key || legacy_slot1 || legacy_slot2 || state_ok) return true;
   return false;
}

int OnInit()
{
   if(EnableTrading) CT_LogBlock("Safety","EnableTrading=true is ignored; REAL_TRADING_ALLOWED=NO.");
   CT_ControllerInit(g_controller,_Symbol,ExpertMagic);
   CT_InitIdleTracker();
   CT_InitIdleRebuild();

   if(!CT_ReadAccountSnapshot(_Symbol,ExpertMagic,g_snapshot,g_positions,g_pending) ||
      !g_snapshot.hedging_account || g_snapshot.unmanaged_positions>0 ||
      g_snapshot.unmanaged_pending>0)
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      CT_LogBlock("Init","Hedging/account-book preflight failed or unmanaged records exist.");
      return INIT_SUCCEEDED;
   }

   CT_SystemCheckpoint staged;
   string reason;
   int slot=0;
   CT_CheckpointLoadStatus load=CT_CheckpointLoad(_Symbol,ExpertMagic,staged,reason,slot);
   if(load==CT_CP_LOAD_NOT_FOUND)
   {
      if(g_snapshot.matching_positions>0 || g_snapshot.matching_pending>0 || CT_DetectLegacyState())
      {
         g_controller.state=CT_STATE_ERROR_RECOVERY;
         CT_LogBlock("Init","No unified checkpoint but broker positions or legacy state exist; automatic empty initialization prohibited.");
         return INIT_SUCCEEDED;
      }
      g_controller.state=CT_STATE_IDLE;
      if(!CT_CommitSystemCheckpoint(reason))
      {
         g_controller.state=CT_STATE_ERROR_RECOVERY;
         CT_LogBlock("Init","Initial empty checkpoint commit failed: "+reason);
         return INIT_SUCCEEDED;
      }
      g_checkpoint_session_valid=true;
      g_registry_session_valid=true;
      CT_LogBlock("Init","Fresh empty state initialized only after clean book and absent legacy stores; initial checkpoint committed.");
      return INIT_SUCCEEDED;
   }
   if(load!=CT_CP_LOAD_OK)
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      CT_LogBlock("Init","Unified checkpoint load refused: "+reason);
      return INIT_SUCCEEDED;
   }

   bool reconciled_change=false;
   if(!CT_ReconcileStagedCheckpoint(staged,reason,reconciled_change))
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      CT_LogBlock("Init","Staged checkpoint reconciliation failed: "+reason);
      return INIT_SUCCEEDED;
   }
   if(reconciled_change && !CT_CheckpointWrite(staged,reason))
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      CT_LogBlock("Init","Reconciled staging checkpoint could not be committed: "+reason);
      return INIT_SUCCEEDED;
   }
   if(!CT_InstallSystemCheckpoint(staged,reason))
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      CT_LogBlock("Init","Atomic staged installation failed; controller remains blocked: "+reason);
      return INIT_SUCCEEDED;
   }
   g_checkpoint_session_valid=true;
   g_registry_session_valid=true;
   CT_LogBlock("Init","One committed SystemCheckpoint loaded, reconciled, and installed.");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(g_checkpoint_session_valid)
   {
      string save_reason;
      if(!CT_CommitSystemCheckpoint(save_reason))
         CT_LogBlock("Deinit","Unified checkpoint save failed: "+save_reason);
      else
         CT_LogBlock("Deinit","Unified checkpoint save/read-back/commit verified.");
   }
   PrintFormat("[CTEA] Deinitialized, reason=%d",reason);
}

void OnTick()
{
   if(g_controller.state==CT_STATE_ERROR_RECOVERY) return;
   if(!CT_ReadAccountSnapshot(_Symbol,ExpertMagic,g_snapshot,g_positions,g_pending) ||
      !g_snapshot.hedging_account || g_snapshot.unmanaged_positions>0 ||
      g_snapshot.unmanaged_pending>0)
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      g_runtime_revision++;
      CT_LogBlock("OnTick","Read-only book/account preflight failed; fail-closed.");
      return;
   }
   bool history_changed=false;
   CT_LogicalPosition before_registry[];
   CT_RegistryTicketHistory before_history[];
   if(!CT_SystemCheckpointCopyArray(g_registry,before_registry) ||
      !CT_SystemCheckpointCopyTickets(g_ticket_history,before_history))
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      g_runtime_revision++;
      CT_LogBlock("OnTick","Could not stage pre-reconciliation Registry state.");
      return;
   }
   double tolerance=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)*0.5;
   if(ArraySize(g_registry)>0)
   {
      if(!CT_HistoryReconcileRegistry(_Symbol,ExpertMagic,g_registry,g_positions,
                                      g_ticket_history,g_registry_conflicts,
                                      history_changed,tolerance) ||
         !CT_RegistryReconcileSnapshot(g_registry,g_positions,g_ticket_history,
                                       g_registry_conflicts,tolerance))
      {
         g_controller.state=CT_STATE_ERROR_RECOVERY;
         g_runtime_revision++;
         CT_LogBlock("OnTick","History/Registry identity reconciliation failed; fail-closed.");
         return;
      }
      bool registry_changed=(history_changed ||
                             !CT_RegistryArraysEqual(before_registry,g_registry) ||
                             !CT_TicketArraysEqual(before_history,g_ticket_history));
      if(registry_changed)
      {
         g_runtime_revision++;
         string save_reason;
         if(!CT_CommitSystemCheckpoint(save_reason))
         {
            g_controller.state=CT_STATE_ERROR_RECOVERY;
            CT_LogBlock("OnTick","Registry reconciliation could not be committed in unified checkpoint: "+save_reason);
            return;
         }
      }
   }
   else if(g_snapshot.matching_positions>0 || g_snapshot.matching_pending>0)
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      g_runtime_revision++;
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
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      g_runtime_revision++;
      string reason;
      if(!CT_CommitSystemCheckpoint(reason))
         CT_LogEvent("TradeTransaction",event.key,event.kind,
                     "Event is volatile because unified checkpoint commit failed: "+reason);
      else
         CT_LogEvent("TradeTransaction",event.key,event.kind,
                     "Event persisted as pending in a committed checkpoint; effects are not acknowledged or replayed.");
   }
   if(!CT_EventJournalHealthy())
   {
      g_controller.state=CT_STATE_ERROR_RECOVERY;
      g_runtime_revision++;
      CT_LogBlock("TradeTransaction","Event journal capacity exceeded; controller forced into recovery.");
   }
   // Transaction arrival order is not assumed; no trade request is ever submitted.
}
