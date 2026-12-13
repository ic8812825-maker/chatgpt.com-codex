#ifndef CTN_FINANCIAL_LEDGER_MQH
#define CTN_FINANCIAL_LEDGER_MQH

#include "CTNRecoveryManager.mqh"

// Точный сборщик PositionBook объявлен здесь, поскольку ledger подключается раньше PositionBook.
bool CTN_CollectCyclePositionInventoryExact(const string symbol,const ulong magic,
                                            ulong &position_ids[],
                                            ulong &opening_orders[],
                                            int &position_count,const bool verify_live_inventory);

// Финансовый ledger хранится в постоянном файловом sandbox: в тестере —
// локально у агента, на графике — в FILE_COMMON. Terminal Global Variables
// могут автоматически удаляться после длительного отсутствия доступа.
// P_ACCUMULATED пересчитывается по уникальным deal ticket из истории.

struct CTN_FINANCIAL_STATE
{
   long   login;
   string server;
   string symbol;
   ulong  magic;
   ulong  cycle_id;
   datetime cycle_start;
   bool   loss_ready;
   ulong  loser_position_id;
   double initial_loss;
   string t2_loss_deal_tickets;
   bool   target_reached;
   bool   target_event_logged;
};

bool CTN_FinancialReadState(const ulong magic,const string symbol,
                            const ulong cycle_id,CTN_FINANCIAL_STATE &state);

string CTN_FinancialStateFile(const ulong magic,const string symbol,
                              const ulong cycle_id)
{
   string identity=StringFormat("%I64d|%s|%s|%I64u|%I64u",
                   AccountInfoInteger(ACCOUNT_LOGIN),
                   AccountInfoString(ACCOUNT_SERVER),symbol,magic,cycle_id);
   uint hash=CTN_RecoveryHash(identity);
   return StringFormat("CTN_Financial_Ledger_%08X_%I64u.dat",hash,cycle_id);
}

string CTN_FinancialField(const string &body,const string key)
{
   string lines[];
   int count=StringSplit(body,StringGetCharacter("\n",0),lines);
   string prefix=key+"=";
   for(int i=0;i<count;i++)
      if(StringFind(lines[i],prefix)==0)
         return StringSubstr(lines[i],StringLen(prefix));
   return "";
}

