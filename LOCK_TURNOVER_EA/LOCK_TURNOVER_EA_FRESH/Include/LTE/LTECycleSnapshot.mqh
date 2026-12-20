#ifndef LTE_CYCLE_SNAPSHOT_MQH
#define LTE_CYCLE_SNAPSHOT_MQH

#include "LTEObjectRegistry.mqh"
#include "LTEAdaptiveLadder.mqh"

// Strict read-only bridge from the cycle object registry to the adaptive
// basket model. It never infers cycle ownership from Symbol + Magic alone.
struct LTE_CycleLadderSnapshot
{
   LTE_LadderPosition positions[];
   int position_count;
   double realized_net;
   int registered_deals;
   int registered_positions;
   bool verified;
};

void LTE_ResetCycleLadderSnapshot(LTE_CycleLadderSnapshot &snapshot)
{
   ArrayResize(snapshot.positions, 0);
   snapshot.position_count = 0;
   snapshot.realized_net = 0.0;
   snapshot.registered_deals = 0;
   snapshot.registered_positions = 0;
   snapshot.verified = false;
}

bool LTE_CycleSnapshotHasObject(const LTE_ObjectRegistryEntry &entries[],
                                const int entry_count,
                                const LTE_OBJECT_TYPE type,
                                const ulong object_id)
{
   for(int i = 0; i < entry_count; i++)
      if(entries[i].object_type == type && entries[i].object_id == object_id)
         return true;
   return false;
}

bool LTE_LoadVerifiedCycleLadderSnapshot(
   const LTE_CycleIdentity &identity,
   LTE_CycleLadderSnapshot &snapshot,
   string &error_message)
{
   LTE_ResetCycleLadderSnapshot(snapshot);
   error_message = "";

   if(!identity.valid || identity.symbol == "" || identity.magic == 0)
   {
      error_message = "Adaptive snapshot requires a valid Cycle ID, Symbol and Magic.";
      return false;
   }

   LTE_ObjectRegistryEntry entries[];
   int entry_count = 0;
   bool graph_complete = false;
   int unresolved_links = 0;
   if(!LTE_ObjectRegistryLoadCycle(identity, entries, entry_count,
                                   graph_complete, unresolved_links,
                                   error_message))
   {
      error_message = "Cannot load verified cycle object graph: " + error_message;
      return false;
   }
   if(!graph_complete || unresolved_links != 0)
   {
      error_message = "Cycle object graph is incomplete; adaptive snapshot is blocked.";
      return false;
   }

   // Every registered market deal must still be addressable in broker history.
   // Financial result is summed by exact registered DEAL ticket, never by
   // account balance or by a broad Symbol + Magic filter.
   datetime history_to = TimeCurrent();
   if(history_to <= 0 || !HistorySelect((datetime)0, history_to))
   {
      error_message = "Cannot select broker history for the verified cycle ledger.";
      return false;
   }

   for(int i = 0; i < entry_count; i++)
   {
      if(entries[i].object_type != LTE_OBJECT_DEAL)
         continue;

      ulong deal_ticket = entries[i].object_id;
      if(deal_ticket == 0 || !HistoryDealSelect(deal_ticket))
      {
         error_message = "Registered cycle DEAL is missing from broker history: " +
                         (string)deal_ticket;
         return false;
      }

      if(HistoryDealGetString(deal_ticket, DEAL_SYMBOL) != identity.symbol ||
         (ulong)HistoryDealGetInteger(deal_ticket, DEAL_MAGIC) != identity.magic ||
         (ulong)HistoryDealGetInteger(deal_ticket, DEAL_ORDER) != entries[i].related_order_id ||
         (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID) != entries[i].related_position_id)
      {
         error_message = "Registered DEAL metadata no longer matches its cycle registry links: " +
                         (string)deal_ticket;
         return false;
      }

      snapshot.realized_net +=
         HistoryDealGetDouble(deal_ticket, DEAL_PROFIT) +
         HistoryDealGetDouble(deal_ticket, DEAL_COMMISSION) +
         HistoryDealGetDouble(deal_ticket, DEAL_SWAP) +
         HistoryDealGetDouble(deal_ticket, DEAL_FEE);
      snapshot.registered_deals++;
   }

   // Resolve currently open positions exclusively by stable POSITION_IDENTIFIER.
   for(int i = 0; i < entry_count; i++)
   {
      if(entries[i].object_type != LTE_OBJECT_POSITION)
         continue;

      ulong position_id = entries[i].object_id;
      if(position_id == 0)
      {
         error_message = "Cycle registry contains a zero POSITION_IDENTIFIER.";
         return false;
      }
      snapshot.registered_positions++;

      bool found = false;
      for(int p = PositionsTotal() - 1; p >= 0; p--)
      {
         ulong ticket = PositionGetTicket(p);
         if(ticket == 0)
            continue;

         ulong live_id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
         if(live_id != position_id)
            continue;

         if(PositionGetString(POSITION_SYMBOL) != identity.symbol ||
            (ulong)PositionGetInteger(POSITION_MAGIC) != identity.magic)
         {
            error_message = "Registered POSITION_IDENTIFIER resolves to a different Symbol or Magic.";
            return false;
         }

         double volume = PositionGetDouble(POSITION_VOLUME);
         double entry_price = PositionGetDouble(POSITION_PRICE_OPEN);
         ENUM_POSITION_TYPE side =
            (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         if(!MathIsValidNumber(volume) || !MathIsValidNumber(entry_price) ||
            volume <= 0.0 || entry_price <= 0.0 ||
            (side != POSITION_TYPE_BUY && side != POSITION_TYPE_SELL))
         {
            error_message = "Registered open position has invalid side, volume or entry price.";
            return false;
         }

         for(int k = 0; k < snapshot.position_count; k++)
         {
            if(snapshot.positions[k].position_identifier == live_id)
            {
               error_message = "Duplicate live POSITION_IDENTIFIER in adaptive snapshot.";
               return false;
            }
         }

         if(ArrayResize(snapshot.positions, snapshot.position_count + 1) !=
            snapshot.position_count + 1)
         {
            error_message = "Cannot allocate adaptive position snapshot.";
            return false;
         }

         snapshot.positions[snapshot.position_count].position_ticket = ticket;
         snapshot.positions[snapshot.position_count].position_identifier = live_id;
         snapshot.positions[snapshot.position_count].side = side;
         snapshot.positions[snapshot.position_count].volume = volume;
         snapshot.positions[snapshot.position_count].entry_price = entry_price;
         snapshot.position_count++;
         found = true;
         break;
      }
      // A registered position can be closed and remain in the append-only graph.
      // It is therefore valid for a registered identifier to have no live position.
   }

   snapshot.verified = true;
   return true;
}

#endif // LTE_CYCLE_SNAPSHOT_MQH
