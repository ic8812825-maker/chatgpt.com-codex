#ifndef CTN_IDENTITY_MQH
#define CTN_IDENTITY_MQH

#include "CTNInventory.mqh"

// Устойчивые идентификаторы T3–Tn. Счётчик хранится как целое <= 2^53-1,
// поэтому его значение точно представимо в double. Ticket хранится десятичной
// строкой в имени GV, а не преобразуется в double.
string CTN_IdentityScopePrefix(const ulong magic,const string symbol)
{
   return StringFormat("CTN.ID.S.%I64u.%s",magic,CTN_KeyFingerprint(symbol));
}

bool CTN_IdentityEnsureScope(const ulong magic,const string symbol);
uint CTN_IdentityScopeHash(const ulong magic,const string symbol);
string CTN_IdentityCounterKey(const ulong magic,const string symbol);
string CTN_IdentityPendingKey(const ulong magic,const string symbol);
string CTN_IdentityActiveKey(const ulong magic,const string symbol);
bool CTN_IdentityReadActiveCycle(const ulong magic,const string symbol,
                                 ulong &cycle_sequence,string &cycle_id);
bool CTN_IdentityValidateCompletedMarker(const ulong magic,const string symbol,
                                         const ulong sequence);

bool CTN_IdentityWriteValue(const string key,const double value)
{
   if(StringLen(key)>63 || !MathIsValidNumber(value)) return false;
   if(GlobalVariableCheck(key))
      return (GlobalVariableGet(key)==value);
   if(GlobalVariableSet(key,value)==0) return false;
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==value);
}

string CTN_IdentityCommittedKey(const ulong magic,const string symbol,
                                const ulong sequence)
{
   uint scope=CTN_KeyHash(StringFormat("%I64u|%s",magic,symbol));
   return StringFormat("CTN.ID.K.%08X.%I64u",scope,sequence);
}

string CTN_IdentityCommittedIdentityPrefix(const ulong magic,const string symbol,
                                           const ulong sequence)
{
   uint scope=CTN_KeyHash(StringFormat("%I64u|%s",magic,symbol));
   return StringFormat("CTN.ID.KX.%08X.%I64u",scope,sequence);
}

bool CTN_IdentityValidateCommittedMarker(const ulong magic,const string symbol,
                                         const ulong sequence)
{
   if(sequence==0 || sequence>9007199254740991.0 ||
      !CTN_IdentityEnsureScope(magic,symbol))
      return false;
   string key=CTN_IdentityCommittedKey(magic,symbol,sequence);
   string identity=CTN_IdentityCommittedIdentityPrefix(magic,symbol,sequence);
   if(GlobalVariableCheck(key))
   {
      if(GlobalVariableGet(key)!=(double)sequence ||
         !GlobalVariableCheck(identity+".ok") ||
         GlobalVariableGet(identity+".ok")!=1.0 ||
         !GlobalVariableCheck(identity+".mh") ||
         !GlobalVariableCheck(identity+".ml") ||
         !GlobalVariableCheck(identity+".sl") ||
         GlobalVariableGet(identity+".mh")!=(double)(magic>>32) ||
         GlobalVariableGet(identity+".ml")!=(double)(magic & 0xFFFFFFFF) ||
         GlobalVariableGet(identity+".sl")!=(double)StringLen(symbol))
         return false;
      for(int i=0;i<StringLen(symbol);i++)
      {
         string char_key=identity+".s.c"+IntegerToString(i);
         if(!GlobalVariableCheck(char_key) ||
            GlobalVariableGet(char_key)!=(double)StringGetCharacter(symbol,i))
            return false;
      }
      return true;
   }

   // Совместимость только с историческим маркером старого формата.
   string legacy=CTN_IdentityScopePrefix(magic,symbol)+".k"+
                 StringFormat("%I64u",sequence);
   return (StringLen(legacy)<=63 && GlobalVariableCheck(legacy) &&
           GlobalVariableGet(legacy)==(double)sequence);
}

