#ifndef LTE_INITIAL_LOCK_MQH
#define LTE_INITIAL_LOCK_MQH

#include "LTETradeExecutor.mqh"
#include "LTEInventory.mqh"
#include "LTEObjectRegistry.mqh"

enum LTE_INITIAL_LOCK_STATUS
{
   LTE_INITIAL_LOCK_UNPREPARED = 0,
   LTE_INITIAL_LOCK_PREFLIGHT_READY,
   LTE_INITIAL_LOCK_WAITING_FOR_BUY_AND_SELL,
   LTE_INITIAL_LOCK_BUY_ONLY,
   LTE_INITIAL_LOCK_SELL_ONLY,
   LTE_INITIAL_LOCK_BOTH_INCOMPLETE,
   LTE_INITIAL_LOCK_CONFIRMED,
   LTE_INITIAL_LOCK_BLOCKED,
   LTE_INITIAL_LOCK_RECOVERY
};

struct LTE_InitialLockPlan
{
   LTE_INITIAL_LOCK_STATUS status;
   MqlTradeRequest buy_request;
   MqlTradeRequest sell_request;
   LTE_TradePreflight buy_preflight;
   LTE_TradePreflight sell_preflight;
   double combined_required_margin;
   double free_margin_at_preflight;
   long   quote_time_msc;
   string last_error;
};

void LTE_ResetInitialLockPlan(LTE_InitialLockPlan &plan)
{
   plan.status = LTE_INITIAL_LOCK_UNPREPARED;
   ZeroMemory(plan.buy_request);
   ZeroMemory(plan.sell_request);
   plan.buy_preflight.valid = false;
   plan.buy_preflight.required_margin = 0.0;
   plan.buy_preflight.free_margin = 0.0;
   plan.buy_preflight.check_retcode = 0;
   plan.buy_preflight.check_comment = "";
   plan.sell_preflight.valid = false;
   plan.sell_preflight.required_margin = 0.0;
   plan.sell_preflight.free_margin = 0.0;
   plan.sell_preflight.check_retcode = 0;
   plan.sell_preflight.check_comment = "";
   plan.combined_required_margin = 0.0;
   plan.free_margin_at_preflight = 0.0;
   plan.quote_time_msc = 0;
   plan.last_error = "";
}

bool LTE_SelectSupportedFilling(const string symbol,
                                ENUM_ORDER_TYPE_FILLING &filling,
                                string &error_message)
{
   error_message = "";
   long flags = 0;
   long execution_mode = 0;

   if(!SymbolInfoInteger(symbol, SYMBOL_FILLING_MODE, flags) ||
      !SymbolInfoInteger(symbol, SYMBOL_TRADE_EXEMODE, execution_mode))
   {
      error_message = "Cannot read symbol filling/execution capabilities.";
      return false;
   }

   if(execution_mode != SYMBOL_TRADE_EXECUTION_MARKET)
   {
      filling = ORDER_FILLING_RETURN;
      return true;
   }

   if((flags & SYMBOL_FILLING_FOK) != 0)
   {
      filling = ORDER_FILLING_FOK;
      return true;
   }

   if((flags & SYMBOL_FILLING_IOC) != 0)
   {
      filling = ORDER_FILLING_IOC;
      return true;
   }

   error_message = "Market Execution symbol has no supported FOK/IOC filling mode.";
   return false;
}

