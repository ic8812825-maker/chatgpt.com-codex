#ifndef CHANNEL_TURNOVER_CT_SYSTEM_CHECKPOINT_MQH
#define CHANNEL_TURNOVER_CT_SYSTEM_CHECKPOINT_MQH
#include "CT_PositionRegistry.mqh"
#include "CT_ExecutionTracker.mqh"
#include "CT_RebuildProtocol.mqh"
#include "CT_EventJournal.mqh"

#define CT_SYSTEM_CHECKPOINT_SCHEMA 1

// Aggregate header/state model. Variable-length collections are supplied to
// validation as staging arrays; they must be serialized in the same payload.
struct CT_SystemCheckpoint
{
   int schema_version;
   ulong sequence;
   int generation;
   string symbol;
   long magic;
   long account_login;
   string account_server;
   string account_company;
   datetime created_at;
   CT_State controller_state;
   int cycle_id;
   double t1;
   double t2;
   double t3;
   CT_T2Evidence t2_evidence;
   bool role_decision_approved;
   CT_TrackedPair tracker;
   CT_RebuildRecord rebuild;
   ulong event_next_sequence;
   ulong event_committed_sequence;
   int registry_count;
   int ticket_history_count;
   int tracked_deal_count;
   int pending_event_count;
};

bool CT_SystemCheckpointSafeNumber(const double value)
{
   return MathIsValidNumber(value);
}

bool CT_SystemCheckpointValidateLeg(const CT_TrackedLeg &leg)
{
   if(leg.order_ticket==0 || leg.direction==CT_DIRECTION_NONE ||
      (leg.kind!=CT_PENDING_STOP && leg.kind!=CT_PENDING_LIMIT) ||
      !CT_SystemCheckpointSafeNumber(leg.requested_volume) ||
      !CT_SystemCheckpointSafeNumber(leg.filled_volume) ||
      !CT_SystemCheckpointSafeNumber(leg.remaining_volume) ||
      leg.requested_volume<=0.0 || leg.filled_volume<0.0 ||
      leg.remaining_volume<0.0 ||
      leg.filled_volume>leg.requested_volume+1e-8 ||
      MathAbs((leg.requested_volume-leg.filled_volume)-leg.remaining_volume)>1e-8 ||
      leg.status<CT_EXEC_CREATED || leg.status>CT_EXEC_RECONCILIATION_REQUIRED)
      return false;
   if(leg.status==CT_EXEC_FILLED && leg.remaining_volume!=0.0) return false;
   return true;
}

