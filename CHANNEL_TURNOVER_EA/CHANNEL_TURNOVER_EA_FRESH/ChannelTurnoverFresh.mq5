#property strict
#property version   "1.20"
#property description "CHANNEL TURNOVER EA: модульная реализация T1 и T2."

#include <Trade/Trade.mqh>
#include "Include/CTN/CTNMarket.mqh"
#include "Include/CTN/CTNInventory.mqh"
#include "Include/CTN/CTNPointExecution.mqh"
#include "Include/CTN/CTNPositionBook.mqh"
#include "Include/CTN/CTNPointPlanner.mqh"
#include "Include/CTN/CTNRotation.mqh"
#include "Include/CTN/CTNPointTransition.mqh"

input bool   EnableTrading       = false; // Защитный выключатель; включение требует отдельного разрешения владельца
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
   CYCLE_T2_PROCESSING,
   CYCLE_T2_ACTIVE,
   CYCLE_RECOVERY
};

enum ENUM_FIRST_BOUNDARY
{
   BOUNDARY_NONE = 0,
   BOUNDARY_UP   = 1,
   BOUNDARY_DOWN = -1
};

CTrade trade;
ENUM_CYCLE_STATE cycle_state=CYCLE_IDLE;
ENUM_FIRST_BOUNDARY first_boundary=BOUNDARY_NONE;
double cycle_t1=0.0;
double upper_boundary=0.0;
double lower_boundary=0.0;

string TAG_INITIAL_BUY   ="CTN:T1:INITIAL_BUY";
string TAG_INITIAL_SELL  ="CTN:T1:INITIAL_SELL";
string TAG_UP_BUY_STOP   ="CTN:T1:UP_BUY_STOP";
string TAG_UP_SELL_LIMIT ="CTN:T1:UP_SELL_LIMIT";
string TAG_DN_SELL_STOP  ="CTN:T1:DN_SELL_STOP";
string TAG_DN_BUY_LIMIT  ="CTN:T1:DN_BUY_LIMIT";

string StateKey()
{
   return StringFormat("CTN.%I64u.%s.state",StrategyMagic,_Symbol);
}
string PriceKey()
{
   return StringFormat("CTN.%I64u.%s.t1",StrategyMagic,_Symbol);
}
string DirectionKey()
{
   return StringFormat("CTN.%I64u.%s.direction",StrategyMagic,_Symbol);
}
void SaveState()
{
   GlobalVariableSet(StateKey(),(double)cycle_state);
   GlobalVariableSet(DirectionKey(),(double)first_boundary);
}

bool HasStrategyExposure()
{
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==StrategyMagic)
         return true;
   }
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC)==StrategyMagic)
         return true;
   }
   return false;
}

void EnterRecovery(const string reason)
{
   cycle_state=CYCLE_RECOVERY;
   SaveState();
   Print("CHANNEL TURNOVER: RECOVERY: ",reason,
         ". Автоматическое продолжение цикла остановлено.");
}

bool SendMarket(const ENUM_ORDER_TYPE type,const double lots,const string tag)
{
   bool ok=false;
   if(type==ORDER_TYPE_BUY)
      ok=trade.Buy(lots,_Symbol,0.0,0.0,0.0,tag);
   else if(type==ORDER_TYPE_SELL)
      ok=trade.Sell(lots,_Symbol,0.0,0.0,0.0,tag);

   double volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double actual_volume=trade.ResultVolume();
   if(!ok || trade.ResultRetcode()!=TRADE_RETCODE_DONE ||
      actual_volume+volume_step*0.25<lots)
   {
      PrintFormat("Не подтверждено полное открытие %s: requested=%.2f actual=%.2f retcode=%u %s",
                  tag,lots,actual_volume,trade.ResultRetcode(),trade.ResultRetcodeDescription());
      return false;
   }
   return true;
}

