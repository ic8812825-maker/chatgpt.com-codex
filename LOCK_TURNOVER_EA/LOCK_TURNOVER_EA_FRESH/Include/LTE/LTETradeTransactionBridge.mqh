#ifndef LTE_TRADE_TRANSACTION_BRIDGE_MQH
#define LTE_TRADE_TRANSACTION_BRIDGE_MQH

#include "LTEObjectRegistry.mqh"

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

#endif // LTE_TRADE_TRANSACTION_BRIDGE_MQH
