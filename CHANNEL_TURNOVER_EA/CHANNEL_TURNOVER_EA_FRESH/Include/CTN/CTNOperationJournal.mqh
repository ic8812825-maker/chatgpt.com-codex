#ifndef CTN_OPERATION_JOURNAL_MQH
#define CTN_OPERATION_JOURNAL_MQH

// Журнал фиксирует локальную стадию каждой торговой операции.
// SENT записывается и сбрасывается ДО вызова CTrade: после рестарта отсутствие
// события при SENT считается неизвестным результатом, а не разрешением на повтор.
enum ENUM_CTN_OPERATION_STATE
{
   CTN_OP_ABSENT=0,
   CTN_OP_PREPARED=1,
   CTN_OP_SENT=2,
   CTN_OP_CONFIRMED=3, // Сохранено для совместимости журнала T1
   CTN_OP_SERVER_ACCEPTED=4,
   CTN_OP_PARTIALLY_EXECUTED=5,
   CTN_OP_EXECUTED=6,
   CTN_OP_REJECTED=7,
   CTN_OP_CANCELLED=8,
   CTN_OP_RESULT_UNKNOWN=9,
   CTN_OP_RECONCILED=10
};

string CTN_OperationKey(const ulong magic,const string symbol,
                        const string tag,const string field)
{
   return StringFormat("CTN.J.%I64u.%s.%s",magic,
                       CTN_KeyFingerprint(symbol+"|"+tag),field);
}

bool CTN_OperationRead(const ulong magic,const string symbol,const string tag,
                       const int kind,const ENUM_ORDER_TYPE order_type,
                       const double lots,const double price,int &state)
{
   state=CTN_OP_ABSENT;
   string fields[5]={"v","k","t","l","p"};
   string keys[5];
   for(int i=0;i<5;i++)
   {
      keys[i]=CTN_OperationKey(magic,symbol,tag,fields[i]);
      if(!GlobalVariableCheck(keys[i])) return false;
   }
   string state_key=CTN_OperationKey(magic,symbol,tag,"s");
   if(!GlobalVariableCheck(state_key)) return false;

   double values[5];
   for(int i=0;i<5;i++)
   {
      values[i]=GlobalVariableGet(keys[i]);
      if(!MathIsValidNumber(values[i])) return false;
   }
   double stored_state=GlobalVariableGet(state_key);
   if(!MathIsValidNumber(stored_state) ||
      stored_state!=(double)(int)stored_state ||
      stored_state<CTN_OP_PREPARED || stored_state>CTN_OP_RECONCILED)
      return false;

   if(values[0]!=1.0 || values[1]!=(double)kind ||
      values[2]!=(double)order_type || values[3]!=lots || values[4]!=price)
      return false;

   state=(int)stored_state;
   return true;
}

bool CTN_OperationPrepare(const ulong magic,const string symbol,const string tag,
                          const int kind,const ENUM_ORDER_TYPE order_type,
                          const double lots,const double price,int &state)
{
   if(magic==0 || symbol=="" || tag=="" || kind<1 || kind>2 ||
      lots<=0.0 || !MathIsValidNumber(price) || price<0.0)
      return false;

   string state_key=CTN_OperationKey(magic,symbol,tag,"s");
   if(GlobalVariableCheck(state_key))
      return CTN_OperationRead(magic,symbol,tag,kind,order_type,lots,price,state);

   string fields[5]={"v","k","t","l","p"};
   double values[5]={1.0,(double)kind,(double)order_type,lots,price};
   for(int i=0;i<5;i++)
   {
      string key=CTN_OperationKey(magic,symbol,tag,fields[i]);
      if(StringLen(key)>63 || GlobalVariableSet(key,values[i])==0)
         return false;
   }
   GlobalVariablesFlush();
   for(int i=0;i<5;i++)
   {
      string key=CTN_OperationKey(magic,symbol,tag,fields[i]);
      if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=values[i])
         return false;
   }
   // PREPARED публикуется последним: его наличие доказывает, что SEND ещё
   // не был зафиксирован этим экземпляром.
   if(GlobalVariableSet(state_key,(double)CTN_OP_PREPARED)==0) return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(state_key) ||
      GlobalVariableGet(state_key)!=(double)CTN_OP_PREPARED)
      return false;
   state=CTN_OP_PREPARED;
   return true;
}

