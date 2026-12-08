#ifndef CHANNEL_TURNOVER_CT_HISTORY_RECONCILER_MQH
#define CHANNEL_TURNOVER_CT_HISTORY_RECONCILER_MQH
#include "CT_PositionRegistry.mqh"

// Reconstructs lifecycle volume from server deals for each persisted POSITION_IDENTIFIER.
// It never invents logical_id, cycle, generation or role. Missing/foreign/ambiguous
// evidence is a conflict and must leave the controller in ERROR_RECOVERY.
bool CT_HistoryReconcileRegistry(const string symbol,const long magic,
                                 CT_LogicalPosition &logical[],
                                 const CT_PositionRecord &server_positions[],
                                 CT_RegistryTicketHistory &ticket_history[],
                                 CT_RegistryConflict &conflicts[],
                                 bool &changed,const double volume_tolerance)
{
   changed=false;
   ArrayResize(conflicts,0);
   if(symbol=="" || !MathIsValidNumber(volume_tolerance) || volume_tolerance<0.0)
      return false;

   // Registry identities must be unique before querying history.
   for(int i=0;i<ArraySize(logical);i++)
   {
      if(logical[i].logical_id=="" ||
         logical[i].position_identifier==0 || !logical[i].identity_confirmed ||
         logical[i].origin_order_ticket==0 || logical[i].origin_deal_ticket==0 ||
         logical[i].direction==CT_DIRECTION_NONE || !CT_RegistryValidRole(logical[i].role))
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_UNCONFIRMED_IDENTITY,
            logical[i].logical_id,logical[i].position_identifier,logical[i].current_ticket,
            logical[i].current_volume,0.0,"Logical identity or origin references are incomplete");
         continue;
      }
      for(int j=i+1;j<ArraySize(logical);j++)
      {
         if(logical[i].logical_id==logical[j].logical_id ||
            logical[i].position_identifier==logical[j].position_identifier)
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_DUPLICATE_LOGICAL_IDENTIFIER,
               logical[i].logical_id,logical[i].position_identifier,0,0,0,
               "Duplicate logical_id or POSITION_IDENTIFIER before history reconciliation");
      }
   }
   if(ArraySize(conflicts)>0) return false;

   for(int i=0;i<ArraySize(logical);i++)
   {
      ulong position_id=logical[i].position_identifier;
      if(!HistorySelectByPosition(position_id))
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_UNAVAILABLE,
            logical[i].logical_id,position_id,logical[i].current_ticket,
            logical[i].current_volume,0.0,"HistorySelectByPosition failed; no reconstruction is safe");
         continue;
      }

      int deals_total=HistoryDealsTotal();
      double opened_volume=0.0,closed_volume=0.0,origin_order_volume=0.0;
      bool origin_deal_found=false;
      ulong seen_deals[];
      bool record_failed=false;
      for(int d=0;d<deals_total;d++)
      {
         ulong deal_ticket=HistoryDealGetTicket(d);
         if(deal_ticket==0)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_UNAVAILABLE,
               logical[i].logical_id,position_id,0,0,0,"History returned an invalid deal ticket");
            record_failed=true;
            break;
         }
         bool duplicate=false;
         for(int k=0;k<ArraySize(seen_deals);k++)
            if(seen_deals[k]==deal_ticket) duplicate=true;
         if(duplicate)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_DUPLICATE_DEAL_TICKET,
               logical[i].logical_id,position_id,0,0,0,"Duplicate DEAL_TICKET in selected history");
            record_failed=true;
            break;
         }
         int sn=ArraySize(seen_deals);
         if(ArrayResize(seen_deals,sn+1)!=sn+1)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_UNAVAILABLE,
               logical[i].logical_id,position_id,0,0,0,"Cannot allocate deal deduplication set");
            record_failed=true;
            break;
         }
         seen_deals[sn]=deal_ticket;

         ulong deal_position=(ulong)HistoryDealGetInteger(deal_ticket,DEAL_POSITION_ID);
         ulong order_ticket=(ulong)HistoryDealGetInteger(deal_ticket,DEAL_ORDER);
         if(deal_position!=position_id || order_ticket==0)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_ORIGIN_MISMATCH,
               logical[i].logical_id,position_id,0,0,0,
               "Selected position history contains a deal with a different position ID or missing order link");
            record_failed=true;
            break;
         }
         string deal_symbol=HistoryDealGetString(deal_ticket,DEAL_SYMBOL);
         long deal_magic=HistoryDealGetInteger(deal_ticket,DEAL_MAGIC);
         if(deal_symbol!=symbol || deal_magic!=magic)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_OWNERSHIP_MISMATCH,
               logical[i].logical_id,position_id,0,0,0,
               "A deal in the position lifecycle has another symbol or magic; manual/foreign intervention is unresolved");
            record_failed=true;
            break;
         }

         double volume=HistoryDealGetDouble(deal_ticket,DEAL_VOLUME);
         if(!MathIsValidNumber(volume) || volume<=0.0)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_VOLUME_INVALID,
               logical[i].logical_id,position_id,0,0,volume,"Deal volume is invalid");
            record_failed=true;
            break;
         }
         ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal_ticket,DEAL_TYPE);
         ENUM_DEAL_ENTRY deal_entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal_ticket,DEAL_ENTRY);
         bool is_buy=(deal_type==DEAL_TYPE_BUY);
         bool is_sell=(deal_type==DEAL_TYPE_SELL);
         if(!is_buy && !is_sell)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_VOLUME_INVALID,
               logical[i].logical_id,position_id,0,0,volume,
               "Non-market or cancelled deal type is not accepted as position volume evidence");
            record_failed=true;
            break;
         }

         if(deal_ticket==logical[i].origin_deal_ticket)
         {
            origin_deal_found=true;
            if(order_ticket!=logical[i].origin_order_ticket ||
               deal_entry!=DEAL_ENTRY_IN ||
               (logical[i].direction==CT_DIRECTION_BUY && !is_buy) ||
               (logical[i].direction==CT_DIRECTION_SELL && !is_sell))
            {
               CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_ORIGIN_MISMATCH,
                  logical[i].logical_id,position_id,0,0,volume,
                  "origin_deal_ticket does not prove the persisted origin order and direction");
               record_failed=true;
               break;
            }
         }

         if(order_ticket==logical[i].origin_order_ticket && deal_entry==DEAL_ENTRY_IN)
            origin_order_volume+=volume;

         if(deal_entry==DEAL_ENTRY_IN)
         {
            if((logical[i].direction==CT_DIRECTION_BUY && !is_buy) ||
               (logical[i].direction==CT_DIRECTION_SELL && !is_sell))
            {
               CT_RegistryAddConflict(conflicts,CT_REGISTRY_DIRECTION_MISMATCH,
                  logical[i].logical_id,position_id,0,0,volume,
                  "An entry deal reverses the persisted logical position direction");
               record_failed=true;
               break;
            }
            opened_volume+=volume;
         }
         else if(deal_entry==DEAL_ENTRY_OUT || deal_entry==DEAL_ENTRY_OUT_BY)
         {
            if((logical[i].direction==CT_DIRECTION_BUY && !is_sell) ||
               (logical[i].direction==CT_DIRECTION_SELL && !is_buy))
            {
               CT_RegistryAddConflict(conflicts,CT_REGISTRY_DIRECTION_MISMATCH,
                  logical[i].logical_id,position_id,0,0,volume,
                  "An exit deal side does not oppose the persisted position direction");
               record_failed=true;
               break;
            }
            closed_volume+=volume;
         }
         else
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_REVERSAL_UNSUPPORTED,
               logical[i].logical_id,position_id,0,0,volume,
               "DEAL_ENTRY_INOUT reversal cannot be safely assigned to this logical lifecycle");
            record_failed=true;
            break;
         }
      }
      if(record_failed) continue;

      if(!origin_deal_found)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_ORIGIN_MISMATCH,
            logical[i].logical_id,position_id,0,0,0.0,"Persisted origin deal is absent from position history");
         continue;
      }

      // The persisted initial volume is the executed volume of the origin order,
      // including all of its partial fills, not its requested order volume.
      if(MathAbs(origin_order_volume-logical[i].initial_volume)>volume_tolerance)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_VOLUME_INVALID,
            logical[i].logical_id,position_id,logical[i].current_ticket,
            logical[i].initial_volume,origin_order_volume,
            "Executed fills of origin order differ from persisted initial_volume");
         continue;
      }

      if(!HistoryOrderSelect(logical[i].origin_order_ticket))
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_ORIGIN_MISMATCH,
            logical[i].logical_id,position_id,0,0,0.0,"Origin order is absent from order history");
         continue;
      }
      ulong order_position=(ulong)HistoryOrderGetInteger(logical[i].origin_order_ticket,ORDER_POSITION_ID);
      long order_magic=HistoryOrderGetInteger(logical[i].origin_order_ticket,ORDER_MAGIC);
      string order_symbol=HistoryOrderGetString(logical[i].origin_order_ticket,ORDER_SYMBOL);
      if(order_position!=position_id || order_magic!=magic || order_symbol!=symbol)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_ORIGIN_MISMATCH,
            logical[i].logical_id,position_id,0,0,0.0,
            "Origin order does not map to the persisted position identifier, symbol and magic");
         continue;
      }

      double remaining=opened_volume-closed_volume;
      if(!MathIsValidNumber(remaining) || remaining < -volume_tolerance)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_HISTORY_VOLUME_INVALID,
            logical[i].logical_id,position_id,logical[i].current_ticket,
            opened_volume,closed_volume,"History produces a negative remaining position volume");
         continue;
      }
      if(MathAbs(remaining)<=volume_tolerance) remaining=0.0;

      int server_matches=0,server_index=-1;
      for(int p=0;p<ArraySize(server_positions);p++)
         if(server_positions[p].identifier==position_id)
         { server_matches++; server_index=p; }

      if(remaining==0.0)
      {
         if(server_matches!=0)
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_UNKNOWN_SERVER_POSITION,
               logical[i].logical_id,position_id,server_positions[server_index].ticket,
               0.0,server_positions[server_index].volume,
               "History proves zero remaining volume but a live server position exists");
            continue;
         }
         bool was_active=logical[i].active;
         if(was_active && !CT_RegistryMarkClosed(logical,position_id))
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_INVALID_RECORD,
               logical[i].logical_id,position_id,logical[i].current_ticket,
               logical[i].current_volume,0.0,"Could not mark fully closed logical record");
            continue;
         }
         if(was_active) changed=true;
         continue;
      }

      if(!logical[i].active || server_matches!=1)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_MISSING_SERVER_POSITION,
            logical[i].logical_id,position_id,logical[i].current_ticket,
            remaining,(server_matches==1 ? server_positions[server_index].volume : 0.0),
            "Positive history volume does not map to exactly one active server position");
         continue;
      }
      if(server_positions[server_index].symbol!=symbol ||
         server_positions[server_index].magic!=magic ||
         server_positions[server_index].direction!=logical[i].direction ||
         MathAbs(server_positions[server_index].volume-remaining)>volume_tolerance)
      {
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_VOLUME_MISMATCH,
            logical[i].logical_id,position_id,server_positions[server_index].ticket,
            remaining,server_positions[server_index].volume,
            "History-derived volume/direction/ownership differs from the current server snapshot");
         continue;
      }
      if(MathAbs(logical[i].current_volume-remaining)>volume_tolerance)
      { logical[i].current_volume=remaining; changed=true; }
      if(logical[i].current_ticket!=server_positions[server_index].ticket)
      {
         if(!CT_RegistryBindTicket(logical,position_id,server_positions[server_index].ticket,ticket_history))
         {
            CT_RegistryAddConflict(conflicts,CT_REGISTRY_INVALID_RECORD,
               logical[i].logical_id,position_id,server_positions[server_index].ticket,
               remaining,server_positions[server_index].volume,"Could not persist mutable ticket transition");
            continue;
         }
         changed=true;
      }
      if(logical[i].last_reconciled_at==0) { logical[i].last_reconciled_at=TimeCurrent(); changed=true; }
   }

   // No live same-symbol/magic position may be left without exactly one logical record.
   for(int p=0;p<ArraySize(server_positions);p++)
   {
      int matches=0;
      for(int i=0;i<ArraySize(logical);i++)
         if(logical[i].active && logical[i].position_identifier==server_positions[p].identifier)
            matches++;
      if(matches!=1)
         CT_RegistryAddConflict(conflicts,CT_REGISTRY_UNKNOWN_SERVER_POSITION,"",
            server_positions[p].identifier,server_positions[p].ticket,0.0,
            server_positions[p].volume,
            "Live server position has no unique active logical record");
   }
   return (ArraySize(conflicts)==0);
}
#endif
