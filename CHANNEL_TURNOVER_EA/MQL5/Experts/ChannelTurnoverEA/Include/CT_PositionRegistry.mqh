#ifndef CHANNEL_TURNOVER_CT_POSITION_REGISTRY_MQH
#define CHANNEL_TURNOVER_CT_POSITION_REGISTRY_MQH
#include "CT_Types.mqh"

// Logical identity is independent from price, current PnL and mutable position ticket.
struct CT_LogicalPosition {
   string logical_id;
   int cycle_id;
   int generation;
   int origin_point;
   int open_point;
   CT_PositionRole role;
   CT_Direction direction;
   double initial_volume;
   ulong position_identifier;
   ulong current_ticket;
   bool survivor;
   bool active;
   bool identity_confirmed;
};

bool CT_RegistryValidRole(const CT_PositionRole role)
{
   return (role>CT_ROLE_UNASSIGNED && role<=CT_ROLE_SURVIVOR);
}

int CT_RegistryFindByIdentifier(const CT_LogicalPosition &items[],const ulong identifier)
{
   if(identifier==0) return -1;
   for(int i=0;i<ArraySize(items);i++)
      if(items[i].position_identifier==identifier) return i;
   return -1;
}

int CT_RegistryFindByLogicalId(const CT_LogicalPosition &items[],const string logical_id)
{
   if(logical_id=="") return -1;
   for(int i=0;i<ArraySize(items);i++)
      if(items[i].logical_id==logical_id) return i;
   return -1;
}

bool CT_RegistryAdd(CT_LogicalPosition &items[],const CT_LogicalPosition &record)
{
   if(record.logical_id=="" || record.cycle_id<0 || record.generation<0 ||
      record.origin_point<1 || record.open_point<1 || !CT_RegistryValidRole(record.role) ||
      record.direction==CT_DIRECTION_NONE || record.initial_volume<=0.0 ||
      record.position_identifier==0 || !record.identity_confirmed)
      return false;
   if(CT_RegistryFindByLogicalId(items,record.logical_id)>=0 ||
      CT_RegistryFindByIdentifier(items,record.position_identifier)>=0)
      return false;
   int n=ArraySize(items);
   if(ArrayResize(items,n+1)!=n+1) return false;
   items[n]=record;
   return true;
}

bool CT_RegistryBindTicket(CT_LogicalPosition &items[],const ulong identifier,const ulong ticket)
{
   int i=CT_RegistryFindByIdentifier(items,identifier);
   if(i<0 || ticket==0 || !items[i].active) return false;
   items[i].current_ticket=ticket;
   return true;
}

bool CT_RegistryMarkClosed(CT_LogicalPosition &items[],const ulong identifier)
{
   int i=CT_RegistryFindByIdentifier(items,identifier);
   if(i<0 || !items[i].active) return false;
   items[i].active=false;
   items[i].current_ticket=0;
   return true;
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
      items[survivor].cycle_id!=cycle_id)
      return false;
   int big_count=0,small_count=0,survivor_count=0;
   for(int i=0;i<ArraySize(items);i++)
   {
      if(!items[i].active || items[i].cycle_id!=cycle_id) continue;
      // The survivor may originate in an earlier generation and must remain eligible.
      if(items[i].survivor)
      {
         if(items[i].logical_id!=survivor_logical_id) survivor_count++;
         continue;
      }
      if(items[i].generation!=generation) continue;
      if(items[i].role==CT_ROLE_FAR_BIG_TO_CLOSE) {big_count++;close_far_big_id=items[i].logical_id;}
      if(items[i].role==CT_ROLE_NEAR_SMALL_TO_CLOSE) {small_count++;close_near_small_id=items[i].logical_id;}
   }
   if(survivor_count!=1 || big_count!=1 || small_count!=1)
   {
      close_far_big_id="";
      close_near_small_id="";
      return false;
   }
   return true;
}

#endif
