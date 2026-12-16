#ifndef LTE_INITIAL_LOCK_MQH
#define LTE_INITIAL_LOCK_MQH

#include "LTETradeExecutor.mqh"
#include "LTEInventory.mqh"

enum LTE_INITIAL_LOCK_STATUS
{
   LTE_INITIAL_LOCK_UNPREPARED = 0,
   LTE_INITIAL_LOCK_PREFLIGHT_READY,
   LTE_INITIAL_LOCK_WAITING_FOR_BUY_AND_SELL,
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