bool CTN_IdentityEnsureCommittedMarker(const ulong magic,const string symbol,
                                       const ulong sequence)
{
   if(sequence==0 || sequence>9007199254740991.0 ||
      !CTN_IdentityEnsureScope(magic,symbol))
      return false;
   string key=CTN_IdentityCommittedKey(magic,symbol,sequence);
   if(GlobalVariableCheck(key))
      return CTN_IdentityValidateCommittedMarker(magic,symbol,sequence);

   string legacy=CTN_IdentityScopePrefix(magic,symbol)+".k"+
                 StringFormat("%I64u",sequence);
   bool legacy_confirmed=(StringLen(legacy)<=63 &&
                          GlobalVariableCheck(legacy) &&
                          GlobalVariableGet(legacy)==(double)sequence);
   if(!legacy_confirmed)
   {
      string active_key=CTN_IdentityActiveKey(magic,symbol);
      string counter_key=CTN_IdentityCounterKey(magic,symbol);
      string pending_key=CTN_IdentityPendingKey(magic,symbol);
      if(!GlobalVariableCheck(active_key) || !GlobalVariableCheck(counter_key) ||
         GlobalVariableGet(active_key)!=(double)sequence ||
         GlobalVariableGet(counter_key)!=(double)sequence ||
         !GlobalVariableCheck(pending_key) ||
         GlobalVariableGet(pending_key)!=(double)sequence)
         return false;
   }

   string identity=CTN_IdentityCommittedIdentityPrefix(magic,symbol,sequence);
   ulong high=(magic>>32),low=(magic & 0xFFFFFFFF);
   if(!CTN_IdentityWriteValue(identity+".mh",(double)high) ||
      !CTN_IdentityWriteValue(identity+".ml",(double)low) ||
      !CTN_IdentityWriteValue(identity+".sl",(double)StringLen(symbol)))
      return false;
   for(int i=0;i<StringLen(symbol);i++)
      if(!CTN_IdentityWriteValue(identity+".s.c"+IntegerToString(i),
                                 (double)StringGetCharacter(symbol,i)))
         return false;
   GlobalVariablesFlush();
   if(!CTN_IdentityWriteValue(identity+".ok",1.0)) return false;
   GlobalVariablesFlush();
   if(!CTN_IdentityWriteValue(key,(double)sequence)) return false;
   GlobalVariablesFlush();
   return CTN_IdentityValidateCommittedMarker(magic,symbol,sequence);
}

string CTN_IdentityCompletedKey(const ulong magic,const string symbol,
                                const ulong sequence)
{
   return StringFormat("CTN.ID.D.%08X.%I64u",
                       CTN_IdentityScopeHash(magic,symbol),sequence);
}

string CTN_IdentityCompletedIdentityPrefix(const ulong magic,const string symbol,
                                           const ulong sequence)
{
   return StringFormat("CTN.ID.DX.%08X.%I64u",
                       CTN_IdentityScopeHash(magic,symbol),sequence);
}

bool CTN_IdentityValidateCounterHistory(const ulong magic,const string symbol,
                                          const ulong counter)
{
   if(counter>9007199254740991.0 || !CTN_IdentityEnsureScope(magic,symbol))
      return false;
   string prefix=StringFormat("CTN.ID.D.%08X.",CTN_IdentityScopeHash(magic,symbol));
   ulong marker_count=0;
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string name=GlobalVariableName(i);
      if(StringFind(name,prefix)!=0) continue;
      string token=StringSubstr(name,StringLen(prefix));
      long parsed=StringToInteger(token);
      if(parsed<=0 || (double)parsed>9007199254740991.0 ||
         StringFormat("%I64d",parsed)!=token ||
         (ulong)parsed>counter ||
         !CTN_IdentityValidateCompletedMarker(magic,symbol,(ulong)parsed))
         return false;
      marker_count++;
   }
   // Counter монотонен: каждый уже использованный номер обязан иметь ровно
   // один подтверждённый completed marker; пропуск означает RECOVERY.
   if(marker_count!=counter) return false;
   return (counter==0 ||
           CTN_IdentityValidateCompletedMarker(magic,symbol,counter));
}

bool CTN_IdentityValidateCompletedMarker(const ulong magic,const string symbol,
                                         const ulong sequence)
{
   if(sequence==0 || sequence>9007199254740991.0 ||
      !CTN_IdentityEnsureScope(magic,symbol) ||
      !CTN_IdentityValidateCommittedMarker(magic,symbol,sequence))
      return false;
   string key=CTN_IdentityCompletedKey(magic,symbol,sequence);
   string identity=CTN_IdentityCompletedIdentityPrefix(magic,symbol,sequence);
   if(!GlobalVariableCheck(key) ||
      GlobalVariableGet(key)!=(double)sequence ||
      !GlobalVariableCheck(identity+".ok") ||
      GlobalVariableGet(identity+".ok")!=1.0 ||
      !GlobalVariableCheck(identity+".mh") ||
      !GlobalVariableCheck(identity+".ml") ||
      !GlobalVariableCheck(identity+".sl") ||
      GlobalVariableGet(identity+".mh")!=(double)(magic>>32) ||
      GlobalVariableGet(identity+".ml")!=(double)(magic & 0xFFFFFFFF) ||
      GlobalVariableGet(identity+".sl")!=(double)StringLen(symbol))
      return false;
   for(int i=0;i<StringLen(symbol);i++)
   {
      string char_key=identity+".s.c"+IntegerToString(i);
      if(!GlobalVariableCheck(char_key) ||
         GlobalVariableGet(char_key)!=(double)StringGetCharacter(symbol,i))
         return false;
   }
   return true;
}

