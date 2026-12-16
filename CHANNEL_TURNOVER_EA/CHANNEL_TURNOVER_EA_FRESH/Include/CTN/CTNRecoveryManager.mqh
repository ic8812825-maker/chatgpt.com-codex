#ifndef CTN_RECOVERY_MANAGER_MQH
#define CTN_RECOVERY_MANAGER_MQH

#include "CTNMarket.mqh"

#include "CTNIdentity.mqh"

// Локальное устойчивое хранилище восстановления и append-only журнал.
// В тестере файлы хранятся в локальной папке конкретного агента, чтобы
// параллельные тесты не конфликтовали через общий FILE_COMMON. На графике
// используется общая папка терминалов.
// Никакие торговые действия этот модуль самостоятельно не выполняет.

struct CTN_RECOVERY_SNAPSHOT
{
   bool   present;
   bool   valid;
   long   login;
   string server;
   string symbol;
   ulong  magic;
   ulong  cycle_id;
   ulong  checkpoint_sequence;
   int    state;
   int    direction;
   double t1;
   int    generation;
   double previous_point;
   double latest_point;
   double target_point;
};

CTN_RECOVERY_SNAPSHOT g_ctn_recovery_snapshot;
string g_ctn_recovery_state_file="";
string g_ctn_recovery_state_temp="";
string g_ctn_recovery_log_file="";
string g_ctn_recovery_log_temp="";
string g_ctn_recovery_symbol="";
ulong  g_ctn_recovery_magic=0;
bool g_ctn_recovery_storage_ready=false;
bool g_ctn_recovery_storage_corrupt=false;
bool g_ctn_recovery_log_failed=false;

int CTN_StorageLocationFlag()
{
   // FILE_COMMON разделяется всеми тестовыми агентами и терминалами.
   // В тестере каждому агенту нужен собственный sandbox для recovery-файлов.
   return ((bool)MQLInfoInteger(MQL_TESTER) ? 0 : FILE_COMMON);
}

uint CTN_RecoveryHash(const string value)
{
   uint hash=2166136261;
   for(int i=0;i<StringLen(value);i++)
      hash=(hash^(uint)StringGetCharacter(value,i))*16777619;
   return hash;
}

string CTN_RecoveryIdentityText(const ulong magic,const string symbol)
{
   return StringFormat("%I64d|%s|%s|%I64u",
                       AccountInfoInteger(ACCOUNT_LOGIN),
                       AccountInfoString(ACCOUNT_SERVER),symbol,magic);
}

string CTN_RecoveryField(const string &body,const string key)
{
   string lines[];
   int count=StringSplit(body,StringGetCharacter("\n",0),lines);
   string prefix=key+"=";
   for(int i=0;i<count;i++)
      if(StringFind(lines[i],prefix)==0)
         return StringSubstr(lines[i],StringLen(prefix));
   return "";
}

bool CTN_RecoveryWriteSnapshot(const ulong magic,const string symbol,
                               const ulong cycle_id,const ulong checkpoint_sequence,
                               const int state,const int direction,const double t1,
                               const int generation,const double recovery_previous_point,
                               const double recovery_latest_point,const double recovery_target_point)
{
   if(!g_ctn_recovery_storage_ready || g_ctn_recovery_storage_corrupt ||
      g_ctn_recovery_state_file=="" || cycle_id==0 || checkpoint_sequence==0)
      return false;

   string body="CTN_RECOVERY_STATE_V1\n";
   body+="login="+StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN))+"\n";
   body+="server="+AccountInfoString(ACCOUNT_SERVER)+"\n";
   body+="symbol="+symbol+"\n";
   body+="magic="+StringFormat("%I64u",magic)+"\n";
   body+="cycle_id="+StringFormat("%I64u",cycle_id)+"\n";
   body+="checkpoint_sequence="+StringFormat("%I64u",checkpoint_sequence)+"\n";
   body+="state="+IntegerToString(state)+"\n";
   body+="direction="+IntegerToString(direction)+"\n";
   body+="t1="+DoubleToString(t1,16)+"\n";
   body+="generation="+IntegerToString(generation)+"\n";
   body+="previous="+DoubleToString(recovery_previous_point,16)+"\n";
   body+="latest="+DoubleToString(recovery_latest_point,16)+"\n";
   body+="target="+DoubleToString(recovery_target_point,16)+"\n";
   body+="saved_at="+TimeToString(TimeLocal(),TIME_DATE|TIME_SECONDS)+"\n";
   string complete=body+"checksum="+StringFormat("%u",CTN_RecoveryHash(body))+"\n";

   FileDelete(g_ctn_recovery_state_temp,CTN_StorageLocationFlag());
   ResetLastError();
   int handle=FileOpen(g_ctn_recovery_state_temp,FILE_WRITE|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE)
   {
      int err=GetLastError();
      CTN_LogDiagnostic("CRITICAL","RecoveryManager","WriteSnapshot","TEMP_FILE_OPEN_FAILED",
                        magic,symbol,cycle_id,generation,0,0,
                        StringFormat("file='%s' temp='%s' error=%d description='%s' storage_flag=%d",
                                     g_ctn_recovery_state_file,g_ctn_recovery_state_temp,
                                     err,CTN_ErrorDescription(err),CTN_StorageLocationFlag()));
      return false;
   }
   uint written=FileWriteString(handle,complete);
   FileFlush(handle);
   ulong size=FileSize(handle);
   FileClose(handle);
   if(written==0 || size==0 || size<(ulong)StringLen(complete))
   {
      CTN_LogDiagnostic("CRITICAL","RecoveryManager","WriteSnapshot","TEMP_FILE_WRITE_INCOMPLETE",
                        magic,symbol,cycle_id,generation,0,0,
                        StringFormat("temp='%s' written=%u expected_chars=%d file_size=%I64u",
                                     g_ctn_recovery_state_temp,written,StringLen(complete),size));
      FileDelete(g_ctn_recovery_state_temp,CTN_StorageLocationFlag());
      return false;
   }
   ResetLastError();
   if(!FileMove(g_ctn_recovery_state_temp,CTN_StorageLocationFlag(),
                g_ctn_recovery_state_file,CTN_StorageLocationFlag()|FILE_REWRITE))
   {
      int err=GetLastError();
      CTN_LogDiagnostic("CRITICAL","RecoveryManager","WriteSnapshot","ATOMIC_FILE_MOVE_FAILED",
                        magic,symbol,cycle_id,generation,0,0,
                        StringFormat("temp='%s' target='%s' error=%d description='%s'",
                                     g_ctn_recovery_state_temp,g_ctn_recovery_state_file,
                                     err,CTN_ErrorDescription(err)));
      FileDelete(g_ctn_recovery_state_temp,CTN_StorageLocationFlag());
      return false;
   }
   if(!FileIsExist(g_ctn_recovery_state_file,CTN_StorageLocationFlag()))
   {
      CTN_LogDiagnostic("CRITICAL","RecoveryManager","WriteSnapshot","TARGET_FILE_MISSING_AFTER_MOVE",
                        magic,symbol,cycle_id,generation,0,0,
                        StringFormat("target='%s'",g_ctn_recovery_state_file));
      return false;
   }
   return true;
}

