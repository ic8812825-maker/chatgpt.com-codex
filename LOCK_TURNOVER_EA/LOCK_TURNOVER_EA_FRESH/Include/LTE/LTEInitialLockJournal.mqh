#ifndef LTE_INITIAL_LOCK_JOURNAL_MQH
#define LTE_INITIAL_LOCK_JOURNAL_MQH

#include "LTETradeTransactionBridge.mqh"

#include "LTEInitialLock.mqh"
#include "LTEOperationJournal.mqh"

// Persistent two-leg operation identity. This module journals intent only;
// it never sends or retries a broker request.
string LTE_InitialLockOperationId(const LTE_CycleIdentity &identity,
                                  const bool buy_leg)
{
   if(!identity.valid)
      return "";
   return "IL_" + identity.cycle_id + (buy_leg ? "_BUY" : "_SELL");
}

bool LTE_InitialLockReadLegStatus(const LTE_CycleIdentity &identity,
                                  const bool buy_leg,
                                  bool &found,
                                  LTE_OPERATION_STATUS &status,
                                  string &error_message)
{
   return LTE_GetLastOperationStatus(identity,
                                      LTE_InitialLockOperationId(identity, buy_leg),
                                      found, status, error_message);
}

bool LTE_InitialLockPrepareJournal(const LTE_CycleIdentity &identity,
                                   const LTE_InitialLockPlan &plan,
                                   string &error_message)
{
   error_message = "";
   if(!identity.valid || plan.status != LTE_INITIAL_LOCK_PREFLIGHT_READY)
   {
      error_message = "Both-leg journal preparation requires a valid identity and successful pair preflight.";
      return false;
   }

   bool buy_found = false;
   bool sell_found = false;
   LTE_OPERATION_STATUS buy_status = LTE_OP_PREPARED;
   LTE_OPERATION_STATUS sell_status = LTE_OP_PREPARED;

   if(!LTE_InitialLockReadLegStatus(identity, true, buy_found,
                                    buy_status, error_message) ||
      !LTE_InitialLockReadLegStatus(identity, false, sell_found,
                                    sell_status, error_message))
      return false;

   // Any prior record means this cycle's leg must be reconciled, never
   // silently prepared again. This also blocks after a crash between legs.
   if(buy_found || sell_found)
   {
      error_message = "Initial lock journal already contains a leg record; duplicate preparation is forbidden. Reconciliation required.";
      return false;
   }

   LTE_OperationRecord record;
   record.operation_id = LTE_InitialLockOperationId(identity, true);
   record.operation_type = "INITIAL_LOCK_BUY";
   record.status = LTE_OP_PREPARED;
   record.request_id = 0;
   record.order_ticket = 0;
   record.deal_ticket = 0;
   record.executed_volume = 0.0;
   record.executed_price = 0.0;
   record.server_retcode = 0;
   record.requested_volume = plan.buy_request.volume;
   record.requested_price = plan.buy_request.price;
   record.event_time = (long)TimeCurrent();

   if(!LTE_AppendOperationRecord(identity, record, false, error_message))
      return false;

   record.operation_id = LTE_InitialLockOperationId(identity, false);
   record.operation_type = "INITIAL_LOCK_SELL";
   record.requested_volume = plan.sell_request.volume;
   record.requested_price = plan.sell_request.price;
   record.event_time = (long)TimeCurrent();

   if(!LTE_AppendOperationRecord(identity, record, false, error_message))
   {
      error_message = "BUY intent was journaled but SELL intent failed; cycle requires recovery. " + error_message;
      return false;
   }

   return true;
}

