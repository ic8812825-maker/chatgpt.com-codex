#ifndef CTN_OPERATION_JOURNAL_MQH
#define CTN_OPERATION_JOURNAL_MQH

#include "CTNIdentity.mqh"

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



string CTN_OperationScopeToken(const ulong magic,const string symbol)
{
   return StringFormat("%08X",CTN_KeyHash(StringFormat("%I64u|%s",magic,symbol)));
}
string CTN_OperationTagToken(const string tag)
{
   return StringFormat("%08X",CTN_KeyHash(tag));
}
string CTN_OperationBase(const ulong magic,const string symbol,
                         const string tag,const ulong sequence)
{
   return StringFormat("CTN.J%s.%I64u.%s",
                       CTN_OperationScopeToken(magic,symbol),sequence,
                       CTN_OperationTagToken(tag));
}
string CTN_OperationKey(const ulong magic,const string symbol,
                        const string tag,const string field)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   return CTN_OperationBase(magic,symbol,tag,sequence)+"."+field;
}
string CTN_OperationLegacyKey(const ulong magic,const string symbol,
                              const string tag,const string field)
{
   return StringFormat("CTN.J.%I64u.%s.%s",magic,
                       CTN_KeyFingerprint(symbol+"|"+tag),field);
}
string CTN_OperationIdentityBase(const ulong magic,const string symbol,
                                 const string tag,const ulong sequence)
{
   return StringFormat("CTN.JX%s.%I64u.%s",
                       CTN_OperationScopeToken(magic,symbol),sequence,
                       CTN_OperationTagToken(tag));
}
string CTN_OperationSessionBase(const ulong magic,const string symbol,
                                const ulong sequence)
{
   return StringFormat("CTN.JS%s.%I64u",
                       CTN_OperationScopeToken(magic,symbol),sequence);
}
string CTN_OperationSessionIdentityBase(const ulong magic,const string symbol,
                                        const ulong sequence)
{
   return StringFormat("CTN.JY%s.%I64u",
                       CTN_OperationScopeToken(magic,symbol),sequence);
}

bool CTN_OperationWriteImmutable(const string key,const double value)
{
   if(StringLen(key)>63 || !MathIsValidNumber(value)) return false;
   if(GlobalVariableCheck(key)) return (GlobalVariableGet(key)==value);
   if(GlobalVariableSet(key,value)==0) return false;
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==value);
}

bool CTN_OperationEnsureIdentity(const ulong magic,const string symbol,
                                 const string tag,const ulong sequence)
{
   if(sequence==0 || symbol=="" || tag=="" ||
      StringLen(symbol)>31 || StringLen(tag)>31)
      return false;
   string base=CTN_OperationIdentityBase(magic,symbol,tag,sequence);
   ulong high=(magic>>32),low=(magic & 0xFFFFFFFF);
   bool sealed=(GlobalVariableCheck(base+".ok") &&
                GlobalVariableGet(base+".ok")==1.0);
   if(sealed)
   {
      if(!GlobalVariableCheck(base+".mh") || !GlobalVariableCheck(base+".ml") ||
         !GlobalVariableCheck(base+".sl") || !GlobalVariableCheck(base+".tl") ||
         GlobalVariableGet(base+".mh")!=(double)high ||
         GlobalVariableGet(base+".ml")!=(double)low ||
         GlobalVariableGet(base+".sl")!=(double)StringLen(symbol) ||
         GlobalVariableGet(base+".tl")!=(double)StringLen(tag))
         return false;
      for(int i=0;i<StringLen(symbol);i++)
         if(!GlobalVariableCheck(base+".s.c"+IntegerToString(i)) ||
            GlobalVariableGet(base+".s.c"+IntegerToString(i))!=
            (double)StringGetCharacter(symbol,i)) return false;
      for(int i=0;i<StringLen(tag);i++)
         if(!GlobalVariableCheck(base+".t.c"+IntegerToString(i)) ||
            GlobalVariableGet(base+".t.c"+IntegerToString(i))!=
            (double)StringGetCharacter(tag,i)) return false;
      return true;
   }
   if(GlobalVariableCheck(base+".ok")) return false;
   string operation_prefix=CTN_OperationBase(magic,symbol,tag,sequence)+".";
   for(int n=GlobalVariablesTotal()-1;n>=0;--n)
      if(StringFind(GlobalVariableName(n),operation_prefix)==0)
         return false;
   if(!CTN_OperationWriteImmutable(base+".mh",(double)high) ||
      !CTN_OperationWriteImmutable(base+".ml",(double)low) ||
      !CTN_OperationWriteImmutable(base+".sl",(double)StringLen(symbol)) ||
      !CTN_OperationWriteImmutable(base+".tl",(double)StringLen(tag)))
      return false;
   for(int i=0;i<StringLen(symbol);i++)
      if(!CTN_OperationWriteImmutable(base+".s.c"+IntegerToString(i),
                                      (double)StringGetCharacter(symbol,i)))
         return false;
   for(int i=0;i<StringLen(tag);i++)
      if(!CTN_OperationWriteImmutable(base+".t.c"+IntegerToString(i),
                                      (double)StringGetCharacter(tag,i)))
         return false;
   GlobalVariablesFlush();
   if(!CTN_OperationWriteImmutable(base+".ok",1.0)) return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(base+".ok") || GlobalVariableGet(base+".ok")!=1.0)
      return false;
   for(int i=0;i<StringLen(symbol);i++)
      if(GlobalVariableGet(base+".s.c"+IntegerToString(i))!=
         (double)StringGetCharacter(symbol,i)) return false;
   for(int i=0;i<StringLen(tag);i++)
      if(GlobalVariableGet(base+".t.c"+IntegerToString(i))!=
         (double)StringGetCharacter(tag,i)) return false;
   return true;
}