// Вызывается только после устойчивой записи FINANCIAL_CYCLE_COMPLETED
// и подтверждённого flat. Сам маркер публикуется последним.
bool CTN_IdentityMarkCycleCompleted(const ulong magic,const string symbol,
                                    const ulong sequence)
{
   if(sequence==0 || sequence>9007199254740991.0 ||
      !CTN_IdentityEnsureScope(magic,symbol) ||
      !CTN_IdentityValidateCounterHistory(magic,symbol,sequence-1))
      return false;
   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   if(!GlobalVariableCheck(counter_key) || !GlobalVariableCheck(active_key) ||
      GlobalVariableCheck(pending_key) ||
      GlobalVariableGet(counter_key)!=(double)sequence ||
      GlobalVariableGet(active_key)!=(double)sequence ||
      !CTN_IdentityValidateCommittedMarker(magic,symbol,sequence))
      return false;

   string key=CTN_IdentityCompletedKey(magic,symbol,sequence);
   if(GlobalVariableCheck(key))
      return CTN_IdentityValidateCompletedMarker(magic,symbol,sequence);
   string identity=CTN_IdentityCompletedIdentityPrefix(magic,symbol,sequence);
   if(!CTN_IdentityWriteValue(identity+".mh",(double)(magic>>32)) ||
      !CTN_IdentityWriteValue(identity+".ml",(double)(magic & 0xFFFFFFFF)) ||
      !CTN_IdentityWriteValue(identity+".sl",(double)StringLen(symbol)))
      return false;
   for(int i=0;i<StringLen(symbol);i++)
      if(!CTN_IdentityWriteValue(identity+".s.c"+IntegerToString(i),
                                 (double)StringGetCharacter(symbol,i)))
         return false;
   GlobalVariablesFlush();
   if(!CTN_IdentityWriteValue(identity+".ok",1.0)) return false;
   GlobalVariablesFlush();
   if(!CTN_IdentityWriteValue(key,(double)sequence)) return false;
   GlobalVariablesFlush();
   return CTN_IdentityValidateCompletedMarker(magic,symbol,sequence);
}

bool CTN_IdentityReleaseCompletedCycle(const ulong magic,const string symbol,
                                       const ulong sequence)
{
   if(!CTN_IdentityValidateCompletedMarker(magic,symbol,sequence) ||
      !CTN_IdentityValidateCounterHistory(magic,symbol,sequence))
      return false;
   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   if(GlobalVariableCheck(pending_key) ||
      !GlobalVariableCheck(counter_key) || !GlobalVariableCheck(active_key) ||
      GlobalVariableGet(counter_key)!=(double)sequence)
      return false;
   double active=GlobalVariableGet(active_key);
   // Идемпотентность нужна для аварийного окна после успешного release:
   // Active уже равен нулю, но completed marker и counter остаются неизменными.
   if(active==(double)sequence)
   {
      if(!GlobalVariableSetOnCondition(active_key,0.0,(double)sequence))
      {
         if(!GlobalVariableCheck(active_key) || GlobalVariableGet(active_key)!=0.0)
            return false;
      }
   }
   else if(active!=0.0)
      return false;
   GlobalVariablesFlush();
   return GlobalVariableCheck(active_key) &&
          GlobalVariableGet(active_key)==0.0 &&
          GlobalVariableGet(counter_key)==(double)sequence &&
          !GlobalVariableCheck(pending_key) &&
          CTN_IdentityValidateCompletedMarker(magic,symbol,sequence);
}

bool CTN_IdentityNameCycleSequence(const string name,const string prefix,
                                   ulong &sequence)
{
   sequence=0;
   if(StringFind(name,prefix)!=0) return false;
   string remainder=StringSubstr(name,StringLen(prefix));
   int separator=StringFind(remainder,".");
   if(separator<=0) return false;
   string token=StringSubstr(remainder,0,separator);
   long parsed=StringToInteger(token);
   if(parsed<=0 || (double)parsed>9007199254740991.0 ||
      StringFormat("%I64d",parsed)!=token)
      return false;
   sequence=(ulong)parsed;
   return true;
}

