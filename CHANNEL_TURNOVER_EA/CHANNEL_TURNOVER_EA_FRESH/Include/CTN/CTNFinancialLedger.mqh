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
   bool   initial_loss_event_logged;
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
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","WriteState","INVALID_SNAPSHOT_FIELDS",
                        state.magic,state.symbol,state.cycle_id,0,0,0,
                        StringFormat("file='%s' file_length=%d login=%I64d server_empty=%s symbol_empty=%s cycle_start=%I64d",
                                     file,StringLen(file),state.login,
                                     (state.server=="" ? "true" : "false"),
                                     (state.symbol=="" ? "true" : "false"),
                                     (long)state.cycle_start));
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
   body+="initial_loss_event_logged="+IntegerToString(state.initial_loss_event_logged ? 1 : 0)+"\n";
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
      int err=GetLastError();
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","WriteState","TEMP_FILE_OPEN_FAILED",
                        state.magic,state.symbol,state.cycle_id,0,0,0,
                        StringFormat("temp='%s' target='%s' error=%d description='%s' tester=%s storage_flag=%d",
                                     temp,file,err,ErrorDescription(err),
                                     ((bool)MQLInfoInteger(MQL_TESTER) ? "true" : "false"),
                                     CTN_StorageLocationFlag()));
      PrintFormat("FINANCIAL LEDGER: FileOpen временного файла не выполнен. file=%s error=%d tester=%s.",
                  temp,err,(bool)MQLInfoInteger(MQL_TESTER) ? "true" : "false");
      return false;
   }
   uint written=FileWriteString(handle,complete);
   FileFlush(handle);
   ulong size=FileSize(handle);
   FileClose(handle);
   if(written==0 || size<(ulong)StringLen(complete))
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","WriteState","TEMP_FILE_WRITE_INCOMPLETE",
                        state.magic,state.symbol,state.cycle_id,0,0,0,
                        StringFormat("temp='%s' written=%u expected_chars=%d file_size=%I64u",
                                     temp,written,StringLen(complete),size));
      PrintFormat("FINANCIAL LEDGER: неполная запись временного файла. written=%u expected_chars=%d file_size=%I64u.",
                  written,StringLen(complete),size);
      FileDelete(temp,CTN_StorageLocationFlag());
      return false;
   }
   ResetLastError();
   if(!FileMove(temp,CTN_StorageLocationFlag(),file,CTN_StorageLocationFlag()|FILE_REWRITE))
   {
      int err=GetLastError();
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","WriteState","ATOMIC_FILE_MOVE_FAILED",
                        state.magic,state.symbol,state.cycle_id,0,0,0,
                        StringFormat("source='%s' target='%s' error=%d description='%s'",
                                     temp,file,err,ErrorDescription(err)));
      PrintFormat("FINANCIAL LEDGER: FileMove временного файла не выполнен. source=%s target=%s error=%d.",
                  temp,file,err);
      FileDelete(temp,CTN_StorageLocationFlag());
      return false;
   }
   if(!FileIsExist(file,CTN_StorageLocationFlag()))
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","WriteState","TARGET_FILE_MISSING_AFTER_MOVE",
                        state.magic,state.symbol,state.cycle_id,0,0,0,
                        StringFormat("target='%s' temp='%s'",file,temp));
      PrintFormat("FINANCIAL LEDGER: целевой файл отсутствует после FileMove. file=%s.",file);
      return false;
   }

   CTN_FINANCIAL_STATE verify;
   ResetLastError();
   if(!CTN_FinancialReadState(state.magic,state.symbol,state.cycle_id,verify))
   {
      int err=GetLastError();
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","WriteState","SNAPSHOT_READBACK_FAILED",
                        state.magic,state.symbol,state.cycle_id,0,0,0,
                        StringFormat("file='%s' exists=%s error=%d description='%s'",
                                     file,(FileIsExist(file,CTN_StorageLocationFlag()) ? "true" : "false"),
                                     err,ErrorDescription(err)));
      PrintFormat("FINANCIAL LEDGER: контрольное чтение записанного снимка не прошло. file=%s exists=%s error=%d; проверьте формат, checksum и поля файла.",
                  file,FileIsExist(file,CTN_StorageLocationFlag()) ? "true" : "false",err);
      return false;
   }
   bool matches=(verify.login==state.login && verify.server==state.server &&
                 verify.symbol==state.symbol && verify.magic==state.magic &&
                 verify.cycle_id==state.cycle_id &&
                 verify.cycle_start==state.cycle_start &&
                 verify.loss_ready==state.loss_ready &&
                 verify.initial_loss_event_logged==state.initial_loss_event_logged &&
                 verify.loser_position_id==state.loser_position_id &&
                 verify.initial_loss==state.initial_loss &&
                 verify.t2_loss_deal_tickets==state.t2_loss_deal_tickets &&
                 verify.target_reached==state.target_reached &&
                 verify.target_event_logged==state.target_event_logged);
   if(!matches)
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","WriteState","SNAPSHOT_FIELD_READBACK_MISMATCH",
                        state.magic,state.symbol,state.cycle_id,0,0,0,
                        StringFormat("login=%s server=%s symbol=%s magic=%s cycle_id=%s cycle_start=%s loss_ready=%s initial_loss=%.12f target_reached=%s",
                                     (verify.login==state.login ? "ok" : "different"),
                                     (verify.server==state.server ? "ok" : "different"),
                                     (verify.symbol==state.symbol ? "ok" : "different"),
                                     (verify.magic==state.magic ? "ok" : "different"),
                                     (verify.cycle_id==state.cycle_id ? "ok" : "different"),
                                     (verify.cycle_start==state.cycle_start ? "ok" : "different"),
                                     (verify.loss_ready==state.loss_ready ? "ok" : "different"),
                                     state.initial_loss,
                                     (verify.target_reached==state.target_reached ? "ok" : "different")));
      PrintFormat("FINANCIAL LEDGER: поля снимка после чтения не совпали. login=%s server=%s symbol=%s magic=%s cycle_id=%s cycle_start=%s.",
                  verify.login==state.login ? "ok" : "different",
                  verify.server==state.server ? "ok" : "different",
                  verify.symbol==state.symbol ? "ok" : "different",
                  verify.magic==state.magic ? "ok" : "different",
                  verify.cycle_id==state.cycle_id ? "ok" : "different",
                  verify.cycle_start==state.cycle_start ? "ok" : "different");
   }
   return matches;
}