bool CTN_RecoveryLogEvent(const string event_name,const ulong cycle_id,
                          const int state,const string details,
                          const uint retcode)
{
   if(!g_ctn_recovery_storage_ready || g_ctn_recovery_log_file=="")
   {
      g_ctn_recovery_log_failed=true;
      return false;
   }
   ResetLastError();
   int handle=FileOpen(g_ctn_recovery_log_file,
                       FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|CTN_StorageLocationFlag(), '\t');
   if(handle==INVALID_HANDLE)
   {
      int err=GetLastError();
      g_ctn_recovery_log_failed=true;
      PrintFormat("CTN RECOVERY LOG WRITE FAILED stage=FileOpen file='%s' event='%s' cycle_id=%I64u error=%d description='%s' storage_flag=%d",
                  g_ctn_recovery_log_file,event_name,cycle_id,err,
                  CTN_ErrorDescription(err),CTN_StorageLocationFlag());
      return false;
   }
   FileSeek(handle,0,SEEK_END);
   uint written=FileWrite(handle,
             TimeToString(TimeLocal(),TIME_DATE|TIME_SECONDS),
             StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN)),
             AccountInfoString(ACCOUNT_SERVER),
             g_ctn_recovery_symbol,
             StringFormat("%I64u",g_ctn_recovery_magic),
             StringFormat("%I64u",cycle_id),
             IntegerToString(state),
             event_name,
             IntegerToString((int)retcode),
             details);
   FileFlush(handle);
   ulong file_size=FileSize(handle);
   bool ok=(written>0 && file_size>0);
   FileClose(handle);
   if(!ok)
   {
      int err=GetLastError();
      g_ctn_recovery_log_failed=true;
      PrintFormat("CTN RECOVERY LOG WRITE FAILED stage=FileWrite event='%s' cycle_id=%I64u written=%u file_size=%I64u error=%d description='%s'",
                  event_name,cycle_id,written,file_size,err,CTN_ErrorDescription(err));
   }
   return ok;
}

void CTN_LogDiagnostic(const string severity,const string module,
                       const string stage,const string reason,
                       const ulong magic,const string symbol,
                       const ulong cycle_id,const int generation,
                       const ulong order_ticket,const ulong position_id,
                       const string details)
{
   CTN_LogDiagnostic(severity,module,stage,reason,magic,symbol,cycle_id,
                     generation,order_ticket,position_id,details,0,"");
}

void CTN_LogDiagnostic(const string severity,const string module,
                       const string stage,const string reason,
                       const ulong magic,const string symbol,
                       const ulong cycle_id,const int generation,
                       const ulong order_ticket,const ulong position_id,
                       const string details,const uint retcode,
                       const string retcode_text)
{
   string record=StringFormat("severity=%s module=%s stage=%s reason=%s magic=%I64u symbol='%s' cycle_id=%I64u generation=%d order_ticket=%I64u position_id=%I64u retcode=%u retcode_text='%s' details={%s}",
                              severity,module,stage,reason,magic,symbol,
                              cycle_id,generation,order_ticket,position_id,
                              retcode,retcode_text,details);
   PrintFormat("CTN DIAGNOSTIC %s",record);
   if(!CTN_RecoveryLogEvent("DIAGNOSTIC_"+severity,cycle_id,90,record,retcode))
      PrintFormat("CTN DIAGNOSTIC LOG WRITE FAILED module=%s stage=%s reason=%s cycle_id=%I64u file='%s' storage_ready=%s last_error=%d description='%s'",
                  module,stage,reason,cycle_id,g_ctn_recovery_log_file,
                  (g_ctn_recovery_storage_ready ? "true" : "false"),
                  GetLastError(),CTN_ErrorDescription(GetLastError()));
}

bool CTN_RecoveryCloseoutTransitionAllowed(const string kind,
                                            const bool found,
                                            const string previous_phase,
                                            const uint previous_retcode,
                                            const string next_phase,
                                            const uint next_retcode);

// Durable multi-attempt journal for one close-out position.
// Event payload: A|position_id|attempt_id|phase|baseline|request_id|order|deal|retcode|executed|remaining
// Each attempt has its own immutable INTENT and RESULT; RECONCILED closes
// the attempt only after an external broker-history verification.
bool CTN_RecoveryCloseoutAttemptReadLatestDetailed(
                                            const ulong cycle_id,
                                            const ulong position_id,
                                            ulong &attempt_id,string &phase,
                                            double &baseline,uint &request_id,
                                            ulong &order_ticket,ulong &deal_ticket,
                                            uint &retcode,double &executed_volume,
                                            double &remaining_volume,int &state,
                                            bool &found)
{
   attempt_id=0;
   phase="";
   baseline=0.0;
   request_id=0;
   order_ticket=0;
   deal_ticket=0;
   retcode=0;
   executed_volume=0.0;
   remaining_volume=0.0;
   state=0;
   found=false;
   if(!g_ctn_recovery_storage_ready || cycle_id==0 || position_id==0)
      return false;
   if(!FileIsExist(g_ctn_recovery_log_file,CTN_StorageLocationFlag())) return true;
   int handle=FileOpen(g_ctn_recovery_log_file,FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   bool ok=true;
   double volume_step=SymbolInfoDouble(g_ctn_recovery_symbol,SYMBOL_VOLUME_STEP);
   double volume_tolerance=(volume_step>0.0 ? volume_step*0.25 : 1.0e-8);
   string login=StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN));
   string magic=StringFormat("%I64u",g_ctn_recovery_magic);
   string cycle=StringFormat("%I64u",cycle_id);
   string position=StringFormat("%I64u",position_id);
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      if(line=="") continue;
      StringReplace(line,"\r","");
      string fields[];
      int count=StringSplit(line,StringGetCharacter("\t",0),fields);
      if(count<10)
      {
         if(StringFind(line,"FINANCIAL_CLOSEOUT_ATTEMPT")>=0) ok=false;
         if(!ok) break;
         continue;
      }
      if(fields[7]!="FINANCIAL_CLOSEOUT_ATTEMPT" ||
         fields[1]!=login || fields[2]!=AccountInfoString(ACCOUNT_SERVER) ||
         fields[3]!=g_ctn_recovery_symbol || fields[4]!=magic || fields[5]!=cycle)
         continue;
      string parts[];
      if(StringSplit(fields[9],StringGetCharacter("|",0),parts)!=11 ||
         parts[0]!="A")
      { ok=false; break; }
      if(parts[1]!=position) continue;
      long parsed_id=StringToInteger(parts[2]);
      long parsed_request_id=StringToInteger(parts[5]);
      long parsed_order=StringToInteger(parts[6]);
      long parsed_deal=StringToInteger(parts[7]);
      long parsed_retcode=StringToInteger(parts[8]);
      long parsed_state=StringToInteger(fields[6]);
      double parsed_baseline=StringToDouble(parts[4]);
      double parsed_executed=StringToDouble(parts[9]);
      double parsed_remaining=StringToDouble(parts[10]);
      if(parsed_id<=0 || StringFormat("%I64u",(ulong)parsed_id)!=parts[2] ||
         (parts[3]!="INTENT" && parts[3]!="RESULT" && parts[3]!="RECONCILED") ||
         !MathIsValidNumber(parsed_baseline) || parsed_baseline<=0.0 ||
         DoubleToString(parsed_baseline,8)!=parts[4] ||
         parsed_request_id<0 || StringFormat("%u",(uint)parsed_request_id)!=parts[5] ||
         parsed_order<0 || StringFormat("%I64u",(ulong)parsed_order)!=parts[6] ||
         parsed_deal<0 || StringFormat("%I64u",(ulong)parsed_deal)!=parts[7] ||
         parsed_retcode<0 || parsed_retcode>4294967295 ||
         StringFormat("%u",(uint)parsed_retcode)!=parts[8] ||
         parsed_state<0 || parsed_state>2147483647 ||
         IntegerToString((int)parsed_state)!=fields[6] ||
         !MathIsValidNumber(parsed_executed) || parsed_executed<0.0 ||
         DoubleToString(parsed_executed,8)!=parts[9] ||
         !MathIsValidNumber(parsed_remaining) || parsed_remaining<0.0 ||
         DoubleToString(parsed_remaining,8)!=parts[10] ||
         parsed_executed>parsed_baseline+1.0e-8 ||
         MathAbs((parsed_baseline-parsed_executed)-parsed_remaining)>1.0e-8 ||
         (parts[3]=="INTENT" &&
          (parsed_request_id!=0 || parsed_order!=0 || parsed_deal!=0 ||
           parsed_retcode!=0 || parsed_executed!=0.0 ||
           MathAbs(parsed_remaining-parsed_baseline)>1.0e-8)) ||
         (parts[3]!="INTENT" && parsed_request_id<=0))
      { ok=false; break; }
      if(!found)
      {
         if(parts[3]!="INTENT" || (ulong)parsed_id!=1)
         { ok=false; break; }
      }
      else if((ulong)parsed_id==attempt_id)
      {
         if(phase=="INTENT" && parts[3]!="RESULT") { ok=false; break; }
         if(phase=="RESULT" && parts[3]!="RECONCILED") { ok=false; break; }
         if(phase=="RESULT" &&
            (parsed_request_id!=(long)request_id ||
             (ulong)parsed_order!=order_ticket ||
             (ulong)parsed_deal!=deal_ticket ||
             (uint)parsed_retcode!=retcode ||
             MathAbs(parsed_executed-executed_volume)>1.0e-8 ||
             MathAbs(parsed_remaining-remaining_volume)>volume_tolerance))
         { ok=false; break; }
         if(phase=="RECONCILED" || parsed_baseline!=baseline)
         { ok=false; break; }
      }
      else if((ulong)parsed_id==attempt_id+1)
      {
         if(phase!="RECONCILED" || parts[3]!="INTENT")
         { ok=false; break; }
      }
      else { ok=false; break; }
      attempt_id=(ulong)parsed_id;
      phase=parts[3];
      baseline=parsed_baseline;
      request_id=(uint)parsed_request_id;
      order_ticket=(ulong)parsed_order;
      deal_ticket=(ulong)parsed_deal;
      retcode=(uint)parsed_retcode;
      executed_volume=parsed_executed;
      remaining_volume=parsed_remaining;
      state=(int)StringToInteger(fields[6]);
      found=true;
   }
   FileClose(handle);
   return ok;
}

