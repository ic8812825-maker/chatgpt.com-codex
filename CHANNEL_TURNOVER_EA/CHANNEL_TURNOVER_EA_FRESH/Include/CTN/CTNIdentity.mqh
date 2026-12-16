#ifndef CTN_IDENTITY_MQH
#define CTN_IDENTITY_MQH

#include "CTNMarket.mqh"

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
   const int key_length=StringLen(key);
   if(key_length>63)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY STORAGE FAIL stage=WriteValue reason=KEY_TOO_LONG key='%s' key_length=%d max_length=63 value=%.16f",
                  key,key_length,value);
      return false;
   }
   if(!MathIsValidNumber(value))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY STORAGE FAIL stage=WriteValue reason=INVALID_NUMBER key='%s' value=%.16f",
                  key,value);
      return false;
   }

   ResetLastError();
   bool exists=GlobalVariableCheck(key);

   if(exists)
   {
      ResetLastError();
      double stored=GlobalVariableGet(key);
      int get_error=GetLastError();
      if(get_error!=0)
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY STORAGE FAIL stage=WriteValue reason=READ_EXISTING_FAILED key='%s' key_length=%d stored=%.16f expected=%.16f terminal_error=%d terminal_description='%s'",
                     key,key_length,stored,value,get_error,CTN_ErrorDescription(get_error));
         return false;
      }
      if(stored!=value)
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY STORAGE FAIL stage=WriteValue reason=IMMUTABLE_VALUE_CONFLICT key='%s' key_length=%d stored=%.16f expected=%.16f difference=%.16f",
                     key,key_length,stored,value,stored-value);
         return false;
      }
      return true;
   }
   ResetLastError();
   datetime modified=GlobalVariableSet(key,value);
   int set_error=GetLastError();
   if(modified==0)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY STORAGE FAIL stage=WriteValue reason=GLOBAL_VARIABLE_SET_FAILED key='%s' key_length=%d value=%.16f set_result=%I64d terminal_error=%d terminal_description='%s' variables_total=%d",
                  key,key_length,value,(long)modified,set_error,CTN_ErrorDescription(set_error),GlobalVariablesTotal());
      return false;
   }

   ResetLastError();
   bool confirmed=GlobalVariableCheck(key);
   int verify_check_error=GetLastError();
   if(!confirmed)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY STORAGE FAIL stage=WriteValue reason=VERIFY_KEY_MISSING key='%s' key_length=%d expected=%.16f set_result=%I64d terminal_error=%d terminal_description='%s' verify_error=%d verify_description='%s'",
                  key,key_length,value,(long)modified,set_error,CTN_ErrorDescription(set_error),
                  verify_check_error,CTN_ErrorDescription(verify_check_error));
      return false;
   }
   ResetLastError();
   double actual=GlobalVariableGet(key);
   int verify_get_error=GetLastError();
   if(verify_get_error!=0 || actual!=value)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY STORAGE FAIL stage=WriteValue reason=VERIFY_VALUE_MISMATCH key='%s' key_length=%d actual=%.16f expected=%.16f get_error=%d get_description='%s'",
                  key,key_length,actual,value,verify_get_error,CTN_ErrorDescription(verify_get_error));
      return false;
   }
   return true;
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
   if(!CTN_IdentityEnsureScope(magic,symbol))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=ENSURE_SCOPE_FAILED magic=%I64u symbol='%s'",magic,symbol);
      return false;
   }
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   if(GlobalVariableCheck(pending_key))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=PENDING_CYCLE_MARKER_EXISTS key='%s' value=%.16f",pending_key,GlobalVariableGet(pending_key));
      return false;
   }
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   if(!CTN_IdentityReadInteger(active_key,cycle_sequence))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=ACTIVE_SEQUENCE_UNREADABLE key='%s'",active_key);
      return false;
   }
   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   if(!GlobalVariableCheck(counter_key))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=COUNTER_KEY_MISSING key='%s' active_sequence=%I64u",counter_key,cycle_sequence);
      return false;
   }
   double counter_value=GlobalVariableGet(counter_key);
   if(counter_value!=(double)cycle_sequence)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=COUNTER_SEQUENCE_MISMATCH key='%s' counter=%.16f active=%I64u",counter_key,counter_value,cycle_sequence);
      return false;
   }
   if(!CTN_IdentityValidateCommittedMarker(magic,symbol,cycle_sequence))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=COMMITTED_MARKER_INVALID magic=%I64u symbol='%s' sequence=%I64u",magic,symbol,cycle_sequence);
      return false;
   }
   cycle_id=StringFormat("C%I64u.%s.%I64u",magic,CTN_KeyFingerprint(symbol),cycle_sequence);
   if(cycle_id=="")
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=EMPTY_CYCLE_ID magic=%I64u symbol='%s' sequence=%I64u",magic,symbol,cycle_sequence);
      return false;
   }
   return true;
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
   if(generation<3)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=GENERATION_BELOW_3 generation=%d leg=%d tag='%s'",generation,leg,tag);
      return false;
   }
   if(leg!=1 && leg!=2)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=INVALID_LEG leg=%d generation=%d tag='%s'",leg,generation,tag);
      return false;
   }
   if(tag=="")
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=EMPTY_TAG generation=%d leg=%d",generation,leg);
      return false;
   }
   ulong sequence=0;
   if(!CTN_IdentityReadActiveCycle(magic,symbol,sequence,cycle_id))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=READ_ACTIVE_CYCLE_FAILED magic=%I64u symbol='%s' generation=%d leg=%d tag='%s'",magic,symbol,generation,leg,tag);
      return false;
   }
   string leg_code=(leg==1 ? "S" : "B");
   string leg_name=(leg==1 ? "SMALL/STOP" : "BIG/LIMIT");
   uint scope_hash=CTN_IdentityScopeHash(magic,symbol);
   string point_prefix=StringFormat("CTN.ID.P.%u.%I64u.%d",scope_hash,sequence,generation);
   string pair_prefix=StringFormat("CTN.ID.R.%u.%I64u.%d",scope_hash,sequence,generation);
   string operation_prefix=CTN_IdentityOperationPrefix(magic,symbol,sequence,generation,leg_code);
   if(!CTN_IdentityEnsureMarker(point_prefix+".v",(double)generation))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=POINT_MARKER_FAILED key='%s' expected=%d",point_prefix+".v",generation);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(pair_prefix+".v",1.0))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=PAIR_MARKER_FAILED key='%s'",pair_prefix+".v");
      return false;
   }
   ulong magic_high=(magic>>32),magic_low=(magic & 0xFFFFFFFF);
   if(!CTN_IdentityEnsureMarker(operation_prefix+".v",1.0))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=OPERATION_VERSION_FAILED key='%s'",operation_prefix+".v");
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".g",(double)generation))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=GENERATION_MARKER_FAILED key='%s' expected=%d",operation_prefix+".g",generation);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".l",(double)leg))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=LEG_MARKER_FAILED key='%s' expected=%d",operation_prefix+".l",leg);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".sh",(double)scope_hash))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=SCOPE_HASH_MARKER_FAILED key='%s' expected=%u",operation_prefix+".sh",scope_hash);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".mh",(double)magic_high))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=MAGIC_HIGH_MARKER_FAILED key='%s'",operation_prefix+".mh");
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".ml",(double)magic_low))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=MAGIC_LOW_MARKER_FAILED key='%s'",operation_prefix+".ml");
      return false;
   }
   if(!CTN_IdentityWriteText(operation_prefix,"s",symbol))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=SYMBOL_TEXT_FAILED prefix='%s' symbol='%s'",operation_prefix,symbol);
      return false;
   }
   if(!CTN_IdentityWriteText(operation_prefix,"t",tag))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=TAG_TEXT_FAILED prefix='%s' tag='%s'",operation_prefix,tag);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".ok",1.0))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=OPERATION_COMMIT_MARKER_FAILED key='%s'",operation_prefix+".ok");
      return false;
   }
   point_id=StringFormat("%s/P%d",cycle_id,generation);
   pair_id=point_id+"/PAIR";
   operation_id=pair_id+(leg==1 ? "/SMALL" : "/BIG");
   if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG OK stage=EnsureOperation cycle='%s' sequence=%I64u generation=%d leg=%s tag='%s' operation_id='%s'",
               cycle_id,sequence,generation,leg_name,tag,operation_id);
   return true;
}

