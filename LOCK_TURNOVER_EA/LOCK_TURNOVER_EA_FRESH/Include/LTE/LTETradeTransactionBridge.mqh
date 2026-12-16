#ifndef LTE_TRADE_TRANSACTION_BRIDGE_MQH
#define LTE_TRADE_TRANSACTION_BRIDGE_MQH

#include "LTEObjectRegistry.mqh"
#include "LTEOperationJournal.mqh"

// Translate the broker's final/current order state without confusing a
// partially filled order with a full fill or a zero-execution rejection.
// The caller must still reconcile deal history before treating this as the
// operation's final executed-volume result.
bool LTE_MapBrokerOrderState(const ENUM_ORDER_STATE broker_state,
                             LTE_OPERATION_STATUS &operation_status,
                             bool &is_terminal)
{
   is_terminal = false;
   switch(broker_state)
   {
      case ORDER_STATE_STARTED:
      case ORDER_STATE_PLACED:
         operation_status = LTE_OP_SENT;
         return true;

      case ORDER_STATE_PARTIAL:
         operation_status = LTE_OP_PARTIAL;
         return true;

      case ORDER_STATE_FILLED:
         operation_status = LTE_OP_CONFIRMED;
         is_terminal = true;
         return true;

      case ORDER_STATE_CANCELED:
         operation_status = LTE_OP_CANCELLED;
         is_terminal = true;
         return true;

      case ORDER_STATE_REJECTED:
         operation_status = LTE_OP_REJECTED;
         is_terminal = true;
         return true;

      case ORDER_STATE_EXPIRED:
         operation_status = LTE_OP_EXPIRED;
         is_terminal = true;
         return true;

      default:
         operation_status = LTE_OP_UNKNOWN;
         return false;
   }
}

// Captures broker-assigned identifiers after a real BUY/SELL deal appears.
// This bridge is observational: it never submits, modifies or closes trades.
// A deal is registered only when its deal/order comment explicitly carries
// this configured Cycle ID. Missing/conflicting ownership fails closed.

bool LTE_IsOtherCycleComment(const string comment,
                             const LTE_CycleIdentity &identity)
{
   if(StringFind(comment, "LTE:") != 0)
      return false;
   return (comment != LTE_CycleCommentPrefix(identity) &&
           StringFind(comment, LTE_CycleCommentPrefix(identity)) != 0);
}

bool LTE_CaptureTradeOrder(const ulong order_ticket,
                           const LTE_CycleIdentity &identity,
                           bool &captured,
                           string &error_message)
{
   captured = false;
   error_message = "";

   if(!identity.valid || order_ticket == 0)
   {
      error_message = "Trade transaction bridge received invalid identity/order ticket.";
      return false;
   }

   // An ORDER_ADD notification should refer to an active order. If the
   // terminal has already moved it to history, use the historical record.
   bool active_order = OrderSelect(order_ticket);
   if(!active_order && !HistoryOrderSelect(order_ticket))
   {
      error_message = "Cannot select broker order " + (string)order_ticket + ".";
      return false;
   }

   string symbol = "";
   string comment = "";
   ulong magic = 0;
   long setup_time_msc = 0;

   if(active_order)
   {
      symbol = OrderGetString(ORDER_SYMBOL);
      comment = OrderGetString(ORDER_COMMENT);
      magic = (ulong)OrderGetInteger(ORDER_MAGIC);
      setup_time_msc = OrderGetInteger(ORDER_TIME_SETUP_MSC);
   }
   else
   {
      symbol = HistoryOrderGetString(order_ticket, ORDER_SYMBOL);
      comment = HistoryOrderGetString(order_ticket, ORDER_COMMENT);
      magic = (ulong)HistoryOrderGetInteger(order_ticket, ORDER_MAGIC);
      setup_time_msc = HistoryOrderGetInteger(order_ticket, ORDER_TIME_SETUP_MSC);
   }

   if(symbol != identity.symbol || magic != identity.magic)
      return true;

   if(LTE_IsOtherCycleComment(comment, identity))
   {
      error_message = "Order carries a conflicting LTE Cycle ID.";
      return false;
   }

   if(StringFind(comment, LTE_CycleCommentPrefix(identity)) != 0)
      return true;

   if(setup_time_msc <= 0)
   {
      error_message = "Order setup timestamp is unavailable; order registration blocked.";
      return false;
   }

   if(!LTE_ObjectRegistryRegister(identity,
                                  LTE_OBJECT_ORDER,
                                  order_ticket,
                                  0, 0, 0,
                                  LTE_OBJECT_SOURCE_TRANSACTION,
                                  setup_time_msc,
                                  error_message))
   {
      error_message = "ORDER registration failed: " + error_message;
      return false;
   }

   captured = true;
   return true;
}

