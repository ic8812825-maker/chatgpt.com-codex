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

// Convert supported broker swap modes into account-currency per 1 lot
// per ordinary rollover. Unsupported modes return false (never silently zero).
bool NPAGetBrokerSwapRatesInDepositCurrency(
   const string symbol,
   double &buy_per_lot,
   double &sell_per_lot,
   string &reason)
{
   buy_per_lot = 0.0;
   sell_per_lot = 0.0;
   reason = "";

   NPABrokerSwapInfo info;
   if(!NPAReadBrokerSwapInfo(symbol, info))
   {
      reason = "Не удалось прочитать спецификацию свопа.";
      return false;
   }

   if(info.mode == SYMBOL_SWAP_MODE_DISABLED)
   {
      reason = "Своп отключён спецификацией инструмента.";
      return true;
   }

   if(info.mode == SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT)
   {
      buy_per_lot = info.long_value;
      sell_per_lot = info.short_value;
      reason = "Ставки заданы непосредственно в валюте депозита.";
      return true;
   }

   if(info.mode == SYMBOL_SWAP_MODE_POINTS)
   {
      double point = 0.0;
      double tick_size = 0.0;
      double tick_value_profit = 0.0;
      double tick_value_loss = 0.0;

      if(!SymbolInfoDouble(symbol, SYMBOL_POINT, point) ||
         !SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE, tick_size) ||
         !SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT,
                           tick_value_profit) ||
         !SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE_LOSS,
                           tick_value_loss) ||
         point <= 0.0 || tick_size <= 0.0 ||
         !MathIsValidNumber(tick_value_profit) ||
         !MathIsValidNumber(tick_value_loss) ||
         tick_value_profit <= 0.0 || tick_value_loss <= 0.0)
      {
         reason = "Недостаточно корректных tick/point параметров для пересчёта.";
         return false;
      }

      // Use profit/loss tick values separately: conversion into deposit
      // currency can differ by direction on cross-currency instruments.
      double buy_tick_value = tick_value_profit;
      double sell_tick_value = tick_value_profit;
      if(info.long_value < 0.0)
         buy_tick_value = tick_value_loss;
      if(info.short_value < 0.0)
         sell_tick_value = tick_value_loss;

      buy_per_lot = info.long_value * point / tick_size * buy_tick_value;
      sell_per_lot = info.short_value * point / tick_size * sell_tick_value;

      if(!MathIsValidNumber(buy_per_lot) ||
         !MathIsValidNumber(sell_per_lot))
      {
         buy_per_lot = 0.0;
         sell_per_lot = 0.0;
         reason = "Пересчёт свопа в валюту депозита дал некорректное значение.";
         return false;
      }

      reason = "Пункты пересчитаны через point, tick size и tick value.";
      return true;
   }

   reason = "Автопересчёт для этого режима пока не поддерживается: " +
            EnumToString(info.mode);
   return false;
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
