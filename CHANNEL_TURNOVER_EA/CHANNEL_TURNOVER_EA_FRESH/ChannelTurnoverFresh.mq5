#property strict
#property version   "1.00"
#property description "Новая независимая реализация CHANNEL TURNOVER EA: стартовая конструкция T1."

#include <Trade/Trade.mqh>

input bool   EnableTrading       = false; // Защитный выключатель: по умолчанию торговля запрещена
input ulong  StrategyMagic       = 81261208;
input double ChannelStep         = 10.0;   // A, в единицах цены инструмента
input double InitialBuyLots      = 1.00;
input double InitialSellLots     = 1.00;
input double ContinuationLots    = 0.70;
input double ReversalLots        = 1.00;
input uint   DeviationPoints     = 20;

enum ENUM_CYCLE_STATE
{
   CYCLE_IDLE = 0,
   CYCLE_T1_BUILDING,
   CYCLE_T1_ACTIVE,
   CYCLE_RECOVERY
};

CTrade trade;
ENUM_CYCLE_STATE cycle_state = CYCLE_IDLE;
double cycle_t1 = 0.0;
double upper_boundary = 0.0;
double lower_boundary = 0.0;

string TAG_INITIAL_BUY  = "CTN:T1:INITIAL_BUY";
string TAG_INITIAL_SELL = "CTN:T1:INITIAL_SELL";
string TAG_UP_BUY_STOP  = "CTN:T1:UP_BUY_STOP";
string TAG_UP_SELL_LIMIT= "CTN:T1:UP_SELL_LIMIT";
string TAG_DN_SELL_STOP = "CTN:T1:DN_SELL_STOP";
string TAG_DN_BUY_LIMIT = "CTN:T1:DN_BUY_LIMIT";

string StateKey()
{
   return StringFormat("CTN.%I64u.%s.state", StrategyMagic, _Symbol);
}

string PriceKey()
{
   return StringFormat("CTN.%I64u.%s.t1", StrategyMagic, _Symbol);
}

bool IsHedgingAccount()
{
   ENUM_ACCOUNT_MARGIN_MODE mode =
      (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   return (mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
}

double NormalizeVolume(const double lots)
{
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0 || lots < vmin || lots > vmax)
      return 0.0;
   double result = MathRound(lots / step) * step;
   int digits = 2;
   if(step == 1.0) digits = 0;
   else if(step == 0.1) digits = 1;
   else if(step == 0.001) digits = 3;
   return NormalizeDouble(result, digits);
}

double NormalizePrice(const double price)
{
   double tick_size = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick_size <= 0.0) tick_size = _Point;
   return NormalizeDouble(MathRound(price / tick_size) * tick_size, _Digits);
}

bool TradeResultAccepted()
{
   uint rc = trade.ResultRetcode();
   return (rc == TRADE_RETCODE_DONE ||
           rc == TRADE_RETCODE_PLACED ||
           rc == TRADE_RETCODE_DONE_PARTIAL);
}

bool HasStrategyExposure()
{
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == StrategyMagic)
         return true;
   }
   for(int i = OrdersTotal() - 1; i >= 0; --i)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) == _Symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC) == StrategyMagic)
         return true;
   }
   return false;
}

