#property strict
#property version   "000.100"
#property description "LOCK TURNOVER EA: isolated research scaffold; trade execution is not implemented."

// -----------------------------------------------------------------------------
// LOCK TURNOVER EA — safe initial scaffold
// This file intentionally contains NO order placement or position-closing calls.
// Do not enable live trading until risk rules and execution/recovery modules exist.
// -----------------------------------------------------------------------------

input bool   EnableTrading       = false;
input bool   REAL_TRADING_ALLOWED = false;
input ulong  StrategyMagic       = 16122026;
input double InitialBuyLots      = 1.00;
input double InitialSellLots     = 1.00;
input double ProfitSideCloseLots = 0.80;
input double LossSideCloseLots   = 0.50;
input double InitialTriggerPoints = 300.0;
input double ReentryImpulsePoints = 300.0;
input double ReentryRetracementPoints = 150.0;
input double ReentryConfirmationPoints = 100.0;
input bool   EnableRangeTrading  = false;

enum ENUM_LTE_STATE
{
   LTE_IDLE = 0,
   LTE_LOCK_BUILDING,
   LTE_LOCK_ACTIVE,
   LTE_PARTIAL_CLOSE,
   LTE_PARTIAL_VERIFY,
   LTE_FLIP_BUILDING,
   LTE_FLIP_ACTIVE,
   LTE_PROTECTION,
   LTE_TREND_MANAGEMENT,
   LTE_FLAT_WAIT,
   LTE_REENTRY_WAIT,
   LTE_ENTRY_BUILDING,
   LTE_ENTRY_ACTIVE,
   LTE_LOCKED,
   LTE_RECOVERY
};

ENUM_LTE_STATE g_state = LTE_IDLE;
bool g_warning_printed = false;

// Validate only static configuration here. Broker-specific volume-step,
// tick-value, margin and execution checks belong to the execution layer.
bool ValidateInputs()
{
   if(StrategyMagic == 0)
   {
      Print("LTE CONFIG ERROR: StrategyMagic must be non-zero.");
      return false;
   }

   if(InitialBuyLots <= 0.0 || InitialSellLots <= 0.0)
   {
      Print("LTE CONFIG ERROR: initial volumes must be positive.");
      return false;
   }

   if(ProfitSideCloseLots <= 0.0 || LossSideCloseLots <= 0.0)
   {
      Print("LTE CONFIG ERROR: partial-close volumes must be positive.");
      return false;
   }

   if(InitialTriggerPoints <= 0.0 ||
      ReentryImpulsePoints <= 0.0 ||
      ReentryRetracementPoints <= 0.0 ||
      ReentryConfirmationPoints <= 0.0)
   {
      Print("LTE CONFIG ERROR: all point distances must be positive.");
      return false;
   }

   if(ProfitSideCloseLots >= InitialBuyLots ||
      LossSideCloseLots >= InitialSellLots)
   {
      Print("LTE CONFIG ERROR: partial-close volume must be smaller than its source volume.");
      return false;
   }

   return true;
}

int OnInit()
{
   if(!ValidateInputs())
      return INIT_PARAMETERS_INCORRECT;

   long margin_mode = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   bool hedging_account = (margin_mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   Print("LOCK TURNOVER EA initialized in SAFE SCAFFOLD mode.");
   Print("Symbol=", _Symbol,
         "; Magic=", StrategyMagic,
         "; HedgingAccount=", (hedging_account ? "true" : "false"),
         "; EnableTrading=", (EnableTrading ? "true" : "false"),
         "; REAL_TRADING_ALLOWED=", (REAL_TRADING_ALLOWED ? "true" : "false"));

   if(!hedging_account)
      Print("LTE WARNING: lock strategy requires a hedging account. Trading is not implemented.");

   if(EnableTrading || REAL_TRADING_ALLOWED)
      Print("LTE SAFETY: execution layer is absent; no trading request can be sent by this scaffold.");

   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   Print("LOCK TURNOVER EA deinitialized. Reason=", reason);
}

void OnTick()
{
   // Deliberately no trading operations in the initial scaffold.
   // Next stages must add state reconciliation before any execution.
   if(!g_warning_printed && (EnableTrading || REAL_TRADING_ALLOWED))
   {
      Print("LTE SAFETY BLOCK: trading execution is not implemented. No orders sent.");
      g_warning_printed = true;
   }
}
