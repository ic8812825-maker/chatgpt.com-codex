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
                                  ulong &cycle_sequence,string &cycle_id)
{
   cycle_sequence=0;
   cycle_id="";
   if(!CTN_IdentityEnsureScope(magic,symbol))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=ENSURE_SCOPE_FAILED magic=%I64u symbol='%s'",
                  magic,symbol);
      return false;
   }
   string pending_key=CTN_IdentityPendingKey(magic,symbol);
   if(GlobalVariableCheck(pending_key))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=PENDING_CYCLE_MARKER_EXISTS key='%s' value=%.16f",
                  pending_key,GlobalVariableGet(pending_key));
      return false;
   }
   string active_key=CTN_IdentityActiveKey(magic,symbol);
   if(!CTN_IdentityReadInteger(active_key,cycle_sequence))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=ACTIVE_SEQUENCE_UNREADABLE key='%s'",
                  active_key);
      return false;
   }
   string counter_key=CTN_IdentityCounterKey(magic,symbol);
   if(!GlobalVariableCheck(counter_key))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=COUNTER_KEY_MISSING key='%s' active_sequence=%I64u",
                  counter_key,cycle_sequence);
      return false;
   }
   double counter_value=GlobalVariableGet(counter_key);
   if(counter_value!=(double)cycle_sequence)
   {
      PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=COUNTER_SEQUENCE_MISMATCH key='%s' counter=%.16f active=%I64u",
                  counter_key,counter_value,cycle_sequence);
      return false;
   }
   if(!CTN_IdentityValidateCommittedMarker(magic,symbol,cycle_sequence))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=COMMITTED_MARKER_INVALID magic=%I64u symbol='%s' sequence=%I64u",
                  magic,symbol,cycle_sequence);
      return false;
   }
   cycle_id=StringFormat("C%I64u.%s.%I64u",magic,
                         CTN_KeyFingerprint(symbol),cycle_sequence);
   if(cycle_id=="")
   {
      PrintFormat("IDENTITY DIAG FAIL stage=ReadActiveCycle reason=EMPTY_CYCLE_ID magic=%I64u symbol='%s' sequence=%I64u",
                  magic,symbol,cycle_sequence);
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
   if(length>31 || StringLen(length_key)>63)
   {
      PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=LENGTH_LIMIT prefix='%s' field='%s' value_length=%d length_key_length=%d",
                  prefix,field,length,StringLen(length_key));
      return false;
   }
   if(GlobalVariableCheck(length_key))
   {
      double stored_length=GlobalVariableGet(length_key);
      if(stored_length!=(double)length)
      {
         PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=EXISTING_LENGTH_MISMATCH key='%s' stored=%.16f expected=%d value='%s'",
                     length_key,stored_length,length,value);
         return false;
      }
      for(int i=0;i<length;i++)
      {
         string key=prefix+"."+field+StringFormat("%d",i);
         if(!GlobalVariableCheck(key))
         {
            PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=CHAR_KEY_MISSING key='%s' index=%d value='%s'",
                        key,i,value);
            return false;
         }
         double stored_char=GlobalVariableGet(key);
         ushort expected_char=StringGetCharacter(value,i);
         if(stored_char!=(double)expected_char)
         {
            PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=CHAR_MISMATCH key='%s' index=%d stored=%.16f expected_code=%u value='%s'",
                        key,i,stored_char,(uint)expected_char,value);
            return false;
         }
      }
      return true;
   }
   for(int i=0;i<length;i++)
   {
      string key=prefix+"."+field+StringFormat("%d",i);
      ushort character=StringGetCharacter(value,i);
      if(!CTN_IdentityWriteValue(key,(double)character))
      {
         PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=CHAR_WRITE_FAILED key='%s' index=%d code=%u value='%s'",
                     key,i,(uint)character,value);
         return false;
      }
   }
   GlobalVariablesFlush();
   if(!CTN_IdentityWriteValue(length_key,(double)length))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=LENGTH_WRITE_FAILED key='%s' length=%d",
                  length_key,length);
      return false;
   }
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(length_key))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=LENGTH_KEY_MISSING_AFTER_WRITE key='%s'",
                  length_key);
      return false;
   }
   double confirmed_length=GlobalVariableGet(length_key);
   if(confirmed_length!=(double)length)
   {
      PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=LENGTH_READBACK_MISMATCH key='%s' stored=%.16f expected=%d",
                  length_key,confirmed_length,length);
      return false;
   }
   for(int i=0;i<length;i++)
   {
      string key=prefix+"."+field+StringFormat("%d",i);
      if(!GlobalVariableCheck(key))
      {
         PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=CHAR_KEY_MISSING_AFTER_WRITE key='%s' index=%d",
                     key,i);
         return false;
      }
      double stored_char=GlobalVariableGet(key);
      ushort expected_char=StringGetCharacter(value,i);
      if(stored_char!=(double)expected_char)
      {
         PrintFormat("IDENTITY DIAG FAIL stage=WriteText reason=CHAR_READBACK_MISMATCH key='%s' index=%d stored=%.16f expected_code=%u",
                     key,i,stored_char,(uint)expected_char);
         return false;
      }
   }
   return true;
}

