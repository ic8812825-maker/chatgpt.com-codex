#property strict
#property version   "1.30"
#property description "CHANNEL TURNOVER EA: T1, T2, T3 и повторяющийся цикл точек."

// CTNRotation сохраняет намерение закрытия и подтверждает его checkpoint
// до отправки торгового запроса.
bool SaveState();

#include <Trade/Trade.mqh>

input bool   EnableTrading       = false; // Защитный выключатель; включение требует отдельного разрешения владельца
input ulong  StrategyMagic       = 81261208;
input double ChannelStepPoints   = 300.0;  // A, в пунктах (points) символа
input double InitialBuyLots      = 1.00;
input double InitialSellLots     = 1.00;
input double ContinuationLots    = 0.70;
input double ReversalLots        = 1.00;
input uint   DeviationPoints     = 20;

// Перевод шага канала из пунктов символа в абсолютную цену.
double CTN_ChannelStepPrice()
{
   double point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   if(point<=0.0 || ChannelStepPoints<=0.0) return 0.0;
   return ChannelStepPoints*point;
}

enum ENUM_CYCLE_STATE
{
   CYCLE_IDLE = 0,
   CYCLE_T1_BUILDING,
   CYCLE_T1_ACTIVE,
   CYCLE_T2_PROCESSING,
   CYCLE_T2_ACTIVE,
   CYCLE_T3_WAITING,
   CYCLE_POINTS_WAITING,
   CYCLE_RECOVERY,
   // Durable barrier: rotation and 3-position validation completed;
   // the financial ledger must decide before the next pending pair exists.
   CYCLE_FINANCIAL_GATE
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
int cycle_generation=2;
double previous_point=0.0;
double latest_point=0.0;
double target_point=0.0;

// Magic Number изолирует экземпляры по символам. Все торговые и учётные
// операции этого окна используют один и тот же вычисленный идентификатор.
ulong InstanceMagic()
{
   return CTN_SymbolMagic(StrategyMagic,_Symbol);
}
string CTN_CurrentPointLabel()
{
   if(cycle_state==CYCLE_IDLE) return "ОЖИДАНИЕ T1";
   if(cycle_state==CYCLE_T1_BUILDING || cycle_state==CYCLE_T1_ACTIVE)
      return "T1";
   if(cycle_state==CYCLE_T2_PROCESSING || cycle_state==CYCLE_T2_ACTIVE)
      return "T2";
   if(cycle_state==CYCLE_T3_WAITING)
      return "T3";
   if(cycle_state==CYCLE_POINTS_WAITING)
      return StringFormat("T%d",cycle_generation+1);
   if(cycle_state==CYCLE_FINANCIAL_GATE)
      return StringFormat("T%d",cycle_generation);
   if(cycle_state==CYCLE_RECOVERY)
      return "RECOVERY";
   return "НЕИЗВЕСТНО";
}

string CTN_PositionSideText(const ENUM_POSITION_TYPE type)
{
   return (type==POSITION_TYPE_BUY ? "BUY" : "SELL");
}

string CTN_PositionRoleShort(const string comment)
{
   if(StringFind(comment,"INITIAL_BUY")>=0) return "T1 BUY";
   if(StringFind(comment,"INITIAL_SELL")>=0) return "T1 SELL";
   if(StringFind(comment,"POINT:BIG")>=0) return "LIMIT";
   if(StringFind(comment,"POINT:SMALL")>=0) return "STOP";
   return "";
}

string CTN_OrderTypeText(const ENUM_ORDER_TYPE type)
{
   switch(type)
   {
      case ORDER_TYPE_BUY_STOP:       return "BUY STOP";
      case ORDER_TYPE_SELL_STOP:      return "SELL STOP";
      case ORDER_TYPE_BUY_LIMIT:      return "BUY LIMIT";
      case ORDER_TYPE_SELL_LIMIT:     return "SELL LIMIT";
      case ORDER_TYPE_BUY_STOP_LIMIT: return "BUY STOP-LIMIT";
      case ORDER_TYPE_SELL_STOP_LIMIT:return "SELL STOP-LIMIT";
      default:                        return "OTHER";
   }
}

void CTN_UpdateFinancialCalculationPanel()
{
   string current_t=CTN_CurrentPointLabel();
   string position_rows[];
   string order_rows[];
   ulong magic=InstanceMagic();

   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=magic)
         continue;

      string role=CTN_PositionRoleShort(PositionGetString(POSITION_COMMENT));
      string item=CTN_PositionSideText((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE))+
                  " "+DoubleToString(PositionGetDouble(POSITION_VOLUME),2);
      if(role!="") item+=" ["+role+"]";
      int n=ArraySize(position_rows);
      if(ArrayResize(position_rows,n+1)!=n+1) break;
      position_rows[n]=item;
   }

   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0 || !OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol ||
         (ulong)OrderGetInteger(ORDER_MAGIC)!=magic)
         continue;

      string item=CTN_OrderTypeText((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE))+
                  " "+DoubleToString(OrderGetDouble(ORDER_VOLUME_CURRENT),2)+
                  " @"+DoubleToString(OrderGetDouble(ORDER_PRICE_OPEN),_Digits);
      int n=ArraySize(order_rows);
      if(ArrayResize(order_rows,n+1)!=n+1) break;
      order_rows[n]=item;
   }

   int rows=ArraySize(position_rows);
   if(ArraySize(order_rows)>rows) rows=ArraySize(order_rows);
   if(rows<1) rows=1;

   // Comment() использует пропорциональный шрифт, поэтому не имитируем
   // псевдографическую таблицу пробелами фиксированной ширины. Короткие
   // значения и одинаковые разделители сохраняют читаемость на разных DPI.
   string table="СОСТОЯНИЕ ЦИКЛА\n";
   table+="Текущий T | Открытые позиции | Ордера\n";
   table+="----------------------------------------\n";
   for(int row=0;row<rows;row++)
   {
      string point=(row==0 ? current_t : "");
      string position=(row<ArraySize(position_rows) ? position_rows[row] : "—");
      string order=(row<ArraySize(order_rows) ? order_rows[row] : "—");
      table+=point+" | "+position+" | "+order+"\n";
   }

   if(g_cycle_identity_sequence==0)
   {
      Comment(table);
      return;
   }

   CTN_FINANCIAL_STATE financial_state;
   if(!CTN_FinancialReadState(InstanceMagic(),_Symbol,
                              g_cycle_identity_sequence,financial_state) ||
      !financial_state.loss_ready ||
      !MathIsValidNumber(financial_state.initial_loss) ||
      financial_state.initial_loss<=0.0)
   {
      table+="\nФИНАНСОВЫЙ РАСЧЁТ ЦИКЛА\nОжидание подтверждённого убытка T2.";
      Comment(table);
      return;
   }

   double initial_loss=-MathAbs(financial_state.initial_loss);
   double required_profit=2.0*MathAbs(financial_state.initial_loss);
   double cycle_result=initial_loss+required_profit;
   if(!MathIsValidNumber(required_profit) ||
      !MathIsValidNumber(cycle_result) ||
      required_profit<=0.0 || cycle_result<=0.0)
   {
      table+="\nФИНАНСОВЫЙ РАСЧЁТ ЦИКЛА\nRECOVERY: некорректные значения.";
      Comment(table);
      return;
   }

   string currency=AccountInfoString(ACCOUNT_CURRENCY);
   string status=(financial_state.target_reached ?
                  "ЦЕЛЬ ДОСТИГНУТА — закрытие цикла" :
                  "Цель рассчитывается по убытку T2");
   table+="\nФИНАНСОВЫЙ РАСЧЁТ ЦИКЛА #"+
          StringFormat("%I64u",g_cycle_identity_sequence)+"\n";
   table+="Первоначальный убыток: "+DoubleToString(initial_loss,2)+" "+currency+"\n";
   table+="Необходимая прибыль: +"+DoubleToString(required_profit,2)+" "+currency+"\n";
   table+="Итог цикла: +"+DoubleToString(cycle_result,2)+" "+currency+"\n";
   table+=status;
   Comment(table);
}

string InstanceLockKey()
{
   // Блокировка общая для символа: другой StrategyMagic не должен
   // запускать второй экземпляр этой же торговой системы на том же рынке.
   return StringFormat("CTN.%s.instance_lock",_Symbol);
}

double g_instance_lock_value=0.0;
bool g_instance_lock_owned=false;
bool g_restore_waiting_for_history=false;
int g_checkpoint_active_slot=-1;
double g_checkpoint_sequence=0.0;
bool g_checkpoint_loaded=false;
bool g_checkpoint_corrupt=false;
bool g_checkpoint_commit_uncertain=false;
bool g_checkpoint_registry_unsealed=false;
bool g_checkpoint_registry_mismatch=false;
ulong g_cycle_identity_sequence=0;
enum ENUM_CTN_CHECKPOINT_SAVE_RESULT
{
   CTN_SAVE_NOT_STARTED=0,
   CTN_SAVE_ABORTED_BEFORE_COMMIT=1,
   CTN_SAVE_COMMIT_PUBLISHED_UNVERIFIED=2,
   CTN_SAVE_CONFIRMED=3,
   CTN_SAVE_AMBIGUOUS=4,
   CTN_SAVE_BLOCKED=5
};
ENUM_CTN_CHECKPOINT_SAVE_RESULT g_checkpoint_save_result=CTN_SAVE_NOT_STARTED;

// Подключаем модули после объявления общих типов и состояния EA:
// RecoveryManager и Rotation используют состояние основного файла.
#include "Include/CTN/CTNMarket.mqh"
#include "Include/CTN/CTNInstance.mqh"
#include "Include/CTN/CTNInventory.mqh"
#include "Include/CTN/CTNIdentity.mqh"
#include "Include/CTN/CTNOperationJournal.mqh"
#include "Include/CTN/CTNRecoveryManager.mqh"
#include "Include/CTN/CTNFinancialLedger.mqh"
#include "Include/CTN/CTNPointExecution.mqh"
#include "Include/CTN/CTNPositionBook.mqh"
#include "Include/CTN/CTNPointPlanner.mqh"
#include "Include/CTN/CTNRotation.mqh"
#include "Include/CTN/CTNPointTransition.mqh"


bool AcquireInstanceLock()
{
   string key=InstanceLockKey();
   if(!GlobalVariableCheck(key) && GlobalVariableSet(key,0.0)==0)
      return false;

   double current=GlobalVariableGet(key);
   datetime now=TimeLocal();
   // Истёкший heartbeat не доказывает остановку прежнего экземпляра:
   // терминал мог быть временно приостановлен или потерять соединение.
   // Поэтому автоматический перехват ненулевой блокировки запрещён.
   // После аварийного завершения терминала требуется ручная сверка и снятие
   // stale-lock только после подтверждения, что прежний экземпляр остановлен.
   if(current!=0.0)
   {
      double age=(double)now-current;
      PrintFormat("Блокировка символа %s уже занята (heartbeat=%.0f, возраст=%.0f сек.). "
                  "Автоматический перехват запрещён: отсутствие heartbeat не доказывает остановку владельца.",
                  _Symbol,current,age);
      return false;
   }

   double lease=(double)now;
   if(!GlobalVariableSetOnCondition(key,lease,current))
   {
      PrintFormat("Не удалось атомарно захватить блокировку символа %s.",_Symbol);
      return false;
   }
   g_instance_lock_value=lease;
   g_instance_lock_owned=true;
   if(!EventSetTimer(10))
   {
      ReleaseInstanceLock();
      PrintFormat("Не удалось запустить heartbeat блокировки %s; запуск отменён.",_Symbol);
      return false;
   }
   return true;
}

void ReleaseInstanceLock()
{
   EventKillTimer();
   if(!g_instance_lock_owned) return;
   GlobalVariableSetOnCondition(InstanceLockKey(),0.0,g_instance_lock_value);
   g_instance_lock_owned=false;
   g_instance_lock_value=0.0;
}

void OnTimer()
{
   if(!g_instance_lock_owned) return;
   double next_lease=(double)TimeLocal();
   if(next_lease==g_instance_lock_value) return;
   if(!GlobalVariableSetOnCondition(InstanceLockKey(),next_lease,g_instance_lock_value))
   {
      g_instance_lock_owned=false;
      PrintFormat("КРИТИЧЕСКИ: экземпляр потерял блокировку символа %s. Торговые действия заблокированы.",
                  _Symbol);
      return;
   }
   g_instance_lock_value=next_lease;
   if(g_restore_waiting_for_history) CTN_ValidateRestoredTradingState();
}

