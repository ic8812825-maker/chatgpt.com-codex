#ifndef CTN_MARKET_MQH
#define CTN_MARKET_MQH

#include <Trade/Trade.mqh>

// Не зависим от необязательного stdlib.mqh: в журнале сохраняем
// стабильный числовой код терминальной ошибки в текстовом поле.
string CTN_ErrorDescription(const int error_code)
{
   return StringFormat("terminal error %d",error_code);
}

// Forward declarations: CTNMarket is included before CTNInventory in the EA.
ulong CTN_GetCycleSequenceContext();
void CTN_LogDiagnostic(const string severity,const string module,
                       const string stage,const string reason,
                       const ulong magic,const string symbol,
                       const ulong cycle_id,const int generation,
                       const ulong order_ticket,const ulong position_id,
                       const string details,const uint retcode=0,
                       const string retcode_text="");

// Подробная внутренняя диагностика отключена: оставляем только рабочие события EA.
const bool CTN_VERBOSE_DIAGNOSTICS=false;

// Независимый переключатель разрешения реальной торговли. Не является input-параметром.
const bool REAL_TRADING_ALLOWED=false;

bool CTN_RealTradingAllowed()
{
   // NO блокирует только реальный торговый счёт; тестер и демо остаются доступны.
   ENUM_ACCOUNT_TRADE_MODE mode=(ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE);
   bool allowed=(REAL_TRADING_ALLOWED || mode!=ACCOUNT_TRADE_MODE_REAL);
   if(!allowed)
      CTN_LogDiagnostic("WARN","Market","RealTradingGuard","REAL_ACCOUNT_TRADING_HARD_BLOCKED",
                        0,_Symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("REAL_TRADING_ALLOWED=%s account_trade_mode=%d EnableTrading_input_is_not_an_override",
                                     (REAL_TRADING_ALLOWED ? "true" : "false"),(int)mode));
   return allowed;
}

// Общие функции работы с параметрами торгового символа.
// Проверка минимальной дистанции от рынка для отложенных заявок.
bool CTN_PendingPriceAllowed(const string symbol,const ENUM_ORDER_TYPE type,
                             const double price,const MqlTick &tick,
                             string &reason)
{
   reason="";
   double point=0.0;
   long stops_level=0;
   if(!SymbolInfoDouble(symbol,SYMBOL_POINT,point) || point<=0.0)
   {
      reason="не удалось получить корректный SYMBOL_POINT";
      CTN_LogDiagnostic("ERROR","Market","PendingPriceAllowed","SYMBOL_POINT_UNAVAILABLE",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d price=%.10f bid=%.10f ask=%.10f",
                                     (int)type,price,tick.bid,tick.ask));
      return false;
   }
   if(!SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL,stops_level) ||
      stops_level<0)
   {
      reason="не удалось получить корректный SYMBOL_TRADE_STOPS_LEVEL";
      CTN_LogDiagnostic("ERROR","Market","PendingPriceAllowed","STOPS_LEVEL_UNAVAILABLE",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d price=%.10f point=%.10f stops_level=%I64d",
                                     (int)type,price,point,stops_level));
      return false;
   }
   if(price<=0.0 || tick.ask<=0.0 || tick.bid<=0.0 || tick.ask<tick.bid)
   {
      reason=StringFormat("некорректная цена/котировка: price=%.8f bid=%.8f ask=%.8f",
                          price,tick.bid,tick.ask);
      CTN_LogDiagnostic("ERROR","Market","PendingPriceAllowed","INVALID_PRICE_OR_TICK",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d price=%.10f bid=%.10f ask=%.10f",
                                     (int)type,price,tick.bid,tick.ask));
      return false;
   }
   double minimum_distance=(double)stops_level*point;
   double actual_distance=0.0;
   if(type==ORDER_TYPE_BUY_STOP) actual_distance=price-tick.ask;
   else if(type==ORDER_TYPE_SELL_LIMIT) actual_distance=price-tick.bid;
   else if(type==ORDER_TYPE_SELL_STOP) actual_distance=tick.bid-price;
   else if(type==ORDER_TYPE_BUY_LIMIT) actual_distance=tick.ask-price;
   else
   {
      reason="тип не является поддерживаемой отложенной заявкой";
      CTN_LogDiagnostic("ERROR","Market","PendingPriceAllowed","UNSUPPORTED_PENDING_ORDER_TYPE",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d price=%.10f",(int)type,price));
      return false;
   }
   double tolerance=point*0.1;
   if(actual_distance<=0.0 || actual_distance+tolerance<minimum_distance)
   {
      reason=StringFormat("distance=%.8f minimum=%.8f stops_level=%d points",
                          actual_distance,minimum_distance,(int)stops_level);
      CTN_LogDiagnostic("WARN","Market","PendingPriceAllowed","PENDING_PRICE_TOO_CLOSE",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d price=%.10f bid=%.10f ask=%.10f distance=%.10f minimum_distance=%.10f stops_level=%d point=%.10f",
                                     (int)type,price,tick.bid,tick.ask,actual_distance,
                                     minimum_distance,(int)stops_level,point));
      return false;
   }
   return true;
}
// OrderCalcMargin оценивает маржу одного запроса. Суммирование всех новых
// заявок даёт консервативную оценку для предварительного допуска цикла.
bool CTN_AddOrderMargin(const string symbol,const ENUM_ORDER_TYPE type,
                        const double volume,const double price,double &total)
{
   if(volume<=0.0 || price<=0.0 || !MathIsValidNumber(total) || total<0.0)
      return false;
   double required=0.0;
   if(!OrderCalcMargin(type,symbol,volume,price,required) ||
      !MathIsValidNumber(required) || required<0.0)
      return false;
   total+=required;
   return MathIsValidNumber(total);
}

