#ifndef CHANNEL_TURNOVER_CT_SYSTEM_CHECKPOINT_MQH
#define CHANNEL_TURNOVER_CT_SYSTEM_CHECKPOINT_MQH
#include "CT_PositionRegistry.mqh"
#include "CT_ExecutionTracker.mqh"
#include "CT_RebuildProtocol.mqh"
#include "CT_EventJournal.mqh"

#define CT_SYSTEM_CHECKPOINT_SCHEMA 2
#define CT_SYSTEM_CHECKPOINT_MAX_REGISTRY 10000
#define CT_SYSTEM_CHECKPOINT_MAX_TICKET_HISTORY 50000
#define CT_SYSTEM_CHECKPOINT_MAX_DEALS 50000
#define CT_SYSTEM_CHECKPOINT_MAX_EVENTS CT_EVENT_JOURNAL_CAPACITY

// A checkpoint owns every variable-length collection. Counts are derived from
// ArraySize; there are no separately mutable count fields.
struct CT_SystemCheckpoint
{
   int schema_version;
   ulong sequence;
   int generation;
   string checkpoint_id;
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
   CT_TrackedDeal deals[];
   CT_RebuildRecord rebuild;
   CT_LogicalPosition registry[];
   CT_RegistryTicketHistory ticket_history[];
   CT_EventRecord events[];
   ulong event_next_sequence;
   ulong event_committed_sequence;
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
      leg.status<CT_EXEC_CREATED || leg.status>CT_EXEC_RECONCILIATION_REQUIRED ||
      leg.deals_count<0 || leg.deals_count>CT_SYSTEM_CHECKPOINT_MAX_DEALS)
      return false;
   if(leg.status==CT_EXEC_FILLED && leg.remaining_volume>1e-8) return false;
   return true;
}

