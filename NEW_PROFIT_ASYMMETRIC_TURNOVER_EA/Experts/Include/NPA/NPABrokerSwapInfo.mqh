#ifndef NPA_BROKER_SWAP_INFO_MQH
#define NPA_BROKER_SWAP_INFO_MQH

// Read-only snapshot of broker-provided symbol swap settings.
// Raw values are deliberately NOT converted into account-currency-per-lot.
// Their units depend on ENUM_SYMBOL_SWAP_MODE.
struct NPABrokerSwapInfo
{
   ENUM_SYMBOL_SWAP_MODE mode;
   ENUM_DAY_OF_WEEK      triple_rollover_day;
   double                long_value;
   double                short_value;
};

string NPASwapModeUnits(const ENUM_SYMBOL_SWAP_MODE mode)
{
   switch(mode)
   {
      case SYMBOL_SWAP_MODE_DISABLED:
         return "SWAP_DISABLED";
      case SYMBOL_SWAP_MODE_POINTS:
         return "POINTS";
      case SYMBOL_SWAP_MODE_CURRENCY_SYMBOL:
         return "BASE_CURRENCY";
      case SYMBOL_SWAP_MODE_CURRENCY_MARGIN:
         return "MARGIN_CURRENCY";
      case SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT:
         return "DEPOSIT_CURRENCY";
      case SYMBOL_SWAP_MODE_CURRENCY_PROFIT:
         return "PROFIT_CURRENCY";
      case SYMBOL_SWAP_MODE_INTEREST_CURRENT:
         return "ANNUAL_PERCENT_CURRENT_PRICE_360";
      case SYMBOL_SWAP_MODE_INTEREST_OPEN:
         return "ANNUAL_PERCENT_OPEN_PRICE_360";
      case SYMBOL_SWAP_MODE_REOPEN_CURRENT:
         return "REOPEN_CLOSE_PRICE_POINTS";
      case SYMBOL_SWAP_MODE_REOPEN_BID:
         return "REOPEN_BID_POINTS";
   }
   return "UNKNOWN_MODE";
}

bool NPAReadBrokerSwapInfo(const string symbol,
                           NPABrokerSwapInfo &info)
{
   long raw_mode = 0;
   long raw_triple_day = 0;

   if(!SymbolInfoInteger(symbol, SYMBOL_SWAP_MODE, raw_mode))
      return false;
   if(!SymbolInfoInteger(symbol, SYMBOL_SWAP_ROLLOVER3DAYS,
                         raw_triple_day))
      return false;
   if(!SymbolInfoDouble(symbol, SYMBOL_SWAP_LONG, info.long_value))
      return false;
   if(!SymbolInfoDouble(symbol, SYMBOL_SWAP_SHORT, info.short_value))
      return false;

   info.mode = (ENUM_SYMBOL_SWAP_MODE)raw_mode;
   info.triple_rollover_day = (ENUM_DAY_OF_WEEK)raw_triple_day;

   if(!MathIsValidNumber(info.long_value) ||
      !MathIsValidNumber(info.short_value))
      return false;

   return true;
}

void NPALogBrokerSwapInfo(const string symbol)
{
   NPABrokerSwapInfo info;
   if(!NPAReadBrokerSwapInfo(symbol, info))
   {
      PrintFormat("[%s] WARNING: не удалось прочитать параметры свопа брокера. "
                  "last_error=%d", symbol, GetLastError());
      return;
   }

   PrintFormat("[%s] BROKER SWAP: mode=%s (%s), BUY raw=%.8f, "
               "SELL raw=%.8f, triple_day=%s",
               symbol, EnumToString(info.mode),
               NPASwapModeUnits(info.mode),
               info.long_value, info.short_value,
               EnumToString(info.triple_rollover_day));

   Print("Параметры BROKER SWAP выведены как справочные значения. "
         "Они не преобразуются автоматически в валюту счёта и "
         "не заменяют ручные допущения прогноза.");
}

#endif // NPA_BROKER_SWAP_INFO_MQH
