#ifndef CHANNEL_TURNOVER_CT_POSITION_REGISTRY_MQH
#define CHANNEL_TURNOVER_CT_POSITION_REGISTRY_MQH
#include "CT_Types.mqh"

// A logical record is created only after the broker identity has been proven.
// POSITION_IDENTIFIER is the stable link; POSITION_TICKET is mutable.
struct CT_LogicalPosition {
   string logical_id;
   int cycle_id;
   int generation;
   int origin_point;
   int open_point;
   CT_PositionRole role;
   CT_Direction direction;
   double initial_volume;
   double current_volume;
   ulong position_identifier;
   ulong current_ticket;
   ulong origin_order_ticket;
   ulong origin_deal_ticket;
   datetime created_at;
   datetime last_reconciled_at;
   bool survivor;
   bool active;
   bool identity_confirmed;
};

enum CT_RegistryConflictKind {
   CT_REGISTRY_CONFLICT_NONE=0,
   CT_REGISTRY_UNKNOWN_SERVER_POSITION,
   CT_REGISTRY_MISSING_SERVER_POSITION,
   CT_REGISTRY_DUPLICATE_SERVER_IDENTIFIER,
   CT_REGISTRY_DUPLICATE_LOGICAL_IDENTIFIER,
   CT_REGISTRY_DIRECTION_MISMATCH,
   CT_REGISTRY_VOLUME_MISMATCH,
   CT_REGISTRY_UNCONFIRMED_IDENTITY,
   CT_REGISTRY_INVALID_RECORD,
   CT_REGISTRY_HISTORY_UNAVAILABLE,
   CT_REGISTRY_HISTORY_OWNERSHIP_MISMATCH,
   CT_REGISTRY_HISTORY_ORIGIN_MISMATCH,
   CT_REGISTRY_HISTORY_VOLUME_INVALID,
   CT_REGISTRY_HISTORY_REVERSAL_UNSUPPORTED,
   CT_REGISTRY_DUPLICATE_DEAL_TICKET
};

struct CT_RegistryConflict {
   CT_RegistryConflictKind kind;
   string logical_id;
   ulong position_identifier;
   ulong server_ticket;
   double expected_volume;
   double actual_volume;
   string detail;
};

struct CT_RegistryTicketHistory {
   string logical_id;
   ulong position_identifier;
   ulong previous_ticket;
   ulong current_ticket;
   datetime observed_at;
};

bool CT_RegistryValidRole(const CT_PositionRole role)
{
   return (role>CT_ROLE_UNASSIGNED && role<=CT_ROLE_SURVIVOR);
}

int CT_RegistryFindByIdentifier(const CT_LogicalPosition &items[],const ulong identifier)
{
   if(identifier==0) return -1;
   int found=-1;
   for(int i=0;i<ArraySize(items);i++)
      if(items[i].position_identifier==identifier)
      {
         if(found>=0) return -2; // duplicate logical mapping is itself ambiguous
         found=i;
      }
   return found;
}

int CT_RegistryFindByLogicalId(const CT_LogicalPosition &items[],const string logical_id)
{
   if(logical_id=="") return -1;
   int found=-1;
   for(int i=0;i<ArraySize(items);i++)
      if(items[i].logical_id==logical_id)
      {
         if(found>=0) return -2;
         found=i;
      }
   return found;
}

bool CT_RegistryAdd(CT_LogicalPosition &items[],const CT_LogicalPosition &record)
{
   if(record.logical_id=="" || record.cycle_id<0 || record.generation<0 ||
      record.origin_point<1 || record.open_point<1 || !CT_RegistryValidRole(record.role) ||
      record.direction==CT_DIRECTION_NONE || !MathIsValidNumber(record.initial_volume) ||
      record.initial_volume<=0.0 || !MathIsValidNumber(record.current_volume) ||
      record.current_volume<=0.0 || record.position_identifier==0 ||
      record.current_ticket==0 || !record.identity_confirmed)
      return false;
   if(CT_RegistryFindByLogicalId(items,record.logical_id)!=-1 ||
      CT_RegistryFindByIdentifier(items,record.position_identifier)!=-1)
      return false;
   int n=ArraySize(items);
   if(ArrayResize(items,n+1)!=n+1) return false;
   items[n]=record;
   return true;
}