bool CTN_OperationEnsureSessionIdentity(const ulong magic,const string symbol,
                                        const ulong sequence)
{
   if(sequence==0 || symbol=="" || StringLen(symbol)>31) return false;
   string base=CTN_OperationSessionIdentityBase(magic,symbol,sequence);
   ulong high=(magic>>32),low=(magic & 0xFFFFFFFF);
   bool sealed=(GlobalVariableCheck(base+".ok") &&
                GlobalVariableGet(base+".ok")==1.0);
   if(sealed)
   {
      if(!GlobalVariableCheck(base+".mh") || !GlobalVariableCheck(base+".ml") ||
         !GlobalVariableCheck(base+".sl") ||
         GlobalVariableGet(base+".mh")!=(double)high ||
         GlobalVariableGet(base+".ml")!=(double)low ||
         GlobalVariableGet(base+".sl")!=(double)StringLen(symbol))
         return false;
      for(int i=0;i<StringLen(symbol);i++)
         if(!GlobalVariableCheck(base+".s.c"+IntegerToString(i)) ||
            GlobalVariableGet(base+".s.c"+IntegerToString(i))!=
            (double)StringGetCharacter(symbol,i)) return false;
      return true;
   }
   if(GlobalVariableCheck(base+".ok")) return false;
   string session_key=CTN_OperationSessionBase(magic,symbol,sequence)+".session";
   if(GlobalVariableCheck(session_key)) return false;
   if(!CTN_OperationWriteImmutable(base+".mh",(double)high) ||
      !CTN_OperationWriteImmutable(base+".ml",(double)low) ||
      !CTN_OperationWriteImmutable(base+".sl",(double)StringLen(symbol)))
      return false;
   for(int i=0;i<StringLen(symbol);i++)
      if(!CTN_OperationWriteImmutable(base+".s.c"+IntegerToString(i),
                                      (double)StringGetCharacter(symbol,i)))
         return false;
   GlobalVariablesFlush();
   if(!CTN_OperationWriteImmutable(base+".ok",1.0)) return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(base+".ok") || GlobalVariableGet(base+".ok")!=1.0 ||
      !GlobalVariableCheck(base+".mh") || !GlobalVariableCheck(base+".ml") ||
      !GlobalVariableCheck(base+".sl") ||
      GlobalVariableGet(base+".mh")!=(double)high ||
      GlobalVariableGet(base+".ml")!=(double)low ||
      GlobalVariableGet(base+".sl")!=(double)StringLen(symbol))
      return false;
   for(int i=0;i<StringLen(symbol);i++)
      if(!GlobalVariableCheck(base+".s.c"+IntegerToString(i)) ||
         GlobalVariableGet(base+".s.c"+IntegerToString(i))!=
         (double)StringGetCharacter(symbol,i)) return false;
   return true;
}