bool LTE_InitialLockAppendLegStatus(const LTE_CycleIdentity &identity,
                                    const bool buy_leg,
                                    const LTE_OPERATION_STATUS next_status,
                                    const ulong request_id,
                                    const ulong order_ticket,
                                    const ulong deal_ticket,
                                    const double executed_volume,
                                    const double executed_price,
                                    const uint server_retcode,
                                    const bool reconciliation_confirmed,
                                    string &error_message)
{
   error_message = "";
   bool found = false;
   LTE_OPERATION_STATUS current = LTE_OP_PREPARED;

   if(!LTE_InitialLockReadLegStatus(identity, buy_leg, found,
                                    current, error_message))
      return false;

   if(!found)
   {
      error_message = "Cannot advance an initial-lock leg without PREPARED intent.";
      return false;
   }

   LTE_OperationRecord previous_record;
   if(!LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, buy_leg),
                                  found, previous_record, error_message))
      return false;
   if(!found)
   {
      error_message = "Initial-lock operation record disappeared during status update.";
      return false;
   }

   if(!MathIsValidNumber(executed_volume) ||
      !MathIsValidNumber(executed_price) ||
      executed_volume < 0.0 || executed_price < 0.0)
   {
      error_message = "Cumulative execution volume/price must be finite and non-negative.";
      return false;
   }

   if(executed_volume > 0.0 &&
      executed_volume + 0.00000001 < previous_record.executed_volume)
   {
      error_message = "Cumulative executed volume cannot decrease between journal events.";
      return false;
   }

   LTE_OperationRecord record;
   record.operation_id = previous_record.operation_id;
   record.operation_type = previous_record.operation_type;
   record.status = next_status;
   // Preserve the original PREPARED request parameters in every later row.
   record.requested_volume = previous_record.requested_volume;
   record.requested_price = previous_record.requested_price;
   // Zero means "not supplied by this event"; retain the last known broker ID.
   record.request_id = (request_id != 0 ? request_id : previous_record.request_id);
   record.order_ticket = (order_ticket != 0 ? order_ticket : previous_record.order_ticket);
   record.deal_ticket = (deal_ticket != 0 ? deal_ticket : previous_record.deal_ticket);
   // executed_volume is cumulative for the entire operation, not the latest fill.
   // executed_price must be the cumulative volume-weighted average price.
   record.executed_volume = (executed_volume > 0.0 ?
                             executed_volume : previous_record.executed_volume);
   record.executed_price = (executed_price > 0.0 ?
                            executed_price : previous_record.executed_price);
   record.server_retcode = (server_retcode != 0 ?
                            server_retcode : previous_record.server_retcode);
   record.event_time = (long)TimeCurrent();

   return LTE_AppendOperationRecord(identity, record,
                                    reconciliation_confirmed,
                                    error_message);
}