// Compatibility wrapper retained for existing write-path callers.
bool CTN_RecoveryCloseoutAttemptReadLatest(const ulong cycle_id,
                                            const ulong position_id,
                                            ulong &attempt_id,string &phase,
                                            double &baseline,bool &found)
{
   uint request_id=0,retcode=0;
   ulong order_ticket=0,deal_ticket=0;
   double executed_volume=0.0,remaining_volume=0.0;
   int state=0;
   return CTN_RecoveryCloseoutAttemptReadLatestDetailed(
      cycle_id,position_id,attempt_id,phase,baseline,request_id,
      order_ticket,deal_ticket,retcode,executed_volume,remaining_volume,
      state,found);
}

// Appends one immutable event for an attempt and verifies exact readback.
// RESULT is diagnostic evidence; RECONCILED must only be written by a caller
// that has independently matched the attempt's order/deals and remaining volume.
bool CTN_RecoveryCloseoutWriteAttemptEvent(const ulong cycle_id,
                                            const ulong position_id,
                                            const ulong attempt_id,
                                            const string phase,
                                            const double baseline,
                                            const uint request_id,
                                            const ulong order_ticket,
                                            const ulong deal_ticket,
                                            const uint retcode,
                                            const double executed_volume,
                                            const double remaining_volume,
                                            const int state)
{
   if(cycle_id==0 || position_id==0 || attempt_id==0 ||
      (phase!="INTENT" && phase!="RESULT" && phase!="RECONCILED") ||
      !MathIsValidNumber(baseline) || baseline<=0.0 ||
      !MathIsValidNumber(executed_volume) || executed_volume<0.0 ||
      !MathIsValidNumber(remaining_volume) || remaining_volume<0.0 ||
      executed_volume>baseline+1.0e-8 ||
      MathAbs((baseline-executed_volume)-remaining_volume)>1.0e-8)
      return false;
   if(phase=="INTENT")
   {
      if(request_id!=0 || order_ticket!=0 || deal_ticket!=0 ||
         retcode!=0 || executed_volume!=0.0 ||
         MathAbs(remaining_volume-baseline)>1.0e-8)
         return false;
   }
   else if(request_id==0)
      return false;
   ulong latest_id=0;
   string latest_phase="";
   double latest_baseline=0.0;
   bool found=false;
   if(!CTN_RecoveryCloseoutAttemptReadLatest(cycle_id,position_id,
                                              latest_id,latest_phase,
                                              latest_baseline,found))
      return false;
   if(phase=="INTENT")
   {
      ulong expected=(found ? latest_id+1 : 1);
      if(attempt_id!=expected || (found && latest_phase!="RECONCILED") ||
         request_id!=0 || order_ticket!=0 || deal_ticket!=0 ||
         retcode!=0 || executed_volume!=0.0 ||
         MathAbs(remaining_volume-baseline)>1.0e-8)
         return false;
   }
   else
   {
      if(!found || latest_id!=attempt_id || latest_baseline!=baseline ||
         (phase=="RESULT" && latest_phase!="INTENT") ||
         (phase=="RECONCILED" && latest_phase!="RESULT"))
         return false;
   }
   string details=StringFormat("A|%I64u|%I64u|%s|%s|%u|%I64u|%I64u|%u|%s|%s",
                               position_id,attempt_id,phase,DoubleToString(baseline,8),
                               request_id,order_ticket,deal_ticket,retcode,
                               DoubleToString(executed_volume,8),
                               DoubleToString(remaining_volume,8));
   if(!CTN_RecoveryLogEvent("FINANCIAL_CLOSEOUT_ATTEMPT",cycle_id,state,
                            details,retcode))
      return false;
   ulong saved_id=0;
   string saved_phase="";
   double saved_baseline=0.0;
   bool saved_found=false;
   if(!CTN_RecoveryCloseoutAttemptReadLatest(cycle_id,position_id,
                                              saved_id,saved_phase,
                                              saved_baseline,saved_found))
      return false;
   return (saved_found && saved_id==attempt_id && saved_phase==phase &&
           MathAbs(saved_baseline-baseline)<=1.0e-8);
}

// Долговременная запись отдельной операции финансового close-out.
// kind: P=pending order, X=position identifier, S=начало close-out.
// Записи добавляются в существующий журнал в выбранном sandbox.
bool CTN_RecoveryCloseoutFindOperation(const ulong cycle_id,
                                        const string kind,const ulong object_id,
                                        string &phase,uint &retcode,bool &found)
{
   phase="";
   retcode=0;
   found=false;
   if(!g_ctn_recovery_storage_ready || cycle_id==0 ||
      (kind!="P" && kind!="X" && kind!="S") ||
      (kind!="S" && object_id==0))
      return false;
   if(!FileIsExist(g_ctn_recovery_log_file,CTN_StorageLocationFlag())) return true;

   int handle=FileOpen(g_ctn_recovery_log_file,
                       FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   string expected_id=StringFormat("%I64u",object_id);
   bool ok=true;
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      if(line=="") continue;
      StringReplace(line,"\r","");
      string fields[];
      int count=StringSplit(line,StringGetCharacter("\t",0),fields);
      if(count<10)
      {
         if(StringFind(line,"FINANCIAL_CLOSEOUT_OP")>=0) ok=false;
         if(!ok) break;
         continue;
      }
      if(fields[7]!="FINANCIAL_CLOSEOUT_OP") continue;
      // Общий каталог может содержать записи того же symbol/Magic с другого
      // счёта или сервера. Они не относятся к текущему recovery scope.
      if(fields[1]!=StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN)) ||
         fields[2]!=AccountInfoString(ACCOUNT_SERVER) ||
         fields[3]!=g_ctn_recovery_symbol ||
         fields[4]!=StringFormat("%I64u",g_ctn_recovery_magic))
         continue;
      if(fields[5]!=StringFormat("%I64u",cycle_id)) continue;
      string parts[];
      if(StringSplit(fields[9],StringGetCharacter("|",0),parts)!=3)
      { ok=false; break; }
      if(parts[0]!=kind || parts[1]!=expected_id) continue;
      long parsed_retcode=StringToInteger(fields[8]);
      if(parsed_retcode<0 || parsed_retcode>4294967295 ||
         StringFormat("%u",(uint)parsed_retcode)!=fields[8])
      {
         ok=false;
         break;
      }
      uint next_retcode=(uint)parsed_retcode;
      if(!CTN_RecoveryCloseoutTransitionAllowed(kind,found,phase,
                                                 retcode,parts[2],next_retcode))
      {
         ok=false;
         break;
      }
      phase=parts[2];
      retcode=next_retcode;
      found=true;
   }
   FileClose(handle);
   return ok;
}