bool HasLegacyMagicExposure()
{
   string legacy_state=StringFormat("CTN.%I64u.%s.state",StrategyMagic,_Symbol);
   if(InstanceMagic()!=StrategyMagic && GlobalVariableCheck(legacy_state) &&
      (int)GlobalVariableGet(legacy_state)!=CYCLE_IDLE)
      return true;
   if(InstanceMagic()==StrategyMagic) return false;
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

string TAG_INITIAL_BUY   ="CTN:T1:INITIAL_BUY";
string TAG_INITIAL_SELL  ="CTN:T1:INITIAL_SELL";
string TAG_UP_BUY_STOP   ="CTN:T1:UP_BUY_STOP";
string TAG_UP_SELL_LIMIT ="CTN:T1:UP_SELL_LIMIT";
string TAG_DN_SELL_STOP  ="CTN:T1:DN_SELL_STOP";
string TAG_DN_BUY_LIMIT  ="CTN:T1:DN_BUY_LIMIT";

string StateKey()
{
   return StringFormat("CTN.%I64u.%s.state",CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
}
string PriceKey()
{
   return StringFormat("CTN.%I64u.%s.t1",CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
}
string DirectionKey()
{
   return StringFormat("CTN.%I64u.%s.direction",CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
}
string GenerationKey()
{
   return StringFormat("CTN.%I64u.%s.generation",CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
}
string PreviousPointKey()
{
   return StringFormat("CTN.%I64u.%s.previous",CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
}
string LatestPointKey()
{
   return StringFormat("CTN.%I64u.%s.latest",CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
}
string TargetPointKey()
{
   return StringFormat("CTN.%I64u.%s.target",CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
}
// Checkpoint хранится в двух независимых слотах. Поля не перезаписывают
// активный подтверждённый слот; commit-маркер нового слота публикуется последним.
string CheckpointSlotKey(const int slot,const string field)
{
   return StringFormat("CTN.C.%I64u.%s.%d.%s",
                       CTN_SymbolMagic(StrategyMagic,_Symbol),
                       CTN_KeyFingerprint(_Symbol),slot,field);
}

// Диагностический отпечаток реестров текущего экземпляра, а не доказательство
// абсолютной идентичности: две 32-битные суммы теоретически могут столкнуться.
// Совпадение отпечатка НЕ заменяет сверку позиций, ордеров, fills, ролей и истории
// в CTN_ValidateRestoredTradingState. 64-битные ID остаются строками в именах GV.
bool CTN_RegistryFingerprint(double &fingerprint_a,double &fingerprint_b)
{
   ulong magic=CTN_SymbolMagic(StrategyMagic,_Symbol);
   ulong cycle_sequence=CTN_GetCycleSequenceContext();
   uint instance_scope_hash=CTN_KeyHash(StringFormat("%I64u|%s",magic,_Symbol));
   string instance_scope=StringFormat("%08X",instance_scope_hash);
   string prefixes[10];
   prefixes[0]=StringFormat("CTN.O%s.",instance_scope);
   prefixes[1]=StringFormat("CTN.OX%s.",instance_scope);
   prefixes[2]=StringFormat("CTN.I%s.",instance_scope);
   prefixes[3]=StringFormat("CTN.R.%s.",instance_scope);
   prefixes[4]=StringFormat("CTN.L.%s.",instance_scope);
   prefixes[5]=StringFormat("CTN.%I64u.%s.",magic,_Symbol);
   prefixes[6]="";
   prefixes[7]="";
   prefixes[8]="";
   prefixes[9]="";

   if(cycle_sequence==1)
   {
      // Совместимость с историческими ключами первого цикла.
      prefixes[6]=StringFormat("CTN.T.%I64u.%s.",
                               magic,CTN_KeyFingerprint(_Symbol));
      prefixes[7]=StringFormat("CTN.X.%I64u.%u.",magic,CTN_KeyHash(_Symbol));
   }
   else if(cycle_sequence>1)
   {
      uint cycle_scope_hash=CTN_KeyHash(StringFormat("%I64u|%s|%I64u",
                                                     magic,_Symbol,cycle_sequence));
      prefixes[8]=StringFormat("CTN.T.%08X.%I64u.",
                               cycle_scope_hash,cycle_sequence);
      prefixes[9]=StringFormat("CTN.X.%08X.%I64u.",
                               cycle_scope_hash,cycle_sequence);
   }

   uint hash_a=0,hash_b=0,count=0;
   for(int i=0;i<GlobalVariablesTotal();i++)
   {
      string name=GlobalVariableName(i);
      bool belongs=false;
      for(int p=0;p<10;p++)
      {
         // Пустой элемент не является префиксом реестра и должен игнорироваться.
         if(prefixes[p]=="") continue;
         if(StringFind(name,prefixes[p])==0) { belongs=true; break; }
      }
      if(!belongs) continue;
      double value=GlobalVariableGet(name);
      if(!MathIsValidNumber(value)) return false;
      string record=name+"="+DoubleToString(value,16);
      hash_a^=CTN_KeyHash(record);
      hash_b+=CTN_KeyHashSecondary(record);
      count++;
   }
   hash_a^=CTN_KeyHash(IntegerToString((int)count));
   hash_b+=CTN_KeyHashSecondary(IntegerToString((int)count));
   fingerprint_a=(double)hash_a;
   fingerprint_b=(double)hash_b;
   return true;
}

bool CTN_ReadCheckpointSlot(const int slot,double &sequence,int &state,
                            int &direction,double &price,int &generation,
                            double &previous,double &latest,double &target,
                            int &format_version,double &registry_a,
                            double &registry_b,double &cycle_identity_sequence)
{
   string commit_key=CheckpointSlotKey(slot,"commit");
   if(!GlobalVariableCheck(commit_key)) return false;
   sequence=GlobalVariableGet(commit_key);
   if(!MathIsValidNumber(sequence) || sequence<=0.0 ||
      sequence!=MathFloor(sequence) || sequence>9007199254740000.0)
      return false;

   string version_key=CheckpointSlotKey(slot,"version");
   if(!GlobalVariableCheck(version_key)) return false;
   double version=GlobalVariableGet(version_key);
   if(!MathIsValidNumber(version) || (version!=1.0 && version!=2.0 && version!=3.0))
      return false;
   format_version=(int)version;

   int field_count=(format_version==1 ? 7 : (format_version==2 ? 9 : 10));
   string keys[10];
   keys[0]=CheckpointSlotKey(slot,"state");
   keys[1]=CheckpointSlotKey(slot,"dir");
   keys[2]=CheckpointSlotKey(slot,"t1");
   keys[3]=CheckpointSlotKey(slot,"gen");
   keys[4]=CheckpointSlotKey(slot,"prev");
   keys[5]=CheckpointSlotKey(slot,"last");
   keys[6]=CheckpointSlotKey(slot,"target");
   keys[7]=CheckpointSlotKey(slot,"registry_a");
   keys[8]=CheckpointSlotKey(slot,"registry_b");
   keys[9]=CheckpointSlotKey(slot,"cycle_id");
   for(int i=0;i<field_count;i++) if(!GlobalVariableCheck(keys[i])) return false;

   double values[10];
   for(int i=0;i<field_count;i++)
   {
      values[i]=GlobalVariableGet(keys[i]);
      if(!MathIsValidNumber(values[i])) return false;
   }
   state=(int)values[0];
   direction=(int)values[1];
   price=values[2];
   generation=(int)values[3];
   previous=values[4];
   latest=values[5];
   target=values[6];
   registry_a=(format_version>=2 ? values[7] : 0.0);
   registry_b=(format_version>=2 ? values[8] : 0.0);
   cycle_identity_sequence=(format_version>=3 ? values[9] : 0.0);
   if(values[0]!=(double)state || values[1]!=(double)direction ||
      values[3]!=(double)generation ||
      state<(int)CYCLE_IDLE || state>(int)CYCLE_FINANCIAL_GATE ||
      direction<(int)BOUNDARY_DOWN || direction>(int)BOUNDARY_UP ||
      generation<2 || price<0.0)
      return false;
   if(format_version>=2 &&
      (registry_a<0.0 || registry_a>4294967295.0 ||
       registry_b<0.0 || registry_b>4294967295.0 ||
       registry_a!=MathFloor(registry_a) || registry_b!=MathFloor(registry_b)))
      return false;
   if(!MathIsValidNumber(cycle_identity_sequence) ||
      cycle_identity_sequence<0.0 || cycle_identity_sequence>9007199254740991.0 ||
      cycle_identity_sequence!=MathFloor(cycle_identity_sequence) ||
      (state!=CYCLE_IDLE && state!=CYCLE_RECOVERY && cycle_identity_sequence<=0.0))
      return false;
   return true;
}
bool LoadState()
{
   double seq0=0.0,seq1=0.0,p0=0.0,p1=0.0,pr0=0.0,pr1=0.0,
          la0=0.0,la1=0.0,ta0=0.0,ta1=0.0,ra0=0.0,ra1=0.0,rb0=0.0,rb1=0.0,
          ci0=0.0,ci1=0.0;
   int st0=0,st1=0,di0=0,di1=0,ge0=0,ge1=0,ver0=0,ver1=0;
   bool v0=CTN_ReadCheckpointSlot(0,seq0,st0,di0,p0,ge0,pr0,la0,ta0,ver0,ra0,rb0,ci0);
   bool v1=CTN_ReadCheckpointSlot(1,seq1,st1,di1,p1,ge1,pr1,la1,ta1,ver1,ra1,rb1,ci1);
   bool marker0=GlobalVariableCheck(CheckpointSlotKey(0,"commit")) &&
                GlobalVariableGet(CheckpointSlotKey(0,"commit"))>0.0;
   bool marker1=GlobalVariableCheck(CheckpointSlotKey(1,"commit")) &&
                GlobalVariableGet(CheckpointSlotKey(1,"commit"))>0.0;

   int selected=-1;
   if((marker0 && !v0) || (marker1 && !v1))
   {
      g_checkpoint_corrupt=true;
      return false;
   }
   if(v0 && v1)
   {
      if(seq0==seq1)
      {
         if(st0!=st1 || di0!=di1 || p0!=p1 || ge0!=ge1 ||
            pr0!=pr1 || la0!=la1 || ta0!=ta1 ||
            ver0!=ver1 || ra0!=ra1 || rb0!=rb1 || ci0!=ci1)
         {
            g_checkpoint_corrupt=true;
            return false;
         }
         selected=0;
      }
      else selected=(seq0>seq1 ? 0 : 1);
   }
   else if(v0) selected=0;
   else if(v1) selected=1;

   if(selected>=0)
   {
      double live_a=0.0,live_b=0.0;
      if(!CTN_RegistryFingerprint(live_a,live_b))
      {
         g_checkpoint_registry_unsealed=true;
         return false;
      }
      if(selected==0)
      {
         g_checkpoint_sequence=seq0; cycle_state=(ENUM_CYCLE_STATE)st0;
         first_boundary=(ENUM_FIRST_BOUNDARY)di0; cycle_t1=p0;
         cycle_generation=ge0; previous_point=pr0; latest_point=la0; target_point=ta0;
         g_checkpoint_registry_unsealed=(ver0==1);
         g_checkpoint_registry_mismatch=(ver0>=2 && (ra0!=live_a || rb0!=live_b));
         g_cycle_identity_sequence=(ulong)ci0;
      }
      else
      {
         g_checkpoint_sequence=seq1; cycle_state=(ENUM_CYCLE_STATE)st1;
         first_boundary=(ENUM_FIRST_BOUNDARY)di1; cycle_t1=p1;
         cycle_generation=ge1; previous_point=pr1; latest_point=la1; target_point=ta1;
         g_checkpoint_registry_unsealed=(ver1==1);
         g_checkpoint_registry_mismatch=(ver1>=2 && (ra1!=live_a || rb1!=live_b));
         g_cycle_identity_sequence=(ulong)ci1;
      }
      g_checkpoint_active_slot=selected;
      g_checkpoint_loaded=true;
   }
   else if(marker0 || marker1)
   {
      g_checkpoint_corrupt=true;
      return false;
   }
   else if(GlobalVariableCheck(StateKey()))
   {
      cycle_state=(ENUM_CYCLE_STATE)(int)GlobalVariableGet(StateKey());
      if(GlobalVariableCheck(PriceKey())) cycle_t1=GlobalVariableGet(PriceKey());
      if(GlobalVariableCheck(DirectionKey())) first_boundary=(ENUM_FIRST_BOUNDARY)(int)GlobalVariableGet(DirectionKey());
      if(GlobalVariableCheck(GenerationKey())) cycle_generation=(int)GlobalVariableGet(GenerationKey());
      if(GlobalVariableCheck(PreviousPointKey())) previous_point=GlobalVariableGet(PreviousPointKey());
      if(GlobalVariableCheck(LatestPointKey())) latest_point=GlobalVariableGet(LatestPointKey());
      if(GlobalVariableCheck(TargetPointKey())) target_point=GlobalVariableGet(TargetPointKey());
      g_checkpoint_loaded=true;
      g_checkpoint_registry_unsealed=true;
      g_cycle_identity_sequence=0;
   }
   else
   {
      cycle_state=CYCLE_IDLE;
      g_cycle_identity_sequence=0;
      g_checkpoint_loaded=true;
   }

   if(cycle_t1>0.0 && CTN_ChannelStepPrice()>0.0)
   {
      upper_boundary=CTN_NormalizePrice(_Symbol,cycle_t1+CTN_ChannelStepPrice());
      lower_boundary=CTN_NormalizePrice(_Symbol,cycle_t1-CTN_ChannelStepPrice());
   }
   return true;
}
bool SaveState()
{
   g_checkpoint_save_result=CTN_SAVE_NOT_STARTED;
   if(g_checkpoint_corrupt)
   {
      g_checkpoint_save_result=CTN_SAVE_BLOCKED;
      Print("Checkpoint повреждён: автоматическая перезапись слотов запрещена.");
      return false;
   }
   if(!g_checkpoint_loaded && GlobalVariableCheck(StateKey()))
   {
      g_checkpoint_save_result=CTN_SAVE_BLOCKED;
      Print("Checkpoint не загружен: перезапись запрещена.");
      return false;
   }

   if(g_cycle_identity_sequence>9007199254740991.0 ||
      (cycle_state!=CYCLE_IDLE && cycle_state!=CYCLE_RECOVERY &&
       g_cycle_identity_sequence==0))
   {
      g_checkpoint_save_result=CTN_SAVE_BLOCKED;
      return false;
   }
   double registry_a=0.0,registry_b=0.0;
   if(!CTN_RegistryFingerprint(registry_a,registry_b))
   {
      g_checkpoint_save_result=CTN_SAVE_BLOCKED;
      return false;
   }
   int slot=(g_checkpoint_active_slot==0 ? 1 : 0);
   double next_sequence=g_checkpoint_sequence+1.0;
   if(next_sequence<=0.0 || next_sequence>9007199254740000.0)
   {
      g_checkpoint_save_result=CTN_SAVE_BLOCKED;
      return false;
   }

   string commit_key=CheckpointSlotKey(slot,"commit");
   if(GlobalVariableCheck(commit_key))
   {
      double prior_commit=GlobalVariableGet(commit_key);
      if(prior_commit>0.0)
      {
         double prior_seq=0.0,prior_price=0.0,prior_prev=0.0,prior_latest=0.0,prior_target=0.0;
         double prior_a=0.0,prior_b=0.0,prior_cycle_id=0.0;
         int prior_state=0,prior_direction=0,prior_generation=0,prior_version=0;
         bool prior_valid=CTN_ReadCheckpointSlot(slot,prior_seq,prior_state,
                                                 prior_direction,prior_price,
                                                 prior_generation,prior_prev,
                                                 prior_latest,prior_target,
                                                 prior_version,prior_a,prior_b,
                                                 prior_cycle_id);
         if(prior_commit>=next_sequence)
         {
            if(prior_valid && prior_seq==next_sequence &&
               prior_state==(int)cycle_state && prior_direction==(int)first_boundary &&
               prior_price==cycle_t1 && prior_generation==cycle_generation &&
               prior_prev==previous_point && prior_latest==latest_point &&
               prior_target==target_point && prior_version==3 &&
               prior_a==registry_a && prior_b==registry_b &&
               prior_cycle_id==(double)g_cycle_identity_sequence)
            {
               g_checkpoint_active_slot=slot;
               g_checkpoint_sequence=prior_seq;
               g_checkpoint_loaded=true;
               g_checkpoint_registry_unsealed=false;
               g_checkpoint_registry_mismatch=false;
               g_checkpoint_commit_uncertain=false;
               g_checkpoint_save_result=CTN_SAVE_CONFIRMED;
               if(!CTN_RecoveryWriteSnapshot(InstanceMagic(),_Symbol,g_cycle_identity_sequence,
                                             (ulong)g_checkpoint_sequence,(int)cycle_state,
                                             (int)first_boundary,cycle_t1,cycle_generation,
                                             previous_point,latest_point,target_point))
                  return false;
               return true;
            }
            g_checkpoint_commit_uncertain=true;
            g_checkpoint_corrupt=!prior_valid;
            g_checkpoint_save_result=CTN_SAVE_AMBIGUOUS;
            Print("Найден опубликованный commit, не совпадающий с текущим состоянием. Перезапись запрещена.");
            return false;
         }
      }
   }

   if(GlobalVariableSet(commit_key,0.0)==0)
   {
      g_checkpoint_save_result=CTN_SAVE_ABORTED_BEFORE_COMMIT;
      return false;
   }
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(commit_key) || GlobalVariableGet(commit_key)!=0.0)
   {
      g_checkpoint_save_result=CTN_SAVE_ABORTED_BEFORE_COMMIT;
      return false;
   }

   string keys[11];
   keys[0]=CheckpointSlotKey(slot,"version");
   keys[1]=CheckpointSlotKey(slot,"state");
   keys[2]=CheckpointSlotKey(slot,"dir");
   keys[3]=CheckpointSlotKey(slot,"t1");
   keys[4]=CheckpointSlotKey(slot,"gen");
   keys[5]=CheckpointSlotKey(slot,"prev");
   keys[6]=CheckpointSlotKey(slot,"last");
   keys[7]=CheckpointSlotKey(slot,"target");
   keys[8]=CheckpointSlotKey(slot,"registry_a");
   keys[9]=CheckpointSlotKey(slot,"registry_b");
   keys[10]=CheckpointSlotKey(slot,"cycle_id");
   double values[11]={3.0,(double)cycle_state,(double)first_boundary,cycle_t1,
                      (double)cycle_generation,previous_point,latest_point,
                      target_point,registry_a,registry_b,
                      (double)g_cycle_identity_sequence};
   bool written=true;
   for(int i=0;i<11;i++)
      if(GlobalVariableSet(keys[i],values[i])==0) written=false;
   GlobalVariablesFlush();
   if(!written)
   {
      g_checkpoint_save_result=CTN_SAVE_ABORTED_BEFORE_COMMIT;
      return false;
   }
   for(int i=0;i<11;i++)
   {
      if(!GlobalVariableCheck(keys[i]) || GlobalVariableGet(keys[i])!=values[i])
      {
         g_checkpoint_save_result=CTN_SAVE_ABORTED_BEFORE_COMMIT;
         return false;
      }
   }

   if(GlobalVariableSet(commit_key,next_sequence)==0)
   {
      if(GlobalVariableCheck(commit_key))
      {
         double observed_commit=GlobalVariableGet(commit_key);
         if(observed_commit==next_sequence)
         {
            g_checkpoint_commit_uncertain=true;
            g_checkpoint_save_result=CTN_SAVE_COMMIT_PUBLISHED_UNVERIFIED;
         }
         else if(observed_commit==0.0)
            g_checkpoint_save_result=CTN_SAVE_ABORTED_BEFORE_COMMIT;
         else
         {
            g_checkpoint_commit_uncertain=true;
            g_checkpoint_save_result=CTN_SAVE_AMBIGUOUS;
         }
      }
      else
      {
         g_checkpoint_commit_uncertain=true;
         g_checkpoint_save_result=CTN_SAVE_AMBIGUOUS;
      }
      return false;
   }
   g_checkpoint_save_result=CTN_SAVE_COMMIT_PUBLISHED_UNVERIFIED;
   g_checkpoint_commit_uncertain=true;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(commit_key) || GlobalVariableGet(commit_key)!=next_sequence)
   {
      g_checkpoint_save_result=CTN_SAVE_AMBIGUOUS;
      return false;
   }

   double verify_seq=0.0,verify_price=0.0,verify_prev=0.0,verify_latest=0.0,
          verify_target=0.0,verify_a=0.0,verify_b=0.0,verify_cycle_id=0.0;
   int verify_state=0,verify_direction=0,verify_generation=0,verify_version=0;
   if(!CTN_ReadCheckpointSlot(slot,verify_seq,verify_state,verify_direction,
                              verify_price,verify_generation,verify_prev,
                              verify_latest,verify_target,verify_version,
                              verify_a,verify_b,verify_cycle_id) ||
      verify_seq!=next_sequence || verify_state!=(int)cycle_state ||
      verify_direction!=(int)first_boundary || verify_price!=cycle_t1 ||
      verify_generation!=cycle_generation || verify_prev!=previous_point ||
      verify_latest!=latest_point || verify_target!=target_point ||
      verify_version!=3 || verify_a!=registry_a || verify_b!=registry_b ||
      verify_cycle_id!=(double)g_cycle_identity_sequence)
   {
      g_checkpoint_save_result=CTN_SAVE_COMMIT_PUBLISHED_UNVERIFIED;
      Print("Commit опубликован, но итоговая проверка checkpoint не завершена; слоты не перезаписываются.");
      return false;
   }

   g_checkpoint_active_slot=slot;
   g_checkpoint_sequence=next_sequence;
   g_checkpoint_loaded=true;
   g_checkpoint_registry_unsealed=false;
   g_checkpoint_registry_mismatch=false;
   g_checkpoint_commit_uncertain=false;
   g_checkpoint_save_result=CTN_SAVE_CONFIRMED;
   if(!CTN_RecoveryWriteSnapshot(InstanceMagic(),_Symbol,g_cycle_identity_sequence,
                                 (ulong)g_checkpoint_sequence,(int)cycle_state,
                                 (int)first_boundary,cycle_t1,cycle_generation,
                                 previous_point,latest_point,target_point))
   {
      Print("RECOVERY STORAGE: checkpoint сохранён, но файл состояния цикла не подтверждён.");
      CTN_RecoveryLogEvent("STATE_SNAPSHOT_WRITE_FAILED",g_cycle_identity_sequence,
                           (int)cycle_state,"Failed to persist verified checkpoint snapshot.");
      return false;
   }
   if(!CTN_RecoveryLogEvent("CHECKPOINT_SAVED",g_cycle_identity_sequence,
                           (int)cycle_state,"Verified checkpoint and recovery snapshot saved."))
      return false;
   return true;
}
bool HasStrategyExposure()
{
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==CTN_SymbolMagic(StrategyMagic,_Symbol))
         return true;
   }
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC)==CTN_SymbolMagic(StrategyMagic,_Symbol))
         return true;
   }
   return false;
}

bool CTN_CancelPendingOrdersInRecovery();

void EnterRecovery(const string reason)
{
   // Даже при временно недоступной истории немедленно фиксируем RECOVERY:
   // ожидание истории не должно оставлять уже принятые pending-ордера активными.
   if(CTN_HistoryAccessUncertain())
   {
      g_restore_waiting_for_history=true;
      Print("RECOVERY: история временно недоступна; торговое продолжение заблокировано, отмена активных заявок всё равно будет предпринята. Причина: ",reason);
   }
   cycle_state=CYCLE_RECOVERY;
   if(g_checkpoint_commit_uncertain)
   {
      Print("RECOVERY: commit предыдущего SaveState опубликован, но итоговая проверка не завершена; слоты не перезаписываются.");
   }
   else if(!SaveState())
      Print("RECOVERY: состояние не удалось полностью сохранить; требуется ручная сверка.");
   CTN_RecoveryLogEvent("RECOVERY_ENTERED",g_cycle_identity_sequence,
                        (int)cycle_state,reason);
   Print("CHANNEL TURNOVER: RECOVERY: ",reason,
         ". Автоматическое продолжение цикла остановлено.");
   // Не ждём следующего тика: сразу пытаемся снять все активные заявки
   // этого экземпляра, чтобы они не могли открыть новые позиции после RECOVERY.
   if(!CTN_CancelPendingOrdersInRecovery())
      Print("RECOVERY: часть отложенных заявок пока активна; отмена будет повторяться на следующих тиках.");
}

bool SendMarket(const ENUM_ORDER_TYPE type,const double lots,const string tag)
{
   if(!CTN_RealTradingAllowed()) return false;
   if(!CTN_TradeEnvironmentAllowed() || !CTN_SymbolOrderAllowed(_Symbol,type))
   {
      PrintFormat("Рыночная операция %s отклонена: торговля запрещена терминалом/аккаунтом или режимом символа.",tag);
      return false;
   }
   if(!CTN_VolumeLimitFits(_Symbol,
      (type==ORDER_TYPE_BUY ? lots : 0.0),
      (type==ORDER_TYPE_SELL ? lots : 0.0)))
   {
      PrintFormat("Рыночная операция %s отклонена: превышен SYMBOL_VOLUME_LIMIT.",tag);
      return false;
   }
   MqlTick current_tick;
   if(!SymbolInfoTick(_Symbol,current_tick) ||
      (type!=ORDER_TYPE_BUY && type!=ORDER_TYPE_SELL) ||
      !CTN_OrderMarginFitsFree(_Symbol,type,lots,
         (type==ORDER_TYPE_BUY ? current_tick.ask : current_tick.bid)))
   {
      PrintFormat("Рыночная операция %s отклонена: маржа не рассчитана или недостаточна.",tag);
      return false;
   }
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
   if(!CTN_RealTradingAllowed()) return false;
   if(!CTN_TradeEnvironmentAllowed() || !CTN_SymbolOrderAllowed(_Symbol,type))
   {
      PrintFormat("Отложенная заявка %s отклонена: торговля запрещена терминалом/аккаунтом или режимом символа.",tag);
      return false;
   }
   if(!CTN_VolumeLimitFits(_Symbol,
      (type==ORDER_TYPE_BUY_LIMIT || type==ORDER_TYPE_BUY_STOP ? lots : 0.0),
      (type==ORDER_TYPE_SELL_LIMIT || type==ORDER_TYPE_SELL_STOP ? lots : 0.0)))
   {
      PrintFormat("Отложенная заявка %s отклонена: превышен SYMBOL_VOLUME_LIMIT.",tag);
      return false;
   }
   MqlTick current_tick;
   string distance_reason="";
   if(!SymbolInfoTick(_Symbol,current_tick) ||
      !CTN_PendingPriceAllowed(_Symbol,type,price,current_tick,distance_reason))
   {
      PrintFormat("Отложенная заявка %s отклонена предварительной проверкой stop level: %s",
                  tag,distance_reason);
      return false;
   }
   if(!CTN_OrderMarginFitsFree(_Symbol,type,lots,price))
   {
      PrintFormat("Отложенная заявка %s отклонена: маржа не рассчитана или недостаточна.",tag);
      return false;
   }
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
   if(!CTN_StoreOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,tag,order_ticket))
   {
      // Не допускаем T1 ACTIVE с заявкой, ticket которой не попал в реестр.
      if(!CTN_CancelNewPointOrder(trade,order_ticket))
         PrintFormat("RECOVERY: не сохранён ticket %s; отмена order=%I64u не подтверждена",tag,order_ticket);
      return false;
   }
   return true;
}

int CTN_T1CountPositionsByComment(const string tag)
{
   int count=0;
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==InstanceMagic() &&
         PositionGetString(POSITION_COMMENT)==tag)
         count++;
   }
   return count;
}

bool CTN_T1PositionMatches(const ulong ticket,const ENUM_ORDER_TYPE type,const double lots)
{
   if(ticket==0 || !PositionSelectByTicket(ticket)) return false;
   ENUM_POSITION_TYPE expected=(type==ORDER_TYPE_BUY ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   return (PositionGetString(POSITION_SYMBOL)==_Symbol &&
           (ulong)PositionGetInteger(POSITION_MAGIC)==InstanceMagic() &&
           (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)==expected &&
           MathAbs(PositionGetDouble(POSITION_VOLUME)-lots)<=tolerance);
}

bool CTN_T1EnsureMarket(const ENUM_ORDER_TYPE type,const double lots,const string tag)
{
   int state=CTN_OP_ABSENT;
   if(!CTN_OperationPrepare(InstanceMagic(),_Symbol,tag,1,type,lots,0.0,state))
      return false;

   int matches=CTN_T1CountPositionsByComment(tag);
   if(matches>1) return false;
   ulong observed=CTN_FindPositionByComment(_Symbol,InstanceMagic(),tag);
   if(observed!=0)
   {
      if(!CTN_T1PositionMatches(observed,type,lots)) return false;
      return CTN_OperationSetState(InstanceMagic(),_Symbol,tag,CTN_OP_CONFIRMED);
   }

   if(CTN_HistoryAccessUncertain()) return false;
   if(state==CTN_OP_SENT || state==CTN_OP_CONFIRMED)
   {
      // SENT без найденной позиции — неизвестный результат. Не повторяем.
      return false;
   }
   if(state!=CTN_OP_PREPARED) return false;

   // SENT и GlobalVariablesFlush происходят ДО торгового вызова. Поэтому
   // после рестарта PREPARED безопасно продолжить, а SENT без результата — нет.
   if(!CTN_OperationSetState(InstanceMagic(),_Symbol,tag,CTN_OP_SENT))
      return false;
   if(!SendMarket(type,lots,tag)) return false;

   observed=CTN_FindPositionByComment(_Symbol,InstanceMagic(),tag);
   if(observed==0 || !CTN_T1PositionMatches(observed,type,lots))
      return false;
   return CTN_OperationSetState(InstanceMagic(),_Symbol,tag,CTN_OP_CONFIRMED);
}

bool CTN_T1EnsurePending(const ENUM_ORDER_TYPE type,const double lots,
                         const double price,const string tag)
{
   int state=CTN_OP_ABSENT;
   if(!CTN_OperationPrepare(InstanceMagic(),_Symbol,tag,2,type,lots,price,state))
      return false;

   ulong observed=CTN_FindOrderTicketByComment(InstanceMagic(),_Symbol,tag);
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;
   if(observed!=0)
   {
      if(!CTN_OrderMatchesPlan(observed,_Symbol,InstanceMagic(),type,price,lots))
         return false;
      if(!CTN_OrderIsActive(observed) || CTN_OrderHasAnyFill(observed))
         return false;
      if(!CTN_StoreOrderTicket(InstanceMagic(),_Symbol,tag,observed))
         return false;
      return CTN_OperationSetState(InstanceMagic(),_Symbol,tag,CTN_OP_CONFIRMED);
   }

   if(state==CTN_OP_SENT || state==CTN_OP_CONFIRMED)
   {
      // Запрос мог быть принят/исполнен, но его результат пока не найден.
      return false;
   }
   if(state!=CTN_OP_PREPARED) return false;

   if(!CTN_StoreOrderIntent(InstanceMagic(),_Symbol,tag))
      return false;
   if(!CTN_OperationSetState(InstanceMagic(),_Symbol,tag,CTN_OP_SENT))
      return false;
   if(!SendPending(type,lots,price,tag)) return false;

   observed=CTN_FindOrderTicketByComment(InstanceMagic(),_Symbol,tag);
   if(observed==0 || g_ctn_history_access_uncertain ||
      g_ctn_order_inventory_ambiguous ||
      !CTN_OrderMatchesPlan(observed,_Symbol,InstanceMagic(),type,price,lots) ||
      !CTN_OrderIsActive(observed) || CTN_OrderHasAnyFill(observed))
      return false;
   return CTN_OperationSetState(InstanceMagic(),_Symbol,tag,CTN_OP_CONFIRMED);
}


int CTN_T1OperationIndex(const string tag)
{
   if(tag==TAG_INITIAL_BUY) return 0;
   if(tag==TAG_INITIAL_SELL) return 1;
   if(tag==TAG_UP_BUY_STOP) return 2;
   if(tag==TAG_UP_SELL_LIMIT) return 3;
   if(tag==TAG_DN_SELL_STOP) return 4;
   if(tag==TAG_DN_BUY_LIMIT) return 5;
   return -1;
}

// Проверяет, что каждая уже существующая T1-позиция/заявка имеет
// собственную запись текущего Cycle ID, а неизвестные торговые объекты
// не будут приняты за результат восстановления.
bool CTN_T1ValidateBuildingInventory()
{
   ulong active_sequence=0;
   string active_cycle_id="";
   if(g_cycle_identity_sequence==0 ||
      !CTN_SetCycleSequenceContext(g_cycle_identity_sequence) ||
      !CTN_IdentityReadActiveCycle(InstanceMagic(),_Symbol,
                                   active_sequence,active_cycle_id) ||
      active_sequence!=g_cycle_identity_sequence)
      return false;
   CTN_ResetHistoryAccessStatus();
   if(!HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   string tags[6]={TAG_INITIAL_BUY,TAG_INITIAL_SELL,
                   TAG_UP_BUY_STOP,TAG_UP_SELL_LIMIT,
                   TAG_DN_SELL_STOP,TAG_DN_BUY_LIMIT};
   ENUM_ORDER_TYPE types[6];
   types[0]=ORDER_TYPE_BUY;
   types[1]=ORDER_TYPE_SELL;
   types[2]=ORDER_TYPE_BUY_STOP;
   types[3]=ORDER_TYPE_SELL_LIMIT;
   types[4]=ORDER_TYPE_SELL_STOP;
   types[5]=ORDER_TYPE_BUY_LIMIT;
   double lots[6];
   lots[0]=CTN_NormalizeVolume(_Symbol,InitialBuyLots);
   lots[1]=CTN_NormalizeVolume(_Symbol,InitialSellLots);
   lots[2]=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   lots[3]=CTN_NormalizeVolume(_Symbol,ReversalLots);
   lots[4]=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   lots[5]=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(cycle_t1<=0.0 || CTN_ChannelStepPrice()<=0.0) return false;
   double expected_upper=CTN_NormalizePrice(_Symbol,cycle_t1+CTN_ChannelStepPrice());
   double expected_lower=CTN_NormalizePrice(_Symbol,cycle_t1-CTN_ChannelStepPrice());
   double prices[6]={0.0,0.0,expected_upper,expected_upper,
                     expected_lower,expected_lower};
   bool has_record[6];
   bool has_object[6];
   int states[6];
   for(int init=0;init<6;init++)
   {
      has_record[init]=false;
      has_object[init]=false;
      states[init]=CTN_OP_ABSENT;
   }

   bool any_record=false;
   for(int i=0;i<6;i++)
   {
      has_record[i]=CTN_OperationRecordExists(InstanceMagic(),_Symbol,tags[i]);
      if(has_record[i])
      {
         any_record=true;
         if(!CTN_OperationRead(InstanceMagic(),_Symbol,tags[i],
                               (i<2 ? 1 : 2),types[i],lots[i],prices[i],states[i]))
            return false;
         if(states[i]!=CTN_OP_PREPARED &&
            states[i]!=CTN_OP_SENT &&
            states[i]!=CTN_OP_CONFIRMED)
            return false;
      }
   }

   if(!CTN_OperationSessionExists(InstanceMagic(),_Symbol))
   {
      if(any_record || !CTN_OperationSessionStart(InstanceMagic(),_Symbol))
         return false;
   }

   int position_count=0;
   for(int p=PositionsTotal()-1;p>=0;--p)
   {
      ulong ticket=PositionGetTicket(p);
      if(ticket==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=InstanceMagic())
         continue;
      position_count++;
      string comment=PositionGetString(POSITION_COMMENT);
      int index=CTN_T1OperationIndex(comment);
      if(index<0 || index>1 || !has_record[index] ||
         (states[index]!=CTN_OP_SENT && states[index]!=CTN_OP_CONFIRMED) ||
         !CTN_T1PositionMatches(ticket,types[index],lots[index]))
         return false;
      if(has_object[index]) return false;
      has_object[index]=true;
   }
   if(position_count>2) return false;

   int order_count=0;
   for(int o=OrdersTotal()-1;o>=0;--o)
   {
      ulong ticket=OrderGetTicket(o);
      if(ticket==0 || OrderGetString(ORDER_SYMBOL)!=_Symbol ||
         (ulong)OrderGetInteger(ORDER_MAGIC)!=InstanceMagic())
         continue;
      order_count++;
      string comment=OrderGetString(ORDER_COMMENT);
      int index=CTN_T1OperationIndex(comment);
      if(index<2 || index>5 || !has_record[index] ||
         (states[index]!=CTN_OP_SENT && states[index]!=CTN_OP_CONFIRMED) ||
         !CTN_OrderMatchesPlan(ticket,_Symbol,InstanceMagic(),types[index],
                               CTN_NormalizePrice(_Symbol,prices[index]),lots[index]) ||
         !CTN_OrderIsActive(ticket) || CTN_OrderHasAnyFill(ticket))
         return false;
      if(has_object[index]) return false;
      has_object[index]=true;
   }
   if(order_count>4) return false;

   // Проверяем историю, чтобы не принять старое исполнение/удаление
   // за отсутствие операции и не отправить повторный запрос.
   for(int i=0;i<2;i++)
   {
      if(has_object[i]) continue;
      int deals=HistoryDealsTotal();
      for(int d=0;d<deals;d++)
      {
         ulong deal=HistoryDealGetTicket(d);
         if(deal==0) continue;
         if(HistoryDealGetString(deal,DEAL_SYMBOL)==_Symbol &&
            (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)==InstanceMagic() &&
            HistoryDealGetString(deal,DEAL_COMMENT)==tags[i])
            return false;
      }
   }
   for(int i=2;i<6;i++)
   {
      if(has_object[i]) continue;
      ulong historical_ticket=CTN_FindOrderTicketByComment(InstanceMagic(),_Symbol,tags[i]);
      if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
         return false;
      if(historical_ticket!=0 && !OrderSelect(historical_ticket))
         return false;
   }

   // Запрос со статусом SENT/CONFIRMED без фактического объекта
   // неоднозначен; PREPARED без объекта можно безопасно продолжить.
   for(int i=0;i<6;i++)
   {
      if(!has_record[i]) continue;
      if((states[i]==CTN_OP_SENT || states[i]==CTN_OP_CONFIRMED) &&
         !has_object[i])
         return false;
      if(states[i]==CTN_OP_PREPARED && has_object[i])
         return false;
   }
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;
   return true;
}

bool CTN_T1ValidateJournalForActiveCycle()
{
   ulong active_sequence=0;
   string active_cycle_id="";
   if(g_cycle_identity_sequence==0 ||
      !CTN_SetCycleSequenceContext(g_cycle_identity_sequence) ||
      !CTN_IdentityReadActiveCycle(InstanceMagic(),_Symbol,
                                   active_sequence,active_cycle_id) ||
      active_sequence!=g_cycle_identity_sequence ||
      !CTN_OperationSessionExists(InstanceMagic(),_Symbol))
      return false;

   string tags[6]={TAG_INITIAL_BUY,TAG_INITIAL_SELL,
                   TAG_UP_BUY_STOP,TAG_UP_SELL_LIMIT,
                   TAG_DN_SELL_STOP,TAG_DN_BUY_LIMIT};
   ENUM_ORDER_TYPE types[6];
   types[0]=ORDER_TYPE_BUY;
   types[1]=ORDER_TYPE_SELL;
   types[2]=ORDER_TYPE_BUY_STOP;
   types[3]=ORDER_TYPE_SELL_LIMIT;
   types[4]=ORDER_TYPE_SELL_STOP;
   types[5]=ORDER_TYPE_BUY_LIMIT;
   double lots[6];
   lots[0]=CTN_NormalizeVolume(_Symbol,InitialBuyLots);
   lots[1]=CTN_NormalizeVolume(_Symbol,InitialSellLots);
   lots[2]=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   lots[3]=CTN_NormalizeVolume(_Symbol,ReversalLots);
   lots[4]=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   lots[5]=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(cycle_t1<=0.0 || CTN_ChannelStepPrice()<=0.0) return false;
   double expected_upper=CTN_NormalizePrice(_Symbol,cycle_t1+CTN_ChannelStepPrice());
   double expected_lower=CTN_NormalizePrice(_Symbol,cycle_t1-CTN_ChannelStepPrice());
   double prices[6]={0.0,0.0,expected_upper,expected_upper,
                     expected_lower,expected_lower};
   for(int i=0;i<6;i++)
   {
      int state=CTN_OP_ABSENT;
      if(!CTN_OperationRecordExists(InstanceMagic(),_Symbol,tags[i]) ||
         !CTN_OperationRead(InstanceMagic(),_Symbol,tags[i],
                            (i<2 ? 1 : 2),types[i],lots[i],prices[i],state) ||
         state!=CTN_OP_CONFIRMED)
         return false;
   }
   return true;
}

bool ContinueT1Build()
{
   if(!EnableTrading || cycle_state!=CYCLE_T1_BUILDING) return false;
   if(!CTN_T1ValidateBuildingInventory())
   {
      if(CTN_HistoryAccessUncertain())
      {
         g_restore_waiting_for_history=true;
         return false;
      }
      EnterRecovery("T1_BUILDING не подтверждена текущим Cycle ID, checkpoint и фактической книгой ордеров/позиций");
      return false;
   }
   if(!CTN_IsHedgingAccount())
   {
      EnterRecovery("восстановление T1 требует hedging-счёт");
      return false;
   }
   if(cycle_t1<=0.0 || CTN_ChannelStepPrice()<=0.0)
   {
      EnterRecovery("в checkpoint отсутствуют корректные координаты T1");
      return false;
   }

   upper_boundary=CTN_NormalizePrice(_Symbol,cycle_t1+CTN_ChannelStepPrice());
   lower_boundary=CTN_NormalizePrice(_Symbol,cycle_t1-CTN_ChannelStepPrice());
   double buy_lots=CTN_NormalizeVolume(_Symbol,InitialBuyLots);
   double sell_lots=CTN_NormalizeVolume(_Symbol,InitialSellLots);
   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(buy_lots<=0.0 || sell_lots<=0.0 || small_lots<=0.0 || big_lots<=0.0)
   {
      EnterRecovery("объёмы T1 больше не соответствуют параметрам символа");
      return false;
   }

   if(!CTN_T1ValidateBuildingInventory())
   {
      if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; }
      EnterRecovery("Обнаружен orphan или конфликт торговых объектов до отправки следующей операции T1");
      return false;
   }
   bool ok=CTN_T1EnsureMarket(ORDER_TYPE_BUY,buy_lots,TAG_INITIAL_BUY);
   if(!ok) { if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; } EnterRecovery("T1 BUY: результат операции не подтверждён"); return false; }
   if(!CTN_T1ValidateBuildingInventory())
   {
      if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; }
      EnterRecovery("Обнаружен orphan или конфликт торговых объектов до отправки следующей операции T1");
      return false;
   }
   ok=CTN_T1EnsureMarket(ORDER_TYPE_SELL,sell_lots,TAG_INITIAL_SELL);
   if(!ok) { if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; } EnterRecovery("T1 SELL: результат операции не подтверждён"); return false; }

   // После подтверждения обеих исходных ног закрепляем их точные
   // POSITION_IDENTIFIER за текущим Cycle ID до размещения pending T1.
   double volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(!CTN_RegisterT1PositionBook(_Symbol,InstanceMagic(),
                                  TAG_INITIAL_BUY,TAG_INITIAL_SELL,
                                  buy_lots,sell_lots,volume_step))
   {
      EnterRecovery("исходные BUY/SELL позиции T1 не удалось однозначно закрепить в реестре Cycle ID");
      return false;
   }

   if(!CTN_T1ValidateBuildingInventory())
   {
      if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; }
      EnterRecovery("Обнаружен orphan или конфликт торговых объектов до отправки следующей операции T1");
      return false;
   }
   ok=CTN_T1EnsurePending(ORDER_TYPE_BUY_STOP,small_lots,upper_boundary,TAG_UP_BUY_STOP);
   if(!ok) { if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; } EnterRecovery("T1 верхний BUY STOP: результат операции не подтверждён"); return false; }
   if(!CTN_T1ValidateBuildingInventory())
   {
      if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; }
      EnterRecovery("Обнаружен orphan или конфликт торговых объектов до отправки следующей операции T1");
      return false;
   }
   ok=CTN_T1EnsurePending(ORDER_TYPE_SELL_LIMIT,big_lots,upper_boundary,TAG_UP_SELL_LIMIT);
   if(!ok) { if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; } EnterRecovery("T1 верхний SELL LIMIT: результат операции не подтверждён"); return false; }
   if(!CTN_T1ValidateBuildingInventory())
   {
      if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; }
      EnterRecovery("Обнаружен orphan или конфликт торговых объектов до отправки следующей операции T1");
      return false;
   }
   ok=CTN_T1EnsurePending(ORDER_TYPE_SELL_STOP,small_lots,lower_boundary,TAG_DN_SELL_STOP);
   if(!ok) { if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; } EnterRecovery("T1 нижний SELL STOP: результат операции не подтверждён"); return false; }
   if(!CTN_T1ValidateBuildingInventory())
   {
      if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; }
      EnterRecovery("Обнаружен orphan или конфликт торговых объектов до отправки следующей операции T1");
      return false;
   }
   ok=CTN_T1EnsurePending(ORDER_TYPE_BUY_LIMIT,big_lots,lower_boundary,TAG_DN_BUY_LIMIT);
   if(!ok) { if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return false; } EnterRecovery("T1 нижний BUY LIMIT: результат операции не подтверждён"); return false; }

   if(!CTN_ValidateFreshT1Construction())
   {
      EnterRecovery("после сверки не подтверждена конструкция T1: 2 позиции + 4 активных pending");
      return false;
   }
   cycle_state=CYCLE_T1_ACTIVE;
   if(!SaveState())
   {
      EnterRecovery("не удалось сохранить подтверждённую конструкцию T1");
      return false;
   }
   if(!CTN_RecoveryBeginConfirmedCycle(InstanceMagic(),_Symbol,
                                       g_cycle_identity_sequence,
                                       (ulong)g_checkpoint_sequence,(int)cycle_state,
                                       (int)first_boundary,cycle_t1,cycle_generation,
                                       previous_point,latest_point,target_point))
   {
      EnterRecovery("T1 подтверждена, но очистка/инициализация журнала нового цикла не подтверждена");
      return false;
   }
   PrintFormat("T1 ACTIVE восстановлена/построена: BUY %.2f + SELL %.2f; четыре pending.",
               buy_lots,sell_lots);
   return true;
}