bool CT_RegistryBindTicket(CT_LogicalPosition &items[],const ulong identifier,const ulong ticket,
                          CT_RegistryTicketHistory &history[])
{
   int i=CT_RegistryFindByIdentifier(items,identifier);
   if(i<0 || ticket==0 || !items[i].active || !items[i].identity_confirmed) return false;
   if(items[i].current_ticket==ticket) return true;
   int n=ArraySize(history);
   if(ArrayResize(history,n+1)!=n+1) return false;
   history[n].logical_id=items[i].logical_id;
   history[n].position_identifier=identifier;
   history[n].previous_ticket=items[i].current_ticket;
   history[n].current_ticket=ticket;
   history[n].observed_at=TimeCurrent();
   items[i].current_ticket=ticket;
   return true;
}

bool CT_RegistryMarkClosed(CT_LogicalPosition &items[],const ulong identifier)
{
   int i=CT_RegistryFindByIdentifier(items,identifier);
   if(i<0 || !items[i].active) return false;
   items[i].active=false;
   items[i].current_ticket=0;
   items[i].current_volume=0.0;
   items[i].last_reconciled_at=TimeCurrent();
   return true;
}

void CT_RegistryAddConflict(CT_RegistryConflict &conflicts[],const CT_RegistryConflictKind kind,
                            const string logical_id,const ulong identifier,const ulong ticket,
                            const double expected_volume,const double actual_volume,const string detail)
{
   int n=ArraySize(conflicts);
   if(ArrayResize(conflicts,n+1)!=n+1) return;
   conflicts[n].kind=kind;
   conflicts[n].logical_id=logical_id;
   conflicts[n].position_identifier=identifier;
   conflicts[n].server_ticket=ticket;
   conflicts[n].expected_volume=expected_volume;
   conflicts[n].actual_volume=actual_volume;
   conflicts[n].detail=detail;
}