// Собирает POSITION_IDENTIFIER незавершённых X INTENT из durable журнала.
// Источник — журнал, а не только открытые позиции: полностью закрытая позиция
// исчезает из live inventory и иначе теряется при аварии до записи CLOSED.
bool CTN_RecoveryCollectPendingCloseoutPositions(const ulong cycle_id,
                                                  ulong &position_ids[])
{
   ArrayResize(position_ids,0);
   if(!g_ctn_recovery_storage_ready || cycle_id==0) return false;
   if(!FileIsExist(g_ctn_recovery_log_file,CTN_StorageLocationFlag())) return true;

   int handle=FileOpen(g_ctn_recovery_log_file,
                       FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   string expected_cycle=StringFormat("%I64u",cycle_id);
   string expected_login=StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN));
   string expected_magic=StringFormat("%I64u",g_ctn_recovery_magic);
   ulong candidates[];
   bool ok=true;
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      if(line=="") continue;
      StringReplace(line,"\r","");
      string fields[];
      int count=StringSplit(line,StringGetCharacter("\t",0),fields);
      if(count<10)
      {
         if(StringFind(line,"FINANCIAL_CLOSEOUT_OP")>=0) ok=false;
         if(!ok) break;
         continue;
      }
      if(fields[7]!="FINANCIAL_CLOSEOUT_OP" ||
         fields[1]!=expected_login ||
         fields[2]!=AccountInfoString(ACCOUNT_SERVER) ||
         fields[3]!=g_ctn_recovery_symbol ||
         fields[4]!=expected_magic || fields[5]!=expected_cycle)
         continue;

      string parts[];
      if(StringSplit(fields[9],StringGetCharacter("|",0),parts)!=3)
      { ok=false; break; }
      if(parts[0]!="X") continue;
      if(parts[2]!="INTENT" && parts[2]!="CLOSED" &&
         parts[2]!="ALREADY_CLOSED" && parts[2]!="PARTIAL_CONFIRMED")
      { ok=false; break; }
      long parsed_id=StringToInteger(parts[1]);
      if(parsed_id<=0 || StringFormat("%I64u",(ulong)parsed_id)!=parts[1])
      { ok=false; break; }
      ulong id=(ulong)parsed_id;
      bool duplicate=false;
      for(int i=0;i<ArraySize(candidates);i++)
         if(candidates[i]==id) { duplicate=true; break; }
      if(!duplicate)
      {
         int old_size=ArraySize(candidates);
         int next=ArrayResize(candidates,old_size+1);
         if(next!=old_size+1) { ok=false; break; }
         candidates[old_size]=id;
      }
   }
   FileClose(handle);
   if(!ok) return false;

   for(int i=0;i<ArraySize(candidates);i++)
   {
      string latest_phase="";
      uint latest_retcode=0;
      bool found=false;
      if(!CTN_RecoveryCloseoutFindOperation(cycle_id,"X",candidates[i],
                                            latest_phase,latest_retcode,found))
         return false;
      if(!found || (latest_phase!="INTENT" && latest_phase!="PARTIAL_CONFIRMED")) continue;
      int old_size=ArraySize(position_ids);
      int next=ArrayResize(position_ids,old_size+1);
      if(next!=old_size+1) return false;
      position_ids[old_size]=candidates[i];
   }
   return true;
}

// Разрешённые переходы close-out заданы явно. Неизвестные фазы и
// повторный запрос после INTENT не могут быть опубликованы как новый этап.
bool CTN_RecoveryCloseoutTransitionAllowed(const string kind,
                                            const bool found,
                                            const string previous_phase,
                                            const uint previous_retcode,
                                            const string next_phase,
                                            const uint next_retcode)
{
   if(found && previous_phase==next_phase)
      return previous_retcode==next_retcode; // идемпотентный readback

   if(kind=="S")
   {
      if(!found) return next_phase=="STARTED";
      return (previous_phase=="STARTED" && next_phase=="TRADING_FLAT");
   }
   if(kind=="P")
   {
      if(!found) return next_phase=="INTENT";
      if(previous_phase!="INTENT") return false;
      return (next_phase=="CANCELLED" ||
              next_phase=="FILLED_OR_PARTIAL" ||
              next_phase=="ALREADY_GONE");
   }
   if(kind=="X")
   {
      if(!found) return next_phase=="INTENT";
      if(previous_phase!="INTENT") return false;
      return (next_phase=="CLOSED" || next_phase=="ALREADY_CLOSED" ||
              next_phase=="PARTIAL_CONFIRMED");
   }
   return false;
}

bool CTN_RecoveryCloseoutWriteOperation(const ulong cycle_id,
                                         const string kind,const ulong object_id,
                                         const string phase,const int state,
                                         const uint retcode=0)
{
   if(cycle_id==0 || phase=="" || StringFind(phase,"|")>=0 ||
      StringFind(phase,"\t")>=0 ||
      (kind!="P" && kind!="X" && kind!="S") ||
      (kind!="S" && object_id==0))
      return false;

   string previous_phase="";
   uint previous_retcode=0;
   bool found=false;
   if(!CTN_RecoveryCloseoutFindOperation(cycle_id,kind,object_id,
                                         previous_phase,previous_retcode,found))
      return false;
   if(!CTN_RecoveryCloseoutTransitionAllowed(kind,found,previous_phase,
                                              previous_retcode,phase,retcode))
      return false;
   if(found && previous_phase==phase && previous_retcode==retcode)
      return true;

   string details=kind+"|"+StringFormat("%I64u",object_id)+"|"+phase;
   if(!CTN_RecoveryLogEvent("FINANCIAL_CLOSEOUT_OP",cycle_id,state,
                            details,retcode))
      return false;
   string saved_phase="";
   uint saved_retcode=0;
   bool saved_found=false;
   if(!CTN_RecoveryCloseoutFindOperation(cycle_id,kind,object_id,
                                         saved_phase,saved_retcode,saved_found))
      return false;
   return (saved_found && saved_phase==phase && saved_retcode==retcode);
}


