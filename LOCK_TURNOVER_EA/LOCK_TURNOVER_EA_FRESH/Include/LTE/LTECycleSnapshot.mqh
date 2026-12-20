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
         double accrued_swap = PositionGetDouble(POSITION_SWAP);
         ENUM_POSITION_TYPE side =
            (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         if(!MathIsValidNumber(volume) || !MathIsValidNumber(entry_price) ||
            !MathIsValidNumber(accrued_swap) ||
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
         snapshot.positions[snapshot.position_count].accrued_swap = accrued_swap;
         snapshot.position_count++;
         found = true;
         break;
      }
      // A registered position can be closed and remain in the append-only graph.
      // It is therefore valid for a registered identifier to have no live position.
   }

   // A live position carrying this cycle identity must never be silently
   // omitted just because its POSITION_IDENTIFIER was not registered.
   for(int p = PositionsTotal() - 1; p >= 0; p--)
   {
      ulong ticket = PositionGetTicket(p);
      if(ticket == 0)
         continue;

      string live_symbol = PositionGetString(POSITION_SYMBOL);
      ulong live_magic = (ulong)PositionGetInteger(POSITION_MAGIC);
      string live_comment = PositionGetString(POSITION_COMMENT);
      if(!LTE_IdentityMatches(identity, live_symbol, live_magic, live_comment))
         continue;

      ulong live_id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(!LTE_CycleSnapshotHasObject(entries, entry_count,
                                     LTE_OBJECT_POSITION, live_id))
      {
         error_message = "A live position matches the cycle identity but is absent from the object registry: " +
                         (string)ticket;
         return false;
      }
   }

   snapshot.verified = true;
   return true;
}

bool LTE_BuildBrokerLadderState(const string symbol,
                                const LTE_CycleLadderSnapshot &snapshot,
                                const double estimated_close_cost_per_lot,
                                LTE_LadderState &state,
                                string &error_message)
{
   error_message = "";
   ZeroMemory(state);

   if(!snapshot.verified || snapshot.position_count <= 0 ||
      ArraySize(snapshot.positions) < snapshot.position_count)
   {
      error_message = "A verified non-empty cycle position snapshot is required.";
      return false;
   }
   if(!MathIsValidNumber(estimated_close_cost_per_lot) ||
      estimated_close_cost_per_lot < 0.0)
   {
      error_message = "Estimated close cost per lot must be a finite non-negative value.";
      return false;
   }

   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double tick_size = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   double tick_profit = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   double tick_loss = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);

   if(!MathIsValidNumber(point) || !MathIsValidNumber(tick_size) ||
      !MathIsValidNumber(tick_profit) || !MathIsValidNumber(tick_loss) ||
      !MathIsValidNumber(bid) || !MathIsValidNumber(ask) ||
      point <= 0.0 || tick_size <= 0.0 ||
      tick_profit <= 0.0 || tick_loss <= 0.0 ||
      bid <= 0.0 || ask < bid)
   {
      error_message = "Broker point, tick values, tick size or quotes are invalid.";
      return false;
   }

   state.realized_net = snapshot.realized_net;
   state.current_price = (bid + ask) * 0.5;
   state.spread_price = ask - bid;
   state.point_size = point;
   state.buy_money_per_point_profit = tick_profit * point / tick_size;
   state.buy_money_per_point_loss = tick_loss * point / tick_size;
   state.sell_money_per_point_profit = tick_profit * point / tick_size;
   state.sell_money_per_point_loss = tick_loss * point / tick_size;
   state.estimated_close_cost_per_lot = estimated_close_cost_per_lot;

   if(!MathIsValidNumber(state.current_price) ||
      !MathIsValidNumber(state.spread_price) || state.spread_price<0.0 ||
      !MathIsValidNumber(state.buy_money_per_point_profit) ||
      !MathIsValidNumber(state.buy_money_per_point_loss) ||
      state.buy_money_per_point_profit <= 0.0 ||
      state.buy_money_per_point_loss <= 0.0)
   {
      error_message = "Broker money-per-point conversion is invalid.";
      return false;
   }
   return true;
}


// Values the live basket at executable liquidation sides: BUY closes at Bid,
// SELL closes at Ask. This is separate from the midpoint scenario model.
bool LTE_EvaluateBrokerLiquidation(const string symbol,
                                   const LTE_CycleLadderSnapshot &snapshot,
                                   const LTE_LadderState &state,
                                   double &floating_gross,
                                   double &estimated_close_cost,
                                   double &net_cycle_result,
                                   string &error_message)
{
   floating_gross = 0.0;
   estimated_close_cost = 0.0;
   net_cycle_result = 0.0;
   error_message = "";

   if(!snapshot.verified || snapshot.position_count <= 0 ||
      ArraySize(snapshot.positions) < snapshot.position_count)
   {
      error_message = "Verified non-empty snapshot required for liquidation valuation.";
      return false;
   }

   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   if(!MathIsValidNumber(bid) || !MathIsValidNumber(ask) ||
      bid <= 0.0 || ask < bid)
   {
      error_message = "Executable Bid/Ask quotes are invalid.";
      return false;
   }

   double total_volume = 0.0;
   for(int i = 0; i < snapshot.position_count; i++)
   {
      const LTE_LadderPosition position = snapshot.positions[i];
      // The ladder valuation applies half-spread internally to obtain
      // Bid for BUY liquidation and Ask for SELL liquidation.
      double executable_mid = (bid + ask) * 0.5;
      double result = 0.0;\n       if(!LTE_LadderTryPositionResultAtPrice(position, executable_mid, state, result))\n       {\n          error_message = \"OrderCalcProfit failed for a live cycle position.\";\n          return false;\n       }
      if(!MathIsValidNumber(result))
      {
         error_message = "Position liquidation result is not finite.";
         return false;
      }
      floating_gross += result;
      total_volume += position.volume;
   }

   estimated_close_cost = total_volume * state.estimated_close_cost_per_lot;
   net_cycle_result = state.realized_net + floating_gross - estimated_close_cost;
   if(!MathIsValidNumber(net_cycle_result) ||
      !MathIsValidNumber(estimated_close_cost))
   {
      error_message = "Liquidation valuation overflowed or became invalid.";
      return false;
   }
   return true;
}

#endif // LTE_CYCLE_SNAPSHOT_MQH