// Builds and checks both opening legs as one logical plan. It does not send
// either request. Combined margin is conservatively estimated as the sum of
// both independent OrderCalcMargin results; broker-specific hedge offsets are
// intentionally not assumed.
bool LTE_PrepareInitialLock(const LTE_CycleIdentity &identity,
                            const double buy_volume,
                            const double sell_volume,
                            const ulong deviation_points,
                            LTE_InitialLockPlan &plan,
                            string &error_message)
{
   LTE_ResetInitialLockPlan(plan);
   error_message = "";

   if(!identity.valid || buy_volume <= 0.0 || sell_volume <= 0.0)
   {
      error_message = "Initial lock requires valid identity and positive BUY/SELL volumes.";
      plan.last_error = error_message;
      return false;
   }

   if(!LTE_ExecutionAuthorizationApproved())
   {
      // Preflight is permitted; this function never calls the sender.
   }

   ENUM_ORDER_TYPE_FILLING filling;
   if(!LTE_SelectSupportedFilling(identity.symbol, filling, error_message))
   {
      plan.last_error = error_message;
      return false;
   }

   MqlTick before_tick;
   if(!SymbolInfoTick(identity.symbol, before_tick) ||
      before_tick.bid <= 0.0 || before_tick.ask <= 0.0 ||
      before_tick.ask < before_tick.bid || before_tick.time_msc <= 0)
   {
      error_message = "Cannot obtain a valid quote before preparing both lock legs.";
      plan.last_error = error_message;
      return false;
   }

   if(!LTE_BuildMarketRequest(identity, true, buy_volume,
                              deviation_points, filling,
                              plan.buy_request, error_message))
   {
      plan.last_error = "BUY request build failed: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   if(!LTE_BuildMarketRequest(identity, false, sell_volume,
                              deviation_points, filling,
                              plan.sell_request, error_message))
   {
      plan.last_error = "SELL request build failed: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   // Give the two initial-lock legs durable, distinct broker-comment tokens.
   // These tags are identification only; no request is submitted here.
   plan.buy_request.comment = LTE_InitialLockLegComment(identity, true);
   plan.sell_request.comment = LTE_InitialLockLegComment(identity, false);
   if(plan.buy_request.comment == "" || plan.sell_request.comment == "")
   {
      error_message = "Cannot assign stable BUY/SELL initial-lock comment tags.";
      plan.last_error = error_message;
      return false;
   }

   MqlTick after_tick;
   if(!SymbolInfoTick(identity.symbol, after_tick) ||
      after_tick.bid <= 0.0 || after_tick.ask <= 0.0 ||
      after_tick.ask < after_tick.bid || after_tick.time_msc <= 0)
   {
      error_message = "Cannot obtain a valid quote after preparing both lock legs.";
      plan.last_error = error_message;
      return false;
   }

   if(before_tick.time_msc != after_tick.time_msc ||
      before_tick.bid != after_tick.bid ||
      before_tick.ask != after_tick.ask ||
      plan.buy_request.price != before_tick.ask ||
      plan.sell_request.price != before_tick.bid)
   {
      error_message = "Quote changed while preparing lock legs; discard and rebuild the pair.";
      plan.last_error = error_message;
      return false;
   }

   plan.quote_time_msc = before_tick.time_msc;

   if(!LTE_PreflightMarketRequest(plan.buy_request,
                                  plan.buy_preflight,
                                  error_message))
   {
      plan.last_error = "BUY preflight failed: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   if(!LTE_PreflightMarketRequest(plan.sell_request,
                                  plan.sell_preflight,
                                  error_message))
   {
      plan.last_error = "SELL preflight failed: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   plan.combined_required_margin =
      plan.buy_preflight.required_margin +
      plan.sell_preflight.required_margin;

   plan.free_margin_at_preflight =
      MathMin(plan.buy_preflight.free_margin,
              plan.sell_preflight.free_margin);

   if(!MathIsValidNumber(plan.combined_required_margin) ||
      plan.combined_required_margin <= 0.0 ||
      !MathIsValidNumber(plan.free_margin_at_preflight) ||
      plan.free_margin_at_preflight <= plan.combined_required_margin)
   {
      error_message = "Combined conservative margin check failed for the two-leg lock.";
      plan.last_error = error_message;
      return false;
   }

   plan.status = LTE_INITIAL_LOCK_PREFLIGHT_READY;
   return true;
}