// Сохраняет подтверждённый синхронный ответ CTrade для одной X INTENT.
// Это диагностическая связь запроса с брокерскими order/deal; она сама по
// себе не разрешает повторное закрытие после перезапуска.
bool CTN_RecoveryCloseoutWriteResult(const ulong cycle_id,const ulong position_id,
                                     const double before_volume,
                                     const bool request_attempted,const bool request_ok,const uint retcode,
                                     const ulong result_order,const ulong result_deal,
                                     const double result_volume,
                                     const double remaining_volume,const uint request_id,const int state)
{
   if(!g_ctn_recovery_storage_ready || cycle_id==0 || position_id==0 ||
      !MathIsValidNumber(before_volume) || before_volume<=0.0 ||
      !MathIsValidNumber(result_volume) || result_volume<0.0 ||
      !MathIsValidNumber(remaining_volume) || remaining_volume<0.0)
      return false;
   string intent_phase="";
   uint intent_retcode=0;
   bool intent_found=false;
   if(!CTN_RecoveryCloseoutFindOperation(cycle_id,"X",position_id,
                                         intent_phase,intent_retcode,intent_found) ||
      !intent_found || intent_phase!="INTENT")
      return false;
   string details=StringFormat("X|%I64u|%s|%d|%d|%u|%u|%I64u|%I64u|%s|%s",
                               position_id,DoubleToString(before_volume,8),
                               (request_attempted ? 1 : 0),(request_ok ? 1 : 0),retcode,request_id,result_order,result_deal,
                               DoubleToString(result_volume,8),
                               DoubleToString(remaining_volume,8));
   // Идемпотентность: для одной позиции допускается только одна неизменная
   // запись результата. Конфликтующий повтор трактуется как RECOVERY.
   int handle=FileOpen(g_ctn_recovery_log_file,
                       FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle!=INVALID_HANDLE)
   {
      bool conflict=false,identical=false;
      while(!FileIsEnding(handle))
      {
         string line=FileReadString(handle);
         string fields[];
         if(StringSplit(line,StringGetCharacter("\t",0),fields)<10) continue;
         if(fields[7]!="FINANCIAL_CLOSEOUT_RESULT" ||
            fields[1]!=StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN)) ||
            fields[2]!=AccountInfoString(ACCOUNT_SERVER) ||
            fields[3]!=g_ctn_recovery_symbol ||
            fields[4]!=StringFormat("%I64u",g_ctn_recovery_magic) ||
            fields[5]!=StringFormat("%I64u",cycle_id))
            continue;
         string parts[];
         if(StringSplit(fields[9],StringGetCharacter("|",0),parts)<2 ||
            parts[0]!="X" || parts[1]!=StringFormat("%I64u",position_id))
            continue;
         if(fields[9]==details && (uint)StringToInteger(fields[8])==retcode)
            identical=true;
         else
            conflict=true;
      }
      FileClose(handle);
      if(conflict) return false;
      if(identical) return true;
   }
   else if(FileIsExist(g_ctn_recovery_log_file,CTN_StorageLocationFlag()))
      return false;

   if(!CTN_RecoveryLogEvent("FINANCIAL_CLOSEOUT_RESULT",cycle_id,state,
                            details,retcode))
      return false;
   handle=FileOpen(g_ctn_recovery_log_file,FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   bool confirmed=false;
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      string fields[];
      if(StringSplit(line,StringGetCharacter("\t",0),fields)<10) continue;
      if(fields[7]=="FINANCIAL_CLOSEOUT_RESULT" &&
         fields[1]==StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN)) &&
         fields[2]==AccountInfoString(ACCOUNT_SERVER) &&
         fields[3]==g_ctn_recovery_symbol &&
         fields[4]==StringFormat("%I64u",g_ctn_recovery_magic) &&
         fields[5]==StringFormat("%I64u",cycle_id) &&
         fields[8]==IntegerToString((int)retcode) && fields[9]==details)
         confirmed=true;
   }
   FileClose(handle);
   return confirmed;
}



// Подтверждает наличие durable TRADE_TRANSACTION_REQUEST для конкретной
// попытки close-out. request_id сверяется вместе с cycle, position_id,
// broker order/deal, retcode и объёмом; одного request_id недостаточно.
bool CTN_RecoveryCloseoutRequestResultConfirmed(const ulong cycle_id,
                                                const ulong position_id,
                                                const ulong attempt_id,
                                                const uint request_id,
                                                const ulong result_order,
                                                const ulong result_deal,
                                                const uint retcode,
                                                const double result_volume,
                                                bool &found)
{
   found=false;
   if(!g_ctn_recovery_storage_ready || cycle_id==0 || position_id==0 ||
      attempt_id==0 || request_id==0 || result_order==0 ||
      !MathIsValidNumber(result_volume) || result_volume<=0.0)
      return false;
   if(!FileIsExist(g_ctn_recovery_log_file,CTN_StorageLocationFlag()))
      return true;

   int handle=FileOpen(g_ctn_recovery_log_file,
                       FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   bool ok=true;
   int matches=0;
   string expected_cycle=StringFormat("%I64u",cycle_id);
   string expected_position=StringFormat("%I64u",position_id);
   string expected_login=StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN));
   string expected_magic=StringFormat("%I64u",g_ctn_recovery_magic);
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      if(line=="") continue;
      StringReplace(line,"\r","");
      string fields[];
      int count=StringSplit(line,StringGetCharacter("\t",0),fields);
      if(count<10)
      {
         if(StringFind(line,"TRADE_REQUEST_RESULT")>=0) ok=false;
         if(!ok) break;
         continue;
      }
      if(fields[7]!="TRADE_REQUEST_RESULT" ||
         fields[1]!=expected_login ||
         fields[2]!=AccountInfoString(ACCOUNT_SERVER) ||
         fields[3]!=g_ctn_recovery_symbol ||
         fields[4]!=expected_magic || fields[5]!=expected_cycle)
         continue;

      string parts[];
      int part_count=StringSplit(fields[9],StringGetCharacter("|",0),parts);
       if(part_count!=11 && part_count!=12)
       { ok=false; break; }
       // Старый Q payload не содержал attempt_id: прежняя единственная
       // попытка однозначно трактуется как attempt 1.
       int request_index=(part_count==12 ? 3 : 2);
       long parsed_attempt=(part_count==12 ? StringToInteger(parts[2]) : 1);
       if(parts[0]!="Q" || parts[1]!=expected_position ||
          parsed_attempt<=0 || (ulong)parsed_attempt!=attempt_id ||
          StringFormat("%I64u",(ulong)parsed_attempt)!=(part_count==12 ? parts[2] : "1") ||
          parts[request_index]!=StringFormat("%u",request_id))
          continue;
       matches++;
       if(matches!=1) { ok=false; break; }

       long position_ticket=StringToInteger(parts[request_index+1]);
       long action=StringToInteger(parts[request_index+2]);
       long order_type=StringToInteger(parts[request_index+3]);
       long parsed_magic=StringToInteger(parts[request_index+4]);
       long parsed_order=StringToInteger(parts[request_index+5]);
       long parsed_deal=StringToInteger(parts[request_index+6]);
       long parsed_retcode=StringToInteger(parts[request_index+7]);
       double parsed_volume=StringToDouble(parts[request_index+8]);
      if(position_ticket<=0 || action!=(long)TRADE_ACTION_DEAL ||
         (order_type!=(long)ORDER_TYPE_BUY && order_type!=(long)ORDER_TYPE_SELL) ||
         parsed_magic<0 || (ulong)parsed_magic!=g_ctn_recovery_magic ||
         parsed_order<=0 || (ulong)parsed_order!=result_order ||
         parsed_deal<0 || (ulong)parsed_deal!=result_deal ||
         parsed_retcode<0 || (uint)parsed_retcode!=retcode ||
         StringFormat("%u",(uint)parsed_retcode)!=parts[request_index+7] ||
         fields[8]!=IntegerToString((int)retcode) ||
         StringFormat("%I64u",(ulong)parsed_order)!=parts[request_index+5] ||
          StringFormat("%I64u",(ulong)parsed_deal)!=parts[request_index+6] ||
         !MathIsValidNumber(parsed_volume) || parsed_volume<=0.0 ||
         MathAbs(parsed_volume-result_volume)>1.0e-8 ||
         DoubleToString(parsed_volume,8)!=parts[request_index+8])
      { ok=false; break; }
   }
   FileClose(handle);
   if(!ok || matches>1) return false;
   found=(matches==1);
   return true;
}