bool CTN_IdentityBindOrderTicket(const ulong magic,const string symbol,
                                 const int generation,const int leg,
                                 const string tag,const ulong ticket)
{
   string leg_name=(leg==1 ? "SMALL/STOP" : (leg==2 ? "BIG/LIMIT" : "INVALID"));
   if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG BEGIN stage=BindOrderTicket magic=%I64u symbol='%s' generation=%d leg=%d(%s) tag='%s' ticket=%I64u",
               magic,symbol,generation,leg,leg_name,tag,ticket);
   if(ticket==0)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=ZERO_TICKET generation=%d leg=%s tag='%s'",generation,leg_name,tag);
      return false;
   }
   ulong sequence=0;
   string cycle_id;
   if(!CTN_IdentityReadActiveCycle(magic,symbol,sequence,cycle_id))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=READ_ACTIVE_CYCLE_FAILED magic=%I64u symbol='%s' generation=%d leg=%s ticket=%I64u",magic,symbol,generation,leg_name,ticket);
      return false;
   }
   string leg_code=(leg==1 ? "S" : "B");
   string operation_prefix=CTN_IdentityOperationPrefix(magic,symbol,sequence,generation,leg_code);
   string point_id,pair_id,operation_id,verified_cycle_id;
   if(!CTN_IdentityEnsureOperation(magic,symbol,generation,leg,tag,verified_cycle_id,point_id,pair_id,operation_id))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=ENSURE_OPERATION_FAILED sequence=%I64u generation=%d leg=%s tag='%s' operation_prefix='%s'",sequence,generation,leg_name,tag,operation_prefix);
      return false;
   }
   if(verified_cycle_id!=cycle_id)
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=CYCLE_ID_MISMATCH active='%s' operation='%s' sequence=%I64u generation=%d leg=%s",cycle_id,verified_cycle_id,sequence,generation,leg_name);
      return false;
   }
   ulong ticket_high=(ticket>>32),ticket_low=(ticket & 0xFFFFFFFF);
   string ticket_prefix=operation_prefix+".tk";
   if(GlobalVariableCheck(ticket_prefix))
   {
      double marker=GlobalVariableGet(ticket_prefix);
      if(marker!=1.0)
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_MARKER_MISMATCH key='%s' stored=%.16f expected=1",ticket_prefix,marker);
         return false;
      }
      string high_key=operation_prefix+".th",low_key=operation_prefix+".tlo";
      if(!GlobalVariableCheck(high_key))
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_HIGH_MISSING key='%s' ticket=%I64u",high_key,ticket);
         return false;
      }
      if(!GlobalVariableCheck(low_key))
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_LOW_MISSING key='%s' ticket=%I64u",low_key,ticket);
         return false;
      }
      double stored_high=GlobalVariableGet(high_key),stored_low=GlobalVariableGet(low_key);
      if(stored_high!=(double)ticket_high || stored_low!=(double)ticket_low)
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_CONFLICT ticket=%I64u stored_high=%.0f expected_high=%.0f stored_low=%.0f expected_low=%.0f generation=%d leg=%s",
                     ticket,stored_high,(double)ticket_high,stored_low,(double)ticket_low,generation,leg_name);
         return false;
      }
   }
   else
   {
      if(!CTN_IdentityWriteValue(operation_prefix+".th",(double)ticket_high))
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_TICKET_HIGH_FAILED key='%s' value=%.0f",operation_prefix+".th",(double)ticket_high);
         return false;
      }
      if(!CTN_IdentityWriteValue(operation_prefix+".tlo",(double)ticket_low))
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_TICKET_LOW_FAILED key='%s' value=%.0f",operation_prefix+".tlo",(double)ticket_low);
         return false;
      }
      GlobalVariablesFlush();
      if(!CTN_IdentityEnsureMarker(ticket_prefix,1.0))
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=CREATE_OPERATION_TICKET_MARKER_FAILED key='%s'",ticket_prefix);
         return false;
      }
   }
   string ticket_text=StringFormat("%I64u",ticket);
   uint scope_hash=CTN_IdentityScopeHash(magic,symbol);
   string reverse_prefix=StringFormat("CTN.ID.TR.%08X.%I64u.%d.%d.%s",scope_hash,sequence,generation,leg,ticket_text);
   string reverse_key=reverse_prefix+".v";
   string fields[4]={"h","q","g","l"};
   double values[4]={(double)scope_hash,(double)sequence,(double)generation,(double)leg};
   if(GlobalVariableCheck(reverse_key))
   {
      double marker=GlobalVariableGet(reverse_key);
      if(marker!=1.0)
      {
         if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MARKER_MISMATCH key='%s' stored=%.16f expected=1",reverse_key,marker);
         return false;
      }
      for(int i=0;i<4;i++)
      {
         string key=reverse_prefix+"."+fields[i];
         if(!GlobalVariableCheck(key))
         {
            if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_FIELD_MISSING field=%s key='%s' index=%d",fields[i],key,i);
            return false;
         }
         double stored=GlobalVariableGet(key);
         if(stored!=values[i])
         {
            if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_FIELD_MISMATCH field=%s key='%s' stored=%.16f expected=%.16f index=%d",fields[i],key,stored,values[i],i);
            return false;
         }
      }
   }
   else
   {
      for(int i=0;i<4;i++)
      {
         string key=reverse_prefix+"."+fields[i];
         if(!CTN_IdentityWriteValue(key,values[i]))
         {
            if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_FIELD_FAILED field=%s key='%s' value=%.16f index=%d",fields[i],key,values[i],i);
            return false;
         }
      }
   }
   if(!CTN_IdentityWriteValue(reverse_prefix+".mh",(double)(magic>>32)))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_MAGIC_HIGH_FAILED key='%s'",reverse_prefix+".mh");
      return false;
   }
   if(!CTN_IdentityWriteValue(reverse_prefix+".ml",(double)(magic & 0xFFFFFFFF)))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_MAGIC_LOW_FAILED key='%s'",reverse_prefix+".ml");
      return false;
   }
   if(!CTN_IdentityWriteText(reverse_prefix,"s",symbol))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_SYMBOL_FAILED prefix='%s' symbol='%s'",reverse_prefix,symbol);
      return false;
   }
   GlobalVariablesFlush();
   string magic_high_key=reverse_prefix+".mh",magic_low_key=reverse_prefix+".ml";
   if(!GlobalVariableCheck(magic_high_key))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_HIGH_MISSING key='%s'",magic_high_key);
      return false;
   }
   if(!GlobalVariableCheck(magic_low_key))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_LOW_MISSING key='%s'",magic_low_key);
      return false;
   }
   double stored_magic_high=GlobalVariableGet(magic_high_key),stored_magic_low=GlobalVariableGet(magic_low_key);
   if(stored_magic_high!=(double)(magic>>32))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_HIGH_MISMATCH key='%s' stored=%.16f expected=%.16f",magic_high_key,stored_magic_high,(double)(magic>>32));
      return false;
   }
   if(stored_magic_low!=(double)(magic & 0xFFFFFFFF))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_LOW_MISMATCH key='%s' stored=%.16f expected=%.16f",magic_low_key,stored_magic_low,(double)(magic & 0xFFFFFFFF));
      return false;
   }
   if(!CTN_IdentityEnsureMarker(reverse_key,1.0))
   {
      if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_COMMIT_MARKER_FAILED key='%s'",reverse_key);
      return false;
   }
   if(CTN_VERBOSE_DIAGNOSTICS) PrintFormat("IDENTITY DIAG OK stage=BindOrderTicket cycle='%s' sequence=%I64u generation=%d leg=%s tag='%s' ticket=%I64u operation_id='%s' reverse_key='%s'",
               cycle_id,sequence,generation,leg_name,tag,ticket,operation_id,reverse_prefix);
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