bool LTE_CaptureTradeDeal(const ulong deal_ticket,
                          const LTE_CycleIdentity &identity,
                          bool &captured,
                          string &error_message)
{
   captured = false;
   error_message = "";

   if(!identity.valid || deal_ticket == 0)
   {
      error_message = "Trade transaction bridge received invalid identity/deal ticket.";
      return false;
   }

   if(!HistoryDealSelect(deal_ticket))
   {
      error_message = "Cannot select broker deal from history. Deal=" +
                      (string)deal_ticket +
                      "; Error=" + IntegerToString(GetLastError());
      return false;
   }

   string deal_symbol = HistoryDealGetString(deal_ticket, DEAL_SYMBOL);
   ulong deal_magic = (ulong)HistoryDealGetInteger(deal_ticket, DEAL_MAGIC);
   string deal_comment = HistoryDealGetString(deal_ticket, DEAL_COMMENT);
   ENUM_DEAL_TYPE deal_type =
      (ENUM_DEAL_TYPE)HistoryDealGetInteger(deal_ticket, DEAL_TYPE);

   // Ignore balance, credit, commission-only and other non-market deals.
   if(deal_type != DEAL_TYPE_BUY && deal_type != DEAL_TYPE_SELL)
      return true;

   ulong order_ticket =
      (ulong)HistoryDealGetInteger(deal_ticket, DEAL_ORDER);
   ulong position_id =
      (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
   long event_time_msc =
      HistoryDealGetInteger(deal_ticket, DEAL_TIME_MSC);

   if(order_ticket == 0 || position_id == 0 || event_time_msc <= 0)
   {
      error_message = "Market deal is missing ORDER, POSITION_IDENTIFIER or broker event time.";
      return false;
   }

   // A partially filled order can remain active when its first deal
   // arrives; support both active and historical originating orders.
   bool active_order = OrderSelect(order_ticket);
   if(!active_order && !HistoryOrderSelect(order_ticket))
   {
      error_message = "Cannot select originating order for deal " +
                      (string)deal_ticket + ".";
      return false;
   }

   string order_symbol = "";
   ulong order_magic = 0;
   string order_comment = "";

   if(active_order)
   {
      order_symbol = OrderGetString(ORDER_SYMBOL);
      order_magic = (ulong)OrderGetInteger(ORDER_MAGIC);
      order_comment = OrderGetString(ORDER_COMMENT);
   }
   else
   {
      order_symbol = HistoryOrderGetString(order_ticket, ORDER_SYMBOL);
      order_magic = (ulong)HistoryOrderGetInteger(order_ticket, ORDER_MAGIC);
      order_comment = HistoryOrderGetString(order_ticket, ORDER_COMMENT);
   }

   if(deal_symbol != identity.symbol || order_symbol != identity.symbol ||
      deal_magic != identity.magic || order_magic != identity.magic)
      return true;

   string prefix = LTE_CycleCommentPrefix(identity);
   bool deal_owned =
      (StringFind(deal_comment, prefix) == 0);
   bool order_owned =
      (StringFind(order_comment, prefix) == 0);

   if(LTE_IsOtherCycleComment(deal_comment, identity) ||
      LTE_IsOtherCycleComment(order_comment, identity))
   {
      error_message = "Deal/order carries a conflicting LTE Cycle ID.";
      return false;
   }

   if(!deal_owned && !order_owned)
   {
      // A broker may rewrite both comments after the initial order was
      // journal-bound. In that case the exact originating order ticket is
      // sufficient ownership evidence; do not broaden matching by direction,
      // symbol or magic alone.
      bool buy_journal_found = false;
      bool sell_journal_found = false;
      LTE_OperationRecord buy_journal_record;
      LTE_OperationRecord sell_journal_record;
      string buy_operation_id = "IL_" + identity.cycle_id + "_BUY";
      string sell_operation_id = "IL_" + identity.cycle_id + "_SELL";

      if(!LTE_GetLastOperationRecord(identity, buy_operation_id,
                                     buy_journal_found, buy_journal_record,
                                     error_message))
         return false;
      if(!LTE_GetLastOperationRecord(identity, sell_operation_id,
                                     sell_journal_found, sell_journal_record,
                                     error_message))
         return false;

      bool buy_ticket_match =
         (buy_journal_found && buy_journal_record.order_ticket != 0 &&
          buy_journal_record.order_ticket == order_ticket);
      bool sell_ticket_match =
         (sell_journal_found && sell_journal_record.order_ticket != 0 &&
          sell_journal_record.order_ticket == order_ticket);
      if(buy_ticket_match && sell_ticket_match)
      {
         error_message = "Deal source order ticket is bound to both initial-lock journal legs.";
         return false;
      }
      order_owned = (buy_ticket_match || sell_ticket_match);
   }

   if(!deal_owned && !order_owned)
      return true;

   // Persist dependencies before the DEAL edge. Register is idempotent for
   // identical typed IDs/links and rejects conflicting ownership.
   if(!LTE_ObjectRegistryRegister(identity,
                                  LTE_OBJECT_ORDER,
                                  order_ticket,
                                  0, 0, 0,
                                  LTE_OBJECT_SOURCE_TRANSACTION,
                                  event_time_msc,
                                  error_message))
   {
      error_message = "ORDER registration failed: " + error_message;
      return false;
   }

   if(!LTE_ObjectRegistryRegister(identity,
                                  LTE_OBJECT_POSITION,
                                  position_id,
                                  0, 0, 0,
                                  LTE_OBJECT_SOURCE_TRANSACTION,
                                  event_time_msc,
                                  error_message))
   {
      error_message = "POSITION_IDENTIFIER registration failed: " + error_message;
      return false;
   }

   if(!LTE_ObjectRegistryRegister(identity,
                                  LTE_OBJECT_DEAL,
                                  deal_ticket,
                                  order_ticket,
                                  0,
                                  position_id,
                                  LTE_OBJECT_SOURCE_TRANSACTION,
                                  event_time_msc,
                                  error_message))
   {
      error_message = "DEAL registration failed: " + error_message;
      return false;
   }

   captured = true;
   return true;
}


// Rebuild the cycle's broker-object index after EA restart.
// History is selected across the account's available range because the
// cycle creation timestamp is not yet persisted independently. Only objects
// with exact Symbol + Magic + LTE:<CycleId>: ownership are registered.
// This routine is read-only with respect to the broker; it never trades.
bool LTE_BackfillTradeHistory(const LTE_CycleIdentity &identity,
                              int &orders_registered,
                              int &deals_registered,
                              string &error_message)
{
   orders_registered = 0;
   deals_registered = 0;
   error_message = "";

   if(!identity.valid)
   {
      error_message = "History backfill requires a valid cycle identity.";
      return false;
   }

   datetime to_time = TimeCurrent();
   if(to_time <= 0)
   {
      error_message = "Broker/server time unavailable for history backfill.";
      return false;
   }

   ResetLastError();
   if(!HistorySelect((datetime)0, to_time))
   {
      error_message = "HistorySelect failed during cycle backfill. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   // Register historical orders first so DEAL -> ORDER links can resolve.
   int history_orders = HistoryOrdersTotal();
   ulong history_order_tickets[];
   if(ArrayResize(history_order_tickets, history_orders) != history_orders)
   {
      error_message = "Cannot allocate historical order ticket snapshot.";
      return false;
   }
   for(int i = 0; i < history_orders; i++)
   {
      history_order_tickets[i] = HistoryOrderGetTicket(i);
      if(history_order_tickets[i] == 0)
      {
         error_message = "Cannot read historical order ticket during backfill.";
         return false;
      }
   }

   for(int i = 0; i < history_orders; i++)
   {
      ulong ticket = history_order_tickets[i];
      bool captured = false;
      string capture_error = "";
      if(!LTE_CaptureTradeOrder(ticket, identity, captured, capture_error))
      {
         error_message = "Historical ORDER backfill failed for ticket " +
                         (string)ticket + ": " + capture_error;
         return false;
      }
      if(captured) orders_registered++;
   }

   // Also index currently active orders; they may not yet be in history.
   int active_orders = OrdersTotal();
   for(int i = 0; i < active_orders; i++)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0)
      {
         error_message = "Cannot read active order ticket during backfill.";
         return false;
      }

      bool captured = false;
      string capture_error = "";
      if(!LTE_CaptureTradeOrder(ticket, identity, captured, capture_error))
      {
         error_message = "Active ORDER backfill failed for ticket " +
                         (string)ticket + ": " + capture_error;
         return false;
      }
      if(captured) orders_registered++;
   }

   // Deals are processed only after their source orders have been indexed.
   int history_deals = HistoryDealsTotal();
   ulong history_deal_tickets[];
   if(ArrayResize(history_deal_tickets, history_deals) != history_deals)
   {
      error_message = "Cannot allocate historical deal ticket snapshot.";
      return false;
   }
   for(int i = 0; i < history_deals; i++)
   {
      history_deal_tickets[i] = HistoryDealGetTicket(i);
      if(history_deal_tickets[i] == 0)
      {
         error_message = "Cannot read historical deal ticket during backfill.";
         return false;
      }
   }

   for(int i = 0; i < history_deals; i++)
   {
      ulong ticket = history_deal_tickets[i];
      bool captured = false;
      string capture_error = "";
      if(!LTE_CaptureTradeDeal(ticket, identity, captured, capture_error))
      {
         error_message = "Historical DEAL backfill failed for ticket " +
                         (string)ticket + ": " + capture_error;
         return false;
      }
      if(captured) deals_registered++;
   }

   return true;
}