bool BuildT1()
{
   if(!EnableTrading) return false;
   if(cycle_state==CYCLE_T1_BUILDING)
      return ContinueT1Build();
   if(cycle_state!=CYCLE_IDLE) return false;
   string active_cycle_key=CTN_IdentityActiveKey(InstanceMagic(),_Symbol);
   string pending_cycle_key=CTN_IdentityPendingKey(InstanceMagic(),_Symbol);
   string counter_cycle_key=CTN_IdentityCounterKey(InstanceMagic(),_Symbol);
   if(GlobalVariableCheck(counter_cycle_key))
   {
      double counter_value=GlobalVariableGet(counter_cycle_key);
      if(!MathIsValidNumber(counter_value) || counter_value<0.0 ||
         counter_value>9007199254740991.0 ||
         counter_value!=MathFloor(counter_value) ||
         !CTN_IdentityValidateCounterHistory(InstanceMagic(),_Symbol,
                                               (ulong)counter_value))
      {
         EnterRecovery("счётчик Cycle ID повреждён или предыдущий цикл не имеет подтверждённого completed-маркера");
         return false;
      }
   }
   if(GlobalVariableCheck(pending_cycle_key))
   {
      EnterRecovery("pending Cycle ID обнаружен без подтверждённого checkpoint; требуется RECOVERY");
      return false;
   }
   if(GlobalVariableCheck(active_cycle_key))
   {
      double active_cycle_value=GlobalVariableGet(active_cycle_key);
      if(!MathIsValidNumber(active_cycle_value) || active_cycle_value<0.0 ||
         active_cycle_value!=MathFloor(active_cycle_value) ||
         active_cycle_value>9007199254740991.0 || active_cycle_value!=0.0)
      {
         if(MathIsValidNumber(active_cycle_value) && active_cycle_value>0.0 &&
            active_cycle_value<=9007199254740991.0 &&
            active_cycle_value==MathFloor(active_cycle_value))
            g_cycle_identity_sequence=(ulong)active_cycle_value;
         EnterRecovery("Active Cycle ID положительный или повреждён; новая T1 запрещена");
         return false;
      }
   }
   if(CTN_OperationLegacyDataExists(InstanceMagic(),_Symbol) ||
      CTN_LegacyInventoryDataExists(InstanceMagic(),_Symbol) ||
      CTN_IdentityHasHistoricalOperationData(InstanceMagic(),_Symbol))
   {
      EnterRecovery("найдены старые записи Operation Journal/Ticket/Intent без подтверждённой изоляции цикла");
      return false;
   }
   if(g_cycle_identity_sequence!=0 || CTN_GetCycleSequenceContext()!=0)
   {
      EnterRecovery("в памяти остался контекст ранее начатого Cycle ID; повторный запуск запрещён");
      return false;
   }
   if(!CTN_IsHedgingAccount())
   {
      Print("T1 запрещена: для одновременных BUY и SELL нужен hedging-счёт.");
      return false;
   }
   if(!CTN_TradeEnvironmentAllowed() ||
      !CTN_SymbolOrderAllowed(_Symbol,ORDER_TYPE_BUY) ||
      !CTN_SymbolOrderAllowed(_Symbol,ORDER_TYPE_SELL) ||
      !CTN_SymbolOrderAllowed(_Symbol,ORDER_TYPE_BUY_STOP) ||
      !CTN_SymbolOrderAllowed(_Symbol,ORDER_TYPE_SELL_LIMIT) ||
      !CTN_SymbolOrderAllowed(_Symbol,ORDER_TYPE_SELL_STOP) ||
      !CTN_SymbolOrderAllowed(_Symbol,ORDER_TYPE_BUY_LIMIT))
   {
      Print("T1 запрещена до резервирования Cycle ID: терминал/аккаунт или режим символа не разрешает все шесть операций.");
      return false;
   }
   if(HasStrategyExposure())
   {
      EnterRecovery("перед новой T1 обнаружены неподтверждённые позиции или pending-ордера; автоматическая очистка запрещена");
      return false;
   }

   double buy_lots=CTN_NormalizeVolume(_Symbol,InitialBuyLots);
   double sell_lots=CTN_NormalizeVolume(_Symbol,InitialSellLots);
   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(CTN_HistoryAccessUncertain()) return false;
   if(buy_lots<=0.0 || sell_lots<=0.0 || small_lots<=0.0 || big_lots<=0.0)
   {
      Print("T1 запрещена: объём не соответствует шагу/минимуму/максимуму символа.");
      return false;
   }
   // В обе стороны T1 создаёт по 2.70 лота: market + STOP + LIMIT.
   // Учитываем также позиции и pending других экземпляров на этом символе.
   if(!CTN_VolumeLimitFits(_Symbol,
      buy_lots+small_lots+big_lots,
      sell_lots+small_lots+big_lots))
   {
      Print("T1 запрещена до резервирования Cycle ID: суммарный объём превышает SYMBOL_VOLUME_LIMIT.");
      return false;
   }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick) || tick.ask<=0.0 || tick.bid<=0.0)
   {
      Print("T1 запрещена: нет корректной котировки.");
      return false;
   }
   cycle_t1=CTN_NormalizePrice(_Symbol,(tick.ask+tick.bid)*0.5);
   upper_boundary=CTN_NormalizePrice(_Symbol,cycle_t1+CTN_ChannelStepPrice());
   lower_boundary=CTN_NormalizePrice(_Symbol,cycle_t1-CTN_ChannelStepPrice());
   if(CTN_ChannelStepPrice()<=0.0 || upper_boundary<=tick.ask || lower_boundary>=tick.bid)
   {
      Print("T1 запрещена: A должно быть положительным, обе границы должны быть за рынком.");
      return false;
   }

   // До создания Cycle ID оцениваем всю конструкцию T1: 2 market + 4 pending.
   // Сумма индивидуальных OrderCalcMargin намеренно консервативна.
   string stop_reason="";
   if(!CTN_PendingPriceAllowed(_Symbol,ORDER_TYPE_BUY_STOP,upper_boundary,tick,stop_reason) ||
      !CTN_PendingPriceAllowed(_Symbol,ORDER_TYPE_SELL_LIMIT,upper_boundary,tick,stop_reason) ||
      !CTN_PendingPriceAllowed(_Symbol,ORDER_TYPE_SELL_STOP,lower_boundary,tick,stop_reason) ||
      !CTN_PendingPriceAllowed(_Symbol,ORDER_TYPE_BUY_LIMIT,lower_boundary,tick,stop_reason))
   {
      PrintFormat("T1 запрещена: граница не соответствует SYMBOL_TRADE_STOPS_LEVEL: %s",
                  stop_reason);
      return false;
   }

   double estimated_margin=0.0;
   bool margin_ok=
      CTN_AddOrderMargin(_Symbol,ORDER_TYPE_BUY,buy_lots,tick.ask,estimated_margin) &&
      CTN_AddOrderMargin(_Symbol,ORDER_TYPE_SELL,sell_lots,tick.bid,estimated_margin) &&
      CTN_AddOrderMargin(_Symbol,ORDER_TYPE_BUY_STOP,small_lots,upper_boundary,estimated_margin) &&
      CTN_AddOrderMargin(_Symbol,ORDER_TYPE_SELL_LIMIT,big_lots,upper_boundary,estimated_margin) &&
      CTN_AddOrderMargin(_Symbol,ORDER_TYPE_SELL_STOP,small_lots,lower_boundary,estimated_margin) &&
      CTN_AddOrderMargin(_Symbol,ORDER_TYPE_BUY_LIMIT,big_lots,lower_boundary,estimated_margin);
   double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(!margin_ok || !MathIsValidNumber(free_margin) || free_margin<0.0 ||
      estimated_margin>free_margin)
   {
      PrintFormat("T1 запрещена: предварительная маржа всей конструкции не подтверждена. "
                  "estimated=%.2f free=%.2f calculation_ok=%s",
                  estimated_margin,free_margin,(margin_ok ? "true" : "false"));
      return false;
   }
   PrintFormat("T1 preflight: estimated margin=%.2f, free margin=%.2f, stops level=%d points, freeze level=%d points.",
               estimated_margin,free_margin,
               (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),
               (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL));

   ulong cycle_sequence=0;
   string cycle_id="";
   if(!CTN_IdentityBeginCycle(InstanceMagic(),_Symbol,cycle_sequence,cycle_id))
   {
      EnterRecovery("резервирование первого Cycle ID не прошло проверку неизменяемых данных/счётчика");
      return false;
   }
   g_cycle_identity_sequence=cycle_sequence;
   if(!CTN_SetCycleSequenceContext(cycle_sequence))
   {
      EnterRecovery("не удалось закрепить контекст Cycle ID для журнала операций");
      return false;
   }
   cycle_state=CYCLE_T1_BUILDING;
   first_boundary=BOUNDARY_NONE;
   if(!SaveState())
   {
      cycle_state=CYCLE_RECOVERY;
      SaveState();
      Print("T1 остановлена: начальный checkpoint не подтверждён.");
      return false;
   }
   if(!CTN_IdentityCommitCycle(InstanceMagic(),_Symbol,cycle_sequence))
   {
      EnterRecovery("Cycle ID зарезервирован, но публикация после checkpoint не подтверждена");
      return false;
   }
   // Финансовая эпоха фиксируется после Commit Cycle ID, но до первого
   // торгового запроса. Для уже активного цикла новая эпоха не создаётся.
   if(!CTN_FinancialLedgerBegin(InstanceMagic(),_Symbol,cycle_sequence))
   {
      EnterRecovery("не удалось надёжно зафиксировать начало финансового цикла до торговых запросов");
      return false;
   }
   // Session Start публикуется только после checkpoint и Commit того же Cycle ID.
   if(!CTN_OperationSessionStart(InstanceMagic(),_Symbol))
   {
      EnterRecovery("не удалось создать изолированную сессию Operation Journal после Commit Cycle ID");
      return false;
   }
   Print("Cycle ID создан и сохранён: ",cycle_id);
   return ContinueT1Build();
}

void CaptureFirstBoundary(const ulong order_ticket)
{
   if(first_boundary!=BOUNDARY_NONE || order_ticket==0) return;

   ulong up1=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_UP_BUY_STOP);
   ulong up2=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_UP_SELL_LIMIT);
   ulong dn1=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_DN_SELL_STOP);
   ulong dn2=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_DN_BUY_LIMIT);

   if(order_ticket==up1 || order_ticket==up2)
      first_boundary=BOUNDARY_UP;
   else if(order_ticket==dn1 || order_ticket==dn2)
      first_boundary=BOUNDARY_DOWN;

   if(first_boundary!=BOUNDARY_NONE)
   {
      cycle_state=CYCLE_T2_PROCESSING;
      if(!SaveState())
      {
         EnterRecovery("не удалось сохранить выбранное направление T2");
         return;
      }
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

   ulong up_stop=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_UP_BUY_STOP);
   ulong up_limit=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_UP_SELL_LIMIT);
   ulong dn_stop=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_DN_SELL_STOP);
   ulong dn_limit=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,TAG_DN_BUY_LIMIT);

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
         if(!SaveState())
         {
            EnterRecovery("не удалось сохранить выбранное направление T2");
            return;
         }
      }
   }
   if(first_boundary==BOUNDARY_NONE) return;

   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   ulong selected_small=(first_boundary==BOUNDARY_UP ? up_stop : dn_stop);
   ulong selected_big=(first_boundary==BOUNDARY_UP ? up_limit : dn_limit);
   ulong opposite_one=(first_boundary==BOUNDARY_UP ? dn_stop : up_stop);
   ulong opposite_two=(first_boundary==BOUNDARY_UP ? dn_limit : up_limit);

   // Терминальная отмена/истечение/отказ до полного исполнения — не ожидание, а RECOVERY.
   if(CTN_OrderIsTerminalIncomplete(selected_small) || CTN_OrderIsTerminalIncomplete(selected_big))
   {
      EnterRecovery("выбранная пара T2 завершилась без полного исполнения");
      return;
   }

   // T2 не завершается, пока обе заявки выбранной пары не исполнены полностью.
   if(!CTN_OrderIsFullyFilled(selected_small,small_lots,_Symbol) ||
      !CTN_OrderIsFullyFilled(selected_big,big_lots,_Symbol))
      return;

   // При проходе цены через обе границы встречные исполнения не трактуются как T2.
   if(!CancelOppositeOrder(opposite_one,"первый ордер противоположной пары")) return;
   if(!CancelOppositeOrder(opposite_two,"второй ордер противоположной пары")) return;

   // Сначала сохраняем неизменяемый identifier исходной позиции, затем закрываем.
   // Если терминал перезапустится после закрытия, T2 сможет доказать его по истории
   // и продолжить регистрацию тройки без повторной команды закрытия.
   string losing_comment=(first_boundary==BOUNDARY_UP ? TAG_INITIAL_SELL : TAG_INITIAL_BUY);
   ulong losing_id=CTN_LoadT2LosingIdentifier(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol);
   if(losing_id==0)
   {
      ulong losing_ticket=CTN_FindPositionByComment(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),losing_comment);
      if(losing_ticket==0 || !PositionSelectByTicket(losing_ticket))
      {
         EnterRecovery("не найдена однозначно исходная убыточная позиция "+losing_comment);
         return;
      }
      losing_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(losing_id==0 ||
         !CTN_StoreT2LosingIdentifier(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,losing_id))
      {
         EnterRecovery("не удалось сохранить POSITION_IDENTIFIER исходной убыточной позиции до закрытия");
         return;
      }
   }

   double losing_expected=CTN_NormalizeVolume(_Symbol,
                           (first_boundary==BOUNDARY_UP ? InitialSellLots : InitialBuyLots));
   ulong losing_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),losing_id);
   if(losing_ticket!=0)
   {
      // Используем тот же адресный механизм закрытия, что и при ротации:
      // частичный ответ брокера не должен оставлять исходную позицию
      // незакрытой при формально завершённом T2.
      if(!CTN_CloseIdentifier(trade,_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),losing_id,
                              cycle_generation,losing_expected))
      {
         EnterRecovery("полное закрытие исходной убыточной позиции T2 не подтверждено");
         return;
      }
   }
   else if(!CTN_PositionIdentifierHasExitDeal(losing_id))
   {
      EnterRecovery("исходная позиция отсутствует, но история не подтверждает её закрытие");
      return;
   }

   if(CTN_FindPositionTicketByIdentifier(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),losing_id)!=0)
   {
      EnterRecovery("после закрытия исходная убыточная позиция T2 всё ещё существует");
      return;
   }

   // Подтверждаем не просто факт выхода, а закрытие всего исходного объёма.
   // Это исключает ложное завершение T2 при частичном выходе или внешнем
   // вмешательстве в позицию с тем же POSITION_IDENTIFIER.
   double losing_exit_volume=CTN_PositionIdentifierExitVolume(losing_id);
   double exit_tolerance=(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)>0.0 ?
                          SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)*0.25 : 0.0000001);
   if(MathAbs(losing_exit_volume-losing_expected)>exit_tolerance)
   {
      EnterRecovery("история не подтверждает полный выход исходного объёма убыточной позиции T2");
      return;
   }

   // Фиксируем L по фактическим закрывающим сделкам исходной позиции.
   // Ready-маркер ledger публикуется последним после сохранения всех полей.
   if(!CTN_FinancialLedgerFixInitialLoss(InstanceMagic(),_Symbol,
                                         g_cycle_identity_sequence,losing_id))
   {
      EnterRecovery("первоначальный реализованный убыток T2 не удалось однозначно зафиксировать в финансовом ledger");
      return;
   }

   string survivor_comment=(first_boundary==BOUNDARY_UP ? TAG_INITIAL_BUY : TAG_INITIAL_SELL);
   ENUM_POSITION_TYPE survivor_type=(first_boundary==BOUNDARY_UP ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
   ENUM_POSITION_TYPE big_type=(first_boundary==BOUNDARY_UP ? POSITION_TYPE_SELL : POSITION_TYPE_BUY);
   ENUM_POSITION_TYPE small_type=(first_boundary==BOUNDARY_UP ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
   double survivor_lots=(first_boundary==BOUNDARY_UP ? InitialBuyLots : InitialSellLots);
   if(!CTN_RegisterT2PositionBookValidated(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),survivor_comment,
                                           selected_big,selected_small,
                                           survivor_type,CTN_NormalizeVolume(_Symbol,survivor_lots),
                                           big_type,big_lots,small_type,small_lots,
                                           SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)))
   {
      EnterRecovery("после T2 серверная книга не подтверждает три отдельные позиции и их логические роли");
      return;
   }

   cycle_state=CYCLE_T2_ACTIVE;
   if(!SaveState())
   {
      EnterRecovery("не удалось сохранить завершение T2");
      return;
   }
   Print("T2 ACTIVE: подтверждены три позиции; сохранены их POSITION_IDENTIFIER и логические роли. ",
         "Исходная прибыльная позиция сохранена.");
}

