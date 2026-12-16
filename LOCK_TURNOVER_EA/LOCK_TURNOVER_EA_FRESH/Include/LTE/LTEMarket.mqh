#ifndef LTE_MARKET_MQH
#define LTE_MARKET_MQH

// LOCK TURNOVER EA — read-only broker/symbol validation.
// No order placement, modification or position closing is implemented here.

struct LTE_MarketSnapshot
{
   string symbol;
   long   trade_mode;
   long   digits;
   long   spread_points;
   double point;
   double tick_size;
   double tick_value_profit;
   double tick_value_loss;
   double volume_min;
   double volume_max;
   double volume_step;
   double bid;
   double ask;
   bool   hedging_account;
};

bool LTE_LoadMarketSnapshot(const string symbol,
                            LTE_MarketSnapshot &snapshot,
                            string &error_message)
{
   error_message = "";
   snapshot.symbol = "";
   snapshot.trade_mode = 0;
   snapshot.digits = 0;
   snapshot.spread_points = 0;
   snapshot.point = 0.0;
   snapshot.tick_size = 0.0;
   snapshot.tick_value_profit = 0.0;
   snapshot.tick_value_loss = 0.0;
   snapshot.volume_min = 0.0;
   snapshot.volume_max = 0.0;
   snapshot.volume_step = 0.0;
   snapshot.bid = 0.0;
   snapshot.ask = 0.0;
   snapshot.hedging_account = false;

   if(symbol == "")
   {
      error_message = "Symbol is empty.";
      return false;
   }

   snapshot.symbol = symbol;

   long margin_mode = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   snapshot.hedging_account =
      (margin_mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   if(!SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE, snapshot.trade_mode))
   {
      error_message = "Cannot read SYMBOL_TRADE_MODE.";
      return false;
   }

   if(!SymbolInfoInteger(symbol, SYMBOL_DIGITS, snapshot.digits))
   {
      error_message = "Cannot read SYMBOL_DIGITS.";
      return false;
   }

   if(!SymbolInfoInteger(symbol, SYMBOL_SPREAD, snapshot.spread_points))
   {
      error_message = "Cannot read SYMBOL_SPREAD.";
      return false;
   }

   if(!SymbolInfoDouble(symbol, SYMBOL_POINT, snapshot.point) ||
      !SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE, snapshot.tick_size) ||
      !SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT, snapshot.tick_value_profit) ||
      !SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE_LOSS, snapshot.tick_value_loss) ||
      !SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN, snapshot.volume_min) ||
      !SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX, snapshot.volume_max) ||
      !SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP, snapshot.volume_step) ||
      !SymbolInfoDouble(symbol, SYMBOL_BID, snapshot.bid) ||
      !SymbolInfoDouble(symbol, SYMBOL_ASK, snapshot.ask))
   {
      error_message = "Cannot read one or more required symbol properties.";
      return false;
   }

   if(snapshot.point <= 0.0 ||
      snapshot.tick_size <= 0.0 ||
      snapshot.tick_value_profit <= 0.0 ||
      snapshot.tick_value_loss <= 0.0)
   {
      error_message = "Invalid point, tick size or tick value.";
      return false;
   }

   if(snapshot.volume_min <= 0.0 ||
      snapshot.volume_max < snapshot.volume_min ||
      snapshot.volume_step <= 0.0)
   {
      error_message = "Invalid broker volume constraints.";
      return false;
   }

   if(snapshot.ask <= 0.0 || snapshot.bid <= 0.0 ||
      snapshot.ask < snapshot.bid)
   {
      error_message = "Invalid or unavailable Bid/Ask.";
      return false;
   }

   return true;
}

// Validates the requested volume without rounding it.
// A volume that does not match the broker's minimum/maximum/step is rejected.
bool LTE_IsVolumeValid(const LTE_MarketSnapshot &snapshot,
                       const double volume,
                       string &error_message)
{
   error_message = "";

   if(volume <= 0.0)
   {
      error_message = "Volume must be positive.";
      return false;
   }

   if(volume < snapshot.volume_min - 1e-10)
   {
      error_message = "Volume is below SYMBOL_VOLUME_MIN.";
      return false;
   }

   if(volume > snapshot.volume_max + 1e-10)
   {
      error_message = "Volume is above SYMBOL_VOLUME_MAX.";
      return false;
   }

   double steps = (volume - snapshot.volume_min) / snapshot.volume_step;
   double nearest_steps = MathRound(steps);
   double aligned_volume = snapshot.volume_min +
                           nearest_steps * snapshot.volume_step;
   double tolerance = MathMax(1e-10, snapshot.volume_step * 1e-7);

   if(MathAbs(volume - aligned_volume) > tolerance)
   {
      error_message = "Volume does not match SYMBOL_VOLUME_STEP. No rounding was applied.";
      return false;
   }

   return true;
}

bool LTE_IsDirectionAllowed(const LTE_MarketSnapshot &snapshot,
                            const bool is_buy,
                            string &error_message)
{
   error_message = "";

   if(snapshot.trade_mode == SYMBOL_TRADE_MODE_DISABLED)
   {
      error_message = "Trading is disabled for this symbol.";
      return false;
   }

   if(snapshot.trade_mode == SYMBOL_TRADE_MODE_CLOSEONLY)
   {
      error_message = "Symbol is close-only; opening exposure is prohibited.";
      return false;
   }

   if(is_buy && snapshot.trade_mode == SYMBOL_TRADE_MODE_SHORTONLY)
   {
      error_message = "Symbol currently permits short positions only.";
      return false;
   }

   if(!is_buy && snapshot.trade_mode == SYMBOL_TRADE_MODE_LONGONLY)
   {
      error_message = "Symbol currently permits long positions only.";
      return false;
   }

   return true;
}

#endif // LTE_MARKET_MQH