bool CTN_IdentityEnsureScope(const ulong magic,const string symbol)
{
   if(magic==0 || symbol=="") return false;
   string prefix=CTN_IdentityScopePrefix(magic,symbol);
   string length_key=prefix+".sl";
   int length=StringLen(symbol);
   if(length>31 || StringLen(length_key)>63) return false;

   if(GlobalVariableCheck(length_key))
   {
      if(GlobalVariableGet(length_key)!=(double)length) return false;
      for(int i=0;i<length;i++)
      {
         string key=prefix+StringFormat(".c%d",i);
         if(!GlobalVariableCheck(key) ||
            GlobalVariableGet(key)!=(double)StringGetCharacter(symbol,i))
            return false;
      }
      return true;
   }

   for(int i=0;i<length;i++)
   {
      string key=prefix+StringFormat(".c%d",i);
      if(!CTN_IdentityWriteValue(key,(double)StringGetCharacter(symbol,i)))
         return false;
   }
   GlobalVariablesFlush();
   if(!CTN_IdentityWriteValue(length_key,(double)length)) return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(length_key) ||
      GlobalVariableGet(length_key)!=(double)length) return false;
   for(int i=0;i<length;i++)
   {
      string key=prefix+StringFormat(".c%d",i);
      if(!GlobalVariableCheck(key) ||
         GlobalVariableGet(key)!=(double)StringGetCharacter(symbol,i))
         return false;
   }
   return true;
}

string CTN_IdentityCounterKey(const ulong magic,const string symbol)
{
   return CTN_IdentityScopePrefix(magic,symbol)+".n";
}
string CTN_IdentityPendingKey(const ulong magic,const string symbol)
{
   return CTN_IdentityScopePrefix(magic,symbol)+".r";
}
string CTN_IdentityActiveKey(const ulong magic,const string symbol)
{
   return CTN_IdentityScopePrefix(magic,symbol)+".q";
}

bool CTN_IdentityReadInteger(const string key,ulong &value)
{
   value=0;
   if(!GlobalVariableCheck(key)) return false;
   double raw=GlobalVariableGet(key);
   if(!MathIsValidNumber(raw) || raw<1.0 ||
      raw>9007199254740991.0 || raw!=MathFloor(raw)) return false;
   value=(ulong)raw;
   return ((double)value==raw);
}

bool CTN_IdentityBeginCycle(const ulong magic,const string symbol,
                            ulong &cycle_sequence,string &cycle_id)
{
   cycle_sequence=0;
   cycle_id="";
   if(!CTN_IdentityEnsureScope(magic,symbol)) return false;

   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   if(GlobalVariableCheck(pending_key)) return false;

   if(!GlobalVariableCheck(counter_key))
   {
      if(GlobalVariableSet(counter_key,0.0)==0) return false;
      GlobalVariablesFlush();
   }
   if(!GlobalVariableCheck(active_key))
   {
      if(GlobalVariableSet(active_key,0.0)==0) return false;
      GlobalVariablesFlush();
   }

   double counter=GlobalVariableGet(counter_key);
   double active=GlobalVariableGet(active_key);
   if(!MathIsValidNumber(counter) || !MathIsValidNumber(active) ||
      counter<0.0 || counter>9007199254740991.0 ||
      counter!=MathFloor(counter) || active!=0.0)
      return false;
   if(!CTN_IdentityValidateCounterHistory(magic,symbol,(ulong)counter))
      return false;

   // Следующий номер допускается только после отдельного completed-маркера
   // предыдущего цикла. Active остаётся нулевым до Commit новой T1.
   const ulong candidate=(ulong)counter+1;
   if(candidate==0 || candidate>9007199254740991.0)
      return false;
   if(!CTN_IdentityWriteValue(pending_key,(double)candidate)) return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(pending_key) ||
      GlobalVariableGet(pending_key)!=(double)candidate)
      return false;

   if(!GlobalVariableSetOnCondition(counter_key,(double)candidate,counter))
   {
      double observed=GlobalVariableGet(counter_key);
      if(observed!=(double)candidate) return false;
   }
   GlobalVariablesFlush();
   cycle_sequence=candidate;
   cycle_id=StringFormat("C%I64u.%s.%I64u",magic,
                         CTN_KeyFingerprint(symbol),cycle_sequence);
   return (cycle_id!="");
}