bool CTN_EnsurePointPair(const int generation,const double from_point,const double to_point)
{
   string small_tag=CTN_PointSmallTag(generation);
   string big_tag=CTN_PointBigTag(generation);
   ulong magic=CTN_SymbolMagic(StrategyMagic,_Symbol);
   string cycle_id,point_id,pair_id,small_operation_id,big_operation_id;
   if(!CTN_IdentityEnsurePair(magic,_Symbol,generation,small_tag,big_tag,
                              cycle_id,point_id,pair_id,
                              small_operation_id,big_operation_id))
      return false;
   ulong small_ticket=CTN_LoadOrderTicket(magic,_Symbol,small_tag);
   ulong big_ticket=CTN_LoadOrderTicket(magic,_Symbol,big_tag);
   if((small_ticket!=0 && !CTN_IdentityBindOrderTicket(magic,_Symbol,generation,1,small_tag,small_ticket)) ||
      (big_ticket!=0 && !CTN_IdentityBindOrderTicket(magic,_Symbol,generation,2,big_tag,big_ticket)))
      return false;
   if(CTN_HistoryAccessUncertain()) return false;
   if(CTN_OrderInventoryAmbiguous() && (!g_ctn_order_intent_unresolved || g_ctn_order_candidate_ambiguous))
      return false;

   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   bool upward=(to_point>from_point);
   double expected_price=CTN_NormalizePrice(_Symbol,to_point);
   ENUM_ORDER_TYPE expected_small=(upward ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP);
   ENUM_ORDER_TYPE expected_big=(upward ? ORDER_TYPE_SELL_LIMIT : ORDER_TYPE_BUY_LIMIT);

   bool small_intent=CTN_OrderIntentExists(magic,_Symbol,small_tag);
   bool big_intent=CTN_OrderIntentExists(magic,_Symbol,big_tag);
   int small_state=CTN_OP_ABSENT;
   int big_state=CTN_OP_ABSENT;

   // Первая установка пары: сначала готовятся обе независимые записи и
   // оба intent, затем checkpoint, и только после этого разрешается отправка.
   if(!small_intent && !big_intent && small_ticket==0 && big_ticket==0)
   {
      if(!CTN_OperationPrepare(magic,_Symbol,small_tag,1,expected_small,
                               small_lots,expected_price,small_state) ||
         !CTN_OperationPrepare(magic,_Symbol,big_tag,2,expected_big,
                               big_lots,expected_price,big_state) ||
         small_state!=CTN_OP_PREPARED || big_state!=CTN_OP_PREPARED)
         return false;
      if(!CTN_StoreOrderIntent(magic,_Symbol,small_tag) ||
         !CTN_StoreOrderIntent(magic,_Symbol,big_tag) || !SaveState())
         return false;
   }
   else
   {
      // Если авария произошла при записи двух intent до checkpoint,
      // ни одна отправка ещё не могла начаться. Завершаем только PREPARED.
      if(!small_intent || !big_intent)
      {
         if(small_ticket!=0 || big_ticket!=0)
            return false; // Потеря intent при уже существующей заявке — RECOVERY.
         if(!CTN_OperationPrepare(magic,_Symbol,small_tag,1,expected_small,
                                  small_lots,expected_price,small_state) ||
            !CTN_OperationPrepare(magic,_Symbol,big_tag,2,expected_big,
                                  big_lots,expected_price,big_state) ||
            small_state!=CTN_OP_PREPARED || big_state!=CTN_OP_PREPARED)
            return false;
         if(!small_intent && !CTN_StoreOrderIntent(magic,_Symbol,small_tag))
            return false;
         if(!big_intent && !CTN_StoreOrderIntent(magic,_Symbol,big_tag))
            return false;
         g_ctn_order_inventory_ambiguous=false;
         g_ctn_order_intent_unresolved=false;
         g_ctn_order_candidate_ambiguous=false;
         if(!SaveState()) return false;
      }
      if(!CTN_OperationPrepare(magic,_Symbol,small_tag,1,expected_small,
                               small_lots,expected_price,small_state) ||
         !CTN_OperationPrepare(magic,_Symbol,big_tag,2,expected_big,
                               big_lots,expected_price,big_state))
         return false;

      if((small_ticket!=0 &&
          !CTN_OrderMatchesPlan(small_ticket,_Symbol,magic,expected_small,
                                expected_price,small_lots)) ||
         (big_ticket!=0 &&
          !CTN_OrderMatchesPlan(big_ticket,_Symbol,magic,expected_big,
                                expected_price,big_lots)))
         return false;

      // Отсутствующая заявка может быть отправлена только при PREPARED.
      // SENT/RESULT_UNKNOWN без обнаруженного ticket остаются заблокированными.
      if((small_ticket==0 && small_state!=CTN_OP_PREPARED) ||
         (big_ticket==0 && big_state!=CTN_OP_PREPARED))
         return false;

      // Флаг выставляется только когда comment search не нашёл заявку, а
      // история доступна. При неоднозначных кандидатах он не выставляется.
      if(g_ctn_order_intent_unresolved)
      {
         g_ctn_order_inventory_ambiguous=false;
         g_ctn_order_intent_unresolved=false;
         g_ctn_order_candidate_ambiguous=false;
      }
   }

   if(small_ticket!=0)
   {
      if(small_state==CTN_OP_PREPARED)
      {
         if(!CTN_OperationSetState(magic,_Symbol,small_tag,CTN_OP_SENT)) return false;
         small_state=CTN_OP_SENT;
      }
      if(small_state==CTN_OP_SENT || small_state==CTN_OP_RESULT_UNKNOWN)
         if(!CTN_OperationSetState(magic,_Symbol,small_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
   }
   if(big_ticket!=0)
   {
      if(big_state==CTN_OP_PREPARED)
      {
         if(!CTN_OperationSetState(magic,_Symbol,big_tag,CTN_OP_SENT)) return false;
         big_state=CTN_OP_SENT;
      }
      if(big_state==CTN_OP_SENT || big_state==CTN_OP_RESULT_UNKNOWN)
         if(!CTN_OperationSetState(magic,_Symbol,big_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
   }

   if(small_ticket!=0 && big_ticket!=0) return true;

   // При восстановлении PREPARED после рестарта повторно публикуем и
   // проверяем checkpoint до любого ещё не выполненного OrderSend.
   if(!SaveState()) return false;

   if(!CTN_PlaceNextPointPair(trade,_Symbol,magic,generation,
                              from_point,to_point,small_lots,big_lots,true))
      return false;

   small_ticket=CTN_LoadOrderTicket(magic,_Symbol,small_tag);
   big_ticket=CTN_LoadOrderTicket(magic,_Symbol,big_tag);
   if(CTN_HistoryAccessUncertain() || CTN_OrderInventoryAmbiguous() ||
      small_ticket==0 || big_ticket==0)
      return false;
   return (CTN_OrderMatchesPlan(small_ticket,_Symbol,magic,expected_small,
                               expected_price,small_lots) &&
           CTN_OrderMatchesPlan(big_ticket,_Symbol,magic,expected_big,
                                expected_price,big_lots));
}

// INITIAL_SURVIVOR — не вечная исходная позиция, а carry-позиция,
// которая должна быть закрыта при следующем переходе. В поколении 2 это
// исходная прибыльная T1; начиная с поколения 3 — BIG/LIMIT предыдущего поколения.
bool CTN_ValidateSurvivorRole(const int generation)
{
   if(first_boundary==BOUNDARY_NONE || generation<2) return false;
   ulong survivor=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,generation,"INITIAL_SURVIVOR");
   if(survivor==0) return false;
   ulong ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),survivor);
   if(ticket==0 || !PositionSelectByTicket(ticket)) return false;

   if(generation==2)
   {
      ulong expected_id=CTN_LoadT1PositionRoleIdentifier(InstanceMagic(),_Symbol,
                             (first_boundary==BOUNDARY_UP ? "T1_BUY" : "T1_SELL"));
      ENUM_POSITION_TYPE expected_type=(first_boundary==BOUNDARY_UP ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
      double expected_lots=CTN_NormalizeVolume(_Symbol,
                             (first_boundary==BOUNDARY_UP ? InitialBuyLots : InitialSellLots));
      double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
      double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
      return (survivor==expected_id &&
              (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)==expected_type &&
              MathAbs(PositionGetDouble(POSITION_VOLUME)-expected_lots)<=tolerance &&
              CTN_PositionOriginMatches(_Symbol,InstanceMagic(),survivor,1,0));
   }

   ulong previous_big=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,
                                                       generation-1,"BIG");
   if(previous_big==0 || survivor!=previous_big) return false;
   ulong previous_big_order=0;
   if(generation==3)
      previous_big_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,
                       (first_boundary==BOUNDARY_UP ? TAG_UP_SELL_LIMIT : TAG_DN_BUY_LIMIT));
   else
      previous_big_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,
                                              CTN_PointBigTag(generation-1));
   return (previous_big_order!=0 &&
           CTN_ValidatePositionAgainstOrder(survivor,previous_big_order,
                                             CTN_NormalizeVolume(_Symbol,ReversalLots)) &&
           CTN_PositionOriginMatches(_Symbol,InstanceMagic(),survivor,
                                      generation-1,previous_big_order));
}

bool CTN_CompleteT3Rotation()
{
   // В T3 закрываются Carry=T1 survivor и T2 STOP/SMALL;
   // T2 LIMIT/BIG сохраняется и становится Carry следующего поколения.
   ulong big_order=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,CTN_PointBigTag(3));
   ulong small_order=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,CTN_PointSmallTag(3));
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(!CTN_ValidateSurvivorRole(2))
   {
      Print("RECOVERY: исходная сохранённая позиция перед ротацией T3 изменила направление/объём или отсутствует.");
      return false;
   }
   ulong magic=CTN_SymbolMagic(StrategyMagic,_Symbol);
   double expected_big=CTN_NormalizeVolume(_Symbol,ReversalLots);
   double expected_small=CTN_NormalizeVolume(_Symbol,ContinuationLots);

   // T3 использует тот же commit-маркер, что и последующие переходы.
   // Если тройка уже доказана, повторно закрывать старые позиции запрещено.
   if(!CTN_PointTransitionCheckpointCommitted(_Symbol,magic,2,big_order,small_order))
   {
      if(!CTN_PointTransitionAlreadyCommitted(_Symbol,magic,2,big_order,small_order))
      {
         if(!CTN_ExecutePositionRotation(trade,_Symbol,magic,2,
                                         big_order,small_order,
                                         expected_big,expected_small,step))
            return false;
         if(!CTN_PointTransitionAlreadyCommitted(_Symbol,magic,2,big_order,small_order))
            return false;
      }
      if(!CTN_StorePointTransitionCommitted(_Symbol,magic,2))
         return false;
   }

   ulong survivor=CTN_LoadPositionRoleIdentifier(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,3,"INITIAL_SURVIVOR");
   ulong big_id=CTN_LoadPositionRoleIdentifier(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,3,"BIG");
   ulong small_id=CTN_LoadPositionRoleIdentifier(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,3,"SMALL");
   return (survivor!=0 && big_id!=0 && small_id!=0 &&
           CTN_CountStrategyPositions(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol))==3 &&
           CTN_FindPositionTicketByIdentifier(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),survivor)!=0 &&
           CTN_FindPositionTicketByIdentifier(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),big_id)!=0 &&
           CTN_FindPositionTicketByIdentifier(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),small_id)!=0 &&
           CTN_ValidateSurvivorRole(3) &&
           CTN_ValidatePositionAgainstOrder(big_id,big_order,CTN_NormalizeVolume(_Symbol,ReversalLots)) &&
           CTN_ValidatePositionAgainstOrder(small_id,small_order,CTN_NormalizeVolume(_Symbol,ContinuationLots)));
}

void PrepareT3()
{
   if(cycle_state!=CYCLE_T2_ACTIVE) return;
   double t2=(first_boundary==BOUNDARY_UP ? upper_boundary : lower_boundary);
   double step=CTN_ChannelStepPrice();
   if(step<=0.0 || MathAbs(MathAbs(t2-cycle_t1)-step)>
      SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE)*0.25)
   {
      EnterRecovery("геометрия T1/T2 не соответствует фиксированному шагу A");
      return;
   }

   // По подтверждённому правилу T3 всегда возвращается на уровень T1.
   // Далее T4=T2, T5=T1 и так далее — чередование двух уровней.
   double t3=0.0;
   if(!CTN_CalculateT3Point(cycle_t1,t2,step,t3))
   {
      EnterRecovery("T3 не соответствует обязательному возврату на исходный уровень T1");
      return;
   }
   previous_point=t2;
   latest_point=cycle_t1;
   target_point=t3;
   cycle_generation=2;
   if(!CTN_EnsurePointPair(3,t2,target_point))
   {
      EnterRecovery("не удалось полностью установить пару на T3");
      return;
   }
   cycle_state=CYCLE_T3_WAITING;
   if(!SaveState())
   {
      EnterRecovery("пара T3 установлена, но состояние точки не сохранено");
      return;
   }
   PrintFormat("T3 ожидается на исходном уровне T1: %.*f; далее точки чередуются между уровнями T1 и T2.",
               _Digits,target_point);
}

void ProcessT3()
{
   if(cycle_state!=CYCLE_T3_WAITING) return;
   double small=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big=CTN_NormalizeVolume(_Symbol,ReversalLots);
   ulong small_ticket=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,CTN_PointSmallTag(3));
   ulong big_ticket=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,CTN_PointBigTag(3));
   bool pair_filled=CTN_NextPointPairFullyFilled(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),3,small,big);
   if(CTN_OrderIsTerminalIncomplete(small_ticket) || CTN_OrderIsTerminalIncomplete(big_ticket))
   {
      EnterRecovery("пара T3 завершилась без полного исполнения");
      return;
   }
   if(!pair_filled) return;
   if(!CTN_CompleteT3Rotation())
   {
      EnterRecovery("на T3 не подтверждена ротация: закрытие T1 Carry и T2 STOP, сохранение T2 LIMIT и итоговая тройка");
      return;
   }

   // T3 завершена: ротация подтверждена, остались T2 LIMIT + T3 LIMIT + T3 STOP.
   // Сначала устойчиво сохраняем финансовый шлюз; T4 пока НЕ создаётся.
   latest_point=target_point;
   target_point=previous_point;
   cycle_generation=3;
   cycle_state=CYCLE_FINANCIAL_GATE;
   if(!SaveState())
   {
      EnterRecovery("ротация T3 подтверждена, но финансовый шлюз не сохранён");
      return;
   }
   Print("T3: ротация и тройка позиций подтверждены. До финансовой проверки пара T4 не выставляется.");
}

void ProcessLaterPoints()
{
   if(cycle_state!=CYCLE_POINTS_WAITING || cycle_generation<3) return;
   int next_generation=cycle_generation+1;
   double small=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big=CTN_NormalizeVolume(_Symbol,ReversalLots);

   ulong small_ticket=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,CTN_PointSmallTag(next_generation));
   ulong big_ticket=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,CTN_PointBigTag(next_generation));
   bool pair_filled=CTN_NextPointPairFullyFilled(_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),next_generation,small,big);
   if(CTN_OrderIsTerminalIncomplete(small_ticket) || CTN_OrderIsTerminalIncomplete(big_ticket))
   {
      EnterRecovery("пара очередной точки завершилась без полного исполнения");
      return;
   }
   if(!pair_filled) return;

   if(!CTN_ValidateSurvivorRole(cycle_generation))
   {
      EnterRecovery("сохранённая первоначальная позиция перед ротацией отсутствует или изменила направление/объём");
      return;
   }
   if(!CTN_ProcessPointTransition(trade,_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol),cycle_generation,
                                  big,small,SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP)))
   {
      EnterRecovery("пара точки полностью исполнена, но адресная ротация не подтверждена");
      return;
   }

   int committed_generation=cycle_generation+1;
   ulong committed_survivor=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,committed_generation,"INITIAL_SURVIVOR");
   ulong committed_big=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,committed_generation,"BIG");
   ulong committed_small=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,committed_generation,"SMALL");
   if(committed_survivor==0 || committed_big==0 || committed_small==0 ||
      !CTN_ValidateSurvivorRole(committed_generation) ||
      !CTN_ValidatePositionAgainstOrder(committed_big,big_ticket,CTN_NormalizeVolume(_Symbol,ReversalLots)) ||
      !CTN_ValidatePositionAgainstOrder(committed_small,small_ticket,CTN_NormalizeVolume(_Symbol,ContinuationLots)))
   {
      EnterRecovery("после ротации новая тройка не совпадает с сохранённой позицией и fills двух заявок");
      return;
   }

   // Точка подтверждена и ротация завершена. Меняем границы местами:
   // T4=T2, T5=T3, T6=T2 и далее.
   double reached=target_point;
   target_point=latest_point;
   previous_point=latest_point;
   latest_point=reached;
   cycle_generation=next_generation;

   // Тройка после ротации уже проверена выше. Сначала сохраняем финансовый
   // шлюз без следующей пары; её размещение выполняется отдельной ветвью OnTick.
   cycle_state=CYCLE_FINANCIAL_GATE;
   if(!SaveState())
   {
      EnterRecovery("ротация завершена, но финансовый шлюз не сохранён");
      return;
   }
   PrintFormat("Точка поколения %d завершена; тройка подтверждена, следующая пара ожидает финансовой проверки.",
               cycle_generation);
}

bool CTN_ValidateSavedOrderTag(const string tag)
{
   ulong ticket=CTN_LoadOrderTicket(CTN_SymbolMagic(StrategyMagic,_Symbol),_Symbol,tag);
   return (ticket!=0 && CTN_OrderBelongsToStrategy(ticket,_Symbol,CTN_SymbolMagic(StrategyMagic,_Symbol)));
}

// Первичное подтверждение T1 строже проверки восстановления:
// в момент перехода в ACTIVE должны одновременно существовать ровно
// две исходные позиции и четыре ещё не исполненных отложенных ордера.
bool CTN_ValidateFreshT1Construction()
{
   int position_count=0;
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==InstanceMagic())
         position_count++;
   }
   if(position_count!=2 || !CTN_ValidateInitialLockState() ||
      !CTN_ValidateT1PendingPlan())
      return false;

   int order_count=0;
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC)==InstanceMagic())
         order_count++;
   }
   if(order_count!=4) return false;

   string tags[4]={TAG_UP_BUY_STOP,TAG_UP_SELL_LIMIT,
                   TAG_DN_SELL_STOP,TAG_DN_BUY_LIMIT};
   for(int j=0;j<4;j++)
   {
      ulong ticket=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,tags[j]);
      if(ticket==0 || !CTN_OrderIsActive(ticket) || CTN_OrderHasAnyFill(ticket))
         return false;
   }
   return true;
}

bool CTN_ValidateT1PendingPlan()
{
   ulong tickets[4];
   tickets[0]=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,TAG_UP_BUY_STOP);
   tickets[1]=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,TAG_UP_SELL_LIMIT);
   tickets[2]=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,TAG_DN_SELL_STOP);
   tickets[3]=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,TAG_DN_BUY_LIMIT);

   for(int i=0;i<4;i++)
   {
      if(tickets[i]==0) return false;
      for(int j=i+1;j<4;j++)
         if(tickets[i]==tickets[j]) return false;
   }

   double small=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big=CTN_NormalizeVolume(_Symbol,ReversalLots);
   double upper=CTN_NormalizePrice(_Symbol,upper_boundary);
   double lower=CTN_NormalizePrice(_Symbol,lower_boundary);

   return
      CTN_OrderMatchesPlan(tickets[0],_Symbol,InstanceMagic(),ORDER_TYPE_BUY_STOP,upper,small) &&
      CTN_OrderMatchesPlan(tickets[1],_Symbol,InstanceMagic(),ORDER_TYPE_SELL_LIMIT,upper,big) &&
      CTN_OrderMatchesPlan(tickets[2],_Symbol,InstanceMagic(),ORDER_TYPE_SELL_STOP,lower,small) &&
      CTN_OrderMatchesPlan(tickets[3],_Symbol,InstanceMagic(),ORDER_TYPE_BUY_LIMIT,lower,big);
}

// Проверяет открытую позицию, созданную заявкой, в том числе при частичном
// исполнении. expected_volume здесь равен фактическому объёму fills, а не
// первоначальному объёму заявки.
bool CTN_ValidatePositionAgainstOrder(const ulong position_id,const ulong order_ticket,
                                      const double expected_volume)
{
   if(position_id==0 || order_ticket==0 || expected_volume<=0.0) return false;
   ulong position_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),position_id);
   if(position_ticket==0 || !PositionSelectByTicket(position_ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL)!=_Symbol ||
      (ulong)PositionGetInteger(POSITION_MAGIC)!=InstanceMagic())
      return false;

   ENUM_ORDER_TYPE order_type=(ENUM_ORDER_TYPE)-1;
   if(OrderSelect(order_ticket))
      order_type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
   else if(HistoryOrderSelect(order_ticket))
      order_type=(ENUM_ORDER_TYPE)HistoryOrderGetInteger(order_ticket,ORDER_TYPE);
   else
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   ENUM_POSITION_TYPE expected_type;
   if(order_type==ORDER_TYPE_BUY_STOP || order_type==ORDER_TYPE_BUY_LIMIT)
      expected_type=POSITION_TYPE_BUY;
   else if(order_type==ORDER_TYPE_SELL_STOP || order_type==ORDER_TYPE_SELL_LIMIT)
      expected_type=POSITION_TYPE_SELL;
   else
      return false;

   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   return ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)==expected_type &&
           MathAbs(PositionGetDouble(POSITION_VOLUME)-expected_volume)<=tolerance);
}

// Проверяет сохранённую тройку поколения по трём разным POSITION_IDENTIFIER.
// Дополнительно сверяет текущие объёмы и точное число позиций экземпляра.
ulong CTN_GenerationBigOrder(const int generation)
{
   if(generation<2 || first_boundary==BOUNDARY_NONE) return 0;
   if(generation==2)
      return CTN_LoadOrderTicket(InstanceMagic(),_Symbol,
                 (first_boundary==BOUNDARY_UP ? TAG_UP_SELL_LIMIT : TAG_DN_BUY_LIMIT));
   return CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointBigTag(generation));
}

ulong CTN_GenerationSmallOrder(const int generation)
{
   if(generation<2 || first_boundary==BOUNDARY_NONE) return 0;
   if(generation==2)
      return CTN_LoadOrderTicket(InstanceMagic(),_Symbol,
                 (first_boundary==BOUNDARY_UP ? TAG_UP_BUY_STOP : TAG_DN_SELL_STOP));
   return CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointSmallTag(generation));
}

// Проверяет тройку: carry (будет закрыт на следующей точке),
// BIG/LIMIT (сохранится на следующей ротации) и SMALL/STOP.
bool CTN_ValidatePositionBookGeneration(const int generation,const int expected_count)
{
   if(generation<2 || expected_count!=3 ||
      CTN_CountStrategyPositions(_Symbol,InstanceMagic())!=expected_count)
      return false;

   ulong carry=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,generation,"INITIAL_SURVIVOR");
   ulong big=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,generation,"BIG");
   ulong small=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,generation,"SMALL");
   if(carry==0 || big==0 || small==0 ||
      carry==big || carry==small || big==small)
      return false;

   ulong carry_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),carry);
   ulong big_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),big);
   ulong small_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),small);
   if(carry_ticket==0 || big_ticket==0 || small_ticket==0 ||
      !CTN_ValidateSurvivorRole(generation))
      return false;

   ulong big_order=CTN_GenerationBigOrder(generation);
   ulong small_order=CTN_GenerationSmallOrder(generation);
   if(big_order==0 || small_order==0 ||
      !CTN_ValidatePositionAgainstOrder(big,big_order,
                                        CTN_NormalizeVolume(_Symbol,ReversalLots)) ||
      !CTN_ValidatePositionAgainstOrder(small,small_order,
                                        CTN_NormalizeVolume(_Symbol,ContinuationLots)) ||
      !CTN_PositionOriginMatches(_Symbol,InstanceMagic(),big,generation,big_order) ||
      !CTN_PositionOriginMatches(_Symbol,InstanceMagic(),small,generation,small_order))
      return false;
   return true;
}