bool CTN_FinancialReadState(const ulong magic,const string symbol,
                            const ulong cycle_id,CTN_FINANCIAL_STATE &state)
{
   string file=CTN_FinancialStateFile(magic,symbol,cycle_id);
   if(!FileIsExist(file,CTN_StorageLocationFlag()))
   {
      CTN_LogDiagnostic("ERROR","FinancialLedger","ReadState","SNAPSHOT_FILE_NOT_FOUND",
                        magic,symbol,cycle_id,0,0,0,StringFormat("file='%s'",file));
      return false;
   }
   ResetLastError();
   int handle=FileOpen(file,FILE_READ|FILE_TXT|FILE_ANSI|CTN_StorageLocationFlag());
   if(handle==INVALID_HANDLE)
   {
      int err=GetLastError();
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","ReadState","SNAPSHOT_FILE_OPEN_FAILED",
                        magic,symbol,cycle_id,0,0,0,
                        StringFormat("file='%s' error=%d description='%s'",
                                     file,err,ErrorDescription(err)));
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
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","ReadState","CHECKSUM_FIELD_MISSING",
                        magic,symbol,cycle_id,0,0,0,
                        StringFormat("file='%s' content_length=%d",file,StringLen(content)));
      return false;
   }
   string body=StringSubstr(content,0,checksum_pos);
   string checksum=StringSubstr(content,checksum_pos+9);
   StringReplace(checksum,"\r","");
   StringReplace(checksum,"\n","");
   long stored_checksum=StringToInteger(checksum);
   uint calculated_checksum=CTN_RecoveryHash(body);
   if(stored_checksum!=(long)calculated_checksum)
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","ReadState","CHECKSUM_MISMATCH",
                        magic,symbol,cycle_id,0,0,0,
                        StringFormat("file='%s' stored_checksum=%I64d calculated_checksum=%u body_length=%d",
                                     file,stored_checksum,calculated_checksum,StringLen(body)));
      return false;
   }
   string lines[];
   int count=StringSplit(body,StringGetCharacter("\n",0),lines);
   if(count<2 || lines[0]!="CTN_FINANCIAL_LEDGER_V2")
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","ReadState","UNSUPPORTED_OR_TRUNCATED_FILE_FORMAT",
                        magic,symbol,cycle_id,0,0,0,
                        StringFormat("file='%s' line_count=%d header='%s'",
                                     file,count,(count>0 ? lines[0] : "")));
      return false;
   }

   // t2_loss_deal_tickets is intentionally empty in the initial T1 snapshot.
   // Validate that the key exists, but do not require a non-empty value until
   // loss_ready becomes true.
   string required_fields[9]={"login","server","symbol","magic","cycle_id",
                              "cycle_start","loss_ready","loser_position_id",
                              "initial_loss"};
   for(int f=0;f<9;f++)
   {
      if(CTN_FinancialField(body,required_fields[f])=="")
      {
         CTN_LogDiagnostic("CRITICAL","FinancialLedger","ReadState","REQUIRED_FIELD_MISSING",
                           magic,symbol,cycle_id,0,0,0,
                           StringFormat("file='%s' field='%s'",file,required_fields[f]));
         return false;
      }
   }
   if(StringFind(body,"t2_loss_deal_tickets=")<0)
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","ReadState","T2_DEAL_TICKETS_FIELD_MISSING",
                        magic,symbol,cycle_id,0,0,0,StringFormat("file='%s'",file));
      return false;
   }

   state.login=(long)StringToInteger(CTN_FinancialField(body,"login"));
   state.server=CTN_FinancialField(body,"server");
   state.symbol=CTN_FinancialField(body,"symbol");
   state.magic=(ulong)StringToInteger(CTN_FinancialField(body,"magic"));
   state.cycle_id=(ulong)StringToInteger(CTN_FinancialField(body,"cycle_id"));
   state.cycle_start=(datetime)StringToInteger(CTN_FinancialField(body,"cycle_start"));
   int ready=(int)StringToInteger(CTN_FinancialField(body,"loss_ready"));
   state.loss_ready=(ready==1);
   // Optional field keeps existing V2 snapshots readable. If an older
   // snapshot has loss_ready=true but no event marker, the event is retried.
   string initial_event_flag=CTN_FinancialField(body,"initial_loss_event_logged");
   int initial_event_value=(initial_event_flag=="" ? 0 : (int)StringToInteger(initial_event_flag));
   state.initial_loss_event_logged=(initial_event_value==1);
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

   return (initial_event_value==0 || initial_event_value==1) &&
          (!state.initial_loss_event_logged || state.loss_ready) &&
          state.login==AccountInfoInteger(ACCOUNT_LOGIN) &&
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
   state.initial_loss_event_logged=false;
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
   if(!CTN_FinancialReadState(magic,symbol,cycle_id,state))
   {
      PrintFormat("FINANCIAL LEDGER: не удалось прочитать исходный снимок T2. cycle_id=%I64u error=%d.",
                  cycle_id,GetLastError());
      return false;
   }
   if(loser_id==0 || magic==0 || symbol=="")
   {
      PrintFormat("FINANCIAL LEDGER: недопустимые параметры фиксации T2. magic=%I64u symbol=%s cycle_id=%I64u loser_position_id=%I64u.",
                  magic,symbol,cycle_id,loser_id);
      return false;
   }

   // Получаем только историю конкретной позиции по неизменяемому
   // POSITION_IDENTIFIER. Дата/время не используется для определения членства.
   ResetLastError();
   if(!HistorySelectByPosition(loser_id))
   {
      PrintFormat("FINANCIAL LEDGER: HistorySelectByPosition не подтвердил историю исходной позиции T2. position_id=%I64u error=%d.",
                  loser_id,GetLastError());
      return false;
   }

   double gross=0.0,exit_volume=0.0,entry_volume=0.0;
   string boundary_tickets="|";
   int boundary_count=0;
   bool opening_deal_found=false;
   int selected_deals=HistoryDealsTotal();
   if(selected_deals<=0)
   {
      PrintFormat("FINANCIAL LEDGER: история позиции T2 пуста. position_id=%I64u deals=%d.",
                  loser_id,selected_deals);
      HistorySelect(0,TimeCurrent());
      return false;
   }

   for(int i=0;i<selected_deals;i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0)
      {
         PrintFormat("FINANCIAL LEDGER: не удалось получить тикет сделки позиции T2. position_id=%I64u index=%d total=%d error=%d.",
                     loser_id,i,selected_deals,GetLastError());
         HistorySelect(0,TimeCurrent());
         return false;
      }
      ulong deal_position=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      string deal_symbol=HistoryDealGetString(deal,DEAL_SYMBOL);
      if(deal_position!=loser_id || deal_symbol!=symbol)
      {
         PrintFormat("FINANCIAL LEDGER: HistorySelectByPosition вернул постороннюю сделку. deal=%I64u position_id=%I64u expected_position_id=%I64u symbol=%s expected_symbol=%s.",
                     deal,deal_position,loser_id,deal_symbol,symbol);
         HistorySelect(0,TimeCurrent());
         return false;
      }

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
      if(!MathIsValidNumber(volume) || volume<=0.0)
      {
         PrintFormat("FINANCIAL LEDGER: недопустимый объём сделки исходной позиции. deal=%I64u volume=%.8f.",
                     deal,volume);
         HistorySelect(0,TimeCurrent());
         return false;
      }

      if(entry==DEAL_ENTRY_IN)
      {
         if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic)
         {
            PrintFormat("FINANCIAL LEDGER: входная сделка исходной позиции имеет чужой Magic. deal=%I64u position_id=%I64u deal_magic=%I64u expected_magic=%I64u.",
                        deal,loser_id,(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC),magic);
            HistorySelect(0,TimeCurrent());
            return false;
         }
         opening_deal_found=true;
         entry_volume+=volume;
         continue;
      }
      if(entry==DEAL_ENTRY_INOUT)
      {
         PrintFormat("FINANCIAL LEDGER: встречное исполнение INOUT делает исходную позицию неоднозначной. deal=%I64u position_id=%I64u.",
                     deal,loser_id);
         HistorySelect(0,TimeCurrent());
         return false;
      }
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY)
      {
         PrintFormat("FINANCIAL LEDGER: неизвестный тип сделки в истории исходной позиции. deal=%I64u entry=%d.",
                     deal,(int)entry);
         HistorySelect(0,TimeCurrent());
         return false;
      }

      // Закрывающий DEAL_MAGIC намеренно не фильтруется: внешний/ручной
      // выход остаётся частью результата той же позиции по POSITION_IDENTIFIER.
      double profit=HistoryDealGetDouble(deal,DEAL_PROFIT);
      if(!MathIsValidNumber(profit))
      {
         PrintFormat("FINANCIAL LEDGER: недопустимый DEAL_PROFIT закрывающей сделки. deal=%I64u.",
                     deal);
         HistorySelect(0,TimeCurrent());
         return false;
      }
      string exact_ticket=StringFormat("|%I64u|",deal);
      if(StringFind(boundary_tickets,exact_ticket)>=0)
      {
         PrintFormat("FINANCIAL LEDGER: повторный тикет закрывающей сделки в выборке. deal=%I64u.",
                     deal);
         HistorySelect(0,TimeCurrent());
         return false;
      }
      // Для уже сохранённой границы проверяем членство каждого тикета,
      // но не зависим от порядка выдачи истории терминалом.
      if(state.loss_ready &&
         StringFind(state.t2_loss_deal_tickets,exact_ticket)<0)
      {
         PrintFormat("FINANCIAL LEDGER: обнаружена новая закрывающая сделка вне уже зафиксированной границы T2. deal=%I64u position_id=%I64u.",
                     deal,loser_id);
         HistorySelect(0,TimeCurrent());
         return false;
      }
      gross+=profit;
      exit_volume+=volume;
      boundary_tickets+=StringFormat("%I64u|",deal);
      boundary_count++;
   }

   // Возвращаем общую историю для последующих проверок PositionBook.
   ResetLastError();
   bool history_restored=HistorySelect(0,TimeCurrent());
   if(!history_restored)
   {
      PrintFormat("FINANCIAL LEDGER: не удалось восстановить общую выборку истории после анализа позиции T2. position_id=%I64u error=%d.",
                  loser_id,GetLastError());
      return false;
   }

   double volume_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double volume_tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   if(!opening_deal_found || entry_volume<=0.0 ||
      MathAbs(exit_volume-entry_volume)>volume_tolerance ||
      gross>=0.0 || boundary_count<=0)
   {
      PrintFormat("FINANCIAL LEDGER: строгая проверка исходного убытка T2 не пройдена. position_id=%I64u entry_found=%s entry_volume=%.8f exit_volume=%.8f tolerance=%.8f gross=%.8f exit_deals=%d.",
                  loser_id,opening_deal_found ? "true" : "false",
                  entry_volume,exit_volume,volume_tolerance,gross,boundary_count);
      return false;
   }

   // Повторный вызов не меняет уже зафиксированную границу: он доказывает,
   // что POSITION_IDENTIFIER, gross loss и полный набор exit deal tickets
   // совпадают с неизменяемым снимком.
   if(state.loss_ready)
   {
      int stored_ticket_count=0;
      for(int p=0;p<StringLen(state.t2_loss_deal_tickets);p++)
         if(StringGetCharacter(state.t2_loss_deal_tickets,p)==StringGetCharacter("|",0))
            stored_ticket_count++;
      stored_ticket_count--;
      double loss_tolerance=MathMax(0.00000001,state.initial_loss*1.0e-10);
      if(state.loser_position_id!=loser_id ||
         MathAbs(state.initial_loss-MathAbs(gross))>loss_tolerance ||
         stored_ticket_count!=boundary_count)
      {
         PrintFormat("FINANCIAL LEDGER: повторная сверка T2 не совпала с уже зафиксированной границей. position_id=%I64u stored_position_id=%I64u stored_loss=%.8f history_loss=%.8f stored_deals=%d history_deals=%d.",
                     loser_id,state.loser_position_id,state.initial_loss,
                     MathAbs(gross),stored_ticket_count,boundary_count);
         return false;
      }
   }
   else
   {
      state.loss_ready=true;
      state.loser_position_id=loser_id;
      state.initial_loss=MathAbs(gross);
      state.t2_loss_deal_tickets=boundary_tickets;
      state.target_reached=false;
      state.target_event_logged=false;
      state.initial_loss_event_logged=false;
      if(!CTN_FinancialWriteState(state))
      {
         PrintFormat("FINANCIAL LEDGER: не удалось надёжно сохранить снимок первоначального убытка T2. position_id=%I64u loss=%.8f.",
                     loser_id,state.initial_loss);
         return false;
      }
   }

   // Запись события и финансовый снимок — два отдельных устойчивых шага.
   // Если журнал временно недоступен, следующий вызов повторно проверит
   // те же deal tickets и продолжит с незавершённого шага, не теряя L.
   if(!state.initial_loss_event_logged)
   {
      if(!CTN_RecoveryLogEvent("INITIAL_T2_LOSS_FIXED",cycle_id,3,
                               StringFormat("position_id=%I64u gross_loss=%.8f exit_deals=%d deal_tickets=%s",
                                            loser_id,state.initial_loss,boundary_count,boundary_tickets)))
      {
         PrintFormat("FINANCIAL LEDGER: убыток T2 сохранён, но событие INITIAL_T2_LOSS_FIXED не записано. Повтор требуется; position_id=%I64u loss=%.8f.",
                     loser_id,state.initial_loss);
         return false;
      }
      state.initial_loss_event_logged=true;
      if(!CTN_FinancialWriteState(state))
      {
         PrintFormat("FINANCIAL LEDGER: событие T2 записано, но маркер его фиксации не сохранён. При повторе возможна дублирующая строка журнала; position_id=%I64u.",
                     loser_id);
         return false;
      }
   }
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
   {
      CTN_LogDiagnostic("ERROR","FinancialLedger","Refresh","LEDGER_STATE_MISSING_OR_LOSS_NOT_FIXED",
                        magic,symbol,cycle_id,0,0,0,
                        "Financial snapshot unavailable or initial T2 loss is not fixed");
      return false;
   }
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
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","EXACT_CYCLE_INVENTORY_FAILED",
                        magic,symbol,cycle_id,0,0,0,
                        StringFormat("registered_count=%d history_uncertain=%s inventory_ambiguous=%s",
                                     registered_count,
                                     (g_ctn_history_access_uncertain ? "true" : "false"),
                                     (g_ctn_order_inventory_ambiguous ? "true" : "false")));
      return false;
   }
   // HistorySelectByPosition внутри точного сборщика меняет выбранный набор
   // сделок. Для финансового пересчёта заново выбираем всю историю; членство
   // в цикле далее определяется только POSITION_IDENTIFIER, не датой.
   ResetLastError();
   if(!HistorySelect(0,TimeCurrent()))
   {
      int history_error=GetLastError();
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","FULL_HISTORY_SELECT_FAILED",
                        magic,symbol,cycle_id,0,0,0,
                        StringFormat("history_error=%d description='%s' registered_positions=%d",
                                     history_error,ErrorDescription(history_error),registered_count));
      return false;
   }

   ulong cycle_positions[];
   for(int i=0;i<registered_count;i++)
   {
      ulong position_id=registered_positions[i];
      if(position_id==0)
      {
         CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","ZERO_POSITION_ID_IN_REGISTERED_INVENTORY",
                           magic,symbol,cycle_id,0,0,0,
                           StringFormat("inventory_index=%d registered_count=%d",i,registered_count));
         return false;
      }
      if(position_id==state.loser_position_id) continue;
      int n=ArraySize(cycle_positions);
      if(ArrayResize(cycle_positions,n+1)!=n+1)
      {
         CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","CYCLE_POSITION_ARRAY_RESIZE_FAILED",
                           magic,symbol,cycle_id,0,0,position_id,
                           StringFormat("old_size=%d requested_size=%d",n,n+1));
         return false;
      }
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
         {
            CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","INOUT_DEAL_MAKES_CYCLE_AMBIGUOUS",
                              magic,symbol,cycle_id,0,deal,position_id,
                              StringFormat("deal_entry=%d deal_magic=%I64u belongs_to_cycle=%s",
                                           (int)entry,(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC),
                                           (belongs_to_cycle ? "true" : "false")));
            return false;
         }
         continue;
      }
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) continue;
      if(position_id==state.loser_position_id)
      {
         string exact_ticket=StringFormat("|%I64u|",deal);
         if(StringFind(state.t2_loss_deal_tickets,exact_ticket)<0)
         {
            CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","UNREGISTERED_T2_BOUNDARY_DEAL",
                              magic,symbol,cycle_id,0,deal,position_id,
                              StringFormat("stored_boundary_tickets='%s' deal_profit=%.8f",
                                           state.t2_loss_deal_tickets,
                                           HistoryDealGetDouble(deal,DEAL_PROFIT)));
            return false;
         }
         boundary_seen++;
         boundary_gross+=HistoryDealGetDouble(deal,DEAL_PROFIT);
         continue;
      }
      if(!belongs_to_cycle)
      {
         // Закрывающая сделка с Magic стратегии, которую нельзя связать с
         // открытием этого цикла, делает финансовую историю неоднозначной.
         if(has_strategy_magic)
         {
            CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","STRATEGY_EXIT_DEAL_NOT_IN_CYCLE_INVENTORY",
                              magic,symbol,cycle_id,0,deal,position_id,
                              StringFormat("deal_magic=%I64u deal_profit=%.8f",
                                           (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC),
                                           HistoryDealGetDouble(deal,DEAL_PROFIT)));
            return false;
         }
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
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","T2_BOUNDARY_RECONCILIATION_MISMATCH",
                        magic,symbol,cycle_id,0,0,state.loser_position_id,
                        StringFormat("boundary_seen=%d stored_boundary_count=%d boundary_gross=%.8f initial_loss=%.8f boundary_tickets='%s'",
                                     boundary_seen,stored_boundary_count,boundary_gross,
                                     state.initial_loss,state.t2_loss_deal_tickets));
      return false;
   }
   target=2.0*MathAbs(state.initial_loss);
   if(!MathIsValidNumber(accumulated) || !MathIsValidNumber(target) || target<=0.0)
   {
      CTN_LogDiagnostic("CRITICAL","FinancialLedger","Refresh","INVALID_FINANCIAL_TOTALS",
                        magic,symbol,cycle_id,0,0,0,
                        StringFormat("accumulated=%.12f target=%.12f initial_loss=%.12f",
                                     accumulated,target,state.initial_loss));
      return false;
   }
   CTN_LogDiagnostic("INFO","FinancialLedger","Refresh","FINANCIAL_TOTALS_REBUILT",
                     magic,symbol,cycle_id,0,0,0,
                     StringFormat("accumulated=%.8f target=%.8f registered_positions=%d boundary_deals=%d",
                                  accumulated,target,registered_count,boundary_seen));
   return true;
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