bool CTN_FinancialWriteState(const CTN_FINANCIAL_STATE &state)
{
   string file=CTN_FinancialStateFile(state.magic,state.symbol,state.cycle_id);
   string temp=file+".tmp";
   if(StringLen(file)>63 || state.login<=0 || state.server=="" ||
      state.symbol=="" || state.magic==0 || state.cycle_id==0 ||
      state.cycle_start<=0 || StringFind(state.server,"\n")>=0 ||
      StringFind(state.symbol,"\n")>=0)
   {
      PrintFormat("FINANCIAL LEDGER: некорректные входные данные. file_len=%d login=%I64d server_empty=%s symbol_empty=%s magic=%I64u cycle_id=%I64u cycle_start=%I64d.",
                  StringLen(file),state.login,(state.server=="" ? "true" : "false"),
                  (state.symbol=="" ? "true" : "false"),state.magic,
                  state.cycle_id,(long)state.cycle_start);
      return false;
   }

   string body="CTN_FINANCIAL_LEDGER_V2\n";
   body+="login="+StringFormat("%I64d",state.login)+"\n";
   body+="server="+state.server+"\n";
   body+="symbol="+state.symbol+"\n";
   body+="magic="+StringFormat("%I64u",state.magic)+"\n";
   body+="cycle_id="+StringFormat("%I64u",state.cycle_id)+"\n";
   body+="cycle_start="+StringFormat("%I64d",(long)state.cycle_start)+"\n";
   body+="loss_ready="+IntegerToString(state.loss_ready ? 1 : 0)+"\n";
   body+="loser_position_id="+StringFormat("%I64u",state.loser_position_id)+"\n";
   body+="initial_loss="+DoubleToString(state.initial_loss,16)+"\n";
   body+="t2_loss_deal_tickets="+state.t2_loss_deal_tickets+"\n";
   body+="target_reached="+IntegerToString(state.target_reached ? 1 : 0)+"\n";
   body+="target_event_logged="+IntegerToString(state.target_event_logged ? 1 : 0)+"\n";
   string complete=body+"checksum="+StringFormat("%u",CTN_RecoveryHash(body))+"\n";

   FileDelete(temp,CTN_StorageLocationFlag());
   ResetLastError();
   int handle=FileOpen(temp,FILE_WRITE|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE)
   {
      PrintFormat("FINANCIAL LEDGER: FileOpen временного файла не выполнен. file=%s error=%d tester=%s.",
                  temp,GetLastError(),(bool)MQLInfoInteger(MQL_TESTER) ? "true" : "false");
      return false;
   }
   uint written=FileWriteString(handle,complete);
   FileFlush(handle);
   ulong size=FileSize(handle);
   FileClose(handle);
   if(written==0 || size<(ulong)StringLen(complete))
   {
      PrintFormat("FINANCIAL LEDGER: неполная запись временного файла. written=%u expected_chars=%d file_size=%I64u.",
                  written,StringLen(complete),size);
      FileDelete(temp,CTN_StorageLocationFlag());
      return false;
   }
   ResetLastError();
   if(!FileMove(temp,CTN_StorageLocationFlag(),file,CTN_StorageLocationFlag()|FILE_REWRITE))
   {
      PrintFormat("FINANCIAL LEDGER: FileMove временного файла не выполнен. source=%s target=%s error=%d.",
                  temp,file,GetLastError());
      FileDelete(temp,CTN_StorageLocationFlag());
      return false;
   }
   if(!FileIsExist(file,CTN_StorageLocationFlag()))
   {
      PrintFormat("FINANCIAL LEDGER: целевой файл отсутствует после FileMove. file=%s.",file);
      return false;
   }

   CTN_FINANCIAL_STATE verify;
   ResetLastError();
   if(!CTN_FinancialReadState(state.magic,state.symbol,state.cycle_id,verify))
   {
      PrintFormat("FINANCIAL LEDGER: контрольное чтение записанного снимка не прошло. file=%s exists=%s error=%d; проверьте формат, checksum и поля файла.",
                  file,FileIsExist(file,CTN_StorageLocationFlag()) ? "true" : "false",GetLastError());
      return false;
   }
   bool matches=(verify.login==state.login && verify.server==state.server &&
                 verify.symbol==state.symbol && verify.magic==state.magic &&
                 verify.cycle_id==state.cycle_id &&
                 verify.cycle_start==state.cycle_start &&
                 verify.loss_ready==state.loss_ready &&
                 verify.loser_position_id==state.loser_position_id &&
                 verify.initial_loss==state.initial_loss &&
                 verify.t2_loss_deal_tickets==state.t2_loss_deal_tickets &&
                 verify.target_reached==state.target_reached &&
                 verify.target_event_logged==state.target_event_logged);
   if(!matches)
      PrintFormat("FINANCIAL LEDGER: поля снимка после чтения не совпали. login=%s server=%s symbol=%s magic=%s cycle_id=%s cycle_start=%s.",
                  verify.login==state.login ? "ok" : "different",
                  verify.server==state.server ? "ok" : "different",
                  verify.symbol==state.symbol ? "ok" : "different",
                  verify.magic==state.magic ? "ok" : "different",
                  verify.cycle_id==state.cycle_id ? "ok" : "different",
                  verify.cycle_start==state.cycle_start ? "ok" : "different");
   return matches;
}