// Authoritative open-position reconciliation by stable POSITION_IDENTIFIER.
// It refuses to infer a complete lock from comments or from a successful request.
// The registry must have a complete ORDER->DEAL->POSITION graph first.
bool LTE_VerifyInitialLockRegistry(const LTE_CycleIdentity &identity,
                                   const double expected_buy_volume,
                                   const double expected_sell_volume,
                                   LTE_InitialLockPlan &plan,
                                   double &observed_buy_volume,
                                   double &observed_sell_volume,
                                   int &observed_buy_positions,
                                   int &observed_sell_positions,
                                   string &error_message)
{
   error_message = "";
   observed_buy_volume = 0.0;
   observed_sell_volume = 0.0;
   observed_buy_positions = 0;
   observed_sell_positions = 0;

   if(!identity.valid ||
      !MathIsValidNumber(expected_buy_volume) ||
      !MathIsValidNumber(expected_sell_volume) ||
      expected_buy_volume <= 0.0 ||
      expected_sell_volume <= 0.0)
   {
      error_message = "Registry reconciliation requires valid identity and expected volumes.";
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = error_message;
      return false;
   }

   // A BUY+SELL lock requires two independently maintained positions.
   // Netting accounts merge opposite-side exposure and cannot prove that
   // both initial-lock legs remain open as separate inventory.
   long margin_mode = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   if(margin_mode != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
   {
      error_message = "Initial-lock inventory cannot be confirmed: account is not in RETAIL_HEDGING mode.";
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = error_message;
      return false;
   }

   LTE_OperationRecord buy_leg_record;
   LTE_OperationRecord sell_leg_record;
   bool buy_leg_found = false;
   bool sell_leg_found = false;
   if(!LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, true),
                                  buy_leg_found, buy_leg_record, error_message) ||
      !LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, false),
                                  sell_leg_found, sell_leg_record, error_message))
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Cannot read immutable initial-lock order bindings: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   if(!buy_leg_found || !sell_leg_found ||
      buy_leg_record.operation_id != "IL_" + identity.cycle_id + "_BUY" ||
      sell_leg_record.operation_id != "IL_" + identity.cycle_id + "_SELL" ||
      buy_leg_record.operation_type != "INITIAL_LOCK_BUY" ||
      sell_leg_record.operation_type != "INITIAL_LOCK_SELL" ||
      buy_leg_record.order_ticket == 0 || sell_leg_record.order_ticket == 0 ||
      buy_leg_record.order_ticket == sell_leg_record.order_ticket)
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Both distinct broker order tickets must be bound to correctly typed BUY/SELL initial-lock journal legs.";
      error_message = plan.last_error;
      return false;
   }

   double request_tolerance = 0.00000001;
   if(!MathIsValidNumber(buy_leg_record.requested_volume) ||
      !MathIsValidNumber(sell_leg_record.requested_volume) ||
      !MathIsValidNumber(buy_leg_record.executed_volume) ||
      !MathIsValidNumber(sell_leg_record.executed_volume) ||
      buy_leg_record.requested_volume <= 0.0 ||
      sell_leg_record.requested_volume <= 0.0 ||
      buy_leg_record.executed_volume < 0.0 ||
      sell_leg_record.executed_volume < 0.0)
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Initial-lock journal contains non-finite or non-positive request/execution volumes.";
      error_message = plan.last_error;
      return false;
   }

   if(MathAbs(buy_leg_record.requested_volume - expected_buy_volume) > request_tolerance ||
      MathAbs(sell_leg_record.requested_volume - expected_sell_volume) > request_tolerance)
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Expected inventory volumes differ from immutable PREPARED BUY/SELL journal volumes.";
      error_message = plan.last_error;
      return false;
   }

   if(buy_leg_record.executed_volume > buy_leg_record.requested_volume + request_tolerance ||
      sell_leg_record.executed_volume > sell_leg_record.requested_volume + request_tolerance)
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Journaled cumulative execution exceeds the immutable initial-lock request volumes.";
      error_message = plan.last_error;
      return false;
   }

   LTE_ObjectRegistryEntry entries[];
   int entry_count = 0;
   int unresolved_order_links = 0;
   int unresolved_position_links = 0;

   if(!LTE_ObjectRegistryLoadCycle(identity, entries, entry_count,
                                   unresolved_order_links,
                                   unresolved_position_links,
                                   error_message))
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Object registry load failed: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   if(unresolved_order_links != 0 || unresolved_position_links != 0)
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Object registry graph is incomplete; broker positions cannot be trusted.";
      error_message = plan.last_error;
      return false;
   }

   LTE_MarketSnapshot market;
   if(!LTE_LoadMarketSnapshot(identity.symbol, market, error_message))
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Cannot load volume tolerance: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;

      ulong position_identifier =
         (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(position_identifier == 0)
         continue;

      bool registered = false;
      bool linked_to_buy_order = false;
      bool linked_to_sell_order = false;
      for(int j = 0; j < entry_count; j++)
      {
         if(entries[j].object_type == LTE_OBJECT_POSITION &&
            entries[j].object_id == position_identifier &&
            entries[j].cycle_id == identity.cycle_id &&
            entries[j].symbol == identity.symbol &&
            entries[j].magic == identity.magic)
            registered = true;

         // Keep the two opening legs separate all the way through the
         // DEAL_ORDER -> DEAL_POSITION_ID relationship. A position linked
         // to both initial orders is an ownership/direction conflict.
         if(entries[j].object_type != LTE_OBJECT_DEAL ||
            entries[j].related_position_id != position_identifier)
            continue;

         if(entries[j].related_order_id == buy_leg_record.order_ticket)
            linked_to_buy_order = true;
         if(entries[j].related_order_id == sell_leg_record.order_ticket)
            linked_to_sell_order = true;
      }

      if(!registered || (!linked_to_buy_order && !linked_to_sell_order))
         continue;

      if(linked_to_buy_order && linked_to_sell_order)
      {
         plan.status = LTE_INITIAL_LOCK_RECOVERY;
         plan.last_error = "One position identifier is linked to both initial-lock order tickets.";
         error_message = plan.last_error;
         return false;
      }

      if(PositionGetString(POSITION_SYMBOL) != identity.symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC) != identity.magic)
      {
         plan.status = LTE_INITIAL_LOCK_RECOVERY;
         plan.last_error = "Registered position identifier resolves to a different symbol or Magic.";
         error_message = plan.last_error;
         return false;
      }

      double volume = PositionGetDouble(POSITION_VOLUME);
      if(volume <= 0.0)
         continue;

      ENUM_POSITION_TYPE type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(linked_to_buy_order)
      {
         if(type != POSITION_TYPE_BUY)
         {
            plan.status = LTE_INITIAL_LOCK_RECOVERY;
            plan.last_error = "BUY initial-lock order resolves to a non-BUY open position.";
            error_message = plan.last_error;
            return false;
         }
         observed_buy_volume += volume;
         observed_buy_positions++;
      }
      else if(linked_to_sell_order)
      {
         if(type != POSITION_TYPE_SELL)
         {
            plan.status = LTE_INITIAL_LOCK_RECOVERY;
            plan.last_error = "SELL initial-lock order resolves to a non-SELL open position.";
            error_message = plan.last_error;
            return false;
         }
         observed_sell_volume += volume;
         observed_sell_positions++;
      }
      else
      {
         plan.status = LTE_INITIAL_LOCK_RECOVERY;
         plan.last_error = "Initial-lock position has no unambiguous BUY/SELL order binding.";
         error_message = plan.last_error;
         return false;
      }
   }

   double tolerance = MathMax(1e-8, market.volume_step * 1e-6);
   bool buy_journal_execution_complete =
      (MathAbs(buy_leg_record.executed_volume - expected_buy_volume) <= tolerance);
   bool sell_journal_execution_complete =
      (MathAbs(sell_leg_record.executed_volume - expected_sell_volume) <= tolerance);
   bool buy_complete =
      (MathAbs(observed_buy_volume - expected_buy_volume) <= tolerance &&
       buy_journal_execution_complete);
   bool sell_complete =
      (MathAbs(observed_sell_volume - expected_sell_volume) <= tolerance &&
       sell_journal_execution_complete);
   bool buy_present = (observed_buy_volume > tolerance);
   bool sell_present = (observed_sell_volume > tolerance);

   if(buy_complete && sell_complete &&
      observed_buy_positions > 0 && observed_sell_positions > 0)
   {
      plan.status = LTE_INITIAL_LOCK_CONFIRMED;
      plan.last_error = "";
      return true;
   }

   if(buy_present && !sell_present)
      plan.status = LTE_INITIAL_LOCK_BUY_ONLY;
   else if(!buy_present && sell_present)
      plan.status = LTE_INITIAL_LOCK_SELL_ONLY;
   else if(buy_present || sell_present)
      plan.status = LTE_INITIAL_LOCK_BOTH_INCOMPLETE;
   else
      plan.status = LTE_INITIAL_LOCK_WAITING_FOR_BUY_AND_SELL;

   plan.last_error =
      "Registry reconciliation incomplete: BUY=" +
      DoubleToString(observed_buy_volume, 8) +
      ", SELL=" + DoubleToString(observed_sell_volume, 8) +
      "; journal BUY fills=" + DoubleToString(buy_leg_record.executed_volume, 8) +
      "/" + DoubleToString(buy_leg_record.requested_volume, 8) +
      "; journal SELL fills=" + DoubleToString(sell_leg_record.executed_volume, 8) +
      "/" + DoubleToString(sell_leg_record.requested_volume, 8) +
      ". No automatic duplicate order is permitted.";
   error_message = plan.last_error;
   return false;
}

