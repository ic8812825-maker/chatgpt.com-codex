#property strict
#property version   "1.00"
#property description "Channel Turnover EA - safe research scaffold; trading disabled."

// Channel Turnover EA
// DESIGN BASELINE 1.0
// REAL_TRADING_ALLOWED = NO
//
// This file is an intentionally non-trading MQL5 scaffold.
// It does not open, close, modify, or delete orders or positions.
// Do not enable live execution by changing EnableTrading alone.
// Trading implementation requires closure of OPEN-01..OPEN-08 and independent tests.

input bool EnableTrading = false;

const bool REAL_TRADING_ALLOWED = false;

int OnInit()
{
   if(EnableTrading && !REAL_TRADING_ALLOWED)
   {
      Print("Channel Turnover EA: trading is blocked. REAL_TRADING_ALLOWED=NO.");
   }

   Print("Channel Turnover EA initialized in research-only mode.");
   Print("No trading requests will be sent by this scaffold.");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   PrintFormat("Channel Turnover EA stopped. reason=%d", reason);
}

void OnTick()
{
   // Research scaffold only.
   // Future implementation stages:
   // 1. Read/validate symbol and account mode.
   // 2. Reconstruct authoritative positions/orders/history.
   // 3. Update channel points and state machine.
   // 4. Produce diagnostics only.
   // Trading calls remain intentionally absent.
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   // Reserved for future reconciliation of actual server-side events.
   // No trading action is triggered from this handler in baseline 1.0.
}