// Восстановление ожидания следующей точки. BIG предыдущего поколения
// обязана оставаться открытой; carry и SMALL могут быть закрыты только после
// полного исполнения обеих новых заявок и с подтверждением истории.
bool CTN_ValidateLivePointPositionSet(const int generation,
                                     const ulong small_order,const ulong big_order)
{
   if(generation<2 || small_order==0 || big_order==0 || small_order==big_order)
      return false;

   ulong carry=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,generation,"INITIAL_SURVIVOR");
   ulong retained_big=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,generation,"BIG");
   ulong old_small=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,generation,"SMALL");
   if(carry==0 || retained_big==0 || old_small==0 ||
      carry==retained_big || carry==old_small || retained_big==old_small)
      return false;

   int carry_origin_generation=(generation==2 ? 1 : generation-1);
   ulong retained_origin_order=CTN_GenerationBigOrder(generation);
   ulong small_origin_order=CTN_GenerationSmallOrder(generation);
   if(retained_origin_order==0 || small_origin_order==0 ||
      !CTN_PositionOriginMatches(_Symbol,InstanceMagic(),carry,carry_origin_generation,0) ||
      !CTN_PositionOriginMatches(_Symbol,InstanceMagic(),retained_big,generation,retained_origin_order) ||
      !CTN_PositionOriginMatches(_Symbol,InstanceMagic(),old_small,generation,small_origin_order))
      return false;

   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   double small_filled=CTN_OrderFilledVolume(small_order);
   double big_filled=CTN_OrderFilledVolume(big_order);
   double small_expected=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_expected=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(small_filled>small_expected+tolerance || big_filled>big_expected+tolerance)
      return false;

   bool both_orders_filled=
      CTN_OrderIsFullyFilled(small_order,small_expected,_Symbol) &&
      CTN_OrderIsFullyFilled(big_order,big_expected,_Symbol);

   ulong retained_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),retained_big);
   if(retained_ticket==0 || !PositionSelectByTicket(retained_ticket) ||
      MathAbs(PositionGetDouble(POSITION_VOLUME)-big_expected)>tolerance)
      return false;
   ulong prior_big_order=CTN_GenerationBigOrder(generation);
   if(prior_big_order==0 ||
      !CTN_ValidatePositionAgainstOrder(retained_big,prior_big_order,big_expected))
      return false;

   double carry_initial=0.0,carry_exits=0.0;
   double small_initial=0.0,small_exits=0.0;
   if(!CTN_PositionIdentifierDealVolumes(_Symbol,InstanceMagic(),carry,
                                         carry_initial,carry_exits) ||
      !CTN_PositionIdentifierDealVolumes(_Symbol,InstanceMagic(),old_small,
                                         small_initial,small_exits) ||
      carry_initial<=tolerance ||
      MathAbs(small_initial-small_expected)>tolerance)
      return false;

   ulong carry_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),carry);
   ulong small_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),old_small);
   if(!both_orders_filled)
   {
      if(carry_ticket==0 || small_ticket==0 ||
         !CTN_ValidateSurvivorRole(generation))
         return false;
      if(!PositionSelectByTicket(carry_ticket) ||
         MathAbs(PositionGetDouble(POSITION_VOLUME)-carry_initial)>tolerance)
         return false;
      if(!PositionSelectByTicket(small_ticket) ||
         MathAbs(PositionGetDouble(POSITION_VOLUME)-small_expected)>tolerance)
         return false;
   }
   else
   {
      if(carry_ticket!=0 &&
         !CTN_PositionRemainingVolumeMatchesOrders(_Symbol,InstanceMagic(),carry,
                                                    big_order,small_order,
                                                    carry_initial,step))
         return false;
      if(carry_ticket==0 &&
         !CTN_PositionExitConfirmedAfterOrders(_Symbol,InstanceMagic(),carry,
                                                big_order,small_order,
                                                carry_initial,step))
         return false;
      if(small_ticket!=0 &&
         !CTN_PositionRemainingVolumeMatchesOrders(_Symbol,InstanceMagic(),old_small,
                                                    big_order,small_order,
                                                    small_initial,step))
         return false;
      if(small_ticket==0 &&
         !CTN_PositionExitConfirmedAfterOrders(_Symbol,InstanceMagic(),old_small,
                                                big_order,small_order,
                                                small_initial,step))
         return false;
   }

   ulong new_small=CTN_SinglePositionIdentifierForOrder(small_order);
   ulong new_big=CTN_SinglePositionIdentifierForOrder(big_order);
   bool small_has_fill=(small_filled>tolerance);
   bool big_has_fill=(big_filled>tolerance);
   if(small_has_fill!=(new_small!=0) || big_has_fill!=(new_big!=0))
      return false;
   if(new_small!=0 &&
      (new_small==carry || new_small==retained_big || new_small==old_small ||
       !CTN_ValidatePositionAgainstOrder(new_small,small_order,small_filled)))
      return false;
   if(new_big!=0 &&
      (new_big==carry || new_big==retained_big || new_big==old_small ||
       new_big==new_small ||
       !CTN_ValidatePositionAgainstOrder(new_big,big_order,big_filled)))
      return false;

   int expected_positions=1+(carry_ticket!=0 ? 1 : 0)+(small_ticket!=0 ? 1 : 0)+
                          (new_small!=0 ? 1 : 0)+(new_big!=0 ? 1 : 0);
   return (CTN_CountStrategyPositions(_Symbol,InstanceMagic())==expected_positions &&
           expected_positions>=3 && expected_positions<=5);
}

// Проверяет сохранённую пару при восстановлении по той же геометрии,
// которая используется при её первоначальном размещении.
bool CTN_ValidateSavedPointPair(const int generation,
                                const double from_point,const double to_point)
{
   if(generation<3 || MathAbs(to_point-from_point)<=0.0) return false;
   string small_tag=CTN_PointSmallTag(generation);
   string big_tag=CTN_PointBigTag(generation);
   string cycle_id,point_id,pair_id,small_operation_id,big_operation_id;
   if(!CTN_IdentityEnsurePair(InstanceMagic(),_Symbol,generation,small_tag,big_tag,
                              cycle_id,point_id,pair_id,
                              small_operation_id,big_operation_id))
      return false;
   ulong small=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,small_tag);
   ulong big=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,big_tag);
   if(small==0 || big==0 ||
      !CTN_IdentityBindOrderTicket(InstanceMagic(),_Symbol,generation,1,small_tag,small) ||
      !CTN_IdentityBindOrderTicket(InstanceMagic(),_Symbol,generation,2,big_tag,big))
      return false;
   if(small==0 || big==0 || small==big ||
      !CTN_OrderIntentExists(InstanceMagic(),_Symbol,small_tag) ||
      !CTN_OrderIntentExists(InstanceMagic(),_Symbol,big_tag))
      return false;

   bool upward=(to_point>from_point);
   ENUM_ORDER_TYPE small_type=(upward ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP);
   ENUM_ORDER_TYPE big_type=(upward ? ORDER_TYPE_SELL_LIMIT : ORDER_TYPE_BUY_LIMIT);
   double price=CTN_NormalizePrice(_Symbol,to_point);
   return (CTN_OrderMatchesPlan(small,_Symbol,InstanceMagic(),small_type,price,
                                CTN_NormalizeVolume(_Symbol,ContinuationLots)) &&
           CTN_OrderMatchesPlan(big,_Symbol,InstanceMagic(),big_type,price,
                                CTN_NormalizeVolume(_Symbol,ReversalLots)));
}

// Проверяет все пары от T3 до следующей незавершённой точки, а не только
// ближайшую пару. Каждый ticket должен принадлежать этому экземпляру,
// иметь неизменяемую привязку поколения и вести максимум к одному POSITION_IDENTIFIER.
bool CTN_ValidateCyclePointOrderInventory(const ulong &position_ids[],
                                           const ulong &opening_orders[],
                                           const int position_count)
{
   if(cycle_state!=CYCLE_T3_WAITING && cycle_state!=CYCLE_POINTS_WAITING &&
      cycle_state!=CYCLE_FINANCIAL_GATE)
      return true;

   int completed_generation=(cycle_state==CYCLE_T3_WAITING ? 2 : cycle_generation);
   int last_generation=(cycle_state==CYCLE_FINANCIAL_GATE ? completed_generation : completed_generation+1);
   ulong seen_tickets[];
   int seen_count=0;
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   double small_expected=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_expected=CTN_NormalizeVolume(_Symbol,ReversalLots);

   // В истории должны присутствовать ровно два исходных T1 identifiers
   // и по два новых identifiers на каждое завершённое поколение начиная с T2.
   // Это обнаруживает orphan opening orders/positions вне ожидаемых ролей.
   // Базовый исторический состав: две исходные позиции T1 и по две
   // подтверждённые позиции на каждое завершённое поколение. Частичные fills
   // следующей пары добавят identifiers ниже, по одному на каждый ордер.
   int expected_position_count=2*completed_generation;

   // T1 остаётся частью истории всего цикла: выбранная пара обязана быть
   // полностью исполнена, противоположная — подтверждённо отменена без fills.
   if(first_boundary!=BOUNDARY_UP && first_boundary!=BOUNDARY_DOWN)
      return false;
   string t1_tags[4]={TAG_UP_BUY_STOP,TAG_UP_SELL_LIMIT,
                      TAG_DN_SELL_STOP,TAG_DN_BUY_LIMIT};
   double t1_volumes[4]={small_expected,big_expected,small_expected,big_expected};
   ENUM_ORDER_TYPE t1_types[4]={ORDER_TYPE_BUY_STOP,ORDER_TYPE_SELL_LIMIT,
                                ORDER_TYPE_SELL_STOP,ORDER_TYPE_BUY_LIMIT};
   double t1_prices[4]={upper_boundary,upper_boundary,lower_boundary,lower_boundary};
   ulong t1_tickets[4];
   for(int i=0;i<4;i++)
   {
      t1_tickets[i]=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,t1_tags[i]);
      if(t1_tickets[i]==0 ||
         !CTN_OrderBelongsToStrategy(t1_tickets[i],_Symbol,InstanceMagic()) ||
         !CTN_OrderMatchesPlan(t1_tickets[i],_Symbol,InstanceMagic(),
                               t1_types[i],CTN_NormalizePrice(_Symbol,t1_prices[i]),
                               t1_volumes[i]))
         return false;
      for(int j=0;j<i;j++)
         if(t1_tickets[i]==t1_tickets[j]) return false;
      double filled=CTN_OrderFilledVolume(t1_tickets[i]);
      if(g_ctn_history_access_uncertain ||
         g_ctn_order_inventory_ambiguous)
         return false;
      bool selected=(first_boundary==BOUNDARY_UP ? (i<2) : (i>=2));
      if(selected)
      {
         if(!CTN_OrderIsFullyFilled(t1_tickets[i],t1_volumes[i],_Symbol))
            return false;
      }
      else if(filled>tolerance || !CTN_OrderIsAlreadyCancelled(t1_tickets[i]))
         return false;
   }

   for(int generation=3;generation<=last_generation;generation++)
   {
      string small_tag=CTN_PointSmallTag(generation);
      string big_tag=CTN_PointBigTag(generation);
      ulong small=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,small_tag);
      ulong big=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,big_tag);
      if(small==0 || big==0 || small==big)
         return false;

      string cycle_id,point_id,pair_id,small_operation_id,big_operation_id;
      if(!CTN_IdentityEnsurePair(InstanceMagic(),_Symbol,generation,
                                 small_tag,big_tag,cycle_id,point_id,pair_id,
                                 small_operation_id,big_operation_id) ||
         !CTN_IdentityBindOrderTicket(InstanceMagic(),_Symbol,generation,1,
                                      small_tag,small) ||
         !CTN_IdentityBindOrderTicket(InstanceMagic(),_Symbol,generation,2,
                                      big_tag,big))
         return false;

      ulong pair_tickets[2]={small,big};
      double expected_volumes[2]={small_expected,big_expected};
      for(int leg=0;leg<2;leg++)
      {
         ulong ticket=pair_tickets[leg];
         for(int prior=0;prior<seen_count;prior++)
            if(seen_tickets[prior]==ticket) return false;

         int next=seen_count+1;
         if(ArrayResize(seen_tickets,next)!=next) return false;
         seen_tickets[seen_count]=ticket;
         seen_count=next;

         if(!CTN_OrderBelongsToStrategy(ticket,_Symbol,InstanceMagic()))
            return false;

         double filled=CTN_OrderFilledVolume(ticket);
         if(g_ctn_history_access_uncertain ||
            g_ctn_order_inventory_ambiguous ||
            filled>expected_volumes[leg]+tolerance)
            return false;

         ulong position_id=CTN_SinglePositionIdentifierForOrder(ticket);
         if(g_ctn_history_access_uncertain ||
            g_ctn_order_inventory_ambiguous)
            return false;

         if(filled>tolerance)
         {
            if(generation>completed_generation)
               expected_position_count++;
            if(position_id==0) return false;
            int inventory_index=-1;
            for(int k=0;k<position_count;k++)
               if(opening_orders[k]==ticket)
               {
                  if(inventory_index>=0) return false;
                  inventory_index=k;
               }
            if(inventory_index<0 || position_ids[inventory_index]!=position_id)
               return false;
         }
         else if(position_id!=0)
            return false;

         if(generation<=completed_generation &&
            !CTN_OrderIsFullyFilled(ticket,expected_volumes[leg],_Symbol))
            return false;
         if(g_ctn_history_access_uncertain ||
            g_ctn_order_inventory_ambiguous)
            return false;
      }
   }
   // В финансовом шлюзе следующая пара ещё не существует: все поколения
   // до cycle_generation полностью завершены. В остальных состояниях
   // следующая незавершённая пара может иметь 0, 1 или 2 fills.
   if(cycle_state==CYCLE_FINANCIAL_GATE)
   {
      int next_generation=cycle_generation+1;
      if(CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointSmallTag(next_generation))!=0 ||
         CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointBigTag(next_generation))!=0)
         return false;
   }
   if(position_count!=expected_position_count)
      return false;
   return true;
}

bool CTN_ValidateInitialLockState()
{
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);

   ulong t1_buy_id=CTN_LoadT1PositionRoleIdentifier(InstanceMagic(),_Symbol,"T1_BUY");
   ulong t1_sell_id=CTN_LoadT1PositionRoleIdentifier(InstanceMagic(),_Symbol,"T1_SELL");
   if(t1_buy_id==0 || t1_sell_id==0 || t1_buy_id==t1_sell_id)
      return false;

   if(first_boundary==BOUNDARY_NONE)
   {
      if(CTN_CountStrategyPositions(_Symbol,InstanceMagic())!=2)
         return false;
      ulong buy_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),t1_buy_id);
      ulong sell_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),t1_sell_id);
      if(buy_ticket==0 || sell_ticket==0 || buy_ticket==sell_ticket ||
         !PositionSelectByTicket(buy_ticket))
         return false;

      if(PositionGetString(POSITION_COMMENT)!=TAG_INITIAL_BUY ||
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=POSITION_TYPE_BUY ||
         MathAbs(PositionGetDouble(POSITION_VOLUME)-CTN_NormalizeVolume(_Symbol,InitialBuyLots))>tolerance)
         return false;

      if(!PositionSelectByTicket(sell_ticket))
         return false;
      if(PositionGetString(POSITION_COMMENT)!=TAG_INITIAL_SELL ||
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=POSITION_TYPE_SELL ||
         MathAbs(PositionGetDouble(POSITION_VOLUME)-CTN_NormalizeVolume(_Symbol,InitialSellLots))>tolerance)
         return false;

      return true;
   }

   ulong survivor_id=(first_boundary==BOUNDARY_UP ? t1_buy_id : t1_sell_id);
   ulong losing_role_id=(first_boundary==BOUNDARY_UP ? t1_sell_id : t1_buy_id);
   ulong survivor_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),survivor_id);
   if(survivor_ticket==0 || !PositionSelectByTicket(survivor_ticket))
      return false;

   ENUM_POSITION_TYPE survivor_type=(first_boundary==BOUNDARY_UP ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
   double survivor_lots=(first_boundary==BOUNDARY_UP ? InitialBuyLots : InitialSellLots);
   if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=survivor_type ||
      MathAbs(PositionGetDouble(POSITION_VOLUME)-CTN_NormalizeVolume(_Symbol,survivor_lots))>tolerance)
      return false;

   ulong losing_id=CTN_LoadT2LosingIdentifier(InstanceMagic(),_Symbol);
   if(losing_id!=0 && losing_id!=losing_role_id)
      return false;
   double losing_lots=(first_boundary==BOUNDARY_UP ? InitialSellLots : InitialBuyLots);
   ENUM_POSITION_TYPE losing_type=(first_boundary==BOUNDARY_UP ? POSITION_TYPE_SELL : POSITION_TYPE_BUY);
   ulong losing_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),losing_role_id);
   if(losing_ticket!=0)
   {
      if(!PositionSelectByTicket(losing_ticket)) return false;
      return ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)==losing_type &&
              MathAbs(PositionGetDouble(POSITION_VOLUME)-CTN_NormalizeVolume(_Symbol,losing_lots))<=tolerance);
   }
   return CTN_PositionIdentifierHasExitDeal(losing_role_id);
}


bool CTN_ValidatePersistedStateFields()
{
   if(cycle_state==CYCLE_IDLE || cycle_state==CYCLE_RECOVERY)
      return true;

   if(!g_checkpoint_loaded ||
      !MathIsValidNumber(cycle_t1) || cycle_t1<=0.0 ||
      !MathIsValidNumber(upper_boundary) ||
      !MathIsValidNumber(lower_boundary) ||
      upper_boundary<=lower_boundary ||
      cycle_generation<2 ||
      !MathIsValidNumber(previous_point) ||
      !MathIsValidNumber(latest_point) ||
      !MathIsValidNumber(target_point))
      return false;

   if((cycle_state==CYCLE_T1_ACTIVE ||
       cycle_state==CYCLE_T2_PROCESSING ||
       cycle_state==CYCLE_T2_ACTIVE ||
       cycle_state==CYCLE_T3_WAITING) && cycle_generation!=2)
      return false;

   double tick_size=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick_size<=0.0) tick_size=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   double price_tolerance=(tick_size>0.0 ? tick_size*0.25 : 0.0000001);
   if(MathAbs((upper_boundary-lower_boundary)-2.0*CTN_ChannelStepPrice())>price_tolerance)
      return false;

   if(cycle_state==CYCLE_T1_ACTIVE && first_boundary!=BOUNDARY_NONE)
      return false;

   if(cycle_state==CYCLE_T2_PROCESSING ||
      cycle_state==CYCLE_T2_ACTIVE ||
      cycle_state==CYCLE_T3_WAITING ||
      cycle_state==CYCLE_POINTS_WAITING ||
      cycle_state==CYCLE_FINANCIAL_GATE)
   {
      if(first_boundary==BOUNDARY_NONE)
         return false;
   }

   if(cycle_state==CYCLE_T3_WAITING)
   {
      if(cycle_generation!=2 ||
         !MathIsValidNumber(previous_point) ||
         !MathIsValidNumber(latest_point) ||
         !MathIsValidNumber(target_point) ||
         MathAbs(latest_point-cycle_t1)>price_tolerance ||
         MathAbs(target_point-cycle_t1)>price_tolerance ||
         MathAbs(MathAbs(previous_point-cycle_t1)-CTN_ChannelStepPrice())>price_tolerance)
         return false;
   }

   if(cycle_state==CYCLE_POINTS_WAITING || cycle_state==CYCLE_FINANCIAL_GATE)
   {
      if(cycle_generation<3 ||
         !MathIsValidNumber(previous_point) ||
         !MathIsValidNumber(latest_point) ||
         !MathIsValidNumber(target_point) ||
         MathAbs(MathAbs(target_point-latest_point)-CTN_ChannelStepPrice())>price_tolerance)
         return false;
   }

   return true;
}

// Сверяет все уже зафиксированные логические роли завершённых поколений
// с историческим реестром текущего Cycle ID. Не требует ролей поколения,
// которое ещё строится и может иметь частичные fills.
// Идемпотентный backfill перечислимого индекса для активных циклов,
// созданных до появления CTN.PX. Источник — подтверждённые role-bindings.
// Временная граница cycle_start сохраняется до отдельной проверки exact collector.
bool CTN_BackfillCyclePositionIndexFromRoles()
{
   if(cycle_state==CYCLE_IDLE || cycle_state==CYCLE_RECOVERY)
      return false;
   // T1_BUILDING может содержать подтверждённые частичные fills без
   // завершённой пары T1 role-bindings; его инвентаризация остаётся отдельной.
   if(cycle_state==CYCLE_T1_BUILDING)
      return true;

   ulong magic=InstanceMagic();
   ulong t1_buy=CTN_LoadT1PositionRoleIdentifier(magic,_Symbol,"T1_BUY");
   ulong t1_sell=CTN_LoadT1PositionRoleIdentifier(magic,_Symbol,"T1_SELL");
   if(t1_buy==0 || t1_sell==0 || t1_buy==t1_sell)
      return false;

   ulong ids[];
   if(ArrayResize(ids,2)!=2) return false;
   ids[0]=t1_buy;
   ids[1]=t1_sell;

   int completed_generation=0;
   if(cycle_state==CYCLE_T2_ACTIVE || cycle_state==CYCLE_T3_WAITING)
      completed_generation=2;
   else if(cycle_state==CYCLE_T2_PROCESSING &&
           CTN_PositionRoleRegistryPresent(magic,_Symbol,2))
      completed_generation=2; // Восстановление после частичной фиксации T2.
   else if(cycle_state==CYCLE_POINTS_WAITING || cycle_state==CYCLE_FINANCIAL_GATE)
      completed_generation=cycle_generation;

   for(int generation=2;generation<=completed_generation;generation++)
   {
      ulong survivor=CTN_LoadPositionRoleIdentifier(magic,_Symbol,generation,"INITIAL_SURVIVOR");
      ulong big=CTN_LoadPositionRoleIdentifier(magic,_Symbol,generation,"BIG");
      ulong small=CTN_LoadPositionRoleIdentifier(magic,_Symbol,generation,"SMALL");
      if(survivor==0 || big==0 || small==0 ||
         survivor==big || survivor==small || big==small)
         return false;
      if(generation==2 &&
         survivor!=(first_boundary==BOUNDARY_UP ? t1_buy : t1_sell))
         return false;
      if(generation>2)
      {
         ulong previous_big=CTN_LoadPositionRoleIdentifier(magic,_Symbol,
                                                            generation-1,"BIG");
         if(previous_big==0 || survivor!=previous_big)
            return false;
      }

      ulong generation_ids[3]={survivor,big,small};
      for(int role_index=0;role_index<3;role_index++)
      {
         bool already_listed=false;
         for(int j=0;j<ArraySize(ids);j++)
            if(ids[j]==generation_ids[role_index]) { already_listed=true; break; }
         if(!already_listed)
         {
            int old_size=ArraySize(ids);
            if(ArrayResize(ids,old_size+1)!=old_size+1) return false;
            ids[old_size]=generation_ids[role_index];
         }
      }
   }

   // Сначала собран и проверен весь набор обязательных ролей. Запись
   // выполняется идемпотентно: повторный запуск дополняет частичный backfill.
   for(int i=0;i<ArraySize(ids);i++)
   {
      if(!CTN_StoreCyclePositionIndex(magic,_Symbol,ids[i]))
         return false;
      string key=CTN_CyclePositionIndexKey(magic,_Symbol,ids[i]);
      if(key=="" || !GlobalVariableCheck(key) || GlobalVariableGet(key)!=1.0)
         return false;
   }

   // Индекс должен в точности совпадать с множеством ID из обязательных ролей:
   // лишняя/чужая запись CTN.PX не должна попасть в финансовую историю цикла.
   string prefix=StringFormat("CTN.PX.%s.%I64u.",
                              CTN_InventoryScopeToken(magic,_Symbol),
                              CTN_GetCycleSequenceContext());
   int indexed_count=0;
   int prefix_len=StringLen(prefix);
   for(int gv=GlobalVariablesTotal()-1;gv>=0;--gv)
   {
      string key=GlobalVariableName(gv);
      if(StringFind(key,prefix)!=0) continue;
      string suffix=StringSubstr(key,prefix_len);
      long parsed=StringToInteger(suffix);
      if(parsed<=0) return false;
      ulong indexed_id=(ulong)parsed;
      if(StringFormat("%I64u",indexed_id)!=suffix ||
         GlobalVariableGet(key)!=1.0)
         return false;
      bool role_id_found=false;
      for(int i=0;i<ArraySize(ids);i++)
         if(ids[i]==indexed_id) { role_id_found=true; break; }
      if(!role_id_found) return false;
      indexed_count++;
   }
   if(indexed_count!=ArraySize(ids)) return false;
   return true;
}

bool CTN_PositionIdInCycleHistory(const ulong position_id,
                                  const ulong &position_ids[],
                                  const int position_count)
{
   if(position_id==0 || position_count<0) return false;
   for(int i=0;i<position_count;i++)
      if(position_ids[i]==position_id) return true;
   return false;
}

bool CTN_ValidateCyclePositionRoleBindings(const ulong &position_ids[],
                                           const int position_count)
{
   if(cycle_state==CYCLE_IDLE || cycle_state==CYCLE_RECOVERY ||
      cycle_state==CYCLE_T1_BUILDING) return true;

   ulong t1_buy=CTN_LoadT1PositionRoleIdentifier(InstanceMagic(),_Symbol,"T1_BUY");
   ulong t1_sell=CTN_LoadT1PositionRoleIdentifier(InstanceMagic(),_Symbol,"T1_SELL");
   if(t1_buy==0 || t1_sell==0 || t1_buy==t1_sell ||
      !CTN_PositionIdInCycleHistory(t1_buy,position_ids,position_count) ||
      !CTN_PositionIdInCycleHistory(t1_sell,position_ids,position_count))
      return false;

   int completed_generation=0;
   if(cycle_state==CYCLE_T2_ACTIVE || cycle_state==CYCLE_T3_WAITING)
      completed_generation=2;
   else if(cycle_state==CYCLE_POINTS_WAITING || cycle_state==CYCLE_FINANCIAL_GATE)
      completed_generation=cycle_generation;

   for(int generation=2;generation<=completed_generation;generation++)
   {
      ulong survivor=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,
                                                     generation,"INITIAL_SURVIVOR");
      ulong big=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,
                                                generation,"BIG");
      ulong small=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,
                                                  generation,"SMALL");
      if(survivor==0 || big==0 || small==0 ||
         survivor==big || survivor==small || big==small ||
         !CTN_PositionIdInCycleHistory(survivor,position_ids,position_count) ||
         !CTN_PositionIdInCycleHistory(big,position_ids,position_count) ||
         !CTN_PositionIdInCycleHistory(small,position_ids,position_count))
         return false;
      if(generation==2 && survivor!=(first_boundary==BOUNDARY_UP ? t1_buy : t1_sell))
         return false;
      if(generation>2)
      {
         ulong previous_big=CTN_LoadPositionRoleIdentifier(InstanceMagic(),_Symbol,
                                                             generation-1,"BIG");
         if(previous_big==0 || survivor!=previous_big)
            return false;
      }
   }
   return true;
}