// Read one broker order and reconcile its outcome with the matching initial-lock leg.
// This function is observational only: it never submits or changes broker orders.
bool LTE_InitialLockReconcileBrokerOrder(const LTE_CycleIdentity &identity,
                                         const ulong order_ticket,
                                         string &error_message)
{
   error_message = "";
   if(!identity.valid || order_ticket == 0)
   {
      error_message = "Invalid identity/order ticket for initial-lock reconciliation.";
      return false;
   }

   bool active = OrderSelect(order_ticket);
   bool historical = false;
   if(!active)
      historical = HistoryOrderSelect(order_ticket);
   if(!active && !historical)
   {
      error_message = "Cannot select broker order during initial-lock reconciliation.";
      return false;
   }

   string symbol = (active ? OrderGetString(ORDER_SYMBOL) : HistoryOrderGetString(order_ticket, ORDER_SYMBOL));
   string comment = (active ? OrderGetString(ORDER_COMMENT) : HistoryOrderGetString(order_ticket, ORDER_COMMENT));
   ulong magic = (ulong)(active ? OrderGetInteger(ORDER_MAGIC) : HistoryOrderGetInteger(order_ticket, ORDER_MAGIC));
   ENUM_ORDER_STATE broker_state = (ENUM_ORDER_STATE)(active ? OrderGetInteger(ORDER_STATE) : HistoryOrderGetInteger(order_ticket, ORDER_STATE));
   if(symbol != identity.symbol || magic != identity.magic)
      return true;

   int leg = LTE_InitialLockCommentLeg(comment, identity);
   bool buy_leg = (leg > 0);

   bool found = false;
   LTE_OperationRecord previous;
   if(leg == 0)
   {
      // If the broker has stripped or rewritten the comment, recover the leg
      // only from an already-persisted exact order-ticket binding. Never infer
      // BUY/SELL from order direction alone: other cycle stages may use both.
      bool buy_found = false;
      bool sell_found = false;
      LTE_OperationRecord buy_record;
      LTE_OperationRecord sell_record;
      if(!LTE_GetLastOperationRecord(identity,
                                     LTE_InitialLockOperationId(identity, true),
                                     buy_found, buy_record, error_message))
         return false;
      if(!LTE_GetLastOperationRecord(identity,
                                     LTE_InitialLockOperationId(identity, false),
                                     sell_found, sell_record, error_message))
         return false;

      bool buy_ticket_match =
         (buy_found && buy_record.order_ticket != 0 &&
          buy_record.order_ticket == order_ticket);
      bool sell_ticket_match =
         (sell_found && sell_record.order_ticket != 0 &&
          sell_record.order_ticket == order_ticket);
      if(buy_ticket_match && sell_ticket_match)
      {
         error_message = "Broker order ticket is bound to both initial-lock legs.";
         return false;
      }
      if(buy_ticket_match)
      {
         leg = 1;
         buy_leg = true;
      }
      else if(sell_ticket_match)
      {
         leg = -1;
         buy_leg = false;
      }
      else
      {
         // A same-symbol/magic order is not automatically an initial-lock
         // order. Once the exact B/S comment is absent, only a previously
         // persisted journal ticket may attribute it to one of these legs.
         // It may be another stage of this cycle or an unrelated order using
         // the same symbol/magic, so leave it to its own lifecycle handler.
         //
         // If an initial-lock order lost its comment before its ticket could
         // be journal-bound, the PREPARED operation remains unresolved during
         // startup inspection; guessing its side here would be unsafe.
         return true;
      }
   }
   else
   {
      buy_leg = (leg > 0);
   }

   if(!LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, buy_leg),
                                  found, previous, error_message))
      return false;
   if(!found)
   {
      error_message = "Broker initial-lock order exists without a PREPARED journal record.";
      return false;
   }
   if(previous.order_ticket != 0 && previous.order_ticket != order_ticket)
   {
      error_message = "Multiple broker orders map to one initial-lock operation.";
      return false;
   }

   ENUM_ORDER_TYPE broker_type = (ENUM_ORDER_TYPE)(active ?
      OrderGetInteger(ORDER_TYPE) : HistoryOrderGetInteger(order_ticket, ORDER_TYPE));
   double broker_initial_volume = (active ?
      OrderGetDouble(ORDER_VOLUME_INITIAL) : HistoryOrderGetDouble(order_ticket, ORDER_VOLUME_INITIAL));
   if(broker_type != (buy_leg ? ORDER_TYPE_BUY : ORDER_TYPE_SELL))
   {
      error_message = "Broker order direction does not match the journaled initial-lock leg.";
      return false;
   }
   if(!MathIsValidNumber(broker_initial_volume) || broker_initial_volume <= 0.0 ||
      MathAbs(broker_initial_volume - previous.requested_volume) > 0.00000001)
   {
      error_message = "Broker order initial volume differs from the immutable PREPARED request volume.";
      return false;
   }

   LTE_InitialLockDealTotals totals;
   if(!LTE_SummarizeInitialLockOrderEntryDeals(identity, order_ticket,
                                               buy_leg, totals, error_message))
      return false;
   double executed = (buy_leg ? totals.buy_volume : totals.sell_volume);
   double weighted_price = (buy_leg ? totals.buy_volume_price : totals.sell_volume_price);
   double vwap = (executed > 0.0 ? weighted_price / executed : 0.0);
   double tolerance = 0.00000001;
   double step = SymbolInfoDouble(identity.symbol, SYMBOL_VOLUME_STEP);
   if(step > 0.0)
      tolerance = MathMax(tolerance, step * 1e-6);

   // The broker history is the source of cumulative fill volume. It may
   // advance the journal, but it must never silently erase an earlier fill.
   if(executed + tolerance < previous.executed_volume)
   {
      error_message = "Broker entry history volume is below the previously journaled cumulative execution.";
      return false;
   }
   if(executed > previous.requested_volume + tolerance)
   {
      error_message = "Broker entry deals exceed the immutable initial-lock requested volume.";
      return false;
   }

   LTE_OPERATION_STATUS mapped = LTE_OP_UNKNOWN;
   bool terminal = false;
   bool state_known = LTE_MapBrokerOrderState(broker_state, mapped, terminal);

   // Broker order evidence advances PREPARED to SENT before any later status.
   if(previous.status == LTE_OP_PREPARED)
   {
      if(!LTE_InitialLockAppendLegStatus(identity, buy_leg, LTE_OP_SENT, 0, order_ticket, 0,
                                         previous.executed_volume, previous.executed_price, 0, true, error_message))
         return false;
      if(!LTE_GetLastOperationRecord(identity, LTE_InitialLockOperationId(identity, buy_leg), found, previous, error_message))
         return false;
   }

   LTE_OPERATION_STATUS next_status = (state_known ? mapped : LTE_OP_UNKNOWN);
   if(mapped == LTE_OP_CONFIRMED && MathAbs(executed - previous.requested_volume) > tolerance)
      next_status = LTE_OP_UNKNOWN;
   if(mapped == LTE_OP_PARTIAL && (executed <= tolerance || executed + tolerance >= previous.requested_volume))
      next_status = LTE_OP_UNKNOWN;
   if(!terminal && mapped == LTE_OP_SENT && executed > tolerance)
      next_status = LTE_OP_PARTIAL;

   if(next_status == previous.status &&
      MathAbs(executed - previous.executed_volume) <= tolerance &&
      MathAbs(vwap - previous.executed_price) <= 1e-10 &&
      previous.order_ticket == order_ticket)
      return true;

   if(next_status == LTE_OP_SENT && previous.status == LTE_OP_SENT && executed <= tolerance)
      return true;

   ulong latest_deal_ticket = (buy_leg ? totals.buy_latest_deal_ticket : totals.sell_latest_deal_ticket);
   return LTE_InitialLockAppendLegStatus(identity, buy_leg, next_status, 0, order_ticket, latest_deal_ticket,
                                         executed, vwap, 0, (state_known && terminal), error_message);
}