bool CTN_OrderMarginFitsFree(const string symbol,const ENUM_ORDER_TYPE type,
                             const double volume,const double price)
{
   double required=0.0;
   double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   return (OrderCalcMargin(type,symbol,volume,price,required) &&
           MathIsValidNumber(required) && required>=0.0 &&
           MathIsValidNumber(free_margin) && free_margin>=0.0 &&
           required<=free_margin);
}

// Возвращает true, если цена активного pending находится в freeze zone.
// Удаление в этой зоне не отправляется: вызывающая логика повторит попытку позже.
bool CTN_PendingOrderInsideFreezeLevel(const string symbol,
                                       const ENUM_ORDER_TYPE type,
                                       const double order_price,
                                       const MqlTick &tick)
{
   long freeze_level=SymbolInfoInteger(symbol,SYMBOL_TRADE_FREEZE_LEVEL);
   double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   if(freeze_level<=0) return false;
   if(point<=0.0 || order_price<=0.0 || tick.ask<=0.0 || tick.bid<=0.0)
      return true;
   double reference=(type==ORDER_TYPE_BUY_LIMIT || type==ORDER_TYPE_BUY_STOP ?
                     tick.ask : tick.bid);
   return (MathAbs(order_price-reference)<=(double)freeze_level*point);
}

// Проверка разрешений терминала, MQL-программы и торгового аккаунта.
// Вызывается непосредственно перед созданием новых торговых обязательств.
bool CTN_TradeEnvironmentAllowed()
{
   bool mql_allowed=(bool)MQLInfoInteger(MQL_TRADE_ALLOWED);
   bool terminal_allowed=(bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED);
   bool account_allowed=(bool)AccountInfoInteger(ACCOUNT_TRADE_ALLOWED);
   bool expert_allowed=(bool)AccountInfoInteger(ACCOUNT_TRADE_EXPERT);
   bool allowed=(mql_allowed && terminal_allowed && account_allowed && expert_allowed);
   if(!allowed)
      CTN_LogDiagnostic("WARN","Market","TradeEnvironmentAllowed","TRADE_PERMISSION_DENIED",
                        0,_Symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("mql_allowed=%s terminal_allowed=%s account_allowed=%s expert_allowed=%s",
                                     (mql_allowed ? "true" : "false"),
                                     (terminal_allowed ? "true" : "false"),
                                     (account_allowed ? "true" : "false"),
                                     (expert_allowed ? "true" : "false")));
   return allowed;
}

