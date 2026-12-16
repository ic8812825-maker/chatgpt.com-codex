#ifndef LTE_INVENTORY_MQH
#define LTE_INVENTORY_MQH

#include "LTEIdentity.mqh"

// Read-only inventory of objects that match one verified cycle identity.
// History range is explicit; this module does not submit or modify requests.

struct LTE_InventorySnapshot
{
   int    buy_positions;
   int    sell_positions;
   int    pending_orders;
   int    historical_deals;
   double buy_volume;
   double sell_volume;
   double pending_buy_volume;
   double pending_sell_volume;
   double floating_profit;
   double floating_swap;
   double realized_gross;
   double commission;
   double swap;
   double fee;
   bool   history_loaded;
};

void LTE_ResetInventory(LTE_InventorySnapshot &inventory)
{
   inventory.buy_positions = 0;
   inventory.sell_positions = 0;
   inventory.pending_orders = 0;
   inventory.historical_deals = 0;
   inventory.buy_volume = 0.0;
   inventory.sell_volume = 0.0;
   inventory.pending_buy_volume = 0.0;
   inventory.pending_sell_volume = 0.0;
   inventory.floating_profit = 0.0;
   inventory.floating_swap = 0.0;
   inventory.realized_gross = 0.0;
   inventory.commission = 0.0;
   inventory.swap = 0.0;
   inventory.fee = 0.0;
   inventory.history_loaded = false;
}

bool LTE_IsPendingBuyType(const ENUM_ORDER_TYPE type)
{
   return (type == ORDER_TYPE_BUY_LIMIT ||
           type == ORDER_TYPE_BUY_STOP ||
           type == ORDER_TYPE_BUY_STOP_LIMIT);
}

bool LTE_IsPendingSellType(const ENUM_ORDER_TYPE type)
{
   return (type == ORDER_TYPE_SELL_LIMIT ||
           type == ORDER_TYPE_SELL_STOP ||
           type == ORDER_TYPE_SELL_STOP_LIMIT);
}

bool LTE_LoadInventory(const LTE_CycleIdentity &identity,
                       const datetime history_from,
                       const datetime history_to,
                       LTE_InventorySnapshot &inventory,
                       string &error_message)
{
   LTE_ResetInventory(inventory);
   error_message = "";

   if(!identity.valid)
   {
      error_message = "Cannot inventory an invalid cycle identity.";
      return false;
   }
   if(history_from <= 0 || history_to < history_from)
   {
      error_message = "Invalid history time range.";
      return false;
   }

   // Open positions.
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;

      string symbol = PositionGetString(POSITION_SYMBOL);
      ulong magic = (ulong)PositionGetInteger(POSITION_MAGIC);
      string comment = PositionGetString(POSITION_COMMENT);

      if(!LTE_IdentityMatches(identity, symbol, magic, comment))
         continue;

      ENUM_POSITION_TYPE type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double volume = PositionGetDouble(POSITION_VOLUME);

      if(volume <= 0.0)
         continue;

      inventory.floating_profit += PositionGetDouble(POSITION_PROFIT);
      inventory.floating_swap += PositionGetDouble(POSITION_SWAP);

      if(type == POSITION_TYPE_BUY)
      {
         inventory.buy_positions++;
         inventory.buy_volume += volume;
      }
      else if(type == POSITION_TYPE_SELL)
      {
         inventory.sell_positions++;
         inventory.sell_volume += volume;
      }
   }

   // Active pending orders.
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0)
         continue;

      string symbol = OrderGetString(ORDER_SYMBOL);
      ulong magic = (ulong)OrderGetInteger(ORDER_MAGIC);
      string comment = OrderGetString(ORDER_COMMENT);

      if(!LTE_IdentityMatches(identity, symbol, magic, comment))
         continue;

      ENUM_ORDER_TYPE type =
         (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      double volume = OrderGetDouble(ORDER_VOLUME_CURRENT);

      inventory.pending_orders++;
      if(LTE_IsPendingBuyType(type))
         inventory.pending_buy_volume += volume;
      else if(LTE_IsPendingSellType(type))
         inventory.pending_sell_volume += volume;
   }

   // Historical deals. Only deals carrying the same identity marker count.
   if(!HistorySelect(history_from, history_to))
   {
      error_message = "HistorySelect failed; historical ledger is incomplete.";
      return false;
   }
   inventory.history_loaded = true;

   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;

      string symbol = HistoryDealGetString(ticket, DEAL_SYMBOL);
      ulong magic = (ulong)HistoryDealGetInteger(ticket, DEAL_MAGIC);
      string comment = HistoryDealGetString(ticket, DEAL_COMMENT);

      if(!LTE_IdentityMatches(identity, symbol, magic, comment))
         continue;

      inventory.historical_deals++;
      inventory.realized_gross +=
         HistoryDealGetDouble(ticket, DEAL_PROFIT);
      inventory.commission +=
         HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      inventory.swap +=
         HistoryDealGetDouble(ticket, DEAL_SWAP);
      inventory.fee +=
         HistoryDealGetDouble(ticket, DEAL_FEE);
   }

   return true;
}

#endif // LTE_INVENTORY_MQH