bool CT_SystemCheckpointValidate(const CT_SystemCheckpoint &cp,
                                 const CT_LogicalPosition &registry[],
                                 const CT_RegistryTicketHistory &ticket_history[],
                                 const CT_TrackedDeal &deals[],
                                 const CT_EventRecord &events[])
{
   if(cp.schema_version!=CT_SYSTEM_CHECKPOINT_SCHEMA || cp.sequence==0 ||
      cp.generation<0 || cp.cycle_id<0 || cp.symbol=="" || cp.magic==0 ||
      cp.account_login<=0 || cp.account_server=="" ||
      cp.controller_state<CT_STATE_IDLE || cp.controller_state>CT_STATE_ERROR_RECOVERY ||
      !CT_SystemCheckpointSafeNumber(cp.t1) ||
      !CT_SystemCheckpointSafeNumber(cp.t2) ||
      !CT_SystemCheckpointSafeNumber(cp.t3)) return false;

   if(cp.registry_count!=ArraySize(registry) ||
      cp.ticket_history_count!=ArraySize(ticket_history) ||
      cp.tracked_deal_count!=ArraySize(deals) ||
      cp.pending_event_count!=ArraySize(events)) return false;

   // Registry identities and active/closed representation.
   for(int i=0;i<ArraySize(registry);i++)
   {
      CT_LogicalPosition r;\n      r=registry[i];
      if(r.logical_id=="" || r.position_identifier==0 || !r.identity_confirmed ||
         r.cycle_id<0 || r.generation<0 || !CT_RegistryValidRole(r.role) ||
         r.direction==CT_DIRECTION_NONE || !CT_SystemCheckpointSafeNumber(r.initial_volume) ||
         !CT_SystemCheckpointSafeNumber(r.current_volume) ||
         r.initial_volume<=0.0 || r.current_volume<0.0) return false;
      if(r.active && (r.current_ticket==0 || r.current_volume<=0.0)) return false;
      if(!r.active && (r.current_ticket!=0 || r.current_volume!=0.0)) return false;
      for(int j=i+1;j<ArraySize(registry);j++)
         if(r.logical_id==registry[j].logical_id ||
            r.position_identifier==registry[j].position_identifier) return false;
   }

   // Every ticket-history edge must reference its logical owner and be nontrivial.
   for(int i=0;i<ArraySize(ticket_history);i++)
   {
      int owner=CT_RegistryFindByLogicalId(registry,ticket_history[i].logical_id);
      if(owner<0 || registry[owner].position_identifier!=ticket_history[i].position_identifier ||
         ticket_history[i].previous_ticket==0 || ticket_history[i].current_ticket==0 ||
         ticket_history[i].previous_ticket==ticket_history[i].current_ticket) return false;
   }

   bool tracker_idle=(cp.tracker.pair_id=="");
   if(!tracker_idle &&
      (!CT_SystemCheckpointValidateLeg(cp.tracker.stop_leg) ||
       !CT_SystemCheckpointValidateLeg(cp.tracker.limit_leg))) return false;
   if(tracker_idle && ArraySize(deals)>0) return false;

   double stop_volume=0.0,limit_volume=0.0;
   for(int i=0;i<ArraySize(deals);i++)
   {
      if(deals[i].deal_ticket==0 || deals[i].order_ticket==0 ||
         deals[i].position_identifier==0 || !CT_SystemCheckpointSafeNumber(deals[i].volume) ||
         deals[i].volume<=0.0) return false;
      for(int j=i+1;j<ArraySize(deals);j++)
         if(deals[i].deal_ticket==deals[j].deal_ticket) return false;
      if(!tracker_idle && deals[i].order_ticket==cp.tracker.stop_leg.order_ticket)
         stop_volume+=deals[i].volume;
      else if(!tracker_idle && deals[i].order_ticket==cp.tracker.limit_leg.order_ticket)
         limit_volume+=deals[i].volume;
      else return false;
   }
   if(!tracker_idle &&
      (MathAbs(stop_volume-cp.tracker.stop_leg.filled_volume)>1e-8 ||
       MathAbs(limit_volume-cp.tracker.limit_leg.filled_volume)>1e-8)) return false;

   // An active rebuild must refer to three distinct, persisted logical identities.
   if(cp.rebuild.stage!=CT_REBUILD_IDLE)
   {
      if(cp.rebuild.operation_id=="" || cp.rebuild.cycle_id!=cp.cycle_id ||
         cp.rebuild.to_generation!=cp.rebuild.from_generation+1 ||
         cp.rebuild.survivor_logical_id=="" ||
         cp.rebuild.first_close_logical_id=="" ||
         cp.rebuild.second_close_logical_id=="" ||
         cp.rebuild.survivor_logical_id==cp.rebuild.first_close_logical_id ||
         cp.rebuild.survivor_logical_id==cp.rebuild.second_close_logical_id ||
         cp.rebuild.first_close_logical_id==cp.rebuild.second_close_logical_id ||
         CT_RegistryFindByLogicalId(registry,cp.rebuild.survivor_logical_id)<0 ||
         CT_RegistryFindByLogicalId(registry,cp.rebuild.first_close_logical_id)<0 ||
         CT_RegistryFindByLogicalId(registry,cp.rebuild.second_close_logical_id)<0)
         return false;
   }

   // Pending events must form a gap-free suffix after the committed watermark.
   if(cp.event_next_sequence==0 ||
      cp.event_committed_sequence>=cp.event_next_sequence) return false;
   ulong expected=cp.event_committed_sequence+1;
   for(int i=0;i<ArraySize(events);i++)
   {
      if(events[i].sequence!=expected || events[i].key==0 ||
         events[i].kind==CT_EVENT_NONE) return false;
      if(events[i].kind==CT_EVENT_DEAL_ADD)
         for(int j=i+1;j<ArraySize(events);j++)
            if(events[j].kind==CT_EVENT_DEAL_ADD &&
               events[j].deal_ticket==events[i].deal_ticket) return false;
      expected++;
   }
   if(expected!=cp.event_next_sequence) return false;
   return true;
}
#endif