bool CTN_FinancialReadState(const ulong magic,const string symbol,
                            const ulong cycle_id,CTN_FINANCIAL_STATE &state)
{
   string file=CTN_FinancialStateFile(magic,symbol,cycle_id);
   if(!FileIsExist(file,CTN_StorageLocationFlag())) return false;
   int handle=FileOpen(file,FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE) return false;
   string content="";
   while(!FileIsEnding(handle))
   {
      content+=FileReadString(handle);
      if(!FileIsEnding(handle)) content+="\n";
   }
   FileClose(handle);

   int checksum_pos=StringFind(content,"checksum=");
   if(checksum_pos<=0) return false;
   string body=StringSubstr(content,0,checksum_pos);
   string checksum=StringSubstr(content,checksum_pos+9);
   StringReplace(checksum,"\r","");
   StringReplace(checksum,"\n","");
   if(StringToInteger(checksum)!=(long)CTN_RecoveryHash(body)) return false;
   string lines[];
   int count=StringSplit(body,StringGetCharacter("\n",0),lines);
   if(count<2 || lines[0]!="CTN_FINANCIAL_LEDGER_V2") return false;

   // t2_loss_deal_tickets is intentionally empty in the initial T1 snapshot.
   // Validate that the key exists, but do not require a non-empty value until
   // loss_ready becomes true.
   string required_fields[9]={"login","server","symbol","magic","cycle_id",
                              "cycle_start","loss_ready","loser_position_id",
                              "initial_loss"};
   for(int f=0;f<9;f++)
      if(CTN_FinancialField(body,required_fields[f])=="") return false;
   if(StringFind(body,"t2_loss_deal_tickets=")<0) return false;

   state.login=(long)StringToInteger(CTN_FinancialField(body,"login"));
   state.server=CTN_FinancialField(body,"server");
   state.symbol=CTN_FinancialField(body,"symbol");
   state.magic=(ulong)StringToInteger(CTN_FinancialField(body,"magic"));
   state.cycle_id=(ulong)StringToInteger(CTN_FinancialField(body,"cycle_id"));
   state.cycle_start=(datetime)StringToInteger(CTN_FinancialField(body,"cycle_start"));
   int ready=(int)StringToInteger(CTN_FinancialField(body,"loss_ready"));
   state.loss_ready=(ready==1);
   state.loser_position_id=(ulong)StringToInteger(CTN_FinancialField(body,"loser_position_id"));
   state.initial_loss=StringToDouble(CTN_FinancialField(body,"initial_loss"));
   state.t2_loss_deal_tickets=CTN_FinancialField(body,"t2_loss_deal_tickets");
   string target_flag=CTN_FinancialField(body,"target_reached");
   string target_log_flag=CTN_FinancialField(body,"target_event_logged");
   // Старый V1 snapshot без target flags читается как незавершённый.
   if((target_flag=="")!=(target_log_flag=="")) return false;
   int target_value=(target_flag=="" ? 0 : (int)StringToInteger(target_flag));
   int target_log_value=(target_log_flag=="" ? 0 : (int)StringToInteger(target_log_flag));
   if((target_value!=0 && target_value!=1) ||
      (target_log_value!=0 && target_log_value!=1) ||
      (target_log_value==1 && target_value==0)) return false;
   state.target_reached=(target_value==1);
   state.target_event_logged=(target_log_value==1);

   return state.login==AccountInfoInteger(ACCOUNT_LOGIN) &&
          state.server==AccountInfoString(ACCOUNT_SERVER) &&
          state.symbol==symbol && state.magic==magic &&
          state.cycle_id==cycle_id && state.cycle_start>0 &&
          (ready==0 || ready==1) &&
          (state.loss_ready ?
             (state.loser_position_id>0 && state.initial_loss>0.0 &&
              MathIsValidNumber(state.initial_loss) && StringLen(state.t2_loss_deal_tickets)>2 &&
               StringGetCharacter(state.t2_loss_deal_tickets,0)==StringGetCharacter("|",0) &&
               StringGetCharacter(state.t2_loss_deal_tickets,StringLen(state.t2_loss_deal_tickets)-1)==StringGetCharacter("|",0)) :
              (state.loser_position_id==0 && state.initial_loss==0.0 &&
               state.t2_loss_deal_tickets==""));
}

bool CTN_FinancialLedgerValidateCycle(const ulong magic,const string symbol,
                                      const ulong cycle_id)
{
   CTN_FINANCIAL_STATE state;
   return CTN_FinancialReadState(magic,symbol,cycle_id,state);
}

bool CTN_FinancialLedgerBegin(const ulong magic,const string symbol,
                              const ulong cycle_id)
{
   CTN_FINANCIAL_STATE state;
   bool tester_mode=(bool)MQLInfoInteger(MQL_TESTER);
   // На графике повторный вызов для существующего Cycle ID идемпотентен.
   // В тестере новый BuildT1 всегда резервирует новый цикл до торговых запросов,
   // но тестовый агент может сохранить файлы предыдущего прохода с тем же ID.
   // Поэтому новый тестовый цикл создаёт новый ledger поверх старого файла.
   if(!tester_mode)
   {
      if(CTN_FinancialReadState(magic,symbol,cycle_id,state))
         return true;
      string existing_file=CTN_FinancialStateFile(magic,symbol,cycle_id);
      if(FileIsExist(existing_file,CTN_StorageLocationFlag()))
         return false; // повреждённый live-файл не перезаписываем
   }

   state.login=AccountInfoInteger(ACCOUNT_LOGIN);
   state.server=AccountInfoString(ACCOUNT_SERVER);
   state.symbol=symbol;
   state.magic=magic;
   state.cycle_id=cycle_id;
   state.cycle_start=TimeCurrent();
   state.loss_ready=false;
   state.loser_position_id=0;
   state.initial_loss=0.0;
   state.t2_loss_deal_tickets="";
   state.target_reached=false;
   state.target_event_logged=false;
   if(state.cycle_start<=0)
   {
      PrintFormat("FINANCIAL LEDGER: TimeCurrent вернул недопустимое время начала цикла (%I64d).",
                  (long)state.cycle_start);
      return false;
   }
   // Snapshot создаётся после Commit Cycle ID и до первого торгового запроса.
   return CTN_FinancialWriteState(state);
}