bool SendPending(const ENUM_ORDER_TYPE type,const double lots,
                 const double price,const string tag)
{
   bool ok=false;
   if(type==ORDER_TYPE_BUY_STOP)
      ok=trade.BuyStop(lots,price,_Symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);
   else if(type==ORDER_TYPE_SELL_LIMIT)
      ok=trade.SellLimit(lots,price,_Symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);
   else if(type==ORDER_TYPE_SELL_STOP)
      ok=trade.SellStop(lots,price,_Symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);
   else if(type==ORDER_TYPE_BUY_LIMIT)
      ok=trade.BuyLimit(lots,price,_Symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);

   if(!ok || !CTN_TradeResultAccepted(trade))
   {
      PrintFormat("Не подтверждено размещение %s: retcode=%u, %s",
                  tag,trade.ResultRetcode(),trade.ResultRetcodeDescription());
      return false;
   }

   ulong order_ticket=trade.ResultOrder();
   if(order_ticket==0)
   {
      Print("Не получен ticket отложенного ордера: ",tag);
      return false;
   }
   if(!CTN_StoreOrderTicket(StrategyMagic,_Symbol,tag,order_ticket))
   {
      // Не допускаем T1 ACTIVE с заявкой, ticket которой не попал в реестр.
      if(!CTN_CancelNewPointOrder(trade,order_ticket))
         PrintFormat("RECOVERY: не сохранён ticket %s; отмена order=%I64u не подтверждена",tag,order_ticket);
      return false;
   }
   return true;
}

bool BuildT1()
{
   if(!EnableTrading)
   {
      Print("EnableTrading=false: торговые операции отключены.");
      return false;
   }
   if(!CTN_IsHedgingAccount())
   {
      Print("T1 запрещена: для одновременных BUY и SELL нужен hedging-счёт.");
      return false;
   }
   if(HasStrategyExposure())
   {
      Print("T1 не запускается: уже существуют позиции или ордера этого советника.");
      return false;
   }

   double buy_lots=CTN_NormalizeVolume(_Symbol,InitialBuyLots);
   double sell_lots=CTN_NormalizeVolume(_Symbol,InitialSellLots);
   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(buy_lots<=0.0 || sell_lots<=0.0 || small_lots<=0.0 || big_lots<=0.0)
   {
      Print("T1 запрещена: объём не соответствует шагу/минимуму/максимуму символа.");
      return false;
   }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick) || tick.ask<=0.0 || tick.bid<=0.0)
   {
      Print("T1 запрещена: нет корректной котировки.");
      return false;
   }

   cycle_t1=CTN_NormalizePrice(_Symbol,(tick.ask+tick.bid)*0.5);
   upper_boundary=CTN_NormalizePrice(_Symbol,cycle_t1+ChannelStep);
   lower_boundary=CTN_NormalizePrice(_Symbol,cycle_t1-ChannelStep);
   if(ChannelStep<=0.0 || upper_boundary<=tick.ask || lower_boundary>=tick.bid)
   {
      Print("T1 запрещена: A должно быть положительным, обе границы должны быть за рынком.");
      return false;
   }

   cycle_state=CYCLE_T1_BUILDING;
   first_boundary=BOUNDARY_NONE;
   SaveState();
   GlobalVariableSet(PriceKey(),cycle_t1);

   if(!SendMarket(ORDER_TYPE_BUY,buy_lots,TAG_INITIAL_BUY))
   { EnterRecovery("не удалось подтвердить первоначальный BUY"); return false; }
   if(!SendMarket(ORDER_TYPE_SELL,sell_lots,TAG_INITIAL_SELL))
   { EnterRecovery("не удалось подтвердить первоначальный SELL"); return false; }

   if(!SendPending(ORDER_TYPE_BUY_STOP,small_lots,upper_boundary,TAG_UP_BUY_STOP))
   { EnterRecovery("не удалось подтвердить верхний BUY STOP"); return false; }
   if(!SendPending(ORDER_TYPE_SELL_LIMIT,big_lots,upper_boundary,TAG_UP_SELL_LIMIT))
   { EnterRecovery("не удалось подтвердить верхний SELL LIMIT"); return false; }
   if(!SendPending(ORDER_TYPE_SELL_STOP,small_lots,lower_boundary,TAG_DN_SELL_STOP))
   { EnterRecovery("не удалось подтвердить нижний SELL STOP"); return false; }
   if(!SendPending(ORDER_TYPE_BUY_LIMIT,big_lots,lower_boundary,TAG_DN_BUY_LIMIT))
   { EnterRecovery("не удалось подтвердить нижний BUY LIMIT"); return false; }

   cycle_state=CYCLE_T1_ACTIVE;
   SaveState();
   PrintFormat("T1 ACTIVE: BUY %.2f + SELL %.2f; 4 pending; T1=%.*f, upper=%.*f, lower=%.*f",
               buy_lots,sell_lots,_Digits,cycle_t1,_Digits,upper_boundary,
               _Digits,lower_boundary);
   return true;
}