bool CTN_ValidateRestoredTradingState()
{
   if(cycle_state==CYCLE_IDLE || cycle_state==CYCLE_RECOVERY)
   {
      g_restore_waiting_for_history=false;
      return true;
   }

   CTN_ResetHistoryAccessStatus();
   if(!TerminalInfoInteger(TERMINAL_CONNECTED) || !HistorySelect(0,TimeCurrent()))
   {
      g_restore_waiting_for_history=true;
      Print("Восстановление ожидает доступности торговой истории/соединения; торговые действия запрещены.");
      return false;
   }

   // До проверки отдельных поколений восстанавливаем полный состав позиций
   // Cycle ID из истории открывающих сделок и сверяем его с живыми позициями.
   CTN_FINANCIAL_STATE cycle_financial_state;
   if(!CTN_FinancialReadState(InstanceMagic(),_Symbol,
                              g_cycle_identity_sequence,cycle_financial_state))
   {
      EnterRecovery("финансовая эпоха текущего Cycle ID не читается при восстановлении книги позиций");
      return false;
   }
   // Восстанавливаем CTN.PX для ранее начатых циклов до сверки инвентаризации.
   // При неполных/противоречивых ролях остаёмся в RECOVERY.
   if(!CTN_BackfillCyclePositionIndexFromRoles())
   {
      EnterRecovery("не удалось однозначно восстановить индекс POSITION_IDENTIFIER из ролей Cycle ID");
      return false;
   }

   ulong cycle_position_ids[];
   ulong cycle_opening_orders[];
   int cycle_position_count=0;
   bool cycle_inventory_valid=false;
   // Во время незавершённого T1/T2 часть fills ещё не получила role-binding.
   // Эти два переходных состояния сверяются по истории и журналу операций;
   // после подтверждения полного набора ролей используется только CTN.PX.
   bool t2_roles_committed=(cycle_state==CYCLE_T2_PROCESSING &&
                                CTN_PositionRoleRegistryPresent(InstanceMagic(),_Symbol,2));
   if(cycle_state==CYCLE_T1_BUILDING ||
      (cycle_state==CYCLE_T2_PROCESSING && !t2_roles_committed))
      cycle_inventory_valid=CTN_CollectCyclePositionInventory(_Symbol,InstanceMagic(),
                                                              cycle_financial_state.cycle_start,
                                                              cycle_position_ids,cycle_opening_orders,
                                                              cycle_position_count);
   else
      cycle_inventory_valid=CTN_CollectCyclePositionInventoryExact(_Symbol,InstanceMagic(),
                                                                   cycle_position_ids,cycle_opening_orders,
                                                                   cycle_position_count,true);
   if(!cycle_inventory_valid)
   {
      if(CTN_HistoryAccessUncertain())
      {
         g_restore_waiting_for_history=true;
         Print("Восстановление полного реестра позиций ожидает доступности истории; торговые действия запрещены.");
         return false;
      }
      EnterRecovery("полный реестр POSITION_IDENTIFIER цикла противоречит истории или открытым позициям");
      return false;
   }
   PrintFormat("Полный реестр цикла восстановлен: %d уникальных POSITION_IDENTIFIER.",
               cycle_position_count);

   if(!CTN_ValidateCyclePointOrderInventory(cycle_position_ids,
                                             cycle_opening_orders,
                                             cycle_position_count))
   {
      if(CTN_HistoryAccessUncertain())
      {
         g_restore_waiting_for_history=true;
         Print("Восстановление полного реестра заявок ожидает доступности истории; торговые действия запрещены.");
         return false;
      }
      EnterRecovery("cycle-wide реестр заявок T3–Tn не совпадает с fills, поколениями или POSITION_IDENTIFIER");
      return false;
   }

   if(!CTN_ValidateCyclePositionRoleBindings(cycle_position_ids,cycle_position_count))
   {
      EnterRecovery("сохранённые логические роли завершённых поколений не совпадают с историческим реестром Cycle ID");
      return false;
   }

   if(cycle_state==CYCLE_T1_BUILDING)
   {
      if(!CTN_T1ValidateBuildingInventory())
      {
         if(CTN_HistoryAccessUncertain())
         {
            g_restore_waiting_for_history=true;
            Print("Восстановление T1_BUILDING ожидает доступности истории; торговые действия заблокированы.");
            return false;
         }
         EnterRecovery("checkpoint T1_BUILDING не согласован с журналом текущего Cycle ID или фактическими торговыми объектами");
         return false;
      }
      g_restore_waiting_for_history=false;
      Print("Checkpoint T1_BUILDING и все обнаруженные операции сверены с текущим Cycle ID.");
      return true;
   }

   string failure="";
   if(!CTN_T1ValidateJournalForActiveCycle())
      failure="T1: Operation Journal/Session не подтверждены для текущего Cycle ID";
   if(failure=="" &&
      (cycle_state==CYCLE_T1_ACTIVE || cycle_state==CYCLE_T2_PROCESSING))
   {
      if(!CTN_ValidateInitialLockState() || !CTN_ValidateT1PendingPlan())
         failure="T1: сохранённые позиции и четыре заявки не подтверждены";
   }

   if(failure=="" &&
      (cycle_state==CYCLE_T3_WAITING || cycle_state==CYCLE_POINTS_WAITING))
   {
      int expected_generation=(cycle_state==CYCLE_T3_WAITING ? 3 : cycle_generation+1);
      double pair_from=(cycle_state==CYCLE_T3_WAITING ? previous_point : latest_point);
      if(!CTN_ValidateSavedPointPair(expected_generation,pair_from,target_point))
         failure="сохранённая пара текущей точки не соответствует плану";
   }
   if(failure=="" && cycle_state==CYCLE_FINANCIAL_GATE)
   {
      int next_generation=cycle_generation+1;
      if(CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointSmallTag(next_generation))!=0 ||
         CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointBigTag(next_generation))!=0)
         failure="в финансовом шлюзе обнаружена преждевременно созданная следующая пара";
   }

   if(failure=="" && cycle_state==CYCLE_T2_ACTIVE &&
      !CTN_ValidatePositionBookGeneration(2,3))
      failure="тройка T2 не совпадает с сохранёнными POSITION_IDENTIFIER/объёмами";

   if(failure=="" && cycle_state==CYCLE_T3_WAITING)
   {
      ulong small_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointSmallTag(3));
      ulong big_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointBigTag(3));
      if(!CTN_ValidateLivePointPositionSet(2,small_order,big_order))
         failure="позиции T3 не совпадают с реестром и фактическими fills пары";
   }
   else if(failure=="" && cycle_state==CYCLE_POINTS_WAITING)
   {
      int next_generation=cycle_generation+1;
      ulong small_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointSmallTag(next_generation));
      ulong big_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointBigTag(next_generation));
      if(cycle_generation<3 ||
         !CTN_ValidateLivePointPositionSet(cycle_generation,small_order,big_order))
         failure="позиции точки не совпадают с реестром и фактическими fills пары";
   }
   else if(failure=="" && cycle_state==CYCLE_FINANCIAL_GATE)
   {
      int completed_generation=cycle_generation-1;
      ulong small_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointSmallTag(cycle_generation));
      ulong big_order=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,CTN_PointBigTag(cycle_generation));
      if(cycle_generation<3 ||
         !CTN_ValidateLivePointPositionSet(completed_generation,small_order,big_order))
         failure="тройка после ротации не подтверждена в финансовом шлюзе";
   }

   if(failure=="" &&
      (cycle_state==CYCLE_T3_WAITING || cycle_state==CYCLE_POINTS_WAITING ||
       cycle_state==CYCLE_FINANCIAL_GATE))
   {
      int transition_generation=(cycle_state==CYCLE_T3_WAITING ? 2 :
                                 (cycle_state==CYCLE_FINANCIAL_GATE ? cycle_generation-1 : cycle_generation));
      int pair_generation=transition_generation+1;
      ulong transition_small=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,
                                                   CTN_PointSmallTag(pair_generation));
      ulong transition_big=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,
                                                CTN_PointBigTag(pair_generation));
      bool marker_present=CTN_PointTransitionMarkerPresent(_Symbol,InstanceMagic(),
                                                            transition_generation);
      bool next_roles_present=CTN_PositionRoleRegistryPresent(InstanceMagic(),_Symbol,
                                                               transition_generation+1);
      if(marker_present)
      {
         if(!CTN_PointTransitionCheckpointCommitted(_Symbol,InstanceMagic(),
                                                     transition_generation,
                                                     transition_big,transition_small))
            failure="маркер перехода существует, но не подтверждается fills, survivor, exit-сделками и новой тройкой";
      }
      else if(next_roles_present)
      {
         // Частичная/противоречивая запись ролей не может быть принята как
         // отсутствие ротации. Дописываем marker только после полного доказательства.
         if(!CTN_PointTransitionAlreadyCommitted(_Symbol,InstanceMagic(),
                                                  transition_generation,
                                                  transition_big,transition_small))
            failure="реестр следующего поколения записан частично или противоречит фактической тройке";
         else if(!CTN_StorePointTransitionCommitted(_Symbol,InstanceMagic(),
                                                    transition_generation))
            failure="завершённая ротация доказана, но marker перехода не удалось сохранить";
      }
   }

   if(failure=="" && CTN_OrderInventoryAmbiguous())
      failure="найдено несколько или противоречивых соответствий ticket отложенного ордера";

   if(failure!="")
   {
      if(CTN_HistoryAccessUncertain())
      {
         g_restore_waiting_for_history=true;
         Print("Сверка восстановления отложена: история ордеров/сделок временно недоступна. ",failure);
         return false;
      }
      EnterRecovery(failure);
      return false;
   }

   // При миграции старого checkpoint или изменившемся реестре новый seal
   // публикуется только после успешной сверки текущих позиций, ордеров и истории.
   if((g_checkpoint_registry_unsealed || g_checkpoint_registry_mismatch) &&
      cycle_state!=CYCLE_RECOVERY)
   {
      if(!SaveState())
      {
         EnterRecovery("реестры брокера сверены, но новый checkpoint с привязкой реестров не подтверждён");
         return false;
      }
      Print("Checkpoint повторно подтверждён после сверки реестров с торговым счётом.");
   }

   g_restore_waiting_for_history=false;
   Print("Восстановление истории и фактической книги позиций подтверждено.");
   return true;
}

string CTN_ManualStartButtonName()
{
   return "CTN_MANUAL_START_T1";
}

bool CTN_CreateManualStartButton()
{
   string name=CTN_ManualStartButtonName();
   if(ObjectFind(0,name)>=0) ObjectDelete(0,name);
   if(!ObjectCreate(0,name,OBJ_BUTTON,0,0,0))
   {
      Print("Не удалось создать кнопку ручного запуска T1.");
      return false;
   }
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_RIGHT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,18);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,18);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,170);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,28);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_STATE,false);
   ObjectSetString(0,name,OBJPROP_TEXT,"Ручной запуск T1");
   ChartRedraw(0);
   return true;
}

int OnInit()
{
   if(!CTN_RealTradingAllowed())
   {
      Print("REAL_TRADING_ALLOWED=NO: торговые запросы постоянно запрещены; EnableTrading не может снять эту блокировку.");
      return INIT_SUCCEEDED;
   }
   // Геометрия фиксирована: T3 возвращается на уровень T1, далее точки чередуются.
   if(CTN_ChannelStepPrice()<=0.0 ||
      !CTN_IsStepAlignedToTick(_Symbol,CTN_ChannelStepPrice()) ||
      CTN_NormalizeVolume(_Symbol,InitialBuyLots)<=0.0 ||
      CTN_NormalizeVolume(_Symbol,InitialSellLots)<=0.0 ||
      CTN_NormalizeVolume(_Symbol,ContinuationLots)<=0.0 ||
      CTN_NormalizeVolume(_Symbol,ReversalLots)<=0.0)
   {
      Print("Некорректные параметры: A должно быть кратно tick size; пользовательские объёмы должны быть допустимы. Инициализация запрещена.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(!AcquireInstanceLock())
      return INIT_FAILED;

   if(HasLegacyMagicExposure())
   {
      PrintFormat("Обнаружены позиции/ордера текущего символа со старым базовым Magic=%I64u. ",
                  StrategyMagic,
                  "Автоматический запуск запрещён во избежание захвата чужого/предыдущего цикла.");
      ReleaseInstanceLock();
      return INIT_FAILED;
   }
   trade.SetExpertMagicNumber(InstanceMagic());
   trade.SetDeviationInPoints(DeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   bool recovery_storage_loaded=CTN_RecoveryInit(InstanceMagic(),_Symbol);
   bool financial_completion_recovered=false;
   // Восстановление аварийных окон финансового завершения выполняется
   // до сравнения checkpoint/state: state уже мог быть удалён после marker.
   if(recovery_storage_loaded && !g_ctn_recovery_storage_corrupt)
   {
      string identity_active_key=CTN_IdentityActiveKey(InstanceMagic(),_Symbol);
      string identity_counter_key=CTN_IdentityCounterKey(InstanceMagic(),_Symbol);
      string identity_pending_key=CTN_IdentityPendingKey(InstanceMagic(),_Symbol);
      double identity_active=(GlobalVariableCheck(identity_active_key) ?
                              GlobalVariableGet(identity_active_key) : 0.0);
      double identity_counter=(GlobalVariableCheck(identity_counter_key) ?
                               GlobalVariableGet(identity_counter_key) : 0.0);
      bool identity_numbers_valid=(MathIsValidNumber(identity_active) &&
                                   MathIsValidNumber(identity_counter) &&
                                   identity_active>=0.0 && identity_counter>=0.0 &&
                                   identity_active==MathFloor(identity_active) &&
                                   identity_counter==MathFloor(identity_counter) &&
                                   identity_active<=9007199254740991.0 &&
                                   identity_counter<=9007199254740991.0 &&
                                   identity_active<=identity_counter &&
                                   (identity_active==0.0 || identity_active==identity_counter) &&
                                   !GlobalVariableCheck(identity_pending_key));
      ulong completion_sequence=(ulong)(identity_active>0.0 ? identity_active : identity_counter);
      bool completion_history_valid=false;
      if(identity_numbers_valid)
      {
         if(identity_active>0.0 &&
            !CTN_IdentityValidateCompletedMarker(InstanceMagic(),_Symbol,
                                                  completion_sequence))
         {
            // Active ещё удерживается: допускаем отсутствие marker только
            // для текущего sequence после уже записанного completion event.
            completion_history_valid=CTN_IdentityValidateCounterHistory(
                                         InstanceMagic(),_Symbol,
                                         (ulong)(identity_active-1.0));
         }
         else
            completion_history_valid=CTN_IdentityValidateCounterHistory(
                                         InstanceMagic(),_Symbol,
                                         (ulong)identity_counter);
      }
      bool snapshot_sequence_matches=(!g_ctn_recovery_snapshot.present ||
                                      (g_ctn_recovery_snapshot.valid &&
                                       g_ctn_recovery_snapshot.cycle_id==completion_sequence));
      // PositionBook/FinancialLedger используют sequence-контекст как часть
      // ключа точной инвентаризации. После перезапуска он пуст, поэтому
      // восстанавливаем его только после проверки Identity и committed marker.
      bool completion_context_ready=(identity_numbers_valid &&
                                     completion_history_valid &&
                                     completion_sequence>0 &&
                                     CTN_IdentityValidateCommittedMarker(
                                        InstanceMagic(),_Symbol,completion_sequence) &&
                                     CTN_SetCycleSequenceContext(completion_sequence));
      double realized_accumulated=0.0,realized_target=0.0;
      bool financial_history_valid=false;
      bool target_was_reached=false;
      if(completion_context_ready)
      {
         financial_history_valid=CTN_FinancialLedgerRefresh(
            InstanceMagic(),_Symbol,completion_sequence,
            realized_accumulated,realized_target);
         target_was_reached=CTN_FinancialLedgerTargetReached(
            InstanceMagic(),_Symbol,completion_sequence);
      }
      if(completion_context_ready && snapshot_sequence_matches &&
         financial_history_valid && target_was_reached &&
         CTN_RecoveryEnsureFinancialCompletionRecorded(completion_sequence,
                                      (g_ctn_recovery_snapshot.present ?
                                       g_ctn_recovery_snapshot.state : (int)cycle_state)))
      {
         bool marker_valid=CTN_IdentityValidateCompletedMarker(InstanceMagic(),_Symbol,
                                                               completion_sequence);
         if(!marker_valid && identity_active==(double)completion_sequence)
            marker_valid=CTN_IdentityMarkCycleCompleted(InstanceMagic(),_Symbol,
                                                        completion_sequence);
         bool state_cleared=(!g_ctn_recovery_snapshot.present ||
                             CTN_RecoveryClearStateAfterFinancialCompletion(
                                true,completion_sequence,
                                (g_ctn_recovery_snapshot.present ?
                                 g_ctn_recovery_snapshot.state : (int)cycle_state)));
         if(marker_valid && state_cleared &&
            CTN_IdentityReleaseCompletedCycle(InstanceMagic(),_Symbol,
                                               completion_sequence))
         {
            ulong context=CTN_GetCycleSequenceContext();
            bool context_cleared=(context==0 ||
                                  (context==completion_sequence &&
                                   CTN_ClearCycleSequenceContext(completion_sequence)));
            if(context_cleared)
            {
               cycle_state=CYCLE_IDLE;
               first_boundary=BOUNDARY_NONE;
               g_cycle_identity_sequence=0;
               g_checkpoint_loaded=true;
               g_restore_waiting_for_history=false;
               financial_completion_recovered=true;
               PrintFormat("После перезапуска завершён аварийный переход финансового цикла %I64u в CYCLE_IDLE.",completion_sequence);
            }
            else
               cycle_state=CYCLE_RECOVERY;
         }
         else
         {
            cycle_state=CYCLE_RECOVERY;
            Print("RECOVERY: финансовое завершение обнаружено, но completed marker/state/Active Cycle ID не удалось согласованно восстановить.");
         }
      }
   }

   // Контекст, временно установленный для проверки завершения, не должен
   // мешать восстановлению другого активного checkpoint. При успешном
   // финансовом восстановлении он уже очищен вместе с освобождением Cycle ID.
   if(!financial_completion_recovered)
   {
      ulong completion_context=CTN_GetCycleSequenceContext();
      if(completion_context>0 &&
         !CTN_ClearCycleSequenceContext(completion_context))
      {
         cycle_state=CYCLE_RECOVERY;
         Print("RECOVERY: временный контекст финансового завершения не удалось безопасно очистить.");
      }
   }

   if(!recovery_storage_loaded)
   {
      cycle_state=CYCLE_RECOVERY;
      g_checkpoint_loaded=false;
      Print("Файл восстановления отсутствует в целостном виде или повреждён: RECOVERY; автоматическая перезапись запрещена.");
   }

   if(!LoadState())
   {
      cycle_state=CYCLE_RECOVERY;
      g_checkpoint_loaded=false;
      Print("Checkpoint отсутствует в целостном подтверждённом виде или поколения противоречивы: RECOVERY.");
   }
   else if(financial_completion_recovered)
   {
      // Сохраняем номер и слот checkpoint, но не возобновляем состояние
      // торгового цикла, завершение которого уже подтверждено журналом.
      cycle_state=CYCLE_IDLE;
      first_boundary=BOUNDARY_NONE;
      g_cycle_identity_sequence=0;
      cycle_generation=2;
      cycle_t1=0.0;
      upper_boundary=0.0;
      lower_boundary=0.0;
      previous_point=0.0;
      latest_point=0.0;
      target_point=0.0;
      g_restore_waiting_for_history=false;
      Print("Завершённый цикл восстановлен как CYCLE_IDLE; старое активное состояние checkpoint не возобновляется.");
   }

   // Если терминальный checkpoint отсутствует, но независимый файл состояния
   // целостен и привязан к этому счёту/символу/Magic, восстанавливаем из него
   // high-level состояние. Далее обязательна полная сверка Identity, журнала,
   // позиций, ордеров и истории; до неё торговые действия запрещены.
   if(recovery_storage_loaded && g_ctn_recovery_snapshot.present &&
      g_ctn_recovery_snapshot.valid && !g_checkpoint_corrupt &&
      g_checkpoint_sequence==0)
   {
      cycle_state=(ENUM_CYCLE_STATE)g_ctn_recovery_snapshot.state;
      first_boundary=(ENUM_FIRST_BOUNDARY)g_ctn_recovery_snapshot.direction;
      cycle_t1=g_ctn_recovery_snapshot.t1;
      cycle_generation=g_ctn_recovery_snapshot.generation;
      previous_point=g_ctn_recovery_snapshot.previous_point;
      latest_point=g_ctn_recovery_snapshot.latest_point;
      target_point=g_ctn_recovery_snapshot.target_point;
      g_cycle_identity_sequence=g_ctn_recovery_snapshot.cycle_id;
      g_checkpoint_sequence=(double)g_ctn_recovery_snapshot.checkpoint_sequence;
      g_checkpoint_active_slot=-1;
      g_checkpoint_loaded=true;
      g_checkpoint_registry_unsealed=true;
      g_checkpoint_registry_mismatch=true;
      if(cycle_t1>0.0 && CTN_ChannelStepPrice()>0.0)
      {
         upper_boundary=CTN_NormalizePrice(_Symbol,cycle_t1+CTN_ChannelStepPrice());
         lower_boundary=CTN_NormalizePrice(_Symbol,cycle_t1-CTN_ChannelStepPrice());
      }
      Print("High-level состояние цикла восстановлено из CTN_Recovery_State; требуется полная сверка брокерских реестров.");
   }

   if(!recovery_storage_loaded)
   {
      cycle_state=CYCLE_RECOVERY;
      g_checkpoint_loaded=false;
      CTN_RecoveryLogEvent("RECOVERY_FILE_INVALID",0,(int)cycle_state,
                           "Recovery state file could not be validated.");
   }
   else if(!CTN_RecoverySnapshotMatches(g_checkpoint_loaded,g_cycle_identity_sequence,
                                        (ulong)g_checkpoint_sequence,(int)cycle_state,
                                        (int)first_boundary,cycle_t1,cycle_generation,
                                        previous_point,latest_point,target_point))
   {
      cycle_state=CYCLE_RECOVERY;
      Print("Файл состояния восстановления не совпадает с checkpoint или отсутствует для активного цикла: RECOVERY.");
      CTN_RecoveryLogEvent("RECOVERY_SNAPSHOT_MISMATCH",g_cycle_identity_sequence,
                           (int)cycle_state,"State file and terminal checkpoint disagree.");
   }
   string active_cycle_key=CTN_IdentityActiveKey(InstanceMagic(),_Symbol);
   string pending_cycle_key=CTN_IdentityPendingKey(InstanceMagic(),_Symbol);
   string counter_cycle_key=CTN_IdentityCounterKey(InstanceMagic(),_Symbol);
   bool active_key_exists=GlobalVariableCheck(active_cycle_key);
   bool pending_exists=GlobalVariableCheck(pending_cycle_key);
   bool counter_exists=GlobalVariableCheck(counter_cycle_key);
   double counter_cycle_value=(counter_exists ? GlobalVariableGet(counter_cycle_key) : 0.0);
   bool counter_value_valid=(MathIsValidNumber(counter_cycle_value) &&
                             counter_cycle_value>=0.0 &&
                             counter_cycle_value<=9007199254740991.0 &&
                             counter_cycle_value==MathFloor(counter_cycle_value));
   double active_cycle_value=0.0;
   bool active_value_valid=true;
   if(active_key_exists)
   {
      active_cycle_value=GlobalVariableGet(active_cycle_key);
      active_value_valid=(MathIsValidNumber(active_cycle_value) &&
                          active_cycle_value>=0.0 &&
                          active_cycle_value<=9007199254740991.0 &&
                          active_cycle_value==MathFloor(active_cycle_value));
   }

   if(cycle_state==CYCLE_RECOVERY)
   {
      // RECOVERY не запускает Commit и не принимает pending как разрешение.
      if(active_value_valid && active_cycle_value>0.0)
      {
         g_cycle_identity_sequence=(ulong)active_cycle_value;
         CTN_SetCycleSequenceContext(g_cycle_identity_sequence);
      }
   }
   else if(cycle_state!=CYCLE_IDLE)
   {
      ulong restored_cycle_sequence=0;
      string restored_cycle_id="";
      if(!active_value_valid || g_cycle_identity_sequence==0 ||
         !CTN_IdentityRestoreCycle(InstanceMagic(),_Symbol,
                                  g_cycle_identity_sequence,
                                  restored_cycle_sequence,restored_cycle_id) ||
         !CTN_SetCycleSequenceContext(restored_cycle_sequence))
      {
         cycle_state=CYCLE_RECOVERY;
         SaveState();
         Print("Cycle ID не совпадает с подтверждённым checkpoint или его резервирование противоречиво; RECOVERY.");
      }
      else
         Print("Cycle ID восстановлен по checkpoint: ",restored_cycle_id);
   }
   else
   {
      // CYCLE_IDLE допускается только при полном отсутствии старого Active,
      // pending-резервирования, торговых объектов и неразделённого журнала.
      bool previous_cycle_completed=(counter_value_valid &&
                                      CTN_IdentityValidateCounterHistory(InstanceMagic(),_Symbol,
                                                                         (ulong)counter_cycle_value));
      if(!active_value_valid || active_cycle_value>0.0 || pending_exists ||
         !counter_value_valid || !previous_cycle_completed ||
         HasStrategyExposure() ||
         CTN_OperationLegacyDataExists(InstanceMagic(),_Symbol) ||
         CTN_LegacyInventoryDataExists(InstanceMagic(),_Symbol) ||
         CTN_IdentityHasHistoricalOperationData(InstanceMagic(),_Symbol))
      {
         if(active_value_valid && active_cycle_value>0.0)
         {
            g_cycle_identity_sequence=(ulong)active_cycle_value;
            CTN_SetCycleSequenceContext(g_cycle_identity_sequence);
         }
         cycle_state=CYCLE_RECOVERY;
         SaveState();
         Print("CYCLE_IDLE противоречит Active/pending/торговым объектам/старому журналу: новая T1 запрещена, RECOVERY.");
      }
   }

   // Для любого восстановленного активного цикла начало финансовой эпохи
   // должно существовать заранее. Отсутствие ledger не исправляется датой запуска.
   if(cycle_state!=CYCLE_IDLE && cycle_state!=CYCLE_RECOVERY &&
      !CTN_FinancialLedgerValidateCycle(InstanceMagic(),_Symbol,g_cycle_identity_sequence))
   {
      cycle_state=CYCLE_RECOVERY;
      Print("Финансовый ledger отсутствует или не соответствует активному Cycle ID: RECOVERY.");
      CTN_RecoveryLogEvent("FINANCIAL_LEDGER_MISSING",g_cycle_identity_sequence,
                           (int)cycle_state,"Active cycle has no valid persisted financial start.");
   }

   // Восстановление BUILDING допускается только после совпадения sequence
   // в checkpoint и Identity; все операции далее сверяются по этому контексту.

   if((int)cycle_state<(int)CYCLE_IDLE || (int)cycle_state>(int)CYCLE_FINANCIAL_GATE ||
      (int)first_boundary<(int)BOUNDARY_DOWN || (int)first_boundary>(int)BOUNDARY_UP)
   {
      cycle_state=CYCLE_RECOVERY;
      SaveState();
      Print("После перезапуска обнаружено недопустимое значение состояния/направления: RECOVERY.");
   }
   if(cycle_state==CYCLE_T1_ACTIVE || cycle_state==CYCLE_T2_PROCESSING)
      cycle_state=(first_boundary==BOUNDARY_NONE ? CYCLE_T1_ACTIVE : CYCLE_T2_PROCESSING);

   if(cycle_state!=CYCLE_IDLE && !g_checkpoint_loaded)
   {
      cycle_state=CYCLE_RECOVERY;
      SaveState();
      Print("После перезапуска checkpoint неполон: отсутствует одно или несколько обязательных полей; RECOVERY.");
   }

   if(!CTN_ValidatePersistedStateFields())
   {
      cycle_state=CYCLE_RECOVERY;
      SaveState();
      Print("После перезапуска обязательные поля состояния/геометрии отсутствуют или некорректны: RECOVERY.");
   }

   if(!CTN_ValidateRestoredTradingState() && g_restore_waiting_for_history)
      Print("EA остаётся в ожидании сверки истории; любые торговые действия заблокированы.");

   // Закрывает аварийное окно между сохранением CYCLE_T1_ACTIVE и записью
   // маркера нового журнала: повторный вызов безопасен и не очищает уже начатый лог.
   if(cycle_state==CYCLE_T1_ACTIVE && g_checkpoint_loaded &&
      !CTN_RecoveryLogHasCycleStart(g_cycle_identity_sequence))
   {
      if(!CTN_RecoveryBeginConfirmedCycle(InstanceMagic(),_Symbol,
                                          g_cycle_identity_sequence,
                                          (ulong)g_checkpoint_sequence,(int)cycle_state,
                                          (int)first_boundary,cycle_t1,cycle_generation,
                                          previous_point,latest_point,target_point))
         EnterRecovery("не удалось восстановить отметку подтверждённого запуска T1 и новый журнал");
   }

   CTN_RecoveryLogEvent("EA_INITIALIZED",g_cycle_identity_sequence,
                        (int)cycle_state,"EA initialization and local recovery checks completed.");
   bool tester_mode=(bool)MQLInfoInteger(MQL_TESTER);
   if(!tester_mode)
      CTN_CreateManualStartButton();
   double symbol_point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   PrintFormat("Геометрия канала: ChannelStepPoints=%.1f points; SYMBOL_POINT=%.*f; расстояние от T1 до каждой границы=±%.*f цены.",
               ChannelStepPoints,(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),
               symbol_point,(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS),
               CTN_ChannelStepPrice());
   PrintFormat("CHANNEL TURNOVER EA загружен. Символ=%s, Magic=%I64u; EnableTrading=%s; режим запуска T1: %s.",
               _Symbol,InstanceMagic(),(EnableTrading ? "true" : "false"),
               (tester_mode ? "автоматически в тестере" : "вручную кнопкой на графике"));
   return INIT_SUCCEEDED;
}

// Read-only preflight перед финансовым close-out. Здесь доказывается,
// что точная книга позиций и все известные поколения ордеров согласованы.
// Торговые запросы на этом этапе намеренно не отправляются.
bool CTN_PreflightFinancialCloseout(ulong &position_ids[],
                                      ulong &pending_tickets[])
{
   ArrayResize(position_ids,0);
   ArrayResize(pending_tickets,0);
   // Достижение P_TARGET фиксируется до ликвидации. После этого close-out
   // обязан закрыть всю экспозицию, даже если закрывающие сделки самой
   // ликвидации изменят текущий P_ACCUMULATED.
   if(!CTN_FinancialLedgerTargetReached(InstanceMagic(),_Symbol,
                                         g_cycle_identity_sequence))
      return false;
   if(cycle_state!=CYCLE_T2_ACTIVE &&
      cycle_state!=CYCLE_T3_WAITING &&
      cycle_state!=CYCLE_POINTS_WAITING &&
      cycle_state!=CYCLE_FINANCIAL_GATE)
      return false;
   if(first_boundary!=BOUNDARY_UP && first_boundary!=BOUNDARY_DOWN)
      return false;

   // Основа — перечислимый индекс текущего Cycle ID. Временно откладываем
   // проверку live inventory: частичные fills незавершённой пары ещё могут
   // отсутствовать в CTN.PX и будут добавлены ниже по точным order tickets.
   ulong opening_orders[];
   int position_count=0;
   if(!CTN_CollectCyclePositionInventoryExact(_Symbol,InstanceMagic(),
                                               position_ids,opening_orders,
                                               position_count,false))
      return false;
   if(position_count<=0 ||
      !CTN_ValidateCyclePositionRoleBindings(position_ids,position_count))
      return false;

   string t1_tags[4]={TAG_UP_BUY_STOP,TAG_UP_SELL_LIMIT,
                      TAG_DN_SELL_STOP,TAG_DN_BUY_LIMIT};
   ulong known_tickets[];
   for(int i=0;i<4;i++)
   {
      ulong ticket=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,t1_tags[i]);
      if(ticket==0 || !CTN_OrderBelongsToStrategy(ticket,_Symbol,InstanceMagic()))
         return false;
      for(int j=0;j<ArraySize(known_tickets);j++)
         if(known_tickets[j]==ticket) return false;
      int n=ArraySize(known_tickets);
      if(ArrayResize(known_tickets,n+1)!=n+1) return false;
      known_tickets[n]=ticket;

      bool selected=(first_boundary==BOUNDARY_UP ? i<2 : i>=2);
      double expected=(i==0 || i==2 ?
                       CTN_NormalizeVolume(_Symbol,ContinuationLots) :
                       CTN_NormalizeVolume(_Symbol,ReversalLots));
      if(selected)
      {
         if(!CTN_OrderIsFullyFilled(ticket,expected,_Symbol)) return false;
      }
      else if(CTN_OrderFilledVolume(ticket)>0.0 ||
              !CTN_OrderIsAlreadyCancelled(ticket))
         return false;
   }

   int last_generation=2;
   if(cycle_state==CYCLE_T3_WAITING) last_generation=3;
   else if(cycle_state==CYCLE_POINTS_WAITING) last_generation=cycle_generation+1;
   else if(cycle_state==CYCLE_FINANCIAL_GATE) last_generation=cycle_generation;
   for(int generation=3;generation<=last_generation;generation++)
   {
      string tags[2]={CTN_PointSmallTag(generation),CTN_PointBigTag(generation)};
      for(int leg=0;leg<2;leg++)
      {
         ulong ticket=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,tags[leg]);
         if(ticket==0 || !CTN_OrderBelongsToStrategy(ticket,_Symbol,InstanceMagic()))
            return false;
         for(int j=0;j<ArraySize(known_tickets);j++)
            if(known_tickets[j]==ticket) return false;
         int n=ArraySize(known_tickets);
         if(ArrayResize(known_tickets,n+1)!=n+1) return false;
         known_tickets[n]=ticket;
      }
   }

   // До финансового шлюза следующая пара может быть исполнена частично.
   // В шлюзе все предыдущие пары завершены, а следующая ещё не создана.
   if(cycle_state!=CYCLE_FINANCIAL_GATE)
   {
      int incomplete_generation=(cycle_state==CYCLE_T3_WAITING ? 3 : cycle_generation+1);
      string incomplete_tags[2]={CTN_PointSmallTag(incomplete_generation),
                                 CTN_PointBigTag(incomplete_generation)};
      double volume_step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
      double volume_tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
      for(int leg=0;leg<2;leg++)
      {
         ulong ticket=CTN_LoadOrderTicket(InstanceMagic(),_Symbol,incomplete_tags[leg]);
         if(ticket==0) return false;
         double filled=CTN_OrderFilledVolume(ticket);
         ulong position_id=CTN_SinglePositionIdentifierForOrder(ticket);
         if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
            return false;
         if(filled>volume_tolerance)
         {
            if(position_id==0) return false;
            int found=-1;
            for(int j=0;j<position_count;j++)
               if(position_ids[j]==position_id)
               {
                  if(found>=0) return false;
                  found=j;
               }
            if(found>=0)
            {
               if(opening_orders[found]!=ticket) return false;
            }
            else
            {
               int next=position_count+1;
               if(ArrayResize(position_ids,next)!=next ||
                  ArrayResize(opening_orders,next)!=next)
                  return false;
               position_ids[position_count]=position_id;
               opening_orders[position_count]=ticket;
               position_count=next;
            }
         }
         else if(position_id!=0)
            return false;
      }
   }

   // Ни одна живая позиция экземпляра не должна остаться вне полного списка,
   // включая только что добавленные частичные fills незавершённой пары.
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong live_ticket=PositionGetTicket(i);
      if(live_ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=InstanceMagic())
         continue;
      ulong live_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      bool found=false;
      for(int j=0;j<position_count;j++)
         if(position_ids[j]==live_id) { found=true; break; }
      if(live_id==0 || !found) return false;
   }

   if(!CTN_ValidateCyclePointOrderInventory(position_ids,opening_orders,
                                              position_count))
      return false;
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;

   for(int order_index=OrdersTotal()-1;order_index>=0;--order_index)
   {
      ulong ticket=OrderGetTicket(order_index);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol ||
         (ulong)OrderGetInteger(ORDER_MAGIC)!=InstanceMagic())
         continue;
      bool known=false;
      for(int j=0;j<ArraySize(known_tickets);j++)
         if(known_tickets[j]==ticket) { known=true; break; }
      if(!known) return false;
      int n=ArraySize(pending_tickets);
      if(ArrayResize(pending_tickets,n+1)!=n+1) return false;
      pending_tickets[n]=ticket;
   }
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;

   string closeout_phase="";
   uint closeout_retcode=0;
   bool closeout_found=false;
   if(!CTN_RecoveryCloseoutFindOperation(g_cycle_identity_sequence,"S",0,
                                         closeout_phase,closeout_retcode,
                                         closeout_found))
      return false;
   if(closeout_found)
      return (closeout_phase=="STARTED" || closeout_phase=="TRADING_FLAT");
   return CTN_RecoveryCloseoutWriteOperation(g_cycle_identity_sequence,"S",0,
                                              "STARTED",(int)cycle_state,0);
}