// Читает единственный durable результат X для позиции. Функция ничего
// не меняет в журнале; повреждённые, конфликтующие и повторные записи
// считаются неоднозначностью и блокируют автоматическое восстановление.
bool CTN_RecoveryCloseoutReadResult(const ulong cycle_id,const ulong position_id,
                                    double &before_volume,
                                    bool &request_attempted,bool &request_ok,
                                    uint &retcode,uint &request_id,ulong &result_order,
                                    ulong &result_deal,double &result_volume,
                                    double &remaining_volume,int &state,
                                    bool &found)
{
   before_volume=0.0;
   request_attempted=false;
   request_ok=false;
   retcode=0;
   request_id=0;
   result_order=0;
   result_deal=0;
   result_volume=0.0;
   remaining_volume=0.0;
   state=0;
   found=false;
   if(!g_ctn_recovery_storage_ready || cycle_id==0 || position_id==0)
      return false;
   if(!FileIsExist(g_ctn_recovery_log_file,CTN_StorageLocationFlag()))
      return true;

   int handle=FileOpen(g_ctn_recovery_log_file,
                       FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   bool ok=true;
   int matches=0;
   string expected_cycle=StringFormat("%I64u",cycle_id);
   string expected_position=StringFormat("%I64u",position_id);
   string expected_login=StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN));
   string expected_magic=StringFormat("%I64u",g_ctn_recovery_magic);
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      if(line=="") continue;
      StringReplace(line,"\r","");
      string fields[];
      int count=StringSplit(line,StringGetCharacter("\t",0),fields);
      if(count<10)
      {
         if(StringFind(line,"FINANCIAL_CLOSEOUT_RESULT")>=0) ok=false;
         if(!ok) break;
         continue;
      }
      if(fields[7]!="FINANCIAL_CLOSEOUT_RESULT" ||
         fields[1]!=expected_login || fields[2]!=AccountInfoString(ACCOUNT_SERVER) ||
         fields[3]!=g_ctn_recovery_symbol || fields[4]!=expected_magic ||
         fields[5]!=expected_cycle)
         continue;

      string parts[];
      int parts_count=StringSplit(fields[9],StringGetCharacter("|",0),parts);
      // V1 legacy: 10 полей без request_id. Новая запись: 11 полей.
      // Старые подтверждённые результаты сохраняют читаемость после обновления.
      if(parts_count!=10 && parts_count!=11)
      { ok=false; break; }
      if(parts[0]!="X" || parts[1]!=expected_position) continue;
      matches++;
      if(matches!=1) { ok=false; break; }

      int attempted_value=(int)StringToInteger(parts[3]);
      int request_ok_value=(int)StringToInteger(parts[4]);
      long parsed_retcode=StringToInteger(parts[5]);
      long parsed_request_id=(parts_count==11 ? StringToInteger(parts[6]) : 0);
      int order_index=(parts_count==11 ? 7 : 6);
      int deal_index=order_index+1;
      int result_index=deal_index+1;
      int remaining_index=result_index+1;
      long parsed_order=StringToInteger(parts[order_index]);
      long parsed_deal=StringToInteger(parts[deal_index]);
      long parsed_state=StringToInteger(fields[6]);
      double parsed_before=StringToDouble(parts[2]);
      double parsed_result=StringToDouble(parts[result_index]);
      double parsed_remaining=StringToDouble(parts[remaining_index]);
      if((attempted_value!=0 && attempted_value!=1) ||
         (request_ok_value!=0 && request_ok_value!=1) ||
         parsed_retcode<0 || parsed_request_id<0 || parsed_order<0 || parsed_deal<0 ||
         parsed_state<0 || parsed_state>2147483647 ||
         !MathIsValidNumber(parsed_before) || parsed_before<=0.0 ||
         !MathIsValidNumber(parsed_result) || parsed_result<0.0 ||
         !MathIsValidNumber(parsed_remaining) || parsed_remaining<0.0 ||
         DoubleToString(parsed_before,8)!=parts[2] ||
         DoubleToString(parsed_result,8)!=parts[result_index] ||
         DoubleToString(parsed_remaining,8)!=parts[remaining_index] ||
         StringFormat("%u",(uint)parsed_retcode)!=parts[5] ||
         (parts_count==11 && StringFormat("%u",(uint)parsed_request_id)!=parts[6]) ||
         StringFormat("%I64u",(ulong)parsed_order)!=parts[order_index] ||
         StringFormat("%I64u",(ulong)parsed_deal)!=parts[deal_index] ||
         IntegerToString((int)parsed_state)!=fields[6] ||
         fields[8]!=IntegerToString((int)parsed_retcode))
      { ok=false; break; }

      before_volume=parsed_before;
      request_attempted=(attempted_value==1);
      request_ok=(request_ok_value==1);
      retcode=(uint)parsed_retcode;
      request_id=(uint)parsed_request_id;
      result_order=(ulong)parsed_order;
      result_deal=(ulong)parsed_deal;
      result_volume=parsed_result;
      remaining_volume=parsed_remaining;
      state=(int)parsed_state;
   }
   FileClose(handle);
   if(!ok || matches>1)
   {
      before_volume=0.0;
      request_attempted=false;
      request_ok=false;
      retcode=0;
      request_id=0;
      result_order=0;
      result_deal=0;
      result_volume=0.0;
      remaining_volume=0.0;
      state=0;
      return false;
   }
   found=(matches==1);
   return true;
}