bool CTN_OperationReadPrefix(const string prefix,const int kind,
                             const ENUM_ORDER_TYPE order_type,
                             const double lots,const double price,int &state,
                             double &values_out[])
{
   string fields[5]={"v","k","t","l","p"};
   for(int i=0;i<5;i++)
   {
      string key=prefix+"."+fields[i];
      if(StringLen(key)>63 || !GlobalVariableCheck(key)) return false;
      values_out[i]=GlobalVariableGet(key);
      if(!MathIsValidNumber(values_out[i])) return false;
   }
   string state_key=prefix+".s";
   if(StringLen(state_key)>63 || !GlobalVariableCheck(state_key)) return false;
   double stored_state=GlobalVariableGet(state_key);
   if(!MathIsValidNumber(stored_state) ||
      stored_state!=(double)(int)stored_state ||
      stored_state<CTN_OP_PREPARED || stored_state>CTN_OP_RECONCILED)
      return false;
   if(values_out[0]!=1.0 || values_out[1]!=(double)kind ||
      values_out[2]!=(double)order_type ||
      values_out[3]!=lots || values_out[4]!=price)
      return false;
   state=(int)stored_state;
   return true;
}

bool CTN_OperationRead(const ulong magic,const string symbol,const string tag,
                       const int kind,const ENUM_ORDER_TYPE order_type,
                       const double lots,const double price,int &state)
{
   state=CTN_OP_ABSENT;
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return false;
   string prefix=CTN_OperationBase(magic,symbol,tag,sequence);
   if(GlobalVariableCheck(prefix+".s"))
   {
      if(!CTN_OperationEnsureIdentity(magic,symbol,tag,sequence)) return false;
      double values[5];
      return CTN_OperationReadPrefix(prefix,kind,order_type,lots,price,state,values);
   }

   if(sequence==1)
   {
      string legacy=CTN_OperationLegacyKey(magic,symbol,tag,"");
      legacy=StringSubstr(legacy,0,StringLen(legacy)-1);
      if(GlobalVariableCheck(legacy+".s"))
      {
         double values[5];
         return CTN_OperationReadPrefix(legacy,kind,order_type,lots,price,state,values);
      }
   }
   return false;
}

bool CTN_OperationRecordExists(const ulong magic,const string symbol,const string tag)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return false;
   string prefix=CTN_OperationBase(magic,symbol,tag,sequence);
   string fields[6]={"v","k","t","l","p","s"};
   for(int i=0;i<6;i++)
      if(GlobalVariableCheck(prefix+"."+fields[i])) return true;
   if(sequence==1)
   {
      string legacy=CTN_OperationLegacyKey(magic,symbol,tag,"");
      legacy=StringSubstr(legacy,0,StringLen(legacy)-1);
      for(int i=0;i<6;i++)
         if(GlobalVariableCheck(legacy+"."+fields[i])) return true;
   }
   return false;
}

bool CTN_OperationMigrateLegacy(const ulong magic,const string symbol,
                                const string tag,const ulong sequence)
{
   if(sequence!=1 ||
      !CTN_OperationEnsureIdentity(magic,symbol,tag,sequence))
      return false;
   string old_prefix=CTN_OperationLegacyKey(magic,symbol,tag,"");
   old_prefix=StringSubstr(old_prefix,0,StringLen(old_prefix)-1);
   string new_prefix=CTN_OperationBase(magic,symbol,tag,sequence);
   string fields[6]={"v","k","t","l","p","s"};
   double values[6];
   for(int i=0;i<6;i++)
   {
      string old_key=old_prefix+"."+fields[i];
      if(!GlobalVariableCheck(old_key)) return false;
      values[i]=GlobalVariableGet(old_key);
      if(!MathIsValidNumber(values[i])) return false;
   }
   if(values[0]!=1.0 || values[1]<1.0 || values[1]>2.0 ||
      values[1]!=MathFloor(values[1]) ||
      values[2]<0.0 || values[2]!=(double)(int)values[2] ||
      values[3]<=0.0 || values[4]<0.0 ||
      values[5]<CTN_OP_PREPARED || values[5]>CTN_OP_RECONCILED ||
      values[5]!=(double)(int)values[5])
      return false;
   for(int i=0;i<6;i++)
      if(!CTN_OperationWriteImmutable(new_prefix+"."+fields[i],values[i]))
         return false;
   GlobalVariablesFlush();
   for(int i=0;i<6;i++)
      if(!GlobalVariableCheck(new_prefix+"."+fields[i]) ||
         GlobalVariableGet(new_prefix+"."+fields[i])!=values[i])
         return false;
   return true;
}