// Удаляет pending текущего цикла. Если брокер отклонил запрос,
// ордер останется в книге и будет обработан при следующем OnTick.
bool CTN_CloseoutCancelPending(const ulong ticket)
{
   if(!CTN_RealTradingAllowed()) return false;
   if(ticket==0) return false;

   // Отсутствие в активной книге не доказывает отмену: ордер мог исполниться.
   // Принимаем только явное историческое состояние CANCELED.
   if(!OrderSelect(ticket))
   {
      if(!HistoryOrderSelect(ticket))
      {
         g_ctn_history_access_uncertain=true;
         return false;
      }
      ENUM_ORDER_STATE state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
      return (state==ORDER_STATE_CANCELED);
   }

   if(OrderGetString(ORDER_SYMBOL)!=_Symbol ||
      (ulong)OrderGetInteger(ORDER_MAGIC)!=InstanceMagic())
      return false;

   MqlTick current_tick;
   if(!SymbolInfoTick(_Symbol,current_tick) ||
      CTN_PendingOrderInsideFreezeLevel(_Symbol,
         (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE),
         OrderGetDouble(ORDER_PRICE_OPEN),current_tick))
   {
      PrintFormat("Финальное закрытие: удаление ордера %I64u отложено из-за freeze level/некорректной котировки.",
                  ticket);
      return false;
   }
   bool requested=trade.OrderDelete(ticket);
   uint retcode=trade.ResultRetcode();
   if(OrderSelect(ticket))
   {
      PrintFormat("Финальное закрытие: отложенный ордер %I64u ещё активен; "
                  "OrderDelete=%s, retcode=%u. Повтор будет на следующем тике.",
                  ticket,(requested ? "true" : "false"),retcode);
      return false;
   }

   // После запроса проверяем именно результат CANCELED. FILLED означает,
   // что заявка успела исполниться; следующая сверка должна включить позицию.
   if(!HistoryOrderSelect(ticket))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   ENUM_ORDER_STATE final_state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
   if(final_state!=ORDER_STATE_CANCELED)
   {
      PrintFormat("Финальное закрытие: ордер %I64u исчез из активной книги, "
                  "но историческое состояние не CANCELED (state=%d); "
                  "успех не подтверждён, повторная сверка будет на следующем тике.",
                  ticket,(int)final_state);
      return false;
   }
   return true;
}

// Закрывает оставшуюся часть одной позиции. После частичного исполнения
// остаток обнаруживается по живой торговой книге и закрывается на следующем тике.
bool CTN_CloseoutClosePosition(const ulong position_id)
{
   if(!CTN_RealTradingAllowed()) return false;
   if(position_id==0) return false;
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   double entry_volume=0.0,exit_volume=0.0;
   if(!CTN_PositionIdentifierDealVolumes(_Symbol,InstanceMagic(),position_id,
                                         entry_volume,exit_volume) ||
      entry_volume<=0.0)
      return false;
   double history_remaining=entry_volume-exit_volume;
   if(history_remaining< -tolerance) return false;

   ulong ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),position_id);
   if(ticket==0)
      return (history_remaining<=tolerance);

   if(!PositionSelectByTicket(ticket) ||
      PositionGetString(POSITION_SYMBOL)!=_Symbol ||
      (ulong)PositionGetInteger(POSITION_MAGIC)!=InstanceMagic() ||
      (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=position_id ||
      MathAbs(PositionGetDouble(POSITION_VOLUME)-history_remaining)>tolerance)
      return false;

   double volume=PositionGetDouble(POSITION_VOLUME);
   if(!MathIsValidNumber(volume) || volume<=0.0) return false;

   bool requested=trade.PositionClose(ticket,DeviationPoints);
   uint retcode=trade.ResultRetcode();
   ulong remaining_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),position_id);
   if(remaining_ticket!=0)
   {
      double remaining=0.0;
      if(PositionSelectByTicket(remaining_ticket))
         remaining=PositionGetDouble(POSITION_VOLUME);
      PrintFormat("Финальное закрытие: позиция %I64u не закрыта полностью "
                  "(исходный объём %.8f, остаток %.8f); PositionClose=%s, retcode=%u. "
                  "Повтор будет на следующем тике.",
                  position_id,volume,remaining,(requested ? "true" : "false"),retcode);
      return false;
   }

   // Исчезновение из live inventory само по себе недостаточно: история должна
   // подтвердить, что закрывающие сделки погасили весь входящий объём позиции.
   double final_entry_volume=0.0,final_exit_volume=0.0;
   if(!CTN_PositionIdentifierDealVolumes(_Symbol,InstanceMagic(),position_id,
                                         final_entry_volume,final_exit_volume) ||
      final_entry_volume<=0.0 ||
      final_entry_volume-final_exit_volume>tolerance)
   {
      PrintFormat("Финальное закрытие: позиция %I64u исчезла из торговой книги, "
                  "но история ещё не подтверждает нулевой остаток. Запрос=%s, retcode=%u.",
                  position_id,(requested ? "true" : "false"),retcode);
      return false;
   }
   return true;
}

// Проверяет, что durable X RESULT действительно относится к закрывающему
// ордеру этой позиции и что его исполнения полностью совпадают с ResultVolume.
// Функция только читает историю и текущие заявки; торговых запросов не отправляет.
bool CTN_RecoveryVerifyCloseoutBrokerResult(const ulong position_id,
                                             const ulong result_order,
                                             const ulong result_deal,
                                             const double before_volume,
                                             const double result_volume,
                                             const double recorded_remaining,
                                             const double current_remaining)
{
   if(position_id==0 || result_order==0 || result_volume<=0.0 ||
      !MathIsValidNumber(before_volume) || before_volume<=0.0 ||
      !MathIsValidNumber(recorded_remaining) || recorded_remaining<0.0 ||
      !MathIsValidNumber(current_remaining) || current_remaining<0.0)
      return false;
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   if(MathAbs((before_volume-result_volume)-recorded_remaining)>tolerance ||
      MathAbs(recorded_remaining-current_remaining)>tolerance)
      return false;

   if(!HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   if(!HistoryOrderSelect(result_order)) return false;
   if(HistoryOrderGetString(result_order,ORDER_SYMBOL)!=_Symbol ||
      (ulong)HistoryOrderGetInteger(result_order,ORDER_MAGIC)!=InstanceMagic() ||
      (ulong)HistoryOrderGetInteger(result_order,ORDER_POSITION_ID)!=position_id)
      return false;
   double order_initial_volume=HistoryOrderGetDouble(result_order,ORDER_VOLUME_INITIAL);
   if(!MathIsValidNumber(order_initial_volume) ||
      MathAbs(order_initial_volume-before_volume)>tolerance)
      return false;
   ENUM_ORDER_TYPE order_type=(ENUM_ORDER_TYPE)HistoryOrderGetInteger(result_order,ORDER_TYPE);
   if(order_type!=ORDER_TYPE_BUY && order_type!=ORDER_TYPE_SELL)
      return false;
   ENUM_ORDER_STATE order_state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(result_order,ORDER_STATE);
   if(order_state!=ORDER_STATE_FILLED &&
      order_state!=ORDER_STATE_PARTIAL &&
      order_state!=ORDER_STATE_CANCELED &&
      order_state!=ORDER_STATE_REJECTED &&
      order_state!=ORDER_STATE_EXPIRED)
      return false;

   // Исторический terminal state не достаточен, если ticket всё ещё активен.
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong active_ticket=OrderGetTicket(i);
      if(active_ticket==result_order) return false;
   }

   double order_exit_volume=0.0;
   bool result_deal_found=(result_deal==0);
   int matching_deals=0;
   int total_deals=HistoryDealsTotal();
   for(int i=0;i<total_deals;i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) return false;
      if((ulong)HistoryDealGetInteger(deal,DEAL_ORDER)!=result_order)
         continue;
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=_Symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=InstanceMagic() ||
         (ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=position_id)
         return false;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY)
         return false;
      double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
      if(!MathIsValidNumber(volume) || volume<=0.0) return false;
      order_exit_volume+=volume;
      matching_deals++;
      if(deal==result_deal) result_deal_found=true;
   }
   if(matching_deals<=0 || !result_deal_found ||
      MathAbs(order_exit_volume-result_volume)>tolerance)
      return false;
   return true;
}