bool CTN_OperationSetState(const ulong magic,const string symbol,
                           const string tag,const int next_state)
{
   if(next_state<CTN_OP_PREPARED || next_state>CTN_OP_RECONCILED)
      return false;
   string key=CTN_OperationKey(magic,symbol,tag,"s");
   if(!GlobalVariableCheck(key)) return false;
   double current=GlobalVariableGet(key);
   if(!MathIsValidNumber(current) || current!=(double)(int)current ||
      current<CTN_OP_PREPARED || current>CTN_OP_RECONCILED)
      return false;

   int old_state=(int)current;
   bool allowed=(old_state==(int)next_state);
   // Старый T1 использует прямое подтверждение CONFIRMED; сохраняем
   // прежний допустимый переход PREPARED/SENT -> CONFIRMED.
   if(old_state==CTN_OP_PREPARED &&
      (next_state==CTN_OP_SENT || next_state==CTN_OP_CONFIRMED)) allowed=true;
   if(old_state==CTN_OP_SENT &&
      (next_state==CTN_OP_CONFIRMED || next_state==CTN_OP_SERVER_ACCEPTED ||
       next_state==CTN_OP_RESULT_UNKNOWN || next_state==CTN_OP_REJECTED)) allowed=true;
   if(old_state==CTN_OP_RESULT_UNKNOWN &&
      (next_state==CTN_OP_SERVER_ACCEPTED || next_state==CTN_OP_PARTIALLY_EXECUTED ||
       next_state==CTN_OP_EXECUTED || next_state==CTN_OP_REJECTED ||
       next_state==CTN_OP_CANCELLED || next_state==CTN_OP_RECONCILED)) allowed=true;
   if(old_state==CTN_OP_SERVER_ACCEPTED &&
      (next_state==CTN_OP_PARTIALLY_EXECUTED || next_state==CTN_OP_EXECUTED ||
       next_state==CTN_OP_CANCELLED || next_state==CTN_OP_REJECTED ||
       next_state==CTN_OP_RECONCILED)) allowed=true;
   if(old_state==CTN_OP_PARTIALLY_EXECUTED &&
      (next_state==CTN_OP_EXECUTED || next_state==CTN_OP_CANCELLED ||
       next_state==CTN_OP_REJECTED || next_state==CTN_OP_RECONCILED)) allowed=true;
   if(old_state==CTN_OP_REJECTED || old_state==CTN_OP_CANCELLED ||
      old_state==CTN_OP_EXECUTED || old_state==CTN_OP_CONFIRMED)
      if(next_state==CTN_OP_RECONCILED) allowed=true;
   if(!allowed) return false;
   if(current==(double)next_state) return true;
   if(GlobalVariableSet(key,(double)next_state)==0) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) &&
           GlobalVariableGet(key)==(double)next_state);
}

string CTN_OperationSessionKey(const ulong magic,const string symbol)
{
   return StringFormat("CTN.J.%I64u.%s.t1_session",magic,
                       CTN_KeyFingerprint(symbol+"|T1_SESSION"));
}

bool CTN_OperationSessionStart(const ulong magic,const string symbol)
{
   string key=CTN_OperationSessionKey(magic,symbol);
   if(StringLen(key)>63) return false;
   if(GlobalVariableCheck(key))
      return (GlobalVariableGet(key)==1.0);
   if(GlobalVariableSet(key,1.0)==0) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==1.0);
}

bool CTN_OperationSessionExists(const ulong magic,const string symbol)
{
   string key=CTN_OperationSessionKey(magic,symbol);
   return (StringLen(key)<=63 && GlobalVariableCheck(key) &&
           GlobalVariableGet(key)==1.0);
}

#endif