bool CTN_OperationPrepare(const ulong magic,const string symbol,const string tag,
                          const int kind,const ENUM_ORDER_TYPE order_type,
                          const double lots,const double price,int &state)
{
   state=CTN_OP_ABSENT;
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0 || magic==0 || symbol=="" || tag=="" || kind<1 || kind>2 ||
      lots<=0.0 || !MathIsValidNumber(price) || price<0.0)
   {
      CTN_LogDiagnostic("ERROR","OperationJournal","Prepare","INVALID_OPERATION_PARAMETERS",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("tag='%s' kind=%d order_type=%d lots=%.8f price=%.8f",
                                     tag,kind,(int)order_type,lots,price));
      return false;
   }
   if(!CTN_OperationEnsureIdentity(magic,symbol,tag,sequence))
   {
      CTN_LogDiagnostic("CRITICAL","OperationJournal","Prepare","OPERATION_IDENTITY_WRITE_FAILED",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("tag='%s' kind=%d order_type=%d lots=%.8f price=%.8f",
                                     tag,kind,(int)order_type,lots,price));
      return false;
   }

   string prefix=CTN_OperationBase(magic,symbol,tag,sequence);
   if(GlobalVariableCheck(prefix+".s"))
      return CTN_OperationRead(magic,symbol,tag,kind,order_type,lots,price,state);

   if(sequence==1)
   {
      string legacy=CTN_OperationLegacyKey(magic,symbol,tag,"");
      legacy=StringSubstr(legacy,0,StringLen(legacy)-1);
      if(GlobalVariableCheck(legacy+".s"))
      {
         double legacy_values[5];
         if(!CTN_OperationReadPrefix(legacy,kind,order_type,lots,price,
                                     state,legacy_values) ||
            !CTN_OperationMigrateLegacy(magic,symbol,tag,sequence))
            return false;
         return true;
      }
   }

   string fields[5]={"v","k","t","l","p"};
   for(int i=0;i<5;i++)
      if(GlobalVariableCheck(prefix+"."+fields[i])) return false;

   double values[5]={1.0,(double)kind,(double)order_type,lots,price};
   for(int i=0;i<5;i++)
      if(!CTN_OperationWriteImmutable(prefix+"."+fields[i],values[i]))
         return false;
   GlobalVariablesFlush();
   for(int i=0;i<5;i++)
      if(!GlobalVariableCheck(prefix+"."+fields[i]) ||
         GlobalVariableGet(prefix+"."+fields[i])!=values[i])
         return false;
   if(!CTN_OperationWriteImmutable(prefix+".s",(double)CTN_OP_PREPARED))
      return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(prefix+".s") ||
      GlobalVariableGet(prefix+".s")!=(double)CTN_OP_PREPARED)
      return false;
   state=CTN_OP_PREPARED;
   return true;
}