struct LTE_InitialLockDealTotals
{
   double buy_volume;
   double sell_volume;
   double buy_volume_price;
   double sell_volume_price;
   int buy_deal_count;
   int sell_deal_count;
   ulong buy_latest_deal_ticket;
   ulong sell_latest_deal_ticket;
   long buy_latest_deal_time_msc;
   long sell_latest_deal_time_msc;
};

bool LTE_SummarizeInitialLockEntryDeals(
   const LTE_CycleIdentity &identity,
   LTE_InitialLockDealTotals &totals,
   string &error_message)
{
   totals.buy_volume = 0.0;
   totals.sell_volume = 0.0;
   totals.buy_volume_price = 0.0;
   totals.sell_volume_price = 0.0;
   totals.buy_deal_count = 0;
   totals.sell_deal_count = 0;
   totals.buy_latest_deal_ticket = 0;
   totals.sell_latest_deal_ticket = 0;
   totals.buy_latest_deal_time_msc = 0;
   totals.sell_latest_deal_time_msc = 0;
   error_message = "";

   if(!identity.valid)
   {
      error_message = "Initial-lock deal summary requires valid cycle identity.";
      return false;
   }

   datetime to_time = TimeCurrent();
   if(to_time <= 0 || !HistorySelect((datetime)0, to_time))
   {
      error_message = "Cannot select broker history for initial-lock deal summary. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   int total = HistoryDealsTotal();
   ulong tickets[];
   if(ArrayResize(tickets, total) != total)
   {
      error_message = "Cannot allocate initial-lock deal ticket snapshot.";
      return false;
   }

   for(int i = 0; i < total; i++)
   {
      tickets[i] = HistoryDealGetTicket(i);
      if(tickets[i] == 0)
      {
         error_message = "Cannot snapshot a broker deal ticket.";
         return false;
      }
   }

   for(int i = 0; i < total; i++)
   {
      ulong deal = tickets[i];
      if(!HistoryDealSelect(deal))
      {
         error_message = "Cannot select deal " + (string)deal +
                         " during initial-lock summary.";
         return false;
      }

      if(HistoryDealGetString(deal, DEAL_SYMBOL) != identity.symbol ||
         (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != identity.magic)
         continue;

      ENUM_DEAL_TYPE type =
         (ENUM_DEAL_TYPE)HistoryDealGetInteger(deal, DEAL_TYPE);
      if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL)
         continue;

      ENUM_DEAL_ENTRY entry =
         (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_IN)
         continue;

      string deal_comment = HistoryDealGetString(deal, DEAL_COMMENT);
      double volume = HistoryDealGetDouble(deal, DEAL_VOLUME);
      double price = HistoryDealGetDouble(deal, DEAL_PRICE);
      if(!MathIsValidNumber(volume) || !MathIsValidNumber(price) ||
         volume <= 0.0 || price <= 0.0)
      {
         error_message = "Entry deal has invalid volume or price.";
         return false;
      }

      ulong order_ticket =
         (ulong)HistoryDealGetInteger(deal, DEAL_ORDER);
      if(order_ticket == 0)
      {
         error_message = "Entry deal has no originating order ticket.";
         return false;
      }

      bool active_order = OrderSelect(order_ticket);
      bool historical_order = false;
      if(!active_order)
         historical_order = HistoryOrderSelect(order_ticket);
      if(!active_order && !historical_order)
      {
         error_message = "Cannot select originating order for entry deal " +
                         (string)deal + ".";
         return false;
      }

      string order_comment = (active_order ?
         OrderGetString(ORDER_COMMENT) :
         HistoryOrderGetString(order_ticket, ORDER_COMMENT));
      ulong order_magic = (active_order ?
         (ulong)OrderGetInteger(ORDER_MAGIC) :
         (ulong)HistoryOrderGetInteger(order_ticket, ORDER_MAGIC));
      string order_symbol = (active_order ?
         OrderGetString(ORDER_SYMBOL) :
         HistoryOrderGetString(order_ticket, ORDER_SYMBOL));

      if(order_symbol != identity.symbol || order_magic != identity.magic)
         continue;

      int deal_leg = LTE_InitialLockCommentLeg(deal_comment, identity);
      int order_leg = LTE_InitialLockCommentLeg(order_comment, identity);
      if(deal_leg != 0 && order_leg != 0 && deal_leg != order_leg)
      {
         error_message = "Initial-lock deal and originating order carry conflicting leg tags.";
         return false;
      }

      int leg = (deal_leg != 0 ? deal_leg : order_leg);
      // Untagged cycle operations belong to other/future strategy stages and
      // must never be folded into the original two-leg lock totals.
      if(leg == 0)
         continue;

      if(type == DEAL_TYPE_BUY)
      {
         if(leg != 1)
         {
            error_message = "BUY entry deal is tagged as the SELL initial-lock leg.";
            return false;
         }
         totals.buy_volume += volume;
         totals.buy_volume_price += volume * price;
         totals.buy_deal_count++;
         long deal_time_msc = HistoryDealGetInteger(deal, DEAL_TIME_MSC);
         if(deal_time_msc > totals.buy_latest_deal_time_msc)
         {
            totals.buy_latest_deal_time_msc = deal_time_msc;
            totals.buy_latest_deal_ticket = deal;
         }
      }
      else
      {
         if(leg != -1)
         {
            error_message = "SELL entry deal is tagged as the BUY initial-lock leg.";
            return false;
         }
         totals.sell_volume += volume;
         totals.sell_volume_price += volume * price;
         totals.sell_deal_count++;
         long deal_time_msc = HistoryDealGetInteger(deal, DEAL_TIME_MSC);
         if(deal_time_msc > totals.sell_latest_deal_time_msc)
         {
            totals.sell_latest_deal_time_msc = deal_time_msc;
            totals.sell_latest_deal_ticket = deal;
         }
      }
   }

   return true;
}


// Aggregate entry fills for one exact broker order. Initial-lock reconciliation
// must never mix fills from another order merely because its comment has the
// same BUY/SELL leg tag.
bool LTE_SummarizeInitialLockOrderEntryDeals(
   const LTE_CycleIdentity &identity,
   const ulong order_ticket,
   const bool buy_leg,
   LTE_InitialLockDealTotals &totals,
   string &error_message)
{
   totals.buy_volume = 0.0;
   totals.sell_volume = 0.0;
   totals.buy_volume_price = 0.0;
   totals.sell_volume_price = 0.0;
   totals.buy_deal_count = 0;
   totals.sell_deal_count = 0;
   totals.buy_latest_deal_ticket = 0;
   totals.sell_latest_deal_ticket = 0;
   totals.buy_latest_deal_time_msc = 0;
   totals.sell_latest_deal_time_msc = 0;
   error_message = "";

   if(!identity.valid || order_ticket == 0)
   {
      error_message = "Exact-order deal summary requires valid identity and order ticket.";
      return false;
   }

   datetime to_time = TimeCurrent();
   if(to_time <= 0 || !HistorySelect((datetime)0, to_time))
   {
      error_message = "Cannot select broker history for exact-order deal summary. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   int total = HistoryDealsTotal();
   ulong tickets[];
   if(ArrayResize(tickets, total) != total)
   {
      error_message = "Cannot allocate exact-order deal ticket snapshot.";
      return false;
   }
   for(int i = 0; i < total; i++)
   {
      tickets[i] = HistoryDealGetTicket(i);
      if(tickets[i] == 0)
      {
         error_message = "Cannot snapshot a deal ticket for exact-order reconciliation.";
         return false;
      }
   }

   for(int i = 0; i < total; i++)
   {
      ulong deal = tickets[i];
      if(!HistoryDealSelect(deal))
      {
         error_message = "Cannot select deal during exact-order reconciliation: " +
                         (string)deal;
         return false;
      }
      if((ulong)HistoryDealGetInteger(deal, DEAL_ORDER) != order_ticket)
         continue;
      if(HistoryDealGetString(deal, DEAL_SYMBOL) != identity.symbol ||
         (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != identity.magic)
      {
         error_message = "Deal linked to initial-lock order has conflicting symbol or magic.";
         return false;
      }

      ENUM_DEAL_ENTRY entry =
         (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_IN)
      {
         error_message = "Initial-lock opening order is linked to a non-entry deal; execution classification is ambiguous.";
         return false;
      }

      ENUM_DEAL_TYPE type =
         (ENUM_DEAL_TYPE)HistoryDealGetInteger(deal, DEAL_TYPE);
      if(type != (buy_leg ? DEAL_TYPE_BUY : DEAL_TYPE_SELL))
      {
         error_message = "Entry deal direction conflicts with its exact initial-lock order.";
         return false;
      }

      string deal_comment = HistoryDealGetString(deal, DEAL_COMMENT);
      int deal_leg = LTE_InitialLockCommentLeg(deal_comment, identity);
      if(deal_leg != 0 && deal_leg != (buy_leg ? 1 : -1))
      {
         error_message = "Entry deal comment conflicts with its originating initial-lock order leg.";
         return false;
      }

      double volume = HistoryDealGetDouble(deal, DEAL_VOLUME);
      double price = HistoryDealGetDouble(deal, DEAL_PRICE);
      long time_msc = HistoryDealGetInteger(deal, DEAL_TIME_MSC);
      if(!MathIsValidNumber(volume) || !MathIsValidNumber(price) ||
         volume <= 0.0 || price <= 0.0 || time_msc <= 0)
      {
         error_message = "Exact-order entry deal contains invalid volume, price or time.";
         return false;
      }

      if(buy_leg)
      {
         totals.buy_volume += volume;
         totals.buy_volume_price += volume * price;
         totals.buy_deal_count++;
         if(time_msc > totals.buy_latest_deal_time_msc)
         {
            totals.buy_latest_deal_time_msc = time_msc;
            totals.buy_latest_deal_ticket = deal;
         }
      }
      else
      {
         totals.sell_volume += volume;
         totals.sell_volume_price += volume * price;
         totals.sell_deal_count++;
         if(time_msc > totals.sell_latest_deal_time_msc)
         {
            totals.sell_latest_deal_time_msc = time_msc;
            totals.sell_latest_deal_ticket = deal;
         }
      }
   }
   return true;
}

#endif // LTE_TRADE_TRANSACTION_BRIDGE_MQH