bool SendMarket(const ENUM_ORDER_TYPE type, const double lots, const string tag)
{
   bool ok = false;
   if(type == ORDER_TYPE_BUY)
      ok = trade.Buy(lots, _Symbol, 0.0, 0.0, 0.0, tag);
   else if(type == ORDER_TYPE_SELL)
      ok = trade.Sell(lots, _Symbol, 0.0, 0.0, 0.0, tag);

   if(!ok || !TradeResultAccepted())
   {
      PrintFormat("T1: не подтверждено открытие %s, retcode=%u, %s",
                  tag, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      return false;
   }
   return true;
}

bool SendPending(const ENUM_ORDER_TYPE type, const double lots,
                 const double price, const string tag)
{
   bool ok = false;
   if(type == ORDER_TYPE_BUY_STOP)
      ok = trade.BuyStop(lots, price, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, tag);
   else if(type == ORDER_TYPE_SELL_LIMIT)
      ok = trade.SellLimit(lots, price, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, tag);
   else if(type == ORDER_TYPE_SELL_STOP)
      ok = trade.SellStop(lots, price, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, tag);
   else if(type == ORDER_TYPE_BUY_LIMIT)
      ok = trade.BuyLimit(lots, price, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, tag);

   if(!ok || !TradeResultAccepted())
   {
      PrintFormat("T1: не подтверждено размещение %s, retcode=%u, %s",
                  tag, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      return false;
   }
   return true;
}

// Неуспешная частичная сборка не считается T1. Удаляются только заявки
// данного советника; открытые позиции не закрываются автоматически по догадке.
void EnterRecovery(const string reason)
{
   cycle_state = CYCLE_RECOVERY;
   GlobalVariableSet(StateKey(), (double)cycle_state);
   Print("CHANNEL TURNOVER: RECOVERY: ", reason,
         ". Автоматическое продолжение цикла остановлено.");
}

bool BuildT1()
{
   if(!EnableTrading)
   {
      Print("EnableTrading=false: торговые операции отключены.");
      return false;
   }
   if(!IsHedgingAccount())
   {
      Print("T1 запрещена: для одновременных BUY и SELL нужен hedging-счёт.");
      return false;
   }
   if(HasStrategyExposure())
   {
      Print("T1 не запускается: уже существуют позиции или ордера этого советника.");
      return false;
   }

   double buy_lots  = NormalizeVolume(InitialBuyLots);
   double sell_lots = NormalizeVolume(InitialSellLots);
   double small_lots= NormalizeVolume(ContinuationLots);
   double big_lots  = NormalizeVolume(ReversalLots);
   if(buy_lots <= 0 || sell_lots <= 0 || small_lots <= 0 || big_lots <= 0)
   {
      Print("T1 запрещена: объём не соответствует ограничениям символа.");
      return false;
   }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick) || tick.ask <= 0 || tick.bid <= 0)
   {
      Print("T1 запрещена: нет корректной котировки.");
      return false;
   }

   cycle_t1 = NormalizePrice((tick.ask + tick.bid) * 0.5);
   upper_boundary = NormalizePrice(cycle_t1 + ChannelStep);
   lower_boundary = NormalizePrice(cycle_t1 - ChannelStep);
   if(ChannelStep <= 0.0 || upper_boundary <= tick.ask || lower_boundary >= tick.bid)
   {
      Print("T1 запрещена: A должно быть положительным и границы должны быть за рынком.");
      return false;
   }

   cycle_state = CYCLE_T1_BUILDING;
   GlobalVariableSet(StateKey(), (double)cycle_state);
   GlobalVariableSet(PriceKey(), cycle_t1);

   trade.SetExpertMagicNumber(StrategyMagic);
   trade.SetDeviationInPoints(DeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   // Начальные 2 рыночные позиции и 4 отложенных ордера создаются в T1.
   if(!SendMarket(ORDER_TYPE_BUY, buy_lots, TAG_INITIAL_BUY))
   { EnterRecovery("не удалось подтвердить первоначальный BUY"); return false; }

   if(!SendMarket(ORDER_TYPE_SELL, sell_lots, TAG_INITIAL_SELL))
   { EnterRecovery("не удалось подтвердить первоначальный SELL"); return false; }

   if(!SendPending(ORDER_TYPE_BUY_STOP, small_lots, upper_boundary, TAG_UP_BUY_STOP))
   { EnterRecovery("не удалось подтвердить верхний BUY STOP"); return false; }

   if(!SendPending(ORDER_TYPE_SELL_LIMIT, big_lots, upper_boundary, TAG_UP_SELL_LIMIT))
   { EnterRecovery("не удалось подтвердить верхний SELL LIMIT"); return false; }

   if(!SendPending(ORDER_TYPE_SELL_STOP, small_lots, lower_boundary, TAG_DN_SELL_STOP))
   { EnterRecovery("не удалось подтвердить нижний SELL STOP"); return false; }

   if(!SendPending(ORDER_TYPE_BUY_LIMIT, big_lots, lower_boundary, TAG_DN_BUY_LIMIT))
   { EnterRecovery("не удалось подтвердить нижний BUY LIMIT"); return false; }

   cycle_state = CYCLE_T1_ACTIVE;
   GlobalVariableSet(StateKey(), (double)cycle_state);
   PrintFormat("T1 ACTIVE: BUY %.2f + SELL %.2f; 4 pending; T1=%.*f, upper=%.*f, lower=%.*f",
               buy_lots, sell_lots, _Digits, cycle_t1,
               _Digits, upper_boundary, _Digits, lower_boundary);
   return true;
}

int OnInit()
{
   trade.SetExpertMagicNumber(StrategyMagic);
   trade.SetDeviationInPoints(DeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   if(GlobalVariableCheck(StateKey()))
      cycle_state = (ENUM_CYCLE_STATE)(int)GlobalVariableGet(StateKey());

   if(GlobalVariableCheck(PriceKey()))
      cycle_t1 = GlobalVariableGet(PriceKey());

   Print("Новая независимая версия CHANNEL TURNOVER EA загружена. ",
         "Текущий этап реализации: стартовая конструкция T1.");
   return INIT_SUCCEEDED;
}

void OnTick()
{
   if(cycle_state == CYCLE_IDLE)
   {
      if(EnableTrading)
         BuildT1();
      return;
   }

   if(cycle_state == CYCLE_RECOVERY)
      return;

   // T2 и последующие переходы подключаются отдельными этапами.
   // До их реализации советник не создаёт повторные заявки и не меняет позиции.
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.deal == 0)
      return;
   if(!HistoryDealSelect(trans.deal))
      return;
   if(HistoryDealGetString(trans.deal, DEAL_SYMBOL) != _Symbol)
      return;
   if((ulong)HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != StrategyMagic)
      return;

   PrintFormat("Событие сделки: deal=%I64u order=%I64u entry=%d volume=%.2f price=%.*f",
               trans.deal,
               (ulong)HistoryDealGetInteger(trans.deal, DEAL_ORDER),
               (int)HistoryDealGetInteger(trans.deal, DEAL_ENTRY),
               HistoryDealGetDouble(trans.deal, DEAL_VOLUME),
               _Digits, HistoryDealGetDouble(trans.deal, DEAL_PRICE));
}