void CaptureFirstBoundary(const ulong order_ticket)
{
   if(first_boundary!=BOUNDARY_NONE || order_ticket==0) return;

   ulong up1=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_UP_BUY_STOP);
   ulong up2=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_UP_SELL_LIMIT);
   ulong dn1=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_DN_SELL_STOP);
   ulong dn2=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_DN_BUY_LIMIT);

   if(order_ticket==up1 || order_ticket==up2)
      first_boundary=BOUNDARY_UP;
   else if(order_ticket==dn1 || order_ticket==dn2)
      first_boundary=BOUNDARY_DOWN;

   if(first_boundary!=BOUNDARY_NONE)
   {
      cycle_state=CYCLE_T2_PROCESSING;
      SaveState();
      Print("T2: первое исполнение зафиксировало направление ",
            (first_boundary==BOUNDARY_UP ? "ВВЕРХ" : "ВНИЗ"));
   }
}

bool CancelOppositeOrder(const ulong ticket,const string label)
{
   if(ticket==0)
   {
      EnterRecovery("не сохранён ticket противоположного ордера "+label);
      return false;
   }
   if(CTN_OrderHasAnyFill(ticket))
   {
      EnterRecovery("противоположный ордер уже получил исполнение: "+label);
      return false;
   }
   if(!CTN_OrderIsActive(ticket))
   {
      if(CTN_OrderIsAlreadyCancelled(ticket)) return true;
      EnterRecovery("противоположный ордер отсутствует без подтверждённой отмены: "+label);
      return false;
   }

   if(!CTN_CancelNewPointOrder(trade,ticket))
   {
      PrintFormat("Не подтверждена фактическая отмена %s ticket=%I64u; retcode=%u %s",
                  label,ticket,trade.ResultRetcode(),trade.ResultRetcodeDescription());
      EnterRecovery("отмена/отсутствие исполнения не подтверждены: "+label);
      return false;
   }
   return true;
}

void ProcessT2()
{
   if(cycle_state!=CYCLE_T1_ACTIVE && cycle_state!=CYCLE_T2_PROCESSING)
      return;

   ulong up_stop=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_UP_BUY_STOP);
   ulong up_limit=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_UP_SELL_LIMIT);
   ulong dn_stop=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_DN_SELL_STOP);
   ulong dn_limit=CTN_LoadOrderTicket(StrategyMagic,_Symbol,TAG_DN_BUY_LIMIT);

   if(first_boundary==BOUNDARY_NONE)
   {
      int detected=CTN_DetectFirstBoundary(up_stop,up_limit,dn_stop,dn_limit);
      if(detected==2)
      {
         EnterRecovery("первые исполнения верхней и нижней пар имеют одинаковую временную метку");
         return;
      }
      if(detected==1) first_boundary=BOUNDARY_UP;
      if(detected==-1) first_boundary=BOUNDARY_DOWN;
      if(first_boundary!=BOUNDARY_NONE)
      {
         cycle_state=CYCLE_T2_PROCESSING;
         SaveState();
      }
   }
   if(first_boundary==BOUNDARY_NONE) return;

   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   ulong selected_small=(first_boundary==BOUNDARY_UP ? up_stop : dn_stop);
   ulong selected_big=(first_boundary==BOUNDARY_UP ? up_limit : dn_limit);
   ulong opposite_one=(first_boundary==BOUNDARY_UP ? dn_stop : up_stop);
   ulong opposite_two=(first_boundary==BOUNDARY_UP ? dn_limit : up_limit);

   // T2 не завершается, пока обе заявки выбранной пары не исполнены полностью.
   if(!CTN_OrderIsFullyFilled(selected_small,small_lots,_Symbol) ||
      !CTN_OrderIsFullyFilled(selected_big,big_lots,_Symbol))
      return;

   // При проходе цены через обе границы встречные исполнения не трактуются как T2.
   if(!CancelOppositeOrder(opposite_one,"первый ордер противоположной пары")) return;
   if(!CancelOppositeOrder(opposite_two,"второй ордер противоположной пары")) return;

   // При движении вверх закрывается исходный SELL; при движении вниз — исходный BUY.
   string losing_comment=(first_boundary==BOUNDARY_UP ? TAG_INITIAL_SELL : TAG_INITIAL_BUY);
   ulong losing_ticket=CTN_FindPositionByComment(_Symbol,StrategyMagic,losing_comment);
   if(losing_ticket==0)
   {
      EnterRecovery("не найдена однозначно исходная убыточная позиция "+losing_comment);
      return;
   }

   if(!trade.PositionClose(losing_ticket) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
   {
      PrintFormat("Не удалось закрыть исходную убыточную позицию ticket=%I64u retcode=%u %s",
                  losing_ticket,trade.ResultRetcode(),trade.ResultRetcodeDescription());
      EnterRecovery("закрытие исходной убыточной позиции T2 не подтверждено");
      return;
   }
   if(CTN_PositionExistsByComment(_Symbol,StrategyMagic,losing_comment))
   {
      EnterRecovery("после команды закрытия исходная позиция всё ещё существует");
      return;
   }

   string survivor_comment=(first_boundary==BOUNDARY_UP ? TAG_INITIAL_BUY : TAG_INITIAL_SELL);
   if(!CTN_RegisterT2PositionBook(_Symbol,StrategyMagic,survivor_comment,
                                  selected_big,selected_small,big_lots,small_lots,
                                  SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)))
   {
      EnterRecovery("после T2 серверная книга не подтверждает три отдельные позиции и их логические роли");
      return;
   }

   cycle_state=CYCLE_T2_ACTIVE;
   SaveState();
   Print("T2 ACTIVE: подтверждены три позиции; сохранены их POSITION_IDENTIFIER и логические роли. ",
         "Исходная прибыльная позиция сохранена.");
}

