#ifndef CTN_MARKET_MQH
#define CTN_MARKET_MQH

// Независимый постоянный запрет реальной торговли. Не является input-параметром.
const bool REAL_TRADING_ALLOWED=false;

bool CTN_RealTradingAllowed()
{
   // NO блокирует только реальный торговый счёт; тестер и демо остаются доступны.
   ENUM_ACCOUNT_TRADE_MODE mode=(ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE);
   return (REAL_TRADING_ALLOWED || mode!=ACCOUNT_TRADE_MODE_REAL);
}

// Общие функции работы с параметрами торгового символа.
bool CTN_IsHedgingAccount()
{
   ENUM_ACCOUNT_MARGIN_MODE mode =
      (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   return (mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
}

double CTN_NormalizeVolume(const string symbol,const double lots)
{
   double vmin=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   if(step<=0.0 || lots<vmin || lots>vmax) return 0.0;

   double units=MathRound(lots/step);
   double normalized=units*step;
   if(MathAbs(normalized-lots)>step*0.000001) return 0.0;

   int digits=0;
   double probe=step;
   while(digits<8 && MathAbs(probe-MathRound(probe))>0.00000001)
   {
      probe*=10.0;
      digits++;
   }
   return NormalizeDouble(normalized,digits);
}

double CTN_NormalizePrice(const string symbol,const double price)
{
   double tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick_size<=0.0) tick_size=SymbolInfoDouble(symbol,SYMBOL_POINT);
   int digits=(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   if(tick_size<=0.0) return NormalizeDouble(price,digits);
   return NormalizeDouble(MathRound(price/tick_size)*tick_size,digits);
}

bool CTN_TradeResultAccepted(CTrade &engine)
{
   uint rc=engine.ResultRetcode();
   return (rc==TRADE_RETCODE_DONE ||
           rc==TRADE_RETCODE_PLACED);
}


bool CTN_IsStepAlignedToTick(const string symbol,const double price_step)
{
   double tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick_size<=0.0 || price_step<=0.0) return false;

   double tick_units=price_step/tick_size;
   double nearest_units=MathRound(tick_units);
   double tolerance=MathMax(0.0000001,MathAbs(tick_units)*0.000000001);
   return (MathAbs(tick_units-nearest_units)<=tolerance);
}

#endif