// Cycle ID становится активным только после сохранения checkpoint T1_BUILDING.
// Pending-запись переживает аварийное завершение и повторно используется.
bool CTN_IdentityCommitCycle(const ulong magic,const string symbol,
                             const ulong cycle_sequence)
{
   if(cycle_sequence==0 || !CTN_IdentityEnsureScope(magic,symbol) ||
      cycle_sequence>9007199254740991.0)
      return false;

   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   if(!GlobalVariableCheck(counter_key) || !GlobalVariableCheck(active_key))
      return false;

   double counter=GlobalVariableGet(counter_key);
   double active=GlobalVariableGet(active_key);
   if(!MathIsValidNumber(counter) || !MathIsValidNumber(active) ||
      counter<0.0 || counter!=MathFloor(counter) ||
      active<0.0 || active!=MathFloor(active) ||
      counter<active)
      return false;

   if(active>=(double)cycle_sequence)
   {
      // Старый номер считается подтверждённым после продвижения Active
      // только при наличии его собственного неизменяемого commit-маркера.
      if(GlobalVariableCheck(pending_key))
      {
         ulong pending=0;
         if(!CTN_IdentityReadInteger(pending_key,pending))
            return false;
         if(pending==cycle_sequence)
         {
            if(active!=(double)cycle_sequence ||
               counter!=(double)cycle_sequence)
               return false;
            if(!CTN_IdentityEnsureCommittedMarker(magic,symbol,cycle_sequence))
               return false;
            if(!GlobalVariableDel(pending_key) && GlobalVariableCheck(pending_key))
               return false;
            GlobalVariablesFlush();
            return !GlobalVariableCheck(pending_key);
         }
         if((double)pending!=active+1.0 ||
            (counter!=active && counter!=(double)pending) ||
            !CTN_IdentityValidateCommittedMarker(magic,symbol,cycle_sequence))
            return false;
         return true;
      }
      if(counter!=active) return false;
      if(active==(double)cycle_sequence)
      {
         // Миграция только текущего Active старого формата.
         return CTN_IdentityValidateCommittedMarker(magic,symbol,cycle_sequence);
      }
      return CTN_IdentityValidateCommittedMarker(magic,symbol,cycle_sequence);
   }

   ulong pending=0;
   if(!GlobalVariableCheck(pending_key) ||
      !CTN_IdentityReadInteger(pending_key,pending) ||
      pending!=cycle_sequence ||
      !((active==(double)cycle_sequence-1.0 &&
         (counter==(double)cycle_sequence-1.0 ||
          counter==(double)cycle_sequence)) ||
        (active==0.0 &&
         (counter==(double)cycle_sequence-1.0 ||
          counter==(double)cycle_sequence) &&
         CTN_IdentityValidateCounterHistory(magic,symbol,cycle_sequence-1))))
      return false;
   if(active>0.0 &&
      !CTN_IdentityEnsureCommittedMarker(magic,symbol,(ulong)active))
      return false;

   if(counter==(double)cycle_sequence-1.0)
   {
      if(!GlobalVariableSetOnCondition(counter_key,(double)cycle_sequence,counter))
      {
         double observed=GlobalVariableGet(counter_key);
         if(observed!=(double)cycle_sequence) return false;
      }
      GlobalVariablesFlush();
   }

   if(!GlobalVariableSetOnCondition(active_key,(double)cycle_sequence,active))
   {
      double observed=GlobalVariableGet(active_key);
      if(observed!=(double)cycle_sequence) return false;
   }
   GlobalVariablesFlush();

   if(!GlobalVariableCheck(active_key) ||
      GlobalVariableGet(active_key)!=(double)cycle_sequence ||
      !CTN_IdentityEnsureCommittedMarker(magic,symbol,cycle_sequence))
      return false;

   // Pending удаляется только после подтверждения Active и commit-маркера.
   if(!GlobalVariableCheck(pending_key) ||
      !CTN_IdentityReadInteger(pending_key,pending) ||
      pending!=cycle_sequence)
      return false;
   if(!GlobalVariableDel(pending_key) && GlobalVariableCheck(pending_key))
      return false;
   GlobalVariablesFlush();
   return !GlobalVariableCheck(pending_key);
}

bool CTN_IdentityRestoreCycle(const ulong magic,const string symbol,
                              const ulong checkpoint_cycle_sequence,
                              ulong &cycle_sequence,string &cycle_id)
{
   cycle_sequence=0;
   cycle_id="";
   if(checkpoint_cycle_sequence==0 ||
      checkpoint_cycle_sequence>9007199254740991.0 ||
      !CTN_IdentityEnsureScope(magic,symbol))
      return false;

   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   if(!GlobalVariableCheck(counter_key) || !GlobalVariableCheck(active_key))
      return false;

   double counter=GlobalVariableGet(counter_key);
   double active=GlobalVariableGet(active_key);
   if(!MathIsValidNumber(counter) || !MathIsValidNumber(active) ||
      counter<0.0 || counter!=MathFloor(counter) ||
      active<0.0 || active!=MathFloor(active) ||
      counter<active)
      return false;

   if(GlobalVariableCheck(pending_key))
   {
      ulong pending=0;
      if(!CTN_IdentityReadInteger(pending_key,pending) ||
         pending!=checkpoint_cycle_sequence ||
         // При Active>0 разрешается только завершить резервирование того же
         // самого цикла. Pending следующего номера не является восстановлением.
         (active>0.0 && (double)pending!=active) ||
         (active==0.0 && pending>1 &&
          !CTN_IdentityValidateCounterHistory(magic,symbol,pending-1)) ||
         (active==0.0 && pending==1 && counter!=0.0) ||
         (counter!=(double)pending-1.0 && counter!=(double)pending) ||
         (active==(double)pending && counter!=(double)pending))
         return false;

      if(active>0.0 &&
         !CTN_IdentityEnsureCommittedMarker(magic,symbol,(ulong)active))
         return false;

      if(counter==(double)pending-1.0)
      {
         if(!GlobalVariableSetOnCondition(counter_key,(double)pending,counter))
         {
            double observed=GlobalVariableGet(counter_key);
            if(observed!=(double)pending) return false;
         }
         GlobalVariablesFlush();
      }
      if(!CTN_IdentityCommitCycle(magic,symbol,pending))
         return false;
   }
   else
   {
      if(active!=(double)checkpoint_cycle_sequence ||
         counter!=(double)checkpoint_cycle_sequence)
         return false;
      if(!CTN_IdentityValidateCommittedMarker(magic,symbol,checkpoint_cycle_sequence))
         return false;
   }

   if(!CTN_IdentityReadActiveCycle(magic,symbol,cycle_sequence,cycle_id) ||
      cycle_sequence!=checkpoint_cycle_sequence)
      return false;
   return true;
}