bool CTN_FinancialLedgerFixInitialLoss(const ulong magic,const string symbol,
                                       const ulong cycle_id,const ulong loser_id)
{
   CTN_FINANCIAL_STATE state;
   if(!CTN_FinancialReadState(magic,symbol,cycle_id,state) || loser_id==0)
      return false;
   if(state.loss_ready)
      return state.loser_position_id==loser_id &&
             state.initial_loss>0.0 && StringLen(state.t2_loss_deal_tickets)>2;

   if(!HistorySelect(0,TimeCurrent())) return false;
   double gross=0.0,exit_volume=0.0,entry_volume=0.0;
   string boundary_tickets="|";
   int boundary_count=0;
   bool opening_deal_found=false;
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=loser_id ||
         HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_IN)
      {
         if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic) return false;
         opening_deal_found=true;
         entry_volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
         continue;
      }
      if(entry==DEAL_ENTRY_INOUT) return false;
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) continue;
      // POSITION_IDENTIFIER уже привязывает выход к исходной позиции.
      // Не фильтруем closing DEAL_MAGIC: ручной/внешний выход может иметь
      // другой magic, но остаётся фактическим результатом именно этой позиции.
      gross+=HistoryDealGetDouble(deal,DEAL_PROFIT);
      exit_volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
      boundary_tickets+=StringFormat("%I64u|",deal);
      boundary_count++;
   }
   double volume_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double volume_tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   if(!opening_deal_found || entry_volume<=0.0 ||
      MathAbs(exit_volume-entry_volume)>volume_tolerance ||
      gross>=0.0 || boundary_count<=0) return false;

   state.loss_ready=true;
   state.loser_position_id=loser_id;
   state.initial_loss=MathAbs(gross);
   state.t2_loss_deal_tickets=boundary_tickets;
   state.target_reached=false;
   state.target_event_logged=false;
   if(!CTN_FinancialWriteState(state)) return false;
   if(!CTN_RecoveryLogEvent("INITIAL_T2_LOSS_FIXED",cycle_id,3,
                            StringFormat("position_id=%I64u gross_loss=%.8f exit_deals=%d deal_tickets=%s",
                                          loser_id,state.initial_loss,boundary_count,boundary_tickets)))
      return false;
   return true;
}