bool CTN_IdentityEnsureMarker(const string key,const double value)
{
   if(!CTN_IdentityWriteValue(key,value))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureMarker reason=WRITE_VALUE_FAILED key='%s' expected=%.16f",
                  key,value);
      return false;
   }
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(key))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureMarker reason=MARKER_MISSING_AFTER_FLUSH key='%s' expected=%.16f",
                  key,value);
      return false;
   }
   double stored=GlobalVariableGet(key);
   if(stored!=value)
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureMarker reason=MARKER_VALUE_MISMATCH key='%s' stored=%.16f expected=%.16f",
                  key,stored,value);
      return false;
   }
   return true;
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
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=GENERATION_BELOW_3 generation=%d leg=%d tag='%s'",
                  generation,leg,tag);
      return false;
   }
   if(leg!=1 && leg!=2)
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=INVALID_LEG leg=%d expected=1_SMALL_or_2_BIG generation=%d tag='%s'",
                  leg,generation,tag);
      return false;
   }
   if(tag=="")
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=EMPTY_TAG generation=%d leg=%d",
                  generation,leg);
      return false;
   }
   ulong sequence=0;
   if(!CTN_IdentityReadActiveCycle(magic,symbol,sequence,cycle_id))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=READ_ACTIVE_CYCLE_FAILED magic=%I64u symbol='%s' generation=%d leg=%d tag='%s'",
                  magic,symbol,generation,leg,tag);
      return false;
   }
   string leg_code=(leg==1 ? "S" : "B");
   string leg_name=(leg==1 ? "SMALL" : "BIG");
   uint scope_hash=CTN_IdentityScopeHash(magic,symbol);
   string point_prefix=StringFormat("CTN.ID.P.%u.%I64u.%d",scope_hash,sequence,generation);
   string pair_prefix=StringFormat("CTN.ID.R.%u.%I64u.%d",scope_hash,sequence,generation);
   string operation_prefix=CTN_IdentityOperationPrefix(magic,symbol,sequence,generation,leg_code);
   if(!CTN_IdentityEnsureMarker(point_prefix+".v",(double)generation))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=POINT_MARKER_FAILED key='%s' generation=%d",
                  point_prefix+".v",generation);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(pair_prefix+".v",1.0))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=PAIR_MARKER_FAILED key='%s'",
                  pair_prefix+".v");
      return false;
   }
   ulong magic_high=(magic>>32);
   ulong magic_low=(magic & 0xFFFFFFFF);
   if(!CTN_IdentityEnsureMarker(operation_prefix+".v",1.0))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=OPERATION_VERSION_FAILED key='%s'",
                  operation_prefix+".v");
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".g",(double)generation))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=GENERATION_MARKER_FAILED key='%s' expected=%d",
                  operation_prefix+".g",generation);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".l",(double)leg))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=LEG_MARKER_FAILED key='%s' expected=%d",
                  operation_prefix+".l",leg);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".sh",(double)scope_hash))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=SCOPE_HASH_MARKER_FAILED key='%s' expected=%u",
                  operation_prefix+".sh",scope_hash);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".mh",(double)magic_high))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=MAGIC_HIGH_MARKER_FAILED key='%s'",
                  operation_prefix+".mh");
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".ml",(double)magic_low))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=MAGIC_LOW_MARKER_FAILED key='%s'",
                  operation_prefix+".ml");
      return false;
   }
   if(!CTN_IdentityWriteText(operation_prefix,"s",symbol))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=SYMBOL_TEXT_FAILED prefix='%s' symbol='%s'",
                  operation_prefix,symbol);
      return false;
   }
   if(!CTN_IdentityWriteText(operation_prefix,"t",tag))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=TAG_TEXT_FAILED prefix='%s' tag='%s'",
                  operation_prefix,tag);
      return false;
   }
   if(!CTN_IdentityEnsureMarker(operation_prefix+".ok",1.0))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=EnsureOperation reason=OPERATION_COMMIT_MARKER_FAILED key='%s'",
                  operation_prefix+".ok");
      return false;
   }
   point_id=StringFormat("%s/P%d",cycle_id,generation);
   pair_id=point_id+"/PAIR";
   operation_id=pair_id+"/"+leg_name;
   PrintFormat("IDENTITY DIAG OK stage=EnsureOperation cycle='%s' sequence=%I64u generation=%d leg=%s tag='%s' operation_id='%s'",
               cycle_id,sequence,generation,leg_name,tag,operation_id);
   return true;
}