bool CT_SystemCheckpointValidate(const CT_SystemCheckpoint &cp)
{
   if(cp.schema_version!=CT_SYSTEM_CHECKPOINT_SCHEMA || cp.sequence==0 ||
      cp.generation<0 || cp.sequence!=(ulong)cp.generation+1 ||
      cp.cycle_id<0 || cp.checkpoint_id=="" ||
      cp.symbol=="" || cp.magic==0 || cp.account_login<=0 ||
      cp.account_server=="" ||
      StringLen(cp.checkpoint_id)>128 || StringLen(cp.symbol)>128 ||
      StringLen(cp.account_server)>256 || StringLen(cp.account_company)>256 ||
      StringLen(cp.tracker.pair_id)>256 ||
      cp.created_at<=0 ||
      cp.controller_state<CT_STATE_IDLE || cp.controller_state>CT_STATE_ERROR_RECOVERY ||
      !CT_SystemCheckpointSafeNumber(cp.t1) ||
      !CT_SystemCheckpointSafeNumber(cp.t2) ||
      !CT_SystemCheckpointSafeNumber(cp.t3)) return false;

   int nr=ArraySize(cp.registry), nt=ArraySize(cp.ticket_history);
   int nd=ArraySize(cp.deals), ne=ArraySize(cp.events);
   if(nr>CT_SYSTEM_CHECKPOINT_MAX_REGISTRY ||
      nt>CT_SYSTEM_CHECKPOINT_MAX_TICKET_HISTORY ||
      nd>CT_SYSTEM_CHECKPOINT_MAX_DEALS ||
      ne>CT_SYSTEM_CHECKPOINT_MAX_EVENTS) return false;

   for(int i=0;i<nr;i++)
   {
      CT_LogicalPosition r;
      r=cp.registry[i];
      if(r.logical_id=="" || StringLen(r.logical_id)>256 ||
         StringFind(r.logical_id,"|")>=0 || StringFind(r.logical_id,"\n")>=0 ||
         StringFind(r.logical_id,"\r")>=0 || StringFind(r.logical_id,"\t")>=0 ||
         r.position_identifier==0 || !r.identity_confirmed ||
         r.cycle_id<0 || r.generation<0 || r.origin_point<1 || r.open_point<1 ||
         !CT_RegistryValidRole(r.role) ||
         (r.direction!=CT_DIRECTION_BUY && r.direction!=CT_DIRECTION_SELL) ||
         !CT_SystemCheckpointSafeNumber(r.initial_volume) ||
         !CT_SystemCheckpointSafeNumber(r.current_volume) ||
         r.initial_volume<=0.0 || r.current_volume<0.0 ||
         r.current_volume>r.initial_volume+1e-8) return false;
      if(r.active && (r.current_ticket==0 || r.current_volume<=0.0)) return false;
      if(!r.active && (r.current_ticket!=0 || r.current_volume!=0.0)) return false;
      for(int j=i+1;j<nr;j++)
         if(r.logical_id==cp.registry[j].logical_id ||
            r.position_identifier==cp.registry[j].position_identifier) return false;
   }

   for(int i=0;i<nt;i++)
   {
      CT_RegistryTicketHistory h;
      h=cp.ticket_history[i];
      int owner=CT_RegistryFindByLogicalId(cp.registry,h.logical_id);
      if(owner<0 || cp.registry[owner].position_identifier!=h.position_identifier ||
         h.previous_ticket==0 || h.current_ticket==0 ||
         h.previous_ticket==h.current_ticket) return false;
      for(int j=i+1;j<nt;j++)
         if(h.logical_id==cp.ticket_history[j].logical_id)
         {
            if(h.current_ticket!=cp.ticket_history[j].previous_ticket) return false;
            break;
         }
   }

   for(int i=0;i<nr;i++)
   {
      ulong last_ticket=0;
      bool has_history=false;
      for(int j=0;j<nt;j++)
         if(cp.ticket_history[j].logical_id==cp.registry[i].logical_id)
         { last_ticket=cp.ticket_history[j].current_ticket; has_history=true; }
      if(has_history && cp.registry[i].active && cp.registry[i].current_ticket!=last_ticket)
         return false;
   }

   bool tracker_idle=(cp.tracker.pair_id=="");
   if(tracker_idle)
   {
      if(nd!=0 || cp.tracker.stop_leg.order_ticket!=0 ||
         cp.tracker.limit_leg.order_ticket!=0 || cp.tracker.recovery_required ||
         cp.tracker.stop_leg.direction!=CT_DIRECTION_NONE ||
         cp.tracker.limit_leg.direction!=CT_DIRECTION_NONE ||
         cp.tracker.stop_leg.kind!=CT_PENDING_NONE ||
         cp.tracker.limit_leg.kind!=CT_PENDING_NONE ||
         cp.tracker.stop_leg.requested_volume!=0.0 ||
         cp.tracker.stop_leg.filled_volume!=0.0 ||
         cp.tracker.stop_leg.remaining_volume!=0.0 ||
         cp.tracker.limit_leg.requested_volume!=0.0 ||
         cp.tracker.limit_leg.filled_volume!=0.0 ||
         cp.tracker.limit_leg.remaining_volume!=0.0 ||
         cp.tracker.stop_leg.status!=CT_EXEC_UNKNOWN ||
         cp.tracker.limit_leg.status!=CT_EXEC_UNKNOWN ||
         cp.tracker.stop_leg.deals_count!=0 ||
         cp.tracker.limit_leg.deals_count!=0) return false;
   }
   else if(!CT_SystemCheckpointValidateLeg(cp.tracker.stop_leg) ||
           !CT_SystemCheckpointValidateLeg(cp.tracker.limit_leg)) return false;

   double stop_volume=0.0,limit_volume=0.0;
   int stop_deals=0,limit_deals=0;
   for(int i=0;i<nd;i++)
   {
      CT_TrackedDeal d;
      d=cp.deals[i];
      if(d.deal_ticket==0 || d.order_ticket==0 || d.position_identifier==0 ||
         CT_RegistryFindByIdentifier(cp.registry,d.position_identifier)<0 ||
         !CT_SystemCheckpointSafeNumber(d.volume) || d.volume<=0.0) return false;
      for(int j=i+1;j<nd;j++)
         if(d.deal_ticket==cp.deals[j].deal_ticket) return false;
      if(tracker_idle) return false;
      if(d.order_ticket==cp.tracker.stop_leg.order_ticket) {stop_volume+=d.volume;stop_deals++;}
      else if(d.order_ticket==cp.tracker.limit_leg.order_ticket) {limit_volume+=d.volume;limit_deals++;}
      else return false;
   }
   if(!tracker_idle &&
      (MathAbs(stop_volume-cp.tracker.stop_leg.filled_volume)>1e-8 ||
       MathAbs(limit_volume-cp.tracker.limit_leg.filled_volume)>1e-8)) return false;
   if(!tracker_idle &&
      (cp.tracker.stop_leg.deals_count!=stop_deals ||
       cp.tracker.limit_leg.deals_count!=limit_deals)) return false;

   if(cp.rebuild.stage<CT_REBUILD_IDLE || cp.rebuild.stage>CT_REBUILD_RECOVERY)
      return false;
   if(cp.rebuild.stage!=CT_REBUILD_IDLE)
   {
      if(cp.rebuild.operation_id=="" || cp.rebuild.cycle_id!=cp.cycle_id ||
         cp.rebuild.from_generation<0 ||
         cp.rebuild.to_generation!=cp.rebuild.from_generation+1 ||
         cp.rebuild.survivor_logical_id=="" ||
         cp.rebuild.first_close_logical_id=="" ||
         cp.rebuild.second_close_logical_id=="" ||
         cp.rebuild.survivor_logical_id==cp.rebuild.first_close_logical_id ||
         cp.rebuild.survivor_logical_id==cp.rebuild.second_close_logical_id ||
         cp.rebuild.first_close_logical_id==cp.rebuild.second_close_logical_id ||
         CT_RegistryFindByLogicalId(cp.registry,cp.rebuild.survivor_logical_id)<0 ||
         CT_RegistryFindByLogicalId(cp.registry,cp.rebuild.first_close_logical_id)<0 ||
         CT_RegistryFindByLogicalId(cp.registry,cp.rebuild.second_close_logical_id)<0)
         return false;
   }

   if(cp.event_next_sequence==0 ||
      cp.event_committed_sequence>=cp.event_next_sequence) return false;
   ulong expected=cp.event_committed_sequence+1;
   for(int i=0;i<ne;i++)
   {
      CT_EventRecord e;
      e=cp.events[i];
      if(e.sequence!=expected || e.key==0 || e.kind<=CT_EVENT_NONE ||
         e.kind>CT_EVENT_POSITION || e.time_msc<0) return false;
      if(e.kind==CT_EVENT_DEAL_ADD && (e.deal_ticket==0 || e.key!=e.deal_ticket)) return false;
      if((e.kind==CT_EVENT_ORDER_ADD || e.kind==CT_EVENT_ORDER_UPDATE ||
          e.kind==CT_EVENT_ORDER_DELETE) && (e.order_ticket==0 || e.key!=e.order_ticket)) return false;
      if(e.kind==CT_EVENT_POSITION && (e.position_ticket==0 || e.key!=e.position_ticket)) return false;
      for(int j=i+1;j<ne;j++)
      {
         if(e.kind==CT_EVENT_DEAL_ADD && cp.events[j].kind==CT_EVENT_DEAL_ADD &&
            cp.events[j].deal_ticket==e.deal_ticket) return false;
         if(e.kind==cp.events[j].kind && e.key==cp.events[j].key &&
            e.time_msc==cp.events[j].time_msc) return false;
      }
      expected++;
   }
   if(expected!=cp.event_next_sequence) return false;
   return true;
}