bool CTN_RecoveryInit(const ulong magic,const string symbol)
{
   g_ctn_recovery_storage_ready=false;
   g_ctn_recovery_storage_corrupt=false;
   g_ctn_recovery_log_failed=false;
   g_ctn_recovery_snapshot.present=false;
   g_ctn_recovery_snapshot.valid=false;
   g_ctn_recovery_snapshot.login=0;
   g_ctn_recovery_snapshot.server="";
   g_ctn_recovery_snapshot.symbol="";
   g_ctn_recovery_snapshot.magic=0;
   g_ctn_recovery_snapshot.cycle_id=0;
   g_ctn_recovery_snapshot.checkpoint_sequence=0;
   g_ctn_recovery_snapshot.state=0;
   g_ctn_recovery_snapshot.direction=0;
   g_ctn_recovery_snapshot.t1=0.0;
   g_ctn_recovery_snapshot.generation=0;
   g_ctn_recovery_snapshot.previous_point=0.0;
   g_ctn_recovery_snapshot.latest_point=0.0;
   g_ctn_recovery_snapshot.target_point=0.0;
   g_ctn_recovery_symbol=symbol;
   g_ctn_recovery_magic=magic;

   string suffix=StringFormat("%u",CTN_RecoveryHash(CTN_RecoveryIdentityText(magic,symbol)));
   g_ctn_recovery_state_file="CTN_Recovery_State_"+suffix+".dat";
   g_ctn_recovery_state_temp="CTN_Recovery_State_"+suffix+".tmp";
   g_ctn_recovery_log_file="CTN_Recovery_Log_"+suffix+".csv";
   g_ctn_recovery_log_temp="CTN_Recovery_Log_"+suffix+".new";
   g_ctn_recovery_storage_ready=true;

   if(!FileIsExist(g_ctn_recovery_state_file,CTN_StorageLocationFlag()))
      return true;

   g_ctn_recovery_snapshot.present=true;
   int handle=FileOpen(g_ctn_recovery_state_file,FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE)
   {
      int err=GetLastError();
      g_ctn_recovery_storage_corrupt=true;
      CTN_LogDiagnostic("CRITICAL","RecoveryManager","RecoveryInit","SNAPSHOT_FILE_OPEN_FAILED",
                        magic,symbol,0,0,0,0,
                        StringFormat("file='%s' error=%d description='%s'",
                                     g_ctn_recovery_state_file,err,CTN_ErrorDescription(err)));
      return false;
   }
   string content="";
   while(!FileIsEnding(handle))
   {
      content+=FileReadString(handle);
      if(!FileIsEnding(handle)) content+="\n";
   }
   FileClose(handle);

   int checksum_pos=StringFind(content,"checksum=");
   if(checksum_pos<=0)
   {
      g_ctn_recovery_storage_corrupt=true;
      CTN_LogDiagnostic("CRITICAL","RecoveryManager","RecoveryInit","SNAPSHOT_CHECKSUM_FIELD_MISSING",
                        magic,symbol,0,0,0,0,
                        StringFormat("file='%s' content_length=%d",g_ctn_recovery_state_file,StringLen(content)));
      return false;
   }
   string body=StringSubstr(content,0,checksum_pos);
   string checksum_line=StringSubstr(content,checksum_pos+9);
   StringReplace(checksum_line,"\r","");
   StringReplace(checksum_line,"\n","");
   if(StringToInteger(checksum_line)!=(long)CTN_RecoveryHash(body))
   {
      g_ctn_recovery_storage_corrupt=true;
      CTN_LogDiagnostic("CRITICAL","RecoveryManager","RecoveryInit","SNAPSHOT_CHECKSUM_MISMATCH",
                        magic,symbol,0,0,0,0,
                        StringFormat("file='%s' stored_checksum='%s' calculated_checksum=%u body_length=%d",
                                     g_ctn_recovery_state_file,checksum_line,
                                     CTN_RecoveryHash(body),StringLen(body)));
      return false;
   }

   string header_lines[];
   int header_count=StringSplit(body,StringGetCharacter("\n",0),header_lines);
   if(header_count<2 || header_lines[0]!="CTN_RECOVERY_STATE_V1")
   {
      g_ctn_recovery_storage_corrupt=true;
      return false;
   }

   g_ctn_recovery_snapshot.login=(long)StringToInteger(CTN_RecoveryField(body,"login"));
   g_ctn_recovery_snapshot.server=CTN_RecoveryField(body,"server");
   g_ctn_recovery_snapshot.symbol=CTN_RecoveryField(body,"symbol");
   g_ctn_recovery_snapshot.magic=(ulong)StringToInteger(CTN_RecoveryField(body,"magic"));
   g_ctn_recovery_snapshot.cycle_id=(ulong)StringToInteger(CTN_RecoveryField(body,"cycle_id"));
   g_ctn_recovery_snapshot.checkpoint_sequence=(ulong)StringToInteger(CTN_RecoveryField(body,"checkpoint_sequence"));
   g_ctn_recovery_snapshot.state=(int)StringToInteger(CTN_RecoveryField(body,"state"));
   g_ctn_recovery_snapshot.direction=(int)StringToInteger(CTN_RecoveryField(body,"direction"));
   g_ctn_recovery_snapshot.t1=StringToDouble(CTN_RecoveryField(body,"t1"));
   g_ctn_recovery_snapshot.generation=(int)StringToInteger(CTN_RecoveryField(body,"generation"));
   g_ctn_recovery_snapshot.previous_point=StringToDouble(CTN_RecoveryField(body,"previous"));
   g_ctn_recovery_snapshot.latest_point=StringToDouble(CTN_RecoveryField(body,"latest"));
   g_ctn_recovery_snapshot.target_point=StringToDouble(CTN_RecoveryField(body,"target"));

   g_ctn_recovery_snapshot.valid=
      g_ctn_recovery_snapshot.login==AccountInfoInteger(ACCOUNT_LOGIN) &&
      g_ctn_recovery_snapshot.server==AccountInfoString(ACCOUNT_SERVER) &&
      g_ctn_recovery_snapshot.symbol==symbol &&
      g_ctn_recovery_snapshot.magic==magic &&
      g_ctn_recovery_snapshot.cycle_id>0 &&
      g_ctn_recovery_snapshot.checkpoint_sequence>0 &&
      g_ctn_recovery_snapshot.state>=1 &&
      g_ctn_recovery_snapshot.generation>=2 &&
      MathIsValidNumber(g_ctn_recovery_snapshot.t1) &&
      MathIsValidNumber(g_ctn_recovery_snapshot.previous_point) &&
      MathIsValidNumber(g_ctn_recovery_snapshot.latest_point) &&
      MathIsValidNumber(g_ctn_recovery_snapshot.target_point);
   if(!g_ctn_recovery_snapshot.valid)
   {
      g_ctn_recovery_storage_corrupt=true;
      return false;
   }
   return true;
}

bool CTN_RecoverySnapshotMatches(const bool checkpoint_loaded,
                                 const ulong cycle_id,const ulong checkpoint_sequence,
                                 const int state,const int direction,const double t1,
                                 const int generation,const double recovery_previous_point,
                                 const double recovery_latest_point,const double recovery_target_point)
{
   if(g_ctn_recovery_storage_corrupt) return false;
   if(state==0 && !g_ctn_recovery_snapshot.present) return true;
   if(!checkpoint_loaded || !g_ctn_recovery_snapshot.present ||
      !g_ctn_recovery_snapshot.valid) return false;
   double tolerance=1.0e-10;
   return g_ctn_recovery_snapshot.cycle_id==cycle_id &&
          g_ctn_recovery_snapshot.checkpoint_sequence==checkpoint_sequence &&
          g_ctn_recovery_snapshot.state==state &&
          g_ctn_recovery_snapshot.direction==direction &&
          MathAbs(g_ctn_recovery_snapshot.t1-t1)<=tolerance &&
          g_ctn_recovery_snapshot.generation==generation &&
          MathAbs(g_ctn_recovery_snapshot.previous_point-recovery_previous_point)<=tolerance &&
          MathAbs(g_ctn_recovery_snapshot.latest_point-recovery_latest_point)<=tolerance &&
          MathAbs(g_ctn_recovery_snapshot.target_point-recovery_target_point)<=tolerance;
}

// Проверяет устойчивую запись финансового завершения в постоянном журнале.
// Событие идемпотентно: повторный вызов не добавляет дубликат.
bool CTN_RecoveryFinancialCompletionRecorded(const ulong cycle_id)
{
   if(cycle_id==0 || !g_ctn_recovery_storage_ready ||
      g_ctn_recovery_log_failed ||
      !FileIsExist(g_ctn_recovery_log_file,CTN_StorageLocationFlag()))
      return false;

   int handle=FileOpen(g_ctn_recovery_log_file,FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   bool found=false;
   bool valid=true;
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      if(line=="") continue;
      StringReplace(line,"\r","");
      string fields[];
      int count=StringSplit(line,StringGetCharacter("\t",0),fields);
      if(count<10)
      {
         if(StringFind(line,"FINANCIAL_CYCLE_COMPLETED")>=0)
            valid=false;
         if(!valid) break;
         continue;
      }
      if(fields[7]!="FINANCIAL_CYCLE_COMPLETED") continue;
      if(fields[1]!=StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN)) ||
         fields[2]!=AccountInfoString(ACCOUNT_SERVER) ||
         fields[3]!=g_ctn_recovery_symbol ||
         fields[4]!=StringFormat("%I64u",g_ctn_recovery_magic))
         continue;
      if(fields[5]==StringFormat("%I64u",cycle_id))
         found=true;
   }
   FileClose(handle);
   return (valid && found);
}