// Confirmation is based on observed open inventory, never on a successful
// request/preflight. This is still a provisional comment-identity snapshot;
// the authoritative registry/history reconciliation must be connected before
// any future execution authorization.
bool LTE_VerifyInitialLockInventory(const LTE_CycleIdentity &identity,
                                    const double expected_buy_volume,
                                    const double expected_sell_volume,
                                    LTE_InitialLockPlan &plan,
                                    LTE_InventorySnapshot &inventory,
                                    string &error_message)
{
   error_message = "";

   if(plan.status != LTE_INITIAL_LOCK_PREFLIGHT_READY &&
      plan.status != LTE_INITIAL_LOCK_WAITING_FOR_BUY_AND_SELL)
   {
      error_message = "Initial lock plan is not in a verifiable state.";
      plan.last_error = error_message;
      return false;
   }

   if(!LTE_LoadInventory(identity, (datetime)identity.created_time,
                         TimeCurrent(), inventory, error_message))
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Inventory read failed: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   LTE_MarketSnapshot market;
   if(!LTE_LoadMarketSnapshot(identity.symbol, market, error_message))
   {
      plan.status = LTE_INITIAL_LOCK_RECOVERY;
      plan.last_error = "Cannot load volume tolerance: " + error_message;
      error_message = plan.last_error;
      return false;
   }

   double tolerance = MathMax(1e-8, market.volume_step * 1e-6);
   bool buy_ok = (MathAbs(inventory.buy_volume - expected_buy_volume) <= tolerance);
   bool sell_ok = (MathAbs(inventory.sell_volume - expected_sell_volume) <= tolerance);

   if(inventory.pending_orders != 0 ||
      inventory.buy_positions <= 0 ||
      inventory.sell_positions <= 0 ||
      !buy_ok || !sell_ok)
   {
      plan.status = LTE_INITIAL_LOCK_WAITING_FOR_BUY_AND_SELL;
      plan.last_error =
         "Initial lock not confirmed: observed BUY=" +
         DoubleToString(inventory.buy_volume, 8) +
         ", SELL=" + DoubleToString(inventory.sell_volume, 8) +
         ", pending=" + IntegerToString(inventory.pending_orders) + ".";
      error_message = plan.last_error;
      return false;
   }

   plan.status = LTE_INITIAL_LOCK_CONFIRMED;
   plan.last_error = "";
   return true;
}

#endif // LTE_INITIAL_LOCK_MQH