int OnInit()
{
   trade.SetExpertMagicNumber(StrategyMagic);
   trade.SetDeviationInPoints(DeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   if(GlobalVariableCheck(StateKey()))
      cycle_state=(ENUM_CYCLE_STATE)(int)GlobalVariableGet(StateKey());
   if(GlobalVariableCheck(PriceKey()))
      cycle_t1=GlobalVariableGet(PriceKey());
   if(GlobalVariableCheck(DirectionKey()))
      first_boundary=(ENUM_FIRST_BOUNDARY)(int)GlobalVariableGet(DirectionKey());

   if(cycle_state==CYCLE_T1_BUILDING)
   {
      cycle_state=CYCLE_RECOVERY;
      SaveState();
      Print("Обнаружена незавершённая сборка T1 после перезапуска: включён RECOVERY.");
   }
   if(cycle_state==CYCLE_T1_ACTIVE || cycle_state==CYCLE_T2_PROCESSING)
      cycle_state=(first_boundary==BOUNDARY_NONE ? CYCLE_T1_ACTIVE : CYCLE_T2_PROCESSING);

   Print("CHANNEL TURNOVER EA загружен. Реализованы T1 и переход T2; ",
         "торговля разрешается только при EnableTrading=true.");
   return INIT_SUCCEEDED;
}

void OnTick()
{
   if(!EnableTrading) return;

   if(cycle_state==CYCLE_IDLE)
   {
      if(EnableTrading) BuildT1();
      return;
   }
   if(cycle_state==CYCLE_RECOVERY || cycle_state==CYCLE_T2_ACTIVE)
      return;

   ProcessT2();
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD || trans.deal==0) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)!=_Symbol) return;
   if((ulong)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=StrategyMagic) return;

   ulong order_ticket=(ulong)HistoryDealGetInteger(trans.deal,DEAL_ORDER);
   // Направление определяется ProcessT2 по полной истории исполнений,
   // чтобы сделки противоположных границ с одинаковым DEAL_TIME_MSC
   // не зависели от порядка доставки OnTradeTransaction.

   PrintFormat("Событие сделки: deal=%I64u order=%I64u entry=%d volume=%.2f price=%.*f",
               trans.deal,order_ticket,
               (int)HistoryDealGetInteger(trans.deal,DEAL_ENTRY),
               HistoryDealGetDouble(trans.deal,DEAL_VOLUME),
               _Digits,HistoryDealGetDouble(trans.deal,DEAL_PRICE));
}