bool CTN_OperationSetState(const ulong magic,const string symbol,
                           const string tag,const int next_state)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0 || next_state<CTN_OP_PREPARED ||
      next_state>CTN_OP_RECONCILED)
      return false;
   string prefix=CTN_OperationBase(magic,symbol,tag,sequence);
   if(!GlobalVariableCheck(prefix+".s"))
   {
      if(sequence!=1 ||
         !GlobalVariableCheck(CTN_OperationLegacyKey(magic,symbol,tag,"s")) ||
         !CTN_OperationMigrateLegacy(magic,symbol,tag,sequence))
         return false;
   }
   if(!CTN_OperationEnsureIdentity(magic,symbol,tag,sequence))
      return false;
   string key=prefix+".s";
   if(!GlobalVariableCheck(key)) return false;
   double current=GlobalVariableGet(key);
   if(!MathIsValidNumber(current) || current!=(double)(int)current ||
      current<CTN_OP_PREPARED || current>CTN_OP_RECONCILED)
      return false;

   int old_state=(int)current;
   bool allowed=(old_state==(int)next_state);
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
   if(!allowed)
   {
      CTN_LogDiagnostic("CRITICAL","OperationJournal","SetState","ILLEGAL_STATE_TRANSITION",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("tag='%s' key='%s' old_state=%d requested_state=%d",
                                     tag,key,old_state,next_state));
      return false;
   }
   if(current==(double)next_state) return true;
   ResetLastError();
   datetime modified=GlobalVariableSet(key,(double)next_state);
   int err=GetLastError();
   if(modified==0)
   {
      CTN_LogDiagnostic("CRITICAL","OperationJournal","SetState","STATE_WRITE_FAILED",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("tag='%s' key='%s' old_state=%d new_state=%d set_result=%I64d error=%d description='%s'",
                                     tag,key,old_state,next_state,(long)modified,
                                     err,CTN_ErrorDescription(err)));
      return false;
   }
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=(double)next_state)
   {
      CTN_LogDiagnostic("CRITICAL","OperationJournal","SetState","STATE_READBACK_FAILED",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("tag='%s' key='%s' old_state=%d expected_state=%d actual=%.16f",
                                     tag,key,old_state,next_state,
                                     (GlobalVariableCheck(key) ? GlobalVariableGet(key) : -1.0)));
      return false;
   }
   return true;
}

string CTN_OperationSessionKey(const ulong magic,const string symbol)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   return CTN_OperationSessionBase(magic,symbol,sequence)+".session";
}
string CTN_OperationLegacySessionKey(const ulong magic,const string symbol)
{
   return StringFormat("CTN.J.%I64u.%s.t1_session",magic,
                       CTN_KeyFingerprint(symbol+"|T1_SESSION"));
}

bool CTN_OperationSessionStart(const ulong magic,const string symbol)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   string key=CTN_OperationSessionKey(magic,symbol);
   if(sequence==0 || key=="" || StringLen(key)>63 ||
      !CTN_OperationEnsureSessionIdentity(magic,symbol,sequence))
      return false;
   if(GlobalVariableCheck(key))
      return (GlobalVariableGet(key)==1.0);
   if(sequence==1)
   {
      string legacy=CTN_OperationLegacySessionKey(magic,symbol);
      if(GlobalVariableCheck(legacy) && GlobalVariableGet(legacy)!=1.0)
         return false;
   }
   if(GlobalVariableSet(key,1.0)==0) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==1.0);
}

bool CTN_OperationSessionExists(const ulong magic,const string symbol)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   string key=CTN_OperationSessionKey(magic,symbol);
   if(sequence==0 || key=="" || StringLen(key)>63 ||
      !CTN_OperationEnsureSessionIdentity(magic,symbol,sequence))
      return false;
   if(GlobalVariableCheck(key)) return (GlobalVariableGet(key)==1.0);
   if(sequence==1)
   {
      string legacy=CTN_OperationLegacySessionKey(magic,symbol);
      if(GlobalVariableCheck(legacy) && GlobalVariableGet(legacy)==1.0)
         return CTN_OperationSessionStart(magic,symbol);
   }
   return false;
}

bool CTN_OperationLegacyDataExists(const ulong magic,const string symbol)
{
   // Неразделённые старые ключи не содержат Cycle ID и остаются fail-closed.
   string legacy_prefix=StringFormat("CTN.J.%I64u.",magic);
   string scope=CTN_OperationScopeToken(magic,symbol);
   string prefixes[4];
   prefixes[0]="CTN.J"+scope+".";
   prefixes[1]="CTN.JX"+scope+".";
   prefixes[2]="CTN.JS"+scope+".";
   prefixes[3]="CTN.JY"+scope+".";
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string name=GlobalVariableName(i);
      if(StringFind(name,legacy_prefix)==0) return true;
      for(int p=0;p<4;p++)
      {
         if(StringFind(name,prefixes[p])!=0) continue;
         ulong sequence=0;
         if(!CTN_IdentityNameCycleSequence(name,prefixes[p],sequence) ||
            !CTN_IdentityValidateCompletedMarker(magic,symbol,sequence))
            return true;
         break;
      }
   }
   return false;
}

#endif