bool CTN_IdentityReadActiveCycle(const ulong magic,const string symbol,
                                 ulong &cycle_sequence,string &cycle_id)
{
   cycle_sequence=0;
   cycle_id="";
   if(!CTN_IdentityEnsureScope(magic,symbol) ||
      GlobalVariableCheck(CTN_IdentityPendingKey(magic,symbol)) ||
      !CTN_IdentityReadInteger(CTN_IdentityActiveKey(magic,symbol),cycle_sequence))
      return false;

   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   if(!GlobalVariableCheck(counter_key) ||
      GlobalVariableGet(counter_key)!=(double)cycle_sequence ||
      !CTN_IdentityValidateCommittedMarker(magic,symbol,cycle_sequence))
      return false;

   cycle_id=StringFormat("C%I64u.%s.%I64u",magic,
                         CTN_KeyFingerprint(symbol),cycle_sequence);
   return (cycle_id!="");
}

uint CTN_IdentityScopeHash(const ulong magic,const string symbol)
{
   return CTN_KeyHash(StringFormat("%I64u|%s",magic,symbol));
}

bool CTN_IdentityHasHistoricalOperationData(const ulong magic,const string symbol)
{
   string scope_token=StringFormat("%u",CTN_IdentityScopeHash(magic,symbol));
   string prefixes[3];
   prefixes[0]="CTN.ID.O."+scope_token+".";
   prefixes[1]="CTN.ID.P."+scope_token+".";
   prefixes[2]="CTN.ID.R."+scope_token+".";
   ulong high=(magic>>32),low=(magic & 0xFFFFFFFF);
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string name=GlobalVariableName(i);
      bool operation_record=false;
      for(int p=0;p<3;p++)
      {
         if(StringFind(name,prefixes[p])==0)
         {
            operation_record=true;
            ulong sequence=0;
            if(!CTN_IdentityNameCycleSequence(name,prefixes[p],sequence) ||
               !CTN_IdentityValidateCompletedMarker(magic,symbol,sequence))
               return true;
            break;
         }
      }
      if(operation_record) continue;

      // Обратные ticket-привязки имеют глобальное имя, поэтому сначала
      // подтверждаем полный Magic/Symbol, затем sequence завершённого цикла.
      if(StringFind(name,"CTN.ID.TR.")!=0 ||
         StringLen(name)<3 ||
         StringSubstr(name,StringLen(name)-3)!=".mh")
         continue;
      string base=StringSubstr(name,0,StringLen(name)-3);
      if(!GlobalVariableCheck(base+".ml")) return true;
      if(GlobalVariableGet(base+".mh")!=(double)high ||
         GlobalVariableGet(base+".ml")!=(double)low)
         continue;
      string length_key=base+".sl";
      if(!GlobalVariableCheck(length_key)) return true;
      double length_value=GlobalVariableGet(length_key);
      if(!MathIsValidNumber(length_value) || length_value<0.0 ||
         length_value!=MathFloor(length_value))
         return true;
      if(length_value!=(double)StringLen(symbol))
         continue;
      bool same_symbol=true;
      for(int c=0;c<StringLen(symbol);c++)
      {
         string char_key=base+".s.c"+IntegerToString(c);
         if(!GlobalVariableCheck(char_key)) return true;
         if(GlobalVariableGet(char_key)!=(double)StringGetCharacter(symbol,c))
         {
            same_symbol=false;
            break;
         }
      }
      if(!same_symbol) continue;
      string sequence_key=base+".q";
      if(!GlobalVariableCheck(sequence_key)) return true;
      double raw_sequence=GlobalVariableGet(sequence_key);
      if(!MathIsValidNumber(raw_sequence) || raw_sequence<1.0 ||
         raw_sequence>9007199254740991.0 ||
         raw_sequence!=MathFloor(raw_sequence) ||
         !CTN_IdentityValidateCompletedMarker(magic,symbol,(ulong)raw_sequence))
         return true;
   }
   return false;
}