// Bidirectional reconciliation. This function never assigns a role.
// It only confirms identity links, updates a proven mutable ticket, and reports conflicts.
bool CT_RegistryReconcileSnapshot(CT_LogicalPosition &logical[],
                                 const CT_PositionRecord &server_positions[],
                                 CT_RegistryTicketHistory &ticket_history[],
                                 CT_RegistryConflict &conflicts[],
                                 const double volume_tolerance)
{
   ArrayResize(conflicts,0);
   if(!MathIsValidNumber(volume_tolerance) || volume_tolerance<0.0) return false;

   // First validate registry uniqueness and record integrity.
   for(int i=0;i<ArraySize(logical);i++)
   {
      if(logical[i].logical_id=="" || logical[i].position_identifier==0 ||
         !logical[i].identity_confirmed || !CT_RegistryValidRole(logical[i].role))
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_INVALID_RECORD,logical[i].logical_id,
                                logical[i].position_identifier,logical[i].current_ticket,
                                logical[i].current_volume,0.0,"Invalid or unconfirmed logical record");
         continue;
      }
      for(int j=i+1;j<ArraySize(logical);j++)
      {
         if(logical[i].logical_id==logical[j].logical_id)
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_DUPLICATE_LOGICAL_IDENTIFIER,
                                   logical[i].logical_id,logical[i].position_identifier,0,0,0,
                                   "logical_id is not unique");
         if(logical[i].position_identifier==logical[j].position_identifier)
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_DUPLICATE_LOGICAL_IDENTIFIER,
                                   logical[i].logical_id,logical[i].position_identifier,0,0,0,
                                   "POSITION_IDENTIFIER maps to multiple logical records");
      }
   }

   // Detect duplicate server identifiers before matching anything.
   for(int p=0;p<ArraySize(server_positions);p++)
   {
      ulong id=server_positions[p].identifier;
      if(id==0)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_UNCONFIRMED_IDENTITY,"",0,
                                server_positions[p].ticket,0,server_positions[p].volume,
                                "Server position has no POSITION_IDENTIFIER");
         continue;
      }
      for(int q=p+1;q<ArraySize(server_positions);q++)
         if(server_positions[q].identifier==id)
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_DUPLICATE_SERVER_IDENTIFIER,"",
                                   id,server_positions[p].ticket,0,0,
                                   "Duplicate POSITION_IDENTIFIER in server snapshot");
   }

   // Every server position must map to exactly one logical record.
   for(int p=0;p<ArraySize(server_positions);p++)
   {
      int i=CT_RegistryFindByIdentifier(logical,server_positions[p].identifier);
      if(i==-2) continue;
      if(i<0)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_UNKNOWN_SERVER_POSITION,"",
                                server_positions[p].identifier,server_positions[p].ticket,
                                0.0,server_positions[p].volume,
                                "Live position has no proven logical identity");
         continue;
      }
      if(!logical[i].active)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_UNKNOWN_SERVER_POSITION,logical[i].logical_id,
                                server_positions[p].identifier,server_positions[p].ticket,
                                0.0,server_positions[p].volume,
                                "Closed logical record is present in live book");
         continue;
      }
      if(logical[i].direction!=server_positions[p].direction)
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_DIRECTION_MISMATCH,logical[i].logical_id,
                                server_positions[p].identifier,server_positions[p].ticket,
                                logical[i].current_volume,server_positions[p].volume,
                                "Position direction differs from proven logical record");
      if(MathAbs(logical[i].current_volume-server_positions[p].volume)>volume_tolerance)
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_VOLUME_MISMATCH,logical[i].logical_id,
                                server_positions[p].identifier,server_positions[p].ticket,
                                logical[i].current_volume,server_positions[p].volume,
                                "Position volume differs; partial close/fill history must be reconciled");
      if(logical[i].current_ticket!=server_positions[p].ticket)
      {
         if(!CT_RegistryBindTicket(logical,server_positions[p].identifier,
                                   server_positions[p].ticket,ticket_history))
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_INVALID_RECORD,logical[i].logical_id,
                                   server_positions[p].identifier,server_positions[p].ticket,
                                   logical[i].current_volume,server_positions[p].volume,
                                   "Could not append ticket-change history");
      }
      if(logical[i].last_reconciled_at==0) logical[i].last_reconciled_at=TimeCurrent();
   }

   // Every active logical position must exist in the live server book.
   for(int i=0;i<ArraySize(logical);i++)
   {
      if(!logical[i].active) continue;
      int matches=0;
      for(int p=0;p<ArraySize(server_positions);p++)
         if(server_positions[p].identifier==logical[i].position_identifier) matches++;
      if(matches==0)
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_MISSING_SERVER_POSITION,logical[i].logical_id,
                                logical[i].position_identifier,logical[i].current_ticket,
                                logical[i].current_volume,0.0,
                                "Active logical position is absent from live book; deal history required");
      else if(matches>1)
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_DUPLICATE_SERVER_IDENTIFIER,
                                logical[i].logical_id,logical[i].position_identifier,0,
                                logical[i].current_volume,0.0,
                                "Logical position maps to more than one live position");
   }
   return (ArraySize(conflicts)==0);
}

// The survivor is selected by explicit logical identity, never by distance or PnL.
bool CT_RegistryResolveRoles(const CT_LogicalPosition &items[],const int cycle_id,
                             const int generation,const string survivor_logical_id,
                             string &close_far_big_id,string &close_near_small_id)
{
   close_far_big_id="";
   close_near_small_id="";
   int survivor=CT_RegistryFindByLogicalId(items,survivor_logical_id);
   if(survivor<0 || !items[survivor].active || !items[survivor].survivor ||
      !items[survivor].identity_confirmed || items[survivor].cycle_id!=cycle_id)
      return false;
   int big_count=0,small_count=0,survivor_count=0,active_cycle_count=0;
   bool invalid_survivor_role=false;
   for(int i=0;i<ArraySize(items);i++)
   {
      if(!items[i].active || items[i].cycle_id!=cycle_id) continue;
      active_cycle_count++;
      if(items[i].survivor)
      {
         survivor_count++;
         if(items[i].role!=CT_ROLE_SURVIVOR) invalid_survivor_role=true;
         continue;
      }
      if(items[i].generation!=generation) continue;
      if(items[i].role==CT_ROLE_FAR_BIG_TO_CLOSE) {big_count++;close_far_big_id=items[i].logical_id;}
      if(items[i].role==CT_ROLE_NEAR_SMALL_TO_CLOSE) {small_count++;close_near_small_id=items[i].logical_id;}
   }
   if(active_cycle_count!=3 || survivor_count!=1 || invalid_survivor_role ||
      big_count!=1 || small_count!=1)
   {
      close_far_big_id="";
      close_near_small_id="";
      return false;
   }
   return true;
}
#endif