bool CTN_FinancialLedgerRefresh(const ulong magic,const string symbol,
                                const ulong cycle_id,double &accumulated,
                                double &target)
{
   accumulated=0.0;
   target=0.0;
   CTN_FINANCIAL_STATE state;
   if(!CTN_FinancialReadState(magic,symbol,cycle_id,state) || !state.loss_ready)
      return false;
   // PositionBook является единственным источником состава позиций цикла.
   // Здесь исключается только отдельно зафиксированная убыточная нога T2;
   // все остальные закрывающие сделки сопоставляются по POSITION_IDENTIFIER.
   ulong registered_positions[];
   ulong registered_opening_orders[];
   int registered_count=0;
   if(!CTN_CollectCyclePositionInventoryExact(symbol,magic,
                                              registered_positions,
                                              registered_opening_orders,
                                              registered_count,true))
      return false;
   // HistorySelectByPosition внутри точного сборщика меняет выбранный набор
   // сделок. Для финансового пересчёта заново выбираем всю историю; членство
   // в цикле далее определяется только POSITION_IDENTIFIER, не датой.
   if(!HistorySelect(0,TimeCurrent())) return false;

   ulong cycle_positions[];
   for(int i=0;i<registered_count;i++)
   {
      ulong position_id=registered_positions[i];
      if(position_id==0) return false;
      if(position_id==state.loser_position_id) continue;
      int n=ArraySize(cycle_positions);
      if(ArrayResize(cycle_positions,n+1)!=n+1) return false;
      cycle_positions[n]=position_id;
   }

   // Каждый deal ticket в истории уникален; повторный полный пересчёт
   // идемпотентен и не требует mutable accumulator.
   int boundary_seen=0;
   double boundary_gross=0.0;
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0 || HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      bool belongs_to_cycle=false;
      for(int j=0;j<ArraySize(cycle_positions);j++)
         if(cycle_positions[j]==position_id) { belongs_to_cycle=true; break; }

      bool has_strategy_magic=
         ((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)==magic);
      if(entry==DEAL_ENTRY_INOUT)
      {
         // Встречное исполнение блокирует ledger только если оно относится
         // к позиции текущего цикла или помечено Magic этой стратегии.
         if(position_id==state.loser_position_id || belongs_to_cycle ||
            has_strategy_magic)
            return false;
         continue;
      }
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) continue;
      if(position_id==state.loser_position_id)
      {
         string exact_ticket=StringFormat("|%I64u|",deal);
         if(StringFind(state.t2_loss_deal_tickets,exact_ticket)<0) return false;
         boundary_seen++;
         boundary_gross+=HistoryDealGetDouble(deal,DEAL_PROFIT);
         continue;
      }
      if(!belongs_to_cycle)
      {
         // Закрывающая сделка с Magic стратегии, которую нельзя связать с
         // открытием этого цикла, делает финансовую историю неоднозначной.
         if(has_strategy_magic) return false;
         continue;
      }
      accumulated+=HistoryDealGetDouble(deal,DEAL_PROFIT);
   }
   int stored_boundary_count=0;
   for(int p=0;p<StringLen(state.t2_loss_deal_tickets);p++)
      if(StringGetCharacter(state.t2_loss_deal_tickets,p)==StringGetCharacter("|",0))
         stored_boundary_count++;
   stored_boundary_count--;
   if(boundary_seen<=0 || boundary_seen!=stored_boundary_count ||
      MathAbs(MathAbs(boundary_gross)-state.initial_loss)>MathMax(0.00000001,state.initial_loss*1.0e-10))
      return false;
   target=2.0*MathAbs(state.initial_loss);
   return MathIsValidNumber(accumulated) && MathIsValidNumber(target) && target>0.0;
}


bool CTN_FinancialLedgerMarkTargetReached(const ulong magic,const string symbol,
                                          const ulong cycle_id,
                                          const double accumulated,const double target)
{
   CTN_FINANCIAL_STATE state;
   if(!CTN_FinancialReadState(magic,symbol,cycle_id,state) || !state.loss_ready ||
      !MathIsValidNumber(accumulated) || !MathIsValidNumber(target) || target<=0.0)
      return false;
   double expected_target=2.0*MathAbs(state.initial_loss);
   double tolerance=MathMax(0.00000001,MathAbs(expected_target)*1.0e-10);
   if(MathAbs(target-expected_target)>tolerance || accumulated<target)
      return false;

   if(!state.target_reached)
   {
      state.target_reached=true;
      if(!CTN_FinancialWriteState(state)) return false;
   }
   if(!state.target_event_logged)
   {
      if(!CTN_RecoveryLogEvent("FINANCIAL_TARGET_REACHED",cycle_id,5,
                               StringFormat("P_ACCUMULATED=%.8f P_TARGET=%.8f",
                                            accumulated,target)))
         return false;
      state.target_event_logged=true;
      if(!CTN_FinancialWriteState(state)) return false;
   }
   return true;
}

bool CTN_FinancialLedgerTargetReached(const ulong magic,const string symbol,
                                      const ulong cycle_id)
{
   CTN_FINANCIAL_STATE state;
   return CTN_FinancialReadState(magic,symbol,cycle_id,state) &&
          state.loss_ready && state.target_reached && state.target_event_logged;
}

// target_reached хранит исторический факт. Ликвидацию разрешает только
// повторная проверка текущей реализованной суммы после всех закрытий.
bool CTN_FinancialLedgerCurrentTargetReached(const ulong magic,const string symbol,
                                             const ulong cycle_id,
                                             double &accumulated,double &target)
{
   accumulated=0.0;
   target=0.0;
   if(!CTN_FinancialLedgerRefresh(magic,symbol,cycle_id,accumulated,target))
      return false;
   return (accumulated>=target);
}

#endif // CTN_FINANCIAL_LEDGER_MQH
