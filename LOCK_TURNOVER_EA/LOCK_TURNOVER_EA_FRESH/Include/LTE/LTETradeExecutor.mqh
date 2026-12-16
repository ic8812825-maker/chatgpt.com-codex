#ifndef LTE_TRADE_EXECUTOR_MQH
#define LTE_TRADE_EXECUTOR_MQH

#include "LTEIdentity.mqh"
#include "LTEMarket.mqh"

// Trade-request construction and broker preflight.
// This module deliberately has no OrderSend/PositionClose/OrderDelete call.
// The independent authorization gate is hard-locked until risk decisions C-01
// through C-06 are approved and the execution/recovery path is complete.

struct LTE_TradePreflight
{
   bool   valid;
   double required_margin;
   double free_margin;
   uint   check_retcode;
   string check_comment;
};

bool LTE_ExecutionAuthorizationApproved()
{
   // Do not replace this with an input parameter. This is a source-level
   // fail-closed barrier, independent of EnableTrading/REAL_TRADING_ALLOWED.
   return false;
}

bool LTE_BuildMarketRequest(const LTE_CycleIdentity &identity,
                            const bool is_buy,
                            const double volume,
                            const ulong deviation_points,
                            const ENUM_ORDER_TYPE_FILLING filling,
                            MqlTradeRequest &request,
                            string &error_message)
{
   error_message = "";
   ZeroMemory(request);

   if(!identity.valid || identity.symbol == "" || identity.magic == 0)
   {
      error_message = "Cannot build request: invalid cycle identity.";
      return false;
   }

   LTE_MarketSnapshot market;
   if(!LTE_LoadMarketSnapshot(identity.symbol, market, error_message))
      return false;

   if(!market.hedging_account)
   {
      error_message = "Lock strategy requires a retail hedging account.";
      return false;
   }

   if(!LTE_IsDirectionAllowed(market, is_buy, error_message))
      return false;

   if(!LTE_IsVolumeValid(market, volume, error_message))
      return false;

   long filling_flags = 0;
   if(!SymbolInfoInteger(identity.symbol, SYMBOL_FILLING_MODE, filling_flags))
   {
      error_message = "Cannot read SYMBOL_FILLING_MODE.";
      return false;
   }

   if(filling == ORDER_FILLING_FOK &&
      (filling_flags & SYMBOL_FILLING_FOK) == 0)
   {
      error_message = "Requested FOK filling mode is not supported by the symbol.";
      return false;
   }

   if(filling == ORDER_FILLING_IOC &&
      (filling_flags & SYMBOL_FILLING_IOC) == 0)
   {
      error_message = "Requested IOC filling mode is not supported by the symbol.";
      return false;
   }

   if(filling != ORDER_FILLING_FOK &&
      filling != ORDER_FILLING_IOC &&
      filling != ORDER_FILLING_RETURN)
   {
      error_message = "Unsupported order filling mode.";
      return false;
   }

   long execution_mode = 0;
   if(!SymbolInfoInteger(identity.symbol, SYMBOL_TRADE_EXEMODE, execution_mode))
   {
      error_message = "Cannot read SYMBOL_TRADE_EXEMODE.";
      return false;
   }

   if(filling == ORDER_FILLING_RETURN &&
      execution_mode == SYMBOL_TRADE_EXECUTION_MARKET)
   {
      error_message = "ORDER_FILLING_RETURN is not allowed for Market Execution.";
      return false;
   }

   MqlTick tick;
   if(!SymbolInfoTick(identity.symbol, tick) ||
      tick.bid <= 0.0 || tick.ask <= 0.0 ||
      tick.ask < tick.bid || tick.time_msc <= 0)
   {
      error_message = "A valid current MqlTick is unavailable.";
      return false;
   }

   request.action       = TRADE_ACTION_DEAL;
   request.magic        = identity.magic;
   request.symbol       = identity.symbol;
   request.volume       = volume;
   request.type         = (is_buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   request.price        = (is_buy ? tick.ask : tick.bid);
   request.deviation    = deviation_points;
   request.type_filling = filling;
   request.type_time    = ORDER_TIME_GTC;
   request.comment      = LTE_CycleCommentPrefix(identity);

   return true;
}

bool LTE_PreflightMarketRequest(const MqlTradeRequest &request,
                                LTE_TradePreflight &preflight,
                                string &error_message)
{
   error_message = "";
   preflight.valid = false;
   preflight.required_margin = 0.0;
   preflight.free_margin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   preflight.check_retcode = 0;
   preflight.check_comment = "";

   if(request.action != TRADE_ACTION_DEAL ||
      request.symbol == "" ||
      request.volume <= 0.0 ||
      request.magic == 0 ||
      (request.type != ORDER_TYPE_BUY &&
       request.type != ORDER_TYPE_SELL))
   {
      error_message = "Market request contains invalid required fields.";
      return false;
   }

   if(!MathIsValidNumber(request.price) || request.price <= 0.0)
   {
      error_message = "Market request price is invalid.";
      return false;
   }

   ENUM_ORDER_TYPE order_type = request.type;
   if(!OrderCalcMargin(order_type, request.symbol, request.volume,
                       request.price, preflight.required_margin))
   {
      error_message = "OrderCalcMargin failed. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   if(!MathIsValidNumber(preflight.required_margin) ||
      preflight.required_margin <= 0.0)
   {
      error_message = "OrderCalcMargin returned a non-positive/invalid margin.";
      return false;
   }

   if(!MathIsValidNumber(preflight.free_margin) ||
      preflight.free_margin <= preflight.required_margin)
   {
      error_message = "Insufficient free margin for this individual request.";
      return false;
   }

   MqlTradeCheckResult check;
   ZeroMemory(check);
   ResetLastError();

   if(!OrderCheck(request, check))
   {
      error_message = "OrderCheck call failed. Error=" +
                      IntegerToString(GetLastError()) +
                      "; Retcode=" + IntegerToString((int)check.retcode) +
                      "; Comment=" + check.comment;
      preflight.check_retcode = check.retcode;
      preflight.check_comment = check.comment;
      return false;
   }

   preflight.check_retcode = check.retcode;
   preflight.check_comment = check.comment;

   // Per MQL5 OrderCheck semantics, retcode 0 is the normal successful
   // pre-check result. Some servers/builds may report a positive accepted
   // status; only the documented accepted statuses are allowed.
   bool accepted_retcode =
      (check.retcode == 0 ||
       check.retcode == TRADE_RETCODE_DONE ||
       check.retcode == TRADE_RETCODE_PLACED ||
       check.retcode == TRADE_RETCODE_DONE_PARTIAL);

   if(!accepted_retcode)
   {
      error_message = "OrderCheck returned a non-accepted retcode=" +
                      IntegerToString((int)check.retcode) +
                      "; Comment=" + check.comment;
      return false;
   }

   if(!MathIsValidNumber(check.margin_free) || check.margin_free <= 0.0)
   {
      error_message = "OrderCheck reports non-positive/invalid post-trade free margin.";
      return false;
   }

   preflight.valid = true;
   return true;
}

// Explicit execution entry point. It is intentionally inert until the
// source-level authorization constant is deliberately changed in a reviewed
// implementation after all blocking risk decisions are approved.
bool LTE_SendPreparedRequest(const MqlTradeRequest &request,
                             MqlTradeResult &result,
                             string &error_message)
{
   ZeroMemory(result);
   error_message = "";

   if(!LTE_ExecutionAuthorizationApproved())
   {
      error_message = "Execution blocked: risk authorization has not been approved.";
      return false;
   }

   // No OrderSend is present in this release. The sender will be completed
   // together with PREPARED/SENT/UNKNOWN journal reconciliation and
   // ticket-level inventory. Keeping this function fail-closed prevents a
   // preflight-only request from being mistaken for a submitted order.
   error_message = "Execution sender is not yet implemented.";
   return false;
}

#endif // LTE_TRADE_EXECUTOR_MQH
