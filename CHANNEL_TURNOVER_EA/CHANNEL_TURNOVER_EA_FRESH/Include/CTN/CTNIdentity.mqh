#ifndef CTN_IDENTITY_MQH
#define CTN_IDENTITY_MQH

// Устойчивые идентификаторы T3–Tn. Счётчик хранится как целое <= 2^53-1,
// поэтому его значение точно представимо в double. Ticket хранится десятичной
// строкой в имени GV, а не преобразуется в double.
string CTN_IdentityScopePrefix(const ulong magic,const string symbol)
{
   return StringFormat("CTN.ID.S.%I64u.%s",magic,CTN_KeyFingerprint(symbol));
}

bool CTN_IdentityWriteValue(const string key,const double value)
{
   if(StringLen(key)>63 || !MathIsValidNumber(value)) return false;
   if(GlobalVariableCheck(key))
      return (GlobalVariableGet(key)==value);
   if(GlobalVariableSet(key,value)==0) return false;
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==value);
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
   if(!GlobalVariableCheck(counter_key))
   {
      if(GlobalVariableSet(counter_key,0.0)==0) return false;
      GlobalVariablesFlush();
   }

   ulong pending=0;
   if(GlobalVariableCheck(pending_key))
   {
      if(!CTN_IdentityReadInteger(pending_key,pending)) return false;
      double counter=GlobalVariableGet(counter_key);
      if(!MathIsValidNumber(counter) || counter<0.0 ||
         counter>9007199254740991.0 || counter!=MathFloor(counter))
         return false;
      if(counter==(double)(pending-1))
      {
         if(!GlobalVariableSetOnCondition(counter_key,(double)pending,counter))
            return false;
         GlobalVariablesFlush();
      }
      else if(counter!=(double)pending) return false;
      cycle_sequence=pending;
   }
   else
   {
      double counter=GlobalVariableGet(counter_key);
      if(!MathIsValidNumber(counter) || counter<0.0 ||
         counter>=9007199254740991.0 || counter!=MathFloor(counter))
         return false;
      ulong active_sequence=0;
      if(GlobalVariableCheck(CTN_IdentityActiveKey(magic,symbol)) &&
         (!CTN_IdentityReadInteger(CTN_IdentityActiveKey(magic,symbol),active_sequence) ||
          counter<(double)active_sequence))
         return false;
      ulong candidate=(ulong)counter+1;
      if(!CTN_IdentityWriteValue(pending_key,(double)candidate)) return false;
      GlobalVariablesFlush();
      if(!GlobalVariableCheck(pending_key) ||
         GlobalVariableGet(pending_key)!=(double)candidate)
         return false;
      if(!GlobalVariableSetOnCondition(counter_key,(double)candidate,counter))
         return false;
      GlobalVariablesFlush();
      cycle_sequence=candidate;
   }

   cycle_id=StringFormat("C%I64u.%s.%I64u",magic,
                         CTN_KeyFingerprint(symbol),cycle_sequence);
   return (cycle_sequence>0 && cycle_id!="");
}

// Cycle ID становится активным только после сохранения checkpoint T1_BUILDING.
// Pending-запись переживает аварийное завершение и повторно используется.
bool CTN_IdentityCommitCycle(const ulong magic,const string symbol,
                             const ulong cycle_sequence)
{
   if(cycle_sequence==0 || !CTN_IdentityEnsureScope(magic,symbol)) return false;
   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   ulong pending=0;
   if(GlobalVariableCheck(pending_key))
   {
      if(!CTN_IdentityReadInteger(pending_key,pending) ||
         pending!=cycle_sequence ||
         !GlobalVariableCheck(counter_key) ||
         GlobalVariableGet(counter_key)!=(double)cycle_sequence)
         return false;
   }
   else
   {
      ulong active=0;
      if(!CTN_IdentityReadInteger(active_key,active) || active!=cycle_sequence)
         return false;
      return true;
   }

   if(!CTN_IdentityWriteValue(active_key,(double)cycle_sequence)) return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(active_key) ||
      GlobalVariableGet(active_key)!=(double)cycle_sequence)
      return false;
   if(!GlobalVariableDel(pending_key)) return false;
   GlobalVariablesFlush();
   return !GlobalVariableCheck(pending_key);
}

bool CTN_IdentityRestoreCycle(const ulong magic,const string symbol,
                              const bool allow_legacy_migration,
                              ulong &cycle_sequence,string &cycle_id)
{
   cycle_sequence=0;
   cycle_id="";
   if(!CTN_IdentityEnsureScope(magic,symbol)) return false;

   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   if(GlobalVariableCheck(pending_key))
   {
      if(!CTN_IdentityReadInteger(pending_key,cycle_sequence) ||
         !CTN_IdentityCommitCycle(magic,symbol,cycle_sequence))
         return false;
   }
   else if(!CTN_IdentityReadInteger(active_key,cycle_sequence))
   {
      // Миграция старого checkpoint: ID присваивается уже существующему циклу,
      // старые Tag и торговые заявки не меняются и не создаются заново.
      if(!allow_legacy_migration ||
         !CTN_IdentityBeginCycle(magic,symbol,cycle_sequence,cycle_id) ||
         !CTN_IdentityCommitCycle(magic,symbol,cycle_sequence))
         return false;
   }
   if(!GlobalVariableCheck(CTN_IdentityCounterKey(magic,symbol)) ||
      GlobalVariableGet(CTN_IdentityCounterKey(magic,symbol))<(double)cycle_sequence)
      return false;

   if(cycle_sequence==0) return false;
   cycle_id=StringFormat("C%I64u.%s.%I64u",magic,
                         CTN_KeyFingerprint(symbol),cycle_sequence);
   return (cycle_id!="");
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
      GlobalVariableGet(counter_key)<(double)cycle_sequence)
      return false;
   cycle_id=StringFormat("C%I64u.%s.%I64u",magic,
                         CTN_KeyFingerprint(symbol),cycle_sequence);
   return (cycle_id!="");
}

uint CTN_IdentityScopeHash(const ulong magic,const string symbol)
{
   return CTN_KeyHash(StringFormat("%I64u|%s",magic,symbol));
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
   string cycle_id,point_id,pair_id,operation_id;
   if(!CTN_IdentityEnsureOperation(magic,symbol,generation,leg,tag,
                                   cycle_id,point_id,pair_id,operation_id))
      return false;

   ulong sequence=0;
   if(!CTN_IdentityReadActiveCycle(magic,symbol,sequence,cycle_id)) return false;
   string leg_code=(leg==1 ? "S" : "B");
   string operation_prefix=CTN_IdentityOperationPrefix(magic,symbol,sequence,
                                                        generation,leg_code);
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

   // Обратная запись обнаруживает попытку связать один Ticket с другой операцией.
   string ticket_text=StringFormat("%I64u",ticket);
   string reverse_prefix="CTN.ID.TR."+ticket_text;
   uint scope_hash=CTN_IdentityScopeHash(magic,symbol);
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
   }
   else
   {
      for(int i=0;i<4;i++)
         if(!CTN_IdentityWriteValue(reverse_prefix+"."+fields[i],values[i]))
            return false;
      GlobalVariablesFlush();
      if(!CTN_IdentityEnsureMarker(reverse_key,1.0)) return false;
   }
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