bool CTN_RecoveryEnsureFinancialCompletionRecorded(const ulong cycle_id,
                                                    const int state)
{
   if(cycle_id==0 || !g_ctn_recovery_storage_ready ||
      g_ctn_recovery_storage_corrupt || g_ctn_recovery_log_failed)
      return false;

   string phase="";
   uint retcode=0;
   bool found=false;
   if(!CTN_RecoveryCloseoutFindOperation(cycle_id,"S",0,
                                         phase,retcode,found) ||
      !found || phase!="TRADING_FLAT")
      return false;

   // Независимая повторная проверка фактической пустоты перед публикацией.
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==g_ctn_recovery_symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==g_ctn_recovery_magic)
         return false;
   }
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==g_ctn_recovery_symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC)==g_ctn_recovery_magic)
         return false;
   }

   if(!CTN_RecoveryFinancialCompletionRecorded(cycle_id) &&
      !CTN_RecoveryLogEvent("FINANCIAL_CYCLE_COMPLETED",cycle_id,state,
                           "Financial completion confirmed; identity release may proceed."))
      return false;
   return CTN_RecoveryFinancialCompletionRecorded(cycle_id);
}

bool CTN_RecoveryClearStateAfterFinancialCompletion(const bool financially_completed,
                                                      const ulong cycle_id,
                                                      const int state)
{
   if(!financially_completed || !g_ctn_recovery_storage_ready ||
      g_ctn_recovery_storage_corrupt || !g_ctn_recovery_snapshot.present ||
      !g_ctn_recovery_snapshot.valid ||
      g_ctn_recovery_snapshot.cycle_id!=cycle_id ||
      cycle_id==0 || g_ctn_recovery_symbol=="" || g_ctn_recovery_magic==0)
      return false;

   // Очистка временного state разрешена только после устойчивого TRADING_FLAT
   // в постоянном журнале и независимой проверки фактической пустоты.
   string closeout_phase="";
   uint closeout_retcode=0;
   bool closeout_found=false;
   if(!CTN_RecoveryCloseoutFindOperation(cycle_id,"S",0,
                                         closeout_phase,closeout_retcode,
                                         closeout_found) ||
      !closeout_found || closeout_phase!="TRADING_FLAT")
      return false;
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==g_ctn_recovery_symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==g_ctn_recovery_magic)
         return false;
   }
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==g_ctn_recovery_symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC)==g_ctn_recovery_magic)
         return false;
   }

   // State удаляется только после отдельного подтверждения completed-маркера
   // Identity вызывающей стороной и устойчивой записи события в журнал.
   if(!CTN_RecoveryFinancialCompletionRecorded(cycle_id) ||
      !CTN_IdentityValidateCompletedMarker(g_ctn_recovery_magic,
                                           g_ctn_recovery_symbol,cycle_id))
      return false;
   if(!FileDelete(g_ctn_recovery_state_file,CTN_StorageLocationFlag()) ||
      FileIsExist(g_ctn_recovery_state_file,CTN_StorageLocationFlag()))
      return false;
   g_ctn_recovery_snapshot.present=false;
   g_ctn_recovery_snapshot.valid=false;
   return true;
}

bool CTN_RecoveryLogFileHasCycleStart(const string file_name,const ulong cycle_id)
{
   if(file_name=="" || cycle_id==0 || !FileIsExist(file_name,CTN_StorageLocationFlag()))
      return false;
   int handle=FileOpen(file_name,FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   bool found=false;
   while(!FileIsEnding(handle))
   {
      string line=FileReadString(handle);
      string fields[];
      if(StringSplit(line,StringGetCharacter("\t",0),fields)<10) continue;
      if(fields[1]==StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN)) &&
         fields[2]==AccountInfoString(ACCOUNT_SERVER) &&
         fields[3]==g_ctn_recovery_symbol &&
         fields[4]==StringFormat("%I64u",g_ctn_recovery_magic) &&
         fields[5]==StringFormat("%I64u",cycle_id) &&
         fields[7]=="NEW_CYCLE_T1_CONFIRMED")
      {
         found=true;
         break;
      }
   }
   FileClose(handle);
   return found;
}

bool CTN_RecoveryLogHasCycleStart(const ulong cycle_id)
{
   return CTN_RecoveryLogFileHasCycleStart(g_ctn_recovery_log_file,cycle_id);
}

// Новый журнал сначала полностью записывается и проверяется под временным
// именем. Старый журнал заменяется только после подтверждения snapshot T1.
bool CTN_RecoveryReplaceLogWithCycleStart(const ulong cycle_id,const int state)
{
   if(!g_ctn_recovery_storage_ready || cycle_id==0 ||
      g_ctn_recovery_log_temp=="")
      return false;

   FileDelete(g_ctn_recovery_log_temp,CTN_StorageLocationFlag());
   int handle=FileOpen(g_ctn_recovery_log_temp,
                       FILE_WRITE|FILE_CSV|FILE_ANSI|CTN_StorageLocationFlag(),'\t');
   if(handle==INVALID_HANDLE) return false;
   uint written=FileWrite(handle,
              TimeToString(TimeLocal(),TIME_DATE|TIME_SECONDS),
              StringFormat("%I64d",AccountInfoInteger(ACCOUNT_LOGIN)),
              AccountInfoString(ACCOUNT_SERVER),
              g_ctn_recovery_symbol,
              StringFormat("%I64u",g_ctn_recovery_magic),
              StringFormat("%I64u",cycle_id),
              IntegerToString(state),
              "NEW_CYCLE_T1_CONFIRMED",
              "0",
              "T1 confirmed: 2 market positions and 4 pending orders.");
   FileFlush(handle);
   ulong size=FileSize(handle);
   FileClose(handle);
   if(written==0 || size==0 ||
      !CTN_RecoveryLogFileHasCycleStart(g_ctn_recovery_log_temp,cycle_id))
   {
      FileDelete(g_ctn_recovery_log_temp,CTN_StorageLocationFlag());
      return false;
   }

   if(!FileMove(g_ctn_recovery_log_temp,CTN_StorageLocationFlag(),
                g_ctn_recovery_log_file,CTN_StorageLocationFlag()|FILE_REWRITE))
      return false;
   return CTN_RecoveryLogHasCycleStart(cycle_id);
}

bool CTN_RecoveryBeginConfirmedCycle(const ulong magic,const string symbol,
                                     const ulong cycle_id,const ulong checkpoint_sequence,
                                     const int state,const int direction,const double t1,
                                     const int generation,const double recovery_previous_point,
                                     const double recovery_latest_point,const double recovery_target_point)
{
   if(state!=2 || cycle_id==0 || checkpoint_sequence==0 ||
      !g_ctn_recovery_storage_ready || g_ctn_recovery_storage_corrupt)
      return false;

   // Перед очисткой журнала повторно читаем файл состояния с диска и
   // подтверждаем, что в нём уже находится именно новый подтверждённый T1.
   // Старый state не удаляется: SaveState() уже записал новый snapshot после
   // подтверждения всех шести торговых объектов.
   if(!CTN_RecoveryInit(magic,symbol) ||
      !CTN_RecoverySnapshotMatches(true,cycle_id,checkpoint_sequence,state,
                                    direction,t1,generation,recovery_previous_point,
                                    recovery_latest_point,recovery_target_point))
      return false;

   // Повторный вызов после рестарта идемпотентен только при совпадении
   // нового snapshot и подтверждённой записи старта в новом журнале.
   if(CTN_RecoveryLogHasCycleStart(cycle_id))
      return true;

   // Новый журнал подготовлен отдельно; старый сохраняется до его проверки.
   return CTN_RecoveryReplaceLogWithCycleStart(cycle_id,state);
}

#endif // CTN_RECOVERY_MANAGER_MQH
