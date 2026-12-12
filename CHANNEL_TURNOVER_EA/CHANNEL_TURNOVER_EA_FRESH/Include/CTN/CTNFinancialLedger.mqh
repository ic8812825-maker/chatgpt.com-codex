#ifndef CTN_FINANCIAL_LEDGER_MQH
#define CTN_FINANCIAL_LEDGER_MQH

// Финансовый ledger хранится в FILE_COMMON, а не только в Terminal Global
// Variables: последние могут автоматически удаляться после длительного
// отсутствия доступа. P_ACCUMULATED пересчитывается по уникальным deal ticket
// из истории, поэтому повторный OnTick/перезапуск не удваивает результат.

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
   long   baseline_msc;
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
      return false;

   string body="CTN_FINANCIAL_LEDGER_V1\n";
   body+="login="+StringFormat("%I64d",state.login)+"\n";
   body+="server="+state.server+"\n";
   body+="symbol="+state.symbol+"\n";
   body+="magic="+StringFormat("%I64u",state.magic)+"\n";
   body+="cycle_id="+StringFormat("%I64u",state.cycle_id)+"\n";
   body+="cycle_start="+StringFormat("%I64d",(long)state.cycle_start)+"\n";
   body+="loss_ready="+IntegerToString(state.loss_ready ? 1 : 0)+"\n";
   body+="loser_position_id="+StringFormat("%I64u",state.loser_position_id)+"\n";
   body+="initial_loss="+DoubleToString(state.initial_loss,16)+"\n";
   body+="baseline_msc="+StringFormat("%I64d",state.baseline_msc)+"\n";
   string complete=body+"checksum="+StringFormat("%u",CTN_RecoveryHash(body))+"\n";

   FileDelete(temp,FILE_COMMON);
   int handle=FileOpen(temp,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle==INVALID_HANDLE) return false;
   uint written=FileWriteString(handle,complete);
   FileFlush(handle);
   ulong size=FileSize(handle);
   FileClose(handle);
   if(written==0 || size<(ulong)StringLen(complete))
   {
      FileDelete(temp,FILE_COMMON);
      return false;
   }
   if(!FileMove(temp,FILE_COMMON,file,FILE_COMMON|FILE_REWRITE))
   {
      FileDelete(temp,FILE_COMMON);
      return false;
   }
   if(!FileIsExist(file,FILE_COMMON)) return false;

   CTN_FINANCIAL_STATE verify;
   if(!CTN_FinancialReadState(state.magic,state.symbol,state.cycle_id,verify))
      return false;
   return verify.login==state.login && verify.server==state.server &&
          verify.symbol==state.symbol && verify.magic==state.magic &&
          verify.cycle_id==state.cycle_id &&
          verify.cycle_start==state.cycle_start &&
          verify.loss_ready==state.loss_ready &&
          verify.loser_position_id==state.loser_position_id &&
          verify.initial_loss==state.initial_loss &&
          verify.baseline_msc==state.baseline_msc;
}