enum LTE_INITIAL_LOCK_JOURNAL_STATE
{
   LTE_ILJ_NONE = 0,
   LTE_ILJ_PREPARED_PAIR,
   LTE_ILJ_IN_FLIGHT,
   LTE_ILJ_UNKNOWN,
   LTE_ILJ_PARTIAL,
   LTE_ILJ_BROKER_CONFIRMED,
   LTE_ILJ_BROKER_REJECTED,
   LTE_ILJ_BROKER_CANCELLED,
   LTE_ILJ_BROKER_EXPIRED,
   LTE_ILJ_TERMINAL_WITH_EXECUTION,
   LTE_ILJ_INCONSISTENT,
   LTE_ILJ_READ_ERROR
};

struct LTE_InitialLockJournalSnapshot
{
   LTE_INITIAL_LOCK_JOURNAL_STATE state;
   bool buy_found;
   bool sell_found;
   LTE_OperationRecord buy_record;
   LTE_OperationRecord sell_record;
   string explanation;
};

// Startup-only inspection. It never advances journal states and never retries
// a request. Any record from an earlier process blocks a new preparation until
// broker history and the object registry have been reconciled.
bool LTE_InitialLockLoadJournalSnapshot(
   const LTE_CycleIdentity &identity,
   LTE_InitialLockJournalSnapshot &snapshot,
   string &error_message)
{
   error_message = "";
   snapshot.state = LTE_ILJ_NONE;
   snapshot.buy_found = false;
   snapshot.sell_found = false;
   snapshot.explanation = "";

   if(!identity.valid)
   {
      snapshot.state = LTE_ILJ_READ_ERROR;
      error_message = "Cannot inspect initial-lock journal without valid cycle identity.";
      snapshot.explanation = error_message;
      return false;
   }

   if(!LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, true),
                                  snapshot.buy_found,
                                  snapshot.buy_record,
                                  error_message))
   {
      snapshot.state = LTE_ILJ_READ_ERROR;
      snapshot.explanation = error_message;
      return false;
   }

   if(!LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, false),
                                  snapshot.sell_found,
                                  snapshot.sell_record,
                                  error_message))
   {
      snapshot.state = LTE_ILJ_READ_ERROR;
      snapshot.explanation = error_message;
      return false;
   }

   if(!snapshot.buy_found && !snapshot.sell_found)
   {
      snapshot.state = LTE_ILJ_NONE;
      snapshot.explanation = "No initial-lock intent exists for this cycle.";
      return true;
   }

   if(!snapshot.buy_found || !snapshot.sell_found)
   {
      snapshot.state = LTE_ILJ_INCONSISTENT;
      snapshot.explanation = "Only one leg has a durable PREPARED record; duplicate preparation and sending are forbidden.";
      return true;
   }

   if(snapshot.buy_record.operation_type != "INITIAL_LOCK_BUY" ||
      snapshot.sell_record.operation_type != "INITIAL_LOCK_SELL" ||
      snapshot.buy_record.requested_volume <= 0.0 ||
      snapshot.sell_record.requested_volume <= 0.0)
   {
      snapshot.state = LTE_ILJ_INCONSISTENT;
      snapshot.explanation = "BUY/SELL journal identity or requested volume is inconsistent.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_UNKNOWN ||
      snapshot.sell_record.status == LTE_OP_UNKNOWN)
   {
      snapshot.state = LTE_ILJ_UNKNOWN;
      snapshot.explanation = "At least one leg has UNKNOWN outcome; mandatory broker reconciliation, no retry.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_PARTIAL ||
      snapshot.sell_record.status == LTE_OP_PARTIAL)
   {
      snapshot.state = LTE_ILJ_PARTIAL;
      snapshot.explanation = "At least one leg has partial execution; executed volume must be reconciled before handling any unfilled remainder.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_SENT ||
      snapshot.sell_record.status == LTE_OP_SENT)
   {
      snapshot.state = LTE_ILJ_IN_FLIGHT;
      snapshot.explanation = "At least one leg is SENT; broker outcome must be reconciled before any further action.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_PREPARED ||
      snapshot.sell_record.status == LTE_OP_PREPARED)
   {
      snapshot.state = LTE_ILJ_PREPARED_PAIR;
      snapshot.explanation = "PREPARED intent exists; this cycle cannot be prepared again or sent automatically.";
      return true;
   }

   // A terminal broker state does not mean that no volume was filled.
   // Preserve this distinction so a cancelled/rejected remainder cannot be
   // mistaken for a completely unexecuted initial-lock leg.
   bool buy_terminal_with_fill =
      ((snapshot.buy_record.status == LTE_OP_REJECTED ||
        snapshot.buy_record.status == LTE_OP_CANCELLED ||
        snapshot.buy_record.status == LTE_OP_EXPIRED) &&
       snapshot.buy_record.executed_volume > 0.00000001);
   bool sell_terminal_with_fill =
      ((snapshot.sell_record.status == LTE_OP_REJECTED ||
        snapshot.sell_record.status == LTE_OP_CANCELLED ||
        snapshot.sell_record.status == LTE_OP_EXPIRED) &&
       snapshot.sell_record.executed_volume > 0.00000001);
   if(buy_terminal_with_fill || sell_terminal_with_fill)
   {
      snapshot.state = LTE_ILJ_TERMINAL_WITH_EXECUTION;
      snapshot.explanation = "At least one broker order ended REJECTED/CANCELLED/EXPIRED after a partial fill; executed volume remains open exposure and requires inventory reconciliation before any further action.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_CONFIRMED &&
      snapshot.sell_record.status == LTE_OP_CONFIRMED)
   {
      snapshot.state = LTE_ILJ_BROKER_CONFIRMED;
      snapshot.explanation = "Both journal legs are terminal CONFIRMED; actual open inventory still requires broker reconciliation.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_REJECTED &&
      snapshot.sell_record.status == LTE_OP_REJECTED)
   {
      snapshot.state = LTE_ILJ_BROKER_REJECTED;
      snapshot.explanation = "Both journal legs are terminal REJECTED; cycle remains blocked pending inventory/history verification.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_CANCELLED &&
      snapshot.sell_record.status == LTE_OP_CANCELLED)
   {
      snapshot.state = LTE_ILJ_BROKER_CANCELLED;
      snapshot.explanation = "Both broker orders ended CANCELLED; historical executed volume must still be reconciled.";
      return true;
   }

   if(snapshot.buy_record.status == LTE_OP_EXPIRED &&
      snapshot.sell_record.status == LTE_OP_EXPIRED)
   {
      snapshot.state = LTE_ILJ_BROKER_EXPIRED;
      snapshot.explanation = "Both broker orders ended EXPIRED; historical executed volume must still be reconciled.";
      return true;
   }

   snapshot.state = LTE_ILJ_INCONSISTENT;
   snapshot.explanation = "BUY and SELL journal terminal outcomes differ; manual recovery required.";
   return true;
}