// Проверяет торговый режим символа и маску разрешённых типов заявок.
// Функция относится только к открытию/размещению; закрытие и отмена
// существующих объектов не должны блокироваться режимом CLOSEONLY.
bool CTN_SymbolOrderAllowed(const string symbol,const ENUM_ORDER_TYPE type)
{
   ENUM_SYMBOL_TRADE_MODE trade_mode=
      (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(symbol,SYMBOL_TRADE_MODE);
   long order_mode=SymbolInfoInteger(symbol,SYMBOL_ORDER_MODE);
   long required_mode=0;
   bool is_buy=(type==ORDER_TYPE_BUY || type==ORDER_TYPE_BUY_LIMIT ||
                type==ORDER_TYPE_BUY_STOP || type==ORDER_TYPE_BUY_STOP_LIMIT);
   bool is_sell=(type==ORDER_TYPE_SELL || type==ORDER_TYPE_SELL_LIMIT ||
                 type==ORDER_TYPE_SELL_STOP || type==ORDER_TYPE_SELL_STOP_LIMIT);

   if(is_buy==is_sell || trade_mode==SYMBOL_TRADE_MODE_DISABLED ||
      trade_mode==SYMBOL_TRADE_MODE_CLOSEONLY)
   {
      CTN_LogDiagnostic("WARN","Market","SymbolOrderAllowed","SYMBOL_TRADE_MODE_BLOCKS_ORDER",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d trade_mode=%d order_mode=%d is_buy=%s is_sell=%s",
                                     (int)type,(int)trade_mode,order_mode,
                                     (is_buy ? "true" : "false"),(is_sell ? "true" : "false")));
      return false;
   }
   if(trade_mode==SYMBOL_TRADE_MODE_LONGONLY && !is_buy)
   {
      CTN_LogDiagnostic("WARN","Market","SymbolOrderAllowed","SHORT_ORDER_BLOCKED_BY_LONGONLY",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d trade_mode=%d",(int)type,(int)trade_mode));
      return false;
   }
   if(trade_mode==SYMBOL_TRADE_MODE_SHORTONLY && !is_sell)
   {
      CTN_LogDiagnostic("WARN","Market","SymbolOrderAllowed","BUY_ORDER_BLOCKED_BY_SHORTONLY",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d trade_mode=%d",(int)type,(int)trade_mode));
      return false;
   }
   if(trade_mode!=SYMBOL_TRADE_MODE_FULL &&
      trade_mode!=SYMBOL_TRADE_MODE_LONGONLY &&
      trade_mode!=SYMBOL_TRADE_MODE_SHORTONLY)
   {
      CTN_LogDiagnostic("WARN","Market","SymbolOrderAllowed","UNSUPPORTED_SYMBOL_TRADE_MODE",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d trade_mode=%d order_mode=%d",
                                     (int)type,(int)trade_mode,order_mode));
      return false;
   }

   if(type==ORDER_TYPE_BUY || type==ORDER_TYPE_SELL)
      required_mode=SYMBOL_ORDER_MARKET;
   else if(type==ORDER_TYPE_BUY_LIMIT || type==ORDER_TYPE_SELL_LIMIT)
      required_mode=SYMBOL_ORDER_LIMIT;
   else if(type==ORDER_TYPE_BUY_STOP || type==ORDER_TYPE_SELL_STOP)
      required_mode=SYMBOL_ORDER_STOP;
   else if(type==ORDER_TYPE_BUY_STOP_LIMIT || type==ORDER_TYPE_SELL_STOP_LIMIT)
      required_mode=SYMBOL_ORDER_STOP_LIMIT;
   else
      return false;

   bool allowed=((order_mode & required_mode)==required_mode);
   if(!allowed)
      CTN_LogDiagnostic("WARN","Market","SymbolOrderAllowed","ORDER_TYPE_NOT_ALLOWED_BY_SYMBOL_MASK",
                        0,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("order_type=%d required_mode=%I64d actual_order_mode=%I64d trade_mode=%d",
                                     (int)type,required_mode,order_mode,(int)trade_mode));
   return allowed;
}

// Проверяет SYMBOL_VOLUME_LIMIT с учётом уже открытых позиций,
// активных pending-ордеров и дополнительного планируемого объёма.
// additional_buy/sell — только новые обязательства, ещё не отражённые в торговой книге.
bool CTN_VolumeLimitFits(const string symbol,
                         const double additional_buy,
                         const double additional_sell)
{
   if(!MathIsValidNumber(additional_buy) || !MathIsValidNumber(additional_sell) ||
      additional_buy<0.0 || additional_sell<0.0)
      return false;

   double limit=SymbolInfoDouble(symbol,SYMBOL_VOLUME_LIMIT);
   if(!MathIsValidNumber(limit) || limit<0.0) return false;
   if(limit==0.0) return true; // Ноль означает отсутствие ограничения.

   double buy_volume=additional_buy;
   double sell_volume=additional_sell;
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) return false;
      if(PositionGetString(POSITION_SYMBOL)!=symbol) continue;
      double volume=PositionGetDouble(POSITION_VOLUME);
      if(!MathIsValidNumber(volume) || volume<0.0) return false;
      ENUM_POSITION_TYPE type=(ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(type==POSITION_TYPE_BUY) buy_volume+=volume;
      else if(type==POSITION_TYPE_SELL) sell_volume+=volume;
      else return false;
   }

   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) return false;
      if(OrderGetString(ORDER_SYMBOL)!=symbol) continue;
      double volume=OrderGetDouble(ORDER_VOLUME_CURRENT);
      if(!MathIsValidNumber(volume) || volume<0.0) return false;
      ENUM_ORDER_TYPE type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(type==ORDER_TYPE_BUY_LIMIT || type==ORDER_TYPE_BUY_STOP ||
         type==ORDER_TYPE_BUY_STOP_LIMIT)
         buy_volume+=volume;
      else if(type==ORDER_TYPE_SELL_LIMIT || type==ORDER_TYPE_SELL_STOP ||
              type==ORDER_TYPE_SELL_STOP_LIMIT)
         sell_volume+=volume;
      else
         return false;
   }

   double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   return (MathIsValidNumber(buy_volume) && MathIsValidNumber(sell_volume) &&
           buy_volume<=limit+tolerance && sell_volume<=limit+tolerance);
}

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