string CTN_IdentityOperationPrefix(const ulong magic,const string symbol,
                                   const ulong sequence,const int generation,
                                   const string leg_code)
{
   return StringFormat("CTN.ID.O.%u.%I64u.%d.%s",
                       CTN_IdentityScopeHash(magic,symbol),
                       sequence,generation,leg_code);
}

bool CTN_IdentityWriteText(const string prefix,const string field,
                           const string value)
{
   string length_key=prefix+"."+field+"l";
   int length=StringLen(value);
   if(length>31 || StringLen(length_key)>63) return false;
   if(GlobalVariableCheck(length_key))
   {
      if(GlobalVariableGet(length_key)!=(double)length) return false;
      for(int i=0;i<length;i++)
      {
         string key=prefix+"."+field+StringFormat("%d",i);
         if(!GlobalVariableCheck(key) ||
            GlobalVariableGet(key)!=(double)StringGetCharacter(value,i))
            return false;
      }
      return true;
   }
   for(int i=0;i<length;i++)
   {
      string key=prefix+"."+field+StringFormat("%d",i);
      if(!CTN_IdentityWriteValue(key,(double)StringGetCharacter(value,i)))
         return false;
   }
   GlobalVariablesFlush();
   if(!CTN_IdentityWriteValue(length_key,(double)length)) return false;
   GlobalVariablesFlush();
   if(GlobalVariableGet(length_key)!=(double)length) return false;
   for(int i=0;i<length;i++)
   {
      string key=prefix+"."+field+StringFormat("%d",i);
      if(!GlobalVariableCheck(key) ||
         GlobalVariableGet(key)!=(double)StringGetCharacter(value,i))
         return false;
   }
   return true;
}

bool CTN_IdentityEnsureMarker(const string key,const double value)
{
   if(!CTN_IdentityWriteValue(key,value)) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==value);
}

bool CTN_IdentityEnsureOperation(const ulong magic,const string symbol,
                                 const int generation,const int leg,
                                 const string tag,string &cycle_id,
                                 string &point_id,string &pair_id,
                                 string &operation_id)
{
   cycle_id="";
   point_id="";
   pair_id="";
   operation_id="";
   if(generation<3 || (leg!=1 && leg!=2) || tag=="") return false;

   ulong sequence=0;
   if(!CTN_IdentityReadActiveCycle(magic,symbol,sequence,cycle_id))
      return false;

   string leg_code=(leg==1 ? "S" : "B");
   string leg_name=(leg==1 ? "SMALL" : "BIG");
   uint scope_hash=CTN_IdentityScopeHash(magic,symbol);
   string point_prefix=StringFormat("CTN.ID.P.%u.%I64u.%d",scope_hash,sequence,generation);
   string pair_prefix=StringFormat("CTN.ID.R.%u.%I64u.%d",scope_hash,sequence,generation);
   string operation_prefix=CTN_IdentityOperationPrefix(magic,symbol,sequence,generation,leg_code);

   if(!CTN_IdentityEnsureMarker(point_prefix+".v",(double)generation) ||
      !CTN_IdentityEnsureMarker(pair_prefix+".v",1.0))
      return false;

   ulong magic_high=(magic>>32);
   ulong magic_low=(magic & 0xFFFFFFFF);
   if(!CTN_IdentityEnsureMarker(operation_prefix+".v",1.0) ||
      !CTN_IdentityEnsureMarker(operation_prefix+".g",(double)generation) ||
      !CTN_IdentityEnsureMarker(operation_prefix+".l",(double)leg) ||
      !CTN_IdentityEnsureMarker(operation_prefix+".sh",(double)scope_hash) ||
      !CTN_IdentityEnsureMarker(operation_prefix+".mh",(double)magic_high) ||
      !CTN_IdentityEnsureMarker(operation_prefix+".ml",(double)magic_low) ||
      !CTN_IdentityWriteText(operation_prefix,"s",symbol) ||
      !CTN_IdentityWriteText(operation_prefix,"t",tag))
      return false;

   // ok публикуется последним: его отсутствие означает неполную запись.
   if(!CTN_IdentityEnsureMarker(operation_prefix+".ok",1.0))
      return false;

   point_id=StringFormat("%s/P%d",cycle_id,generation);
   pair_id=point_id+"/PAIR";
   operation_id=pair_id+"/"+leg_name;
   return true;
}