bool CT_SystemCheckpointCopyArray(const CT_LogicalPosition &src[],CT_LogicalPosition &dst[])
{
   int n=ArraySize(src);
   if(n>CT_SYSTEM_CHECKPOINT_MAX_REGISTRY || ArrayResize(dst,n)!=n) return false;
   for(int i=0;i<n;i++) dst[i]=src[i];
   return true;
}
bool CT_SystemCheckpointCopyTickets(const CT_RegistryTicketHistory &src[],CT_RegistryTicketHistory &dst[])
{
   int n=ArraySize(src);
   if(n>CT_SYSTEM_CHECKPOINT_MAX_TICKET_HISTORY || ArrayResize(dst,n)!=n) return false;
   for(int i=0;i<n;i++) dst[i]=src[i];
   return true;
}
bool CT_SystemCheckpointCopyDeals(const CT_TrackedDeal &src[],CT_TrackedDeal &dst[])
{
   int n=ArraySize(src);
   if(n>CT_SYSTEM_CHECKPOINT_MAX_DEALS || ArrayResize(dst,n)!=n) return false;
   for(int i=0;i<n;i++) dst[i]=src[i];
   return true;
}
bool CT_SystemCheckpointCopyEvents(const CT_EventRecord &src[],CT_EventRecord &dst[])
{
   int n=ArraySize(src);
   if(n>CT_SYSTEM_CHECKPOINT_MAX_EVENTS || ArrayResize(dst,n)!=n) return false;
   for(int i=0;i<n;i++) dst[i]=src[i];
   return true;
}

bool CT_SystemCheckpointCopy(const CT_SystemCheckpoint &src,CT_SystemCheckpoint &dst)
{
   dst.schema_version=src.schema_version; dst.sequence=src.sequence;
   dst.generation=src.generation; dst.checkpoint_id=src.checkpoint_id;
   dst.symbol=src.symbol; dst.magic=src.magic; dst.account_login=src.account_login;
   dst.account_server=src.account_server; dst.account_company=src.account_company;
   dst.created_at=src.created_at; dst.controller_state=src.controller_state;
   dst.cycle_id=src.cycle_id; dst.t1=src.t1; dst.t2=src.t2; dst.t3=src.t3;
   dst.t2_evidence=src.t2_evidence; dst.role_decision_approved=src.role_decision_approved;
   dst.tracker=src.tracker; dst.rebuild=src.rebuild;
   dst.event_next_sequence=src.event_next_sequence;
   dst.event_committed_sequence=src.event_committed_sequence;
   return CT_SystemCheckpointCopyArray(src.registry,dst.registry) &&
          CT_SystemCheckpointCopyTickets(src.ticket_history,dst.ticket_history) &&
          CT_SystemCheckpointCopyDeals(src.deals,dst.deals) &&
          CT_SystemCheckpointCopyEvents(src.events,dst.events);
}
#endif