bool LTE_InitialLockHasUnresolvedLeg(const LTE_CycleIdentity &identity,
                                     bool &unresolved,
                                     string &error_message)
{
   unresolved = true;
   bool buy_found = false;
   bool sell_found = false;
   LTE_OPERATION_STATUS buy_status = LTE_OP_PREPARED;
   LTE_OPERATION_STATUS sell_status = LTE_OP_PREPARED;

   if(!LTE_InitialLockReadLegStatus(identity, true, buy_found,
                                    buy_status, error_message) ||
      !LTE_InitialLockReadLegStatus(identity, false, sell_found,
                                    sell_status, error_message))
      return false;

   if(!buy_found && !sell_found)
   {
      unresolved = false;
      return true;
   }

   LTE_OperationRecord buy_record;
   LTE_OperationRecord sell_record;
   if(buy_found &&
      !LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, true),
                                  buy_found, buy_record, error_message))
      return false;
   if(sell_found &&
      !LTE_GetLastOperationRecord(identity,
                                  LTE_InitialLockOperationId(identity, false),
                                  sell_found, sell_record, error_message))
      return false;

   // PARTIAL is non-terminal. A terminal rejection/cancellation/expiry with
   // nonzero executed volume is also unresolved until the resulting inventory
   // has been reconciled; terminal order state alone does not close that risk.
   bool buy_terminal = (buy_status == LTE_OP_CONFIRMED ||
                        buy_status == LTE_OP_REJECTED ||
                        buy_status == LTE_OP_CANCELLED ||
                        buy_status == LTE_OP_EXPIRED);
   bool sell_terminal = (sell_status == LTE_OP_CONFIRMED ||
                         sell_status == LTE_OP_REJECTED ||
                         sell_status == LTE_OP_CANCELLED ||
                         sell_status == LTE_OP_EXPIRED);
   unresolved =
      (buy_found && (!buy_terminal ||
                     buy_record.executed_volume > 0.00000001)) ||
      (sell_found && (!sell_terminal ||
                      sell_record.executed_volume > 0.00000001));
   return true;
}

#endif // LTE_INITIAL_LOCK_JOURNAL_MQH