// Read-only reconciliation для аварийного режима. Подтверждённое полное
// закрытие после X INTENT фиксируется в журнале; открытый/частичный остаток
// не закрывается повторно и остаётся в RECOVERY.
bool CTN_ReconcileCloseoutIntentsInRecovery()
{
   if(g_cycle_identity_sequence==0 ||
      CTN_GetCycleSequenceContext()!=g_cycle_identity_sequence)
      return false;

   ulong position_ids[];
   if(!CTN_RecoveryCollectPendingCloseoutPositions(g_cycle_identity_sequence,
                                                    position_ids))
      return false;

   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   bool unresolved=false;
   for(int i=0;i<ArraySize(position_ids);i++)
   {
      string phase="";
      uint previous_retcode=0;
      bool found=false;
      if(!CTN_RecoveryCloseoutFindOperation(g_cycle_identity_sequence,"X",
                                            position_ids[i],phase,
                                            previous_retcode,found))
         return false;
      if(!found || (phase!="INTENT" && phase!="PARTIAL_CONFIRMED")) continue;

      // Durable attempt journal is the primary recovery source. The volatile
      // callback registration is deliberately not required: it may race with
      // TRADE_TRANSACTION_REQUEST delivery or be lost across terminal restart.
      ulong attempt_id=0,attempt_order=0,attempt_deal=0;
      string attempt_phase="";
      double before_volume=0.0,result_volume=0.0,recorded_remaining=0.0;
      uint result_request_id=0,result_retcode=0;
      int result_state=0;
      bool attempt_found=false;
      if(!CTN_RecoveryCloseoutAttemptReadLatestDetailed(
            g_cycle_identity_sequence,position_ids[i],attempt_id,attempt_phase,
            before_volume,result_request_id,attempt_order,attempt_deal,
            result_retcode,result_volume,recorded_remaining,result_state,
            attempt_found))
         return false;

      // INTENT without RESULT is the crash window around the broker request.
      // Resolve it from the broker's current position and complete deal history:
      // absent position + zero remaining volume means already closed; a live
      // position may be retried only after its volume exactly matches the
      // independently calculated entry-minus-exit volume for this identifier.
      if(!attempt_found || attempt_phase=="INTENT")
      {
         double intent_entry_volume=0.0,intent_exit_volume=0.0;
         if(!CTN_PositionIdentifierDealVolumes(_Symbol,InstanceMagic(),
                                               position_ids[i],
                                               intent_entry_volume,intent_exit_volume))
            return false;
         double intent_remaining=intent_entry_volume-intent_exit_volume;
         if(intent_remaining< -tolerance || intent_entry_volume<=0.0)
            return false;

         ulong intent_live_ticket=CTN_FindPositionTicketByIdentifier(
                                      _Symbol,InstanceMagic(),position_ids[i]);
         if(intent_live_ticket==0)
         {
            if(intent_remaining>tolerance ||
               !CTN_RecoveryCloseoutWriteOperation(
                  g_cycle_identity_sequence,"X",position_ids[i],"CLOSED",0,0))
            {
               unresolved=true;
               continue;
            }
            PrintFormat("RECOVERY: X INTENT для POSITION_IDENTIFIER=%I64u подтверждён как уже закрытый по полной истории сделок; повторный запрос не нужен.",
                        position_ids[i]);
            continue;
         }

         if(!PositionSelectByTicket(intent_live_ticket) ||
            PositionGetString(POSITION_SYMBOL)!=_Symbol ||
            (ulong)PositionGetInteger(POSITION_MAGIC)!=InstanceMagic() ||
            (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=position_ids[i] ||
            MathAbs(PositionGetDouble(POSITION_VOLUME)-intent_remaining)>tolerance)
         {
            unresolved=true;
            continue;
         }

         // В RECOVERY торговый запрос разрешён только при явном EnableTrading.
         // При выключенном защитном переключателе остаёмся в read-only сверке.
         if(!EnableTrading)
         {
            unresolved=true;
            continue;
         }

         // Торговая книга подтверждает, что позиция всё ещё существует.
         // Закрываем только её фактический остаток; при отказе/частичном
         // исполнении оставляем INTENT, чтобы повторить сверку на следующем Tick.
         bool close_completed=CTN_CloseoutClosePosition(position_ids[i]);
         if(!close_completed)
         {
            unresolved=true;
            continue;
         }

         double final_entry_volume=0.0,final_exit_volume=0.0;
         if(!CTN_PositionIdentifierDealVolumes(_Symbol,InstanceMagic(),
                                               position_ids[i],
                                               final_entry_volume,final_exit_volume) ||
            final_entry_volume<=0.0 ||
            final_entry_volume-final_exit_volume>tolerance ||
            CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),
                                               position_ids[i])!=0 ||
            !CTN_RecoveryCloseoutWriteOperation(
               g_cycle_identity_sequence,"X",position_ids[i],"CLOSED",0,0))
         {
            unresolved=true;
            continue;
         }
         PrintFormat("RECOVERY: оставшаяся позиция POSITION_IDENTIFIER=%I64u закрыта и подтверждена историей; X INTENT переведён в CLOSED.",
                     position_ids[i]);
         continue;
      }
      if((attempt_phase!="RESULT" && attempt_phase!="RECONCILED") ||
         result_request_id==0 || attempt_order==0 || result_volume<=0.0 ||
         before_volume<=0.0 ||
         MathAbs((before_volume-result_volume)-recorded_remaining)>tolerance)
      {
         unresolved=true;
         continue;
      }

      double entry_volume=0.0,exit_volume=0.0;
      if(!CTN_PositionIdentifierDealVolumes(_Symbol,InstanceMagic(),
                                            position_ids[i],
                                            entry_volume,exit_volume))
         return false;
      double remaining=entry_volume-exit_volume;
      if(remaining< -tolerance) return false;

      ulong live_ticket=CTN_FindPositionTicketByIdentifier(_Symbol,InstanceMagic(),
                                                            position_ids[i]);
      if(live_ticket!=0)
      {
         if(!PositionSelectByTicket(live_ticket) ||
            PositionGetString(POSITION_SYMBOL)!=_Symbol ||
            (ulong)PositionGetInteger(POSITION_MAGIC)!=InstanceMagic() ||
            remaining<=tolerance ||
            MathAbs(PositionGetDouble(POSITION_VOLUME)-remaining)>tolerance)
            return false;
      }
      else if(remaining>tolerance)
         return false;

      // If the request callback was durably logged, it must agree with the
      // attempt tuple. Absence is acceptable because RESULT already contains
      // request/order/deal correlation; malformed or conflicting evidence is not.
      bool request_callback_found=false;
      if(!CTN_RecoveryCloseoutRequestResultConfirmed(
            g_cycle_identity_sequence,position_ids[i],attempt_id,
            result_request_id,attempt_order,attempt_deal,result_retcode,
            result_volume,request_callback_found))
      {
         unresolved=true;
         continue;
      }

      if(!CTN_RecoveryVerifyCloseoutBrokerResult(position_ids[i],attempt_order,
                                                  attempt_deal,before_volume,
                                                  result_volume,recorded_remaining,
                                                  remaining))
      {
         unresolved=true;
         continue;
      }

      // Re-read and compare the latest durable tuple before advancing phases.
      // This also ensures a repeated RECONCILED pass is checked against current
      // broker history rather than treated as permission to trade.
      ulong confirm_attempt_id=0,confirm_order=0,confirm_deal=0;
      string confirm_phase="";
      double confirm_baseline=0.0,confirm_executed=0.0,confirm_remaining=0.0;
      uint confirm_request_id=0,confirm_retcode=0;
      int confirm_state=0;
      bool confirm_found=false;
      if(!CTN_RecoveryCloseoutAttemptReadLatestDetailed(
            g_cycle_identity_sequence,position_ids[i],confirm_attempt_id,
            confirm_phase,confirm_baseline,confirm_request_id,confirm_order,
            confirm_deal,confirm_retcode,confirm_executed,confirm_remaining,
            confirm_state,confirm_found) ||
         !confirm_found || confirm_attempt_id!=attempt_id ||
         confirm_phase!=attempt_phase || confirm_request_id!=result_request_id ||
         confirm_order!=attempt_order || confirm_deal!=attempt_deal ||
         confirm_retcode!=result_retcode ||
         MathAbs(confirm_baseline-before_volume)>1.0e-8 ||
         MathAbs(confirm_executed-result_volume)>1.0e-8 ||
         MathAbs(confirm_remaining-recorded_remaining)>1.0e-8)
         return false;

      if(attempt_phase=="RESULT" &&
         !CTN_RecoveryCloseoutWriteAttemptEvent(
            g_cycle_identity_sequence,position_ids[i],attempt_id,"RECONCILED",
            before_volume,result_request_id,attempt_order,attempt_deal,
            result_retcode,result_volume,remaining,result_state))
         return false;

      if(live_ticket==0)
      {
         if(!CTN_RecoveryCloseoutWriteOperation(g_cycle_identity_sequence,"X",
                                                 position_ids[i],"CLOSED",
                                                 result_state,result_retcode))
            return false;
         PrintFormat("RECOVERY: попытка %I64u для POSITION_IDENTIFIER=%I64u подтверждена broker order=%I64u и closing deals; повторный запрос не отправлялся.",
                     attempt_id,position_ids[i],attempt_order);
         continue;
      }

      // A partial execution is reconciled, but a new attempt is intentionally
      // not launched here. It requires a separate, explicitly implemented
      // continuation protocol after this recovery stage is validated.
      if(recorded_remaining<=tolerance) return false;
      if(!CTN_RecoveryCloseoutWriteOperation(g_cycle_identity_sequence,"X",
                                              position_ids[i],"PARTIAL_CONFIRMED",
                                              result_state,result_retcode))
         return false;
      PrintFormat("RECOVERY: попытка %I64u частично подтверждена: position_id=%I64u order=%I64u исполнено=%.8f остаток=%.8f. Новая попытка автоматически не отправляется.",
                  attempt_id,position_ids[i],attempt_order,result_volume,remaining);
      unresolved=true;
   }
   if(unresolved)
      Print("RECOVERY: остались незавершённые или не полностью доказанные попытки close-out. Автоматическое повторное закрытие запрещено.");
   return true;
}

// Простое финальное закрытие цикла: pending сначала, затем позиции.
// Каждый вызов заново читает торговую книгу; неудачные и частичные операции
// повторяются на следующем тике без per-position attempt journal.
bool CTN_ProcessFinancialCloseout()
{
   ulong position_ids[];
   ulong pending_tickets[];
   if(!CTN_PreflightFinancialCloseout(position_ids,pending_tickets))
      return false;

   for(int i=0;i<ArraySize(pending_tickets);i++)
      if(!CTN_CloseoutCancelPending(pending_tickets[i]))
         return false;

   // После удаления pending заново получаем позиции: ордер мог исполниться
   // непосредственно перед отменой и создать дополнительную позицию.
   ulong current_positions[];
   ulong current_pending[];
   if(!CTN_PreflightFinancialCloseout(current_positions,current_pending) ||
      ArraySize(current_pending)!=0)
      return false;

   for(int i=0;i<ArraySize(current_positions);i++)
      if(!CTN_CloseoutClosePosition(current_positions[i]))
         return false;

   // Успех определяется фактической книгой, а не только ответом CTrade.
   if(CTN_CountStrategyPositions(_Symbol,InstanceMagic())!=0)
      return false;
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket!=0 && OrderGetString(ORDER_SYMBOL)==_Symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC)==InstanceMagic())
         return false;
   }

   // Сверяем ledger после ликвидации, но не проверяем порог повторно:
   // достижение P_TARGET уже зафиксировано до начала close-out.
   double accumulated=0.0,target=0.0;
   if(!CTN_FinancialLedgerRefresh(InstanceMagic(),_Symbol,
                                  g_cycle_identity_sequence,accumulated,target) ||
      !CTN_FinancialLedgerTargetReached(InstanceMagic(),_Symbol,
                                        g_cycle_identity_sequence))
      return false;

   return CTN_RecoveryCloseoutWriteOperation(g_cycle_identity_sequence,"S",0,
                                              "TRADING_FLAT",(int)cycle_state,0);
}

// Завершает финансовый цикл только после подтверждения журнала, completed
// marker, удаления временного state и освобождения Active Cycle ID.
bool CTN_FinalizeFinancialCycle()
{
   ulong sequence=g_cycle_identity_sequence;
   int completed_state=(int)cycle_state;
   if(sequence==0 ||
      !CTN_RecoveryEnsureFinancialCompletionRecorded(sequence,completed_state))
      return false;

   if(!CTN_IdentityValidateCompletedMarker(InstanceMagic(),_Symbol,sequence) &&
      !CTN_IdentityMarkCycleCompleted(InstanceMagic(),_Symbol,sequence))
      return false;

   if(g_ctn_recovery_snapshot.present &&
      !CTN_RecoveryClearStateAfterFinancialCompletion(true,sequence,completed_state))
      return false;

   if(!CTN_IdentityReleaseCompletedCycle(InstanceMagic(),_Symbol,sequence))
      return false;
   ulong context=CTN_GetCycleSequenceContext();
   if(context==sequence && !CTN_ClearCycleSequenceContext(sequence))
      return false;
   if(context!=0 && context!=sequence)
      return false;

   g_cycle_identity_sequence=0;
   cycle_state=CYCLE_IDLE;
   first_boundary=BOUNDARY_NONE;
   cycle_generation=2;
   cycle_t1=0.0;
   upper_boundary=0.0;
   lower_boundary=0.0;
   previous_point=0.0;
   latest_point=0.0;
   target_point=0.0;
   g_restore_waiting_for_history=false;
   PrintFormat("Финансовый цикл %I64u завершён: журнал и completed-маркер подтверждены, state очищен, Active Cycle ID освобождён. Следующая T1 доступна только вручную.",sequence);
   return true;
}

// Повторно завершает только T2, если обе выбранные заявки уже полностью
// исполнены, а противоположная пара достоверно отменена. ProcessT2 повторно
// сверяет точные POSITION_IDENTIFIER и использует сохранённый close-intent.
bool CTN_ReconcileT2CloseInRecovery()
{
   if(!EnableTrading || first_boundary==BOUNDARY_NONE ||
      g_cycle_identity_sequence==0)
      return false;
   if(CTN_ValidatePositionBookGeneration(2,3))
      return false;

   ulong magic=InstanceMagic();
   ulong up_stop=CTN_LoadOrderTicket(magic,_Symbol,TAG_UP_BUY_STOP);
   ulong up_limit=CTN_LoadOrderTicket(magic,_Symbol,TAG_UP_SELL_LIMIT);
   ulong dn_stop=CTN_LoadOrderTicket(magic,_Symbol,TAG_DN_SELL_STOP);
   ulong dn_limit=CTN_LoadOrderTicket(magic,_Symbol,TAG_DN_BUY_LIMIT);
   ulong selected_small=(first_boundary==BOUNDARY_UP ? up_stop : dn_stop);
   ulong selected_big=(first_boundary==BOUNDARY_UP ? up_limit : dn_limit);
   ulong opposite_one=(first_boundary==BOUNDARY_UP ? dn_stop : up_stop);
   ulong opposite_two=(first_boundary==BOUNDARY_UP ? dn_limit : up_limit);
   if(selected_small==0 || selected_big==0 ||
      opposite_one==0 || opposite_two==0 ||
      g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;

   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(!CTN_OrderIsFullyFilled(selected_small,small_lots,_Symbol) ||
      !CTN_OrderIsFullyFilled(selected_big,big_lots,_Symbol) ||
      !CTN_OrderIsAlreadyCancelled(opposite_one) ||
      !CTN_OrderIsAlreadyCancelled(opposite_two))
      return false;

   cycle_state=CYCLE_T2_PROCESSING;
   ProcessT2();
   if(cycle_state==CYCLE_T2_ACTIVE)
   {
      // T2 может быть доведена до согласованной тройки, но RECOVERY остаётся
      // защёлкнутым: автоматический переход к T3 здесь не выполняется.
      cycle_state=CYCLE_RECOVERY;
      if(!SaveState())
         Print("RECOVERY: T2 закрытие и тройка подтверждены, но checkpoint RECOVERY не удалось повторно сохранить.");
      else
         Print("RECOVERY: закрытие исходной убыточной позиции T2 и тройка подтверждены; цикл остаётся остановленным.");
      return true;
   }

   cycle_state=CYCLE_RECOVERY;
   SaveState();
   return false;
}

// В RECOVERY не создаём новые точки и не продолжаем цикл. Но если обе
// заявки уже полностью исполнены, разрешаем завершить ТОЛЬКО обязательную
// ротацию текущей точки. Повторный вызов безопасен: закрытия адресованы
// POSITION_IDENTIFIER, а существующие close-intent допускают сверенный повтор.
bool CTN_ReconcileFilledRotationInRecovery()
{
   if(!EnableTrading || g_cycle_identity_sequence==0 ||
      cycle_generation<2)
      return false;

   int next_generation=cycle_generation+1;
   ulong magic=InstanceMagic();
   ulong small_order=CTN_LoadOrderTicket(magic,_Symbol,
                                         CTN_PointSmallTag(next_generation));
   ulong big_order=CTN_LoadOrderTicket(magic,_Symbol,
                                       CTN_PointBigTag(next_generation));
   if(small_order==0 || big_order==0 ||
      g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;

   double small_lots=CTN_NormalizeVolume(_Symbol,ContinuationLots);
   double big_lots=CTN_NormalizeVolume(_Symbol,ReversalLots);
   if(!CTN_NextPointPairFullyFilled(_Symbol,magic,next_generation,
                                    small_lots,big_lots))
      return false;

   bool rotated=false;
   if(cycle_generation==2)
      rotated=CTN_CompleteT3Rotation();
   else if(cycle_generation>=3 && CTN_ValidateSurvivorRole(cycle_generation))
      rotated=CTN_ProcessPointTransition(trade,_Symbol,magic,cycle_generation,
                                         big_lots,small_lots,
                                         SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP));

   if(rotated)
      PrintFormat("RECOVERY: обязательная ротация T%d подтверждена; новые точки не выставляются, цикл остаётся остановленным.",
                  next_generation);
   else
      PrintFormat("RECOVERY: обе заявки T%d исполнены, но безопасно завершить адресную ротацию пока не удалось. Повторная сверка будет выполнена на следующем тике.",
                  next_generation);
   return rotated;
}

bool CTN_CancelPendingOrdersInRecovery()
{
   if(!CTN_RealTradingAllowed()) return false;
   bool all_cancelled=true;
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol ||
         (ulong)OrderGetInteger(ORDER_MAGIC)!=InstanceMagic())
         continue;

      bool requested=trade.OrderDelete(ticket);
      uint retcode=trade.ResultRetcode();
      if(OrderSelect(ticket))
      {
         all_cancelled=false;
         PrintFormat("RECOVERY: отложенный ордер %I64u ещё активен; отмена=%s retcode=%u (%s). Повтор будет на следующем тике.",
                     ticket,(requested ? "true" : "false"),retcode,
                     trade.ResultRetcodeDescription());
         continue;
      }
      if(!HistoryOrderSelect(ticket))
      {
         all_cancelled=false;
         g_ctn_history_access_uncertain=true;
         PrintFormat("RECOVERY: ордер %I64u исчез из активной книги, но его исторический статус пока недоступен.",
                     ticket);
         continue;
      }
      ENUM_ORDER_STATE final_state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
      if(final_state==ORDER_STATE_CANCELED)
         PrintFormat("RECOVERY: отложенный ордер %I64u отменён; исполненный до отмены объём остаётся в позициях для ручной/исторической сверки.",
                     ticket);
      else if(final_state!=ORDER_STATE_FILLED &&
              final_state!=ORDER_STATE_EXPIRED &&
              final_state!=ORDER_STATE_REJECTED)
      {
         all_cancelled=false;
         PrintFormat("RECOVERY: ордер %I64u не активен, но терминальный статус не подтверждён (state=%d).",
                     ticket,(int)final_state);
      }
   }
   return all_cancelled;
}

void OnTick()
{
   if(!CTN_RealTradingAllowed()) return;
   if(!g_instance_lock_owned) return;
   if(!GlobalVariableCheck(InstanceLockKey()) ||
      GlobalVariableGet(InstanceLockKey())!=g_instance_lock_value)
   {
      g_instance_lock_owned=false;
      PrintFormat("КРИТИЧЕСКИ: блокировка символа %s принадлежит другому экземпляру. Торговые действия остановлены.",
                  _Symbol);
      return;
   }
   CTN_UpdateFinancialCalculationPanel();
   CTN_ResetHistoryAccessStatus();

   // RECOVERY обрабатывается ДО ожидания восстановления полной истории.
   // Живые pending-ордера можно и нужно пытаться отменять по текущей торговой
   // книге, даже если доступ к истории временно нарушен.
   if(cycle_state==CYCLE_RECOVERY)
   {
      bool pending_orders_clear=CTN_CancelPendingOrdersInRecovery();
      if(!pending_orders_clear && CTN_HistoryAccessUncertain())
         g_restore_waiting_for_history=true;

      // Если пара текущей точки уже полностью исполнена, RECOVERY может
      // завершить только обязательное закрытие Carry + предыдущего STOP.
      // Продолжение цикла и размещение следующей пары здесь запрещены.
      if(pending_orders_clear && !CTN_HistoryAccessUncertain() &&
         EnableTrading)
      {
         CTN_ReconcileT2CloseInRecovery();
         if(!CTN_HistoryAccessUncertain() && !CTN_OrderInventoryAmbiguous())
            CTN_ReconcileFilledRotationInRecovery();
      }

      // Финансовый close-out сверяется отдельно; чужие/неоднозначные позиции
      // не затрагиваются.
      if(!CTN_HistoryAccessUncertain() &&
         !CTN_ReconcileCloseoutIntentsInRecovery() &&
         CTN_HistoryAccessUncertain())
         g_restore_waiting_for_history=true;
      return;
   }

   if(g_restore_waiting_for_history && !CTN_ValidateRestoredTradingState()) return;
   if(g_ctn_recovery_log_failed)
   {
      EnterRecovery("постоянный журнал событий недоступен; торговые действия заблокированы");
      return;
   }
   if(!EnableTrading) return;

   if(cycle_state==CYCLE_IDLE)
   {
      // В тестере графические кнопки не используются: первая T1 создаётся
      // автоматически на первом тике после полной инициализации и проверок.
      // На реальном счёте CYCLE_IDLE ожидает только ручного нажатия кнопки.
      if((bool)MQLInfoInteger(MQL_TESTER) && g_cycle_identity_sequence==0)
         BuildT1();
      return;
   }
   if(cycle_state==CYCLE_T1_BUILDING)
   {
      if(EnableTrading) ContinueT1Build();
      return;
   }
   if(cycle_state>=CYCLE_T2_ACTIVE && cycle_state!=CYCLE_RECOVERY &&
      cycle_state!=CYCLE_FINANCIAL_GATE)
   {
      // До завершения очередной ротации выполняется только проверка
      // целостности/доступности ledger. Решение о достижении цели принимается
      // исключительно в CYCLE_FINANCIAL_GATE после проверки трёх позиций.
      double accumulated=0.0,target=0.0;
      if(!CTN_FinancialLedgerRefresh(InstanceMagic(),_Symbol,
                                    g_cycle_identity_sequence,accumulated,target))
      {
         EnterRecovery("финансовая история цикла неоднозначна или ledger не подтверждён");
         return;
      }
   }
   if(cycle_state==CYCLE_FINANCIAL_GATE)
   {
      double accumulated=0.0,target=0.0;
      if(!CTN_FinancialLedgerRefresh(InstanceMagic(),_Symbol,
                                    g_cycle_identity_sequence,accumulated,target))
      {
         EnterRecovery("финансовый шлюз: реестр не подтвердил актуальный результат");
         return;
      }
      bool target_latched=CTN_FinancialLedgerTargetReached(
         InstanceMagic(),_Symbol,g_cycle_identity_sequence);
      if(accumulated>=target && !target_latched)
      {
         if(!CTN_FinancialLedgerMarkTargetReached(InstanceMagic(),_Symbol,
                                                  g_cycle_identity_sequence,
                                                  accumulated,target))
         {
            EnterRecovery("финансовая цель достигнута, но устойчивый маркер реестра не подтверждён");
            return;
         }
         target_latched=true;
      }
      if(target_latched)
      {
         if(!CTN_ProcessFinancialCloseout())
         {
            if(CTN_HistoryAccessUncertain()) g_restore_waiting_for_history=true;
            else if(CTN_OrderInventoryAmbiguous())
               EnterRecovery("неоднозначная торговая книга при финальном закрытии");
            else Print("Финальное закрытие цикла ещё не завершено; следующая пара не выставляется.");
            return;
         }
         if(!CTN_FinalizeFinancialCycle())
         {
            EnterRecovery("торговая пустота подтверждена, но финансовое завершение не завершено");
            return;
         }
         return;
      }
      int following_generation=cycle_generation+1;
      // В памяти переключаемся на состояние следующей точки до размещения,
      // чтобы проверка ордеров распознавала создаваемую пару как активное поколение.
      // На диске checkpoint остаётся CYCLE_FINANCIAL_GATE до подтверждения обеих заявок.
      cycle_state=CYCLE_POINTS_WAITING;
      if(!CTN_EnsurePointPair(following_generation,latest_point,target_point))
      {
         EnterRecovery("финансовая цель не достигнута, но следующая пара не установлена");
         return;
      }
      if(!SaveState())
      {
         EnterRecovery("следующая пара установлена после финансового шлюза, но checkpoint не сохранён");
         return;
      }
      PrintFormat("Финансовая цель не достигнута (накоплено %.2f из %.2f); пара поколения %d разрешена.",
                  accumulated,target,following_generation);
      return;
   }
   // До выполнения финансового шлюза обработчик не создаёт следующую пару.
   ProcessT2();
   if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return; }
   if(CTN_OrderInventoryAmbiguous()) { EnterRecovery("неоднозначное соответствие ticket отложенного ордера"); return; }
   if(cycle_state==CYCLE_T2_ACTIVE) PrepareT3();
   if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return; }
   if(CTN_OrderInventoryAmbiguous()) { EnterRecovery("неоднозначное соответствие ticket отложенного ордера"); return; }
   if(cycle_state==CYCLE_T3_WAITING) ProcessT3();
   if(CTN_HistoryAccessUncertain()) { g_restore_waiting_for_history=true; return; }
   if(CTN_OrderInventoryAmbiguous()) { EnterRecovery("неоднозначное соответствие ticket отложенного ордера"); return; }
   if(cycle_state==CYCLE_POINTS_WAITING) ProcessLaterPoints();
   if(CTN_HistoryAccessUncertain()) g_restore_waiting_for_history=true;
   else if(CTN_OrderInventoryAmbiguous()) EnterRecovery("неоднозначное соответствие ticket отложенного ордера");
}

void OnChartEvent(const int id,const long &lparam,
                  const double &dparam,const string &sparam)
{
   if(id!=CHARTEVENT_OBJECT_CLICK ||
      sparam!=CTN_ManualStartButtonName())
      return;

   ObjectSetInteger(0,CTN_ManualStartButtonName(),OBJPROP_STATE,false);
   ChartRedraw(0);
   if(!g_instance_lock_owned)
   {
      Print("Ручной запуск T1 отклонён: экземпляр не владеет блокировкой символа.");
      return;
   }
   if(g_ctn_recovery_log_failed)
   {
      Print("Ручной запуск T1 отклонён: постоянный журнал событий недоступен.");
      return;
   }
   if(!EnableTrading)
   {
      Print("Ручной запуск T1 отклонён: EnableTrading=false.");
      return;
   }
   if(cycle_state!=CYCLE_IDLE)
   {
      Print("Ручной запуск T1 отклонён: текущий цикл не находится в CYCLE_IDLE.");
      return;
   }
   BuildT1();
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD || trans.deal==0) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)!=_Symbol) return;
   if((ulong)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=CTN_SymbolMagic(StrategyMagic,_Symbol)) return;

   ulong order_ticket=(ulong)HistoryDealGetInteger(trans.deal,DEAL_ORDER);
   ulong position_id=(ulong)HistoryDealGetInteger(trans.deal,DEAL_POSITION_ID);
   // Направление определяется ProcessT2 по полной истории исполнений,
   // чтобы сделки противоположных границ с одинаковым DEAL_TIME_MSC
   // не зависели от порядка доставки OnTradeTransaction.

   CTN_RecoveryLogEvent("TRADE_DEAL",g_cycle_identity_sequence,
                        (int)cycle_state,
                        StringFormat("deal=%I64u order=%I64u position_id=%I64u entry=%d volume=%.2f price=%.*f",
                                     trans.deal,order_ticket,position_id,
                                     (int)HistoryDealGetInteger(trans.deal,DEAL_ENTRY),
                                     HistoryDealGetDouble(trans.deal,DEAL_VOLUME),
                                     _Digits,HistoryDealGetDouble(trans.deal,DEAL_PRICE)));
   PrintFormat("Событие сделки: deal=%I64u order=%I64u position_id=%I64u entry=%d volume=%.2f price=%.*f",
               trans.deal,order_ticket,position_id,
               (int)HistoryDealGetInteger(trans.deal,DEAL_ENTRY),
               HistoryDealGetDouble(trans.deal,DEAL_VOLUME),
               _Digits,HistoryDealGetDouble(trans.deal,DEAL_PRICE));
}

void OnDeinit(const int reason)
{
   CTN_RecoveryLogEvent("EA_DEINITIALIZED",g_cycle_identity_sequence,
                        (int)cycle_state,StringFormat("reason=%d",reason));
   ObjectDelete(0,CTN_ManualStartButtonName());
   Comment("");
   ReleaseInstanceLock();
}