bool CTN_IdentityBindOrderTicket(const ulong magic,const string symbol,
                                 const int generation,const int leg,
                                 const string tag,const ulong ticket)
{
   string leg_name=(leg==1 ? "SMALL/STOP" : (leg==2 ? "BIG/LIMIT" : "INVALID"));
   PrintFormat("IDENTITY DIAG BEGIN stage=BindOrderTicket magic=%I64u symbol='%s' generation=%d leg=%d(%s) tag='%s' ticket=%I64u",
               magic,symbol,generation,leg,leg_name,tag,ticket);
   if(ticket==0)
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=ZERO_TICKET generation=%d leg=%s tag='%s'",
                  generation,leg_name,tag);
      return false;
   }
   ulong sequence=0;
   string cycle_id;
   if(!CTN_IdentityReadActiveCycle(magic,symbol,sequence,cycle_id))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=READ_ACTIVE_CYCLE_FAILED magic=%I64u symbol='%s' generation=%d leg=%s ticket=%I64u",
                  magic,symbol,generation,leg_name,ticket);
      return false;
   }
   string leg_code=(leg==1 ? "S" : "B");
   string operation_prefix=CTN_IdentityOperationPrefix(magic,symbol,sequence,
                                                        generation,leg_code);
   string point_id,pair_id,operation_id,verified_cycle_id;
   if(!CTN_IdentityEnsureOperation(magic,symbol,generation,leg,tag,
                                   verified_cycle_id,point_id,pair_id,operation_id))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=ENSURE_OPERATION_FAILED sequence=%I64u generation=%d leg=%s tag='%s' operation_prefix='%s'",
                  sequence,generation,leg_name,tag,operation_prefix);
      return false;
   }
   if(verified_cycle_id!=cycle_id)
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=CYCLE_ID_MISMATCH active='%s' operation='%s' sequence=%I64u generation=%d leg=%s",
                  cycle_id,verified_cycle_id,sequence,generation,leg_name);
      return false;
   }
   ulong ticket_high=(ticket>>32);
   ulong ticket_low=(ticket & 0xFFFFFFFF);
   string ticket_prefix=operation_prefix+".tk";
   bool operation_ticket_exists=GlobalVariableCheck(ticket_prefix);
   if(operation_ticket_exists)
   {
      double marker=GlobalVariableGet(ticket_prefix);
      if(marker!=1.0)
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_MARKER_MISMATCH key='%s' stored=%.16f expected=1",
                     ticket_prefix,marker);
         return false;
      }
      string high_key=operation_prefix+".th";
      string low_key=operation_prefix+".tl";
      if(!GlobalVariableCheck(high_key))
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_HIGH_MISSING key='%s' ticket=%I64u",
                     high_key,ticket);
         return false;
      }
      if(!GlobalVariableCheck(low_key))
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_LOW_MISSING key='%s' ticket=%I64u",
                     low_key,ticket);
         return false;
      }
      double stored_high=GlobalVariableGet(high_key);
      double stored_low=GlobalVariableGet(low_key);
      if(stored_high!=(double)ticket_high || stored_low!=(double)ticket_low)
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=OPERATION_TICKET_CONFLICT ticket=%I64u stored_high=%.0f expected_high=%.0f stored_low=%.0f expected_low=%.0f generation=%d leg=%s",
                     ticket,stored_high,(double)ticket_high,stored_low,(double)ticket_low,generation,leg_name);
         return false;
      }
   }
   else
   {
      if(!CTN_IdentityWriteValue(operation_prefix+".th",(double)ticket_high))
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_TICKET_HIGH_FAILED key='%s' value=%.0f",
                     operation_prefix+".th",(double)ticket_high);
         return false;
      }
      if(!CTN_IdentityWriteValue(operation_prefix+".tl",(double)ticket_low))
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_TICKET_LOW_FAILED key='%s' value=%.0f",
                     operation_prefix+".tl",(double)ticket_low);
         return false;
      }
      GlobalVariablesFlush();
      if(!CTN_IdentityEnsureMarker(ticket_prefix,1.0))
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=CREATE_OPERATION_TICKET_MARKER_FAILED key='%s'",
                     ticket_prefix);
         return false;
      }
   }
   string ticket_text=StringFormat("%I64u",ticket);
   uint scope_hash=CTN_IdentityScopeHash(magic,symbol);
   string reverse_prefix=StringFormat("CTN.ID.TR.%08X.%I64u.%d.%d.%s",
                                      scope_hash,sequence,generation,leg,ticket_text);
   string reverse_key=reverse_prefix+".v";
   string fields[4]={"h","q","g","l"};
   double values[4]={(double)scope_hash,(double)sequence,
                     (double)generation,(double)leg};
   if(GlobalVariableCheck(reverse_key))
   {
      double reverse_marker=GlobalVariableGet(reverse_key);
      if(reverse_marker!=1.0)
      {
         PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MARKER_MISMATCH key='%s' stored=%.16f expected=1",
                     reverse_key,reverse_marker);
         return false;
      }
      for(int i=0;i<4;i++)
      {
         string key=reverse_prefix+"."+fields[i];
         if(!GlobalVariableCheck(key))
         {
            PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_FIELD_MISSING field=%s key='%s' index=%d",
                        fields[i],key,i);
            return false;
         }
         double stored=GlobalVariableGet(key);
         if(stored!=values[i])
         {
            PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_FIELD_MISMATCH field=%s key='%s' stored=%.16f expected=%.16f index=%d",
                        fields[i],key,stored,values[i],i);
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
            PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_FIELD_FAILED field=%s key='%s' value=%.16f index=%d",
                        fields[i],key,values[i],i);
            return false;
         }
      }
   }
   if(!CTN_IdentityWriteValue(reverse_prefix+".mh",(double)(magic>>32)))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_MAGIC_HIGH_FAILED key='%s'",
                  reverse_prefix+".mh");
      return false;
   }
   if(!CTN_IdentityWriteValue(reverse_prefix+".ml",(double)(magic & 0xFFFFFFFF)))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_MAGIC_LOW_FAILED key='%s'",
                  reverse_prefix+".ml");
      return false;
   }
   if(!CTN_IdentityWriteText(reverse_prefix,"s",symbol))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=WRITE_REVERSE_SYMBOL_FAILED prefix='%s' symbol='%s'",
                  reverse_prefix,symbol);
      return false;
   }
   GlobalVariablesFlush();
   string magic_high_key=reverse_prefix+".mh";
   string magic_low_key=reverse_prefix+".ml";
   if(!GlobalVariableCheck(magic_high_key))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_HIGH_MISSING key='%s'",
                  magic_high_key);
      return false;
   }
   if(!GlobalVariableCheck(magic_low_key))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_LOW_MISSING key='%s'",
                  magic_low_key);
      return false;
   }
   double stored_magic_high=GlobalVariableGet(magic_high_key);
   double stored_magic_low=GlobalVariableGet(magic_low_key);
   if(stored_magic_high!=(double)(magic>>32))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_HIGH_MISMATCH key='%s' stored=%.16f expected=%.16f",
                  magic_high_key,stored_magic_high,(double)(magic>>32));
      return false;
   }
   if(stored_magic_low!=(double)(magic & 0xFFFFFFFF))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_MAGIC_LOW_MISMATCH key='%s' stored=%.16f expected=%.16f",
                  magic_low_key,stored_magic_low,(double)(magic & 0xFFFFFFFF));
      return false;
   }
   if(!CTN_IdentityEnsureMarker(reverse_key,1.0))
   {
      PrintFormat("IDENTITY DIAG FAIL stage=BindOrderTicket reason=REVERSE_COMMIT_MARKER_FAILED key='%s'",
                  reverse_key);
      return false;
   }
   PrintFormat("IDENTITY DIAG OK stage=BindOrderTicket cycle='%s' sequence=%I64u generation=%d leg=%s tag='%s' ticket=%I64u operation_id='%s' reverse_key='%s'",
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