bool CTN_FinancialReadState(const ulong magic,const string symbol,
                            const ulong cycle_id,CTN_FINANCIAL_STATE &state)
{
   string file=CTN_FinancialStateFile(magic,symbol,cycle_id);
   if(!FileIsExist(file,FILE_COMMON)) return false;
   int handle=FileOpen(file,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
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
   if(count<2 || lines[0]!="CTN_FINANCIAL_LEDGER_V1") return false;

   string required_fields[10]={"login","server","symbol","magic","cycle_id",
                               "cycle_start","loss_ready","loser_position_id",
                               "initial_loss","baseline_msc"};
   for(int f=0;f<10;f++)
      if(CTN_FinancialField(body,required_fields[f])=="") return false;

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
   state.baseline_msc=StringToInteger(CTN_FinancialField(body,"baseline_msc"));

   return state.login==AccountInfoInteger(ACCOUNT_LOGIN) &&
          state.server==AccountInfoString(ACCOUNT_SERVER) &&
          state.symbol==symbol && state.magic==magic &&
          state.cycle_id==cycle_id && state.cycle_start>0 &&
          (ready==0 || ready==1) &&
          (state.loss_ready ?
             (state.loser_position_id>0 && state.initial_loss>0.0 &&
              MathIsValidNumber(state.initial_loss) && state.baseline_msc>0) :
             (state.loser_position_id==0 && state.initial_loss==0.0 &&
              state.baseline_msc==0));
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
   if(CTN_FinancialReadState(magic,symbol,cycle_id,state))
      return true;
   string file=CTN_FinancialStateFile(magic,symbol,cycle_id);
   if(FileIsExist(file,FILE_COMMON)) return false; // повреждённый файл не перезаписываем

   state.login=AccountInfoInteger(ACCOUNT_LOGIN);
   state.server=AccountInfoString(ACCOUNT_SERVER);
   state.symbol=symbol;
   state.magic=magic;
   state.cycle_id=cycle_id;
   state.cycle_start=TimeCurrent();
   state.loss_ready=false;
   state.loser_position_id=0;
   state.initial_loss=0.0;
   state.baseline_msc=0;
   if(state.cycle_start<=0) return false;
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
             state.initial_loss>0.0 && state.baseline_msc>0;

   if(!HistorySelect(0,TimeCurrent())) return false;
   double gross=0.0,exit_volume=0.0;
   long latest_msc=0;
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=loser_id ||
         HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT) return false;
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) continue;
      gross+=HistoryDealGetDouble(deal,DEAL_PROFIT);
      exit_volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
      long time_msc=HistoryDealGetInteger(deal,DEAL_TIME_MSC);
      if(time_msc>latest_msc) latest_msc=time_msc;
   }
   if(gross>=0.0 || exit_volume<=0.0 || latest_msc<=0) return false;

   state.loss_ready=true;
   state.loser_position_id=loser_id;
   state.initial_loss=MathAbs(gross);
   state.baseline_msc=latest_msc;
   if(!CTN_FinancialWriteState(state)) return false;
   if(!CTN_RecoveryLogEvent("INITIAL_T2_LOSS_FIXED",cycle_id,3,
                            StringFormat("position_id=%I64u gross_loss=%.8f baseline_msc=%I64d",
                                         loser_id,state.initial_loss,latest_msc)))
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
   if(!HistorySelect(state.cycle_start,TimeCurrent())) return false;

   // Пересчёт выполняется из уникальных записей истории, а не инкрементом
   // счётчика. Повторный вызов не может повторно прибавить один DEAL_TICKET.
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT) return false;
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) continue;

      ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      long time_msc=HistoryDealGetInteger(deal,DEAL_TIME_MSC);
      if(position_id==state.loser_position_id || time_msc<=state.baseline_msc)
         continue;

      bool has_cycle_entry=false;
      for(int j=0;j<HistoryDealsTotal();j++)
      {
         ulong opening=HistoryDealGetTicket(j);
         if(opening==0) continue;
         if((ulong)HistoryDealGetInteger(opening,DEAL_POSITION_ID)!=position_id ||
            HistoryDealGetString(opening,DEAL_SYMBOL)!=symbol ||
            (ulong)HistoryDealGetInteger(opening,DEAL_MAGIC)!=magic) continue;
         ENUM_DEAL_ENTRY open_entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(opening,DEAL_ENTRY);
         if(open_entry==DEAL_ENTRY_IN &&
            HistoryDealGetInteger(opening,DEAL_TIME)>=(long)state.cycle_start)
         {
            has_cycle_entry=true;
            break;
         }
      }
      if(!has_cycle_entry) return false;
      accumulated+=HistoryDealGetDouble(deal,DEAL_PROFIT);
   }
   target=2.0*MathAbs(state.initial_loss);
   return MathIsValidNumber(accumulated) && MathIsValidNumber(target) && target>0.0;
}

#endif // CTN_FINANCIAL_LEDGER_MQH