bool CTN_IdentityBindOrderTicket(const ulong magic,const string symbol,
                                 const int generation,const int leg,
                                 const string tag,const ulong ticket)
{
   if(ticket==0) return false;
   ulong sequence=0;
   string cycle_id;
   if(!CTN_IdentityReadActiveCycle(magic,symbol,sequence,cycle_id))
      return false;

   string leg_code=(leg==1 ? "S" : "B");
   string operation_prefix=CTN_IdentityOperationPrefix(magic,symbol,sequence,
                                                        generation,leg_code);
   string point_id,pair_id,operation_id,verified_cycle_id;
   if(!CTN_IdentityEnsureOperation(magic,symbol,generation,leg,tag,
                                   verified_cycle_id,point_id,pair_id,operation_id) ||
      verified_cycle_id!=cycle_id)
      return false;

   ulong ticket_high=(ticket>>32);
   ulong ticket_low=(ticket & 0xFFFFFFFF);
   string ticket_prefix=operation_prefix+".tk";
   if(GlobalVariableCheck(ticket_prefix))
   {
      if(GlobalVariableGet(ticket_prefix)!=1.0 ||
         !GlobalVariableCheck(operation_prefix+".th") ||
         !GlobalVariableCheck(operation_prefix+".tl") ||
         GlobalVariableGet(operation_prefix+".th")!=(double)ticket_high ||
         GlobalVariableGet(operation_prefix+".tl")!=(double)ticket_low)
         return false;
   }
   else
   {
      if(!CTN_IdentityWriteValue(operation_prefix+".th",(double)ticket_high) ||
         !CTN_IdentityWriteValue(operation_prefix+".tl",(double)ticket_low))
         return false;
      GlobalVariablesFlush();
      if(!CTN_IdentityEnsureMarker(ticket_prefix,1.0)) return false;
   }

   // Обратная привязка хранит полный Magic и исходный Symbol, а не только хеш.
   string ticket_text=StringFormat("%I64u",ticket);
   uint scope_hash=CTN_IdentityScopeHash(magic,symbol);
   // Ticket может повторно использоваться в другом тестовом запуске, на другом
   // счёте/символе или в следующем цикле. Поэтому обратная связь обязательно
   // ограничена scope + sequence + точным ticket, а не одним номером ticket.
   // Ticket может повторно использоваться тестером для другой логической
   // ноги в том же цикле (например, прежний SMALL/STOP и новый BIG/LIMIT).
   // Поэтому generation и leg включены в сам ключ обратной привязки.
   string reverse_prefix=StringFormat("CTN.ID.TR.%08X.%I64u.%d.%d.%s",
                                      scope_hash,sequence,generation,leg,ticket_text);
   string reverse_key=reverse_prefix+".v";
   string fields[4]={"h","q","g","l"};
   double values[4]={(double)scope_hash,(double)sequence,
                     (double)generation,(double)leg};
   if(GlobalVariableCheck(reverse_key))
   {
      for(int i=0;i<4;i++)
      {
         string key=reverse_prefix+"."+fields[i];
         if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=values[i])
            return false;
      }
      // Тестер может сохранить reverse mapping между прогонами, тогда как
      // запись операции восстанавливается заново. Если все поля mapping
      // совпали с текущими scope/sequence/generation/leg, а ticket операции
      // выше также совпал, это идемпотентное повторение, а не конфликт.
      // Любое несовпадение по-прежнему отклоняется.
   }
   else
   {
      for(int i=0;i<4;i++)
         if(!CTN_IdentityWriteValue(reverse_prefix+"."+fields[i],values[i]))
            return false;
   }

   if(!CTN_IdentityWriteValue(reverse_prefix+".mh",(double)(magic>>32)) ||
      !CTN_IdentityWriteValue(reverse_prefix+".ml",(double)(magic & 0xFFFFFFFF)) ||
      !CTN_IdentityWriteText(reverse_prefix,"s",symbol))
      return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(reverse_prefix+".mh") ||
      !GlobalVariableCheck(reverse_prefix+".ml") ||
      GlobalVariableGet(reverse_prefix+".mh")!=(double)(magic>>32) ||
      GlobalVariableGet(reverse_prefix+".ml")!=(double)(magic & 0xFFFFFFFF))
      return false;
   if(!CTN_IdentityEnsureMarker(reverse_key,1.0)) return false;
   return true;
}

bool CTN_IdentityEnsurePair(const ulong magic,const string symbol,
                            const int generation,const string small_tag,
                            const string big_tag,string &cycle_id,
                            string &point_id,string &pair_id,
                            string &small_operation_id,string &big_operation_id)
{
   string small_cycle,small_point,small_pair;
   string big_cycle,big_point,big_pair;
   if(!CTN_IdentityEnsureOperation(magic,symbol,generation,1,small_tag,
                                   small_cycle,small_point,small_pair,
                                   small_operation_id) ||
      !CTN_IdentityEnsureOperation(magic,symbol,generation,2,big_tag,
                                   big_cycle,big_point,big_pair,
                                   big_operation_id))
      return false;
   if(small_cycle!=big_cycle || small_point!=big_point ||
      small_pair!=big_pair || small_operation_id==big_operation_id)
      return false;
   cycle_id=small_cycle;
   point_id=small_point;
   pair_id=small_pair;
   return true;
}

#endif
