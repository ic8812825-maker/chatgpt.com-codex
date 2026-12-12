#ifndef CTN_FINANCIAL_LEDGER_MQH
#define CTN_FINANCIAL_LEDGER_MQH

// Финансовый ledger одного Cycle ID.
// Учитывает только DEAL_PROFIT закрывающих сделок; комиссии и swap исключены.
// Все DEAL_TICKET хранятся строками в именах Global Variables.

string CTN_FinancialPrefix(const ulong magic,const string symbol,const ulong cycle_id)
{
   uint scope=CTN_KeyHash(StringFormat("%I64u|%s|%I64d|%s",
                      magic,symbol,AccountInfoInteger(ACCOUNT_LOGIN),
                      AccountInfoString(ACCOUNT_SERVER)));
   return StringFormat("CTN.F.%08X.%I64u",scope,cycle_id);
}

bool CTN_FinancialWrite(const string key,const double value)
{
   if(StringLen(key)>63 || !MathIsValidNumber(value)) return false;
   if(GlobalVariableCheck(key))
      return (GlobalVariableGet(key)==value);
   if(GlobalVariableSet(key,value)==0) return false;
   GlobalVariablesFlush();
   return GlobalVariableCheck(key) && GlobalVariableGet(key)==value;
}

bool CTN_FinancialEnsureIdentity(const ulong magic,const string symbol,
                                 const ulong cycle_id)
{
   if(magic==0 || symbol=="" || cycle_id==0) return false;
   string p=CTN_FinancialPrefix(magic,symbol,cycle_id);
   string login_key=p+".login",magic_key=p+".magic",len_key=p+".sl";
   string server_len_key=p+".vl";
   long login=AccountInfoInteger(ACCOUNT_LOGIN);
   string server=AccountInfoString(ACCOUNT_SERVER);
   int sl=StringLen(symbol),vl=StringLen(server);
   if(sl>30 || vl>30) return false;

   if(GlobalVariableCheck(login_key))
   {
      if(!GlobalVariableCheck(magic_key) || !GlobalVariableCheck(len_key) ||
         !GlobalVariableCheck(server_len_key) ||
         GlobalVariableGet(login_key)!=(double)login ||
         GlobalVariableGet(magic_key)!=(double)magic ||
         GlobalVariableGet(len_key)!=(double)sl ||
         GlobalVariableGet(server_len_key)!=(double)vl)
         return false;
      for(int i=0;i<sl;i++)
      {
         string k=p+".s"+IntegerToString(i);
         if(!GlobalVariableCheck(k) ||
            GlobalVariableGet(k)!=(double)StringGetCharacter(symbol,i)) return false;
      }
      for(int j=0;j<vl;j++)
      {
         string k=p+".v"+IntegerToString(j);
         if(!GlobalVariableCheck(k) ||
            GlobalVariableGet(k)!=(double)StringGetCharacter(server,j)) return false;
      }
      return true;
   }

   if(!CTN_FinancialWrite(magic_key,(double)magic) ||
      !CTN_FinancialWrite(len_key,(double)sl) ||
      !CTN_FinancialWrite(server_len_key,(double)vl)) return false;
   for(int a=0;a<sl;a++)
      if(!CTN_FinancialWrite(p+".s"+IntegerToString(a),
                            (double)StringGetCharacter(symbol,a))) return false;
   for(int b=0;b<vl;b++)
      if(!CTN_FinancialWrite(p+".v"+IntegerToString(b),
                            (double)StringGetCharacter(server,b))) return false;
   GlobalVariablesFlush();
   if(!CTN_FinancialWrite(login_key,(double)login)) return false;
   return GlobalVariableCheck(login_key) &&
          GlobalVariableGet(login_key)==(double)login;
}

bool CTN_FinancialLedgerValidateCycle(const ulong magic,const string symbol,
                                      const ulong cycle_id)
{
   if(!CTN_FinancialEnsureIdentity(magic,symbol,cycle_id)) return false;
   string p=CTN_FinancialPrefix(magic,symbol,cycle_id);
   string start_key=p+".start";
   if(!GlobalVariableCheck(start_key)) return false;
   double start=GlobalVariableGet(start_key);
   return MathIsValidNumber(start) && start>0.0 &&
          start<=2147483647.0 && start==MathFloor(start);
}

bool CTN_FinancialLedgerBegin(const ulong magic,const string symbol,
                              const ulong cycle_id)
{
   if(!CTN_FinancialEnsureIdentity(magic,symbol,cycle_id)) return false;
   string key=CTN_FinancialPrefix(magic,symbol,cycle_id)+".start";
   if(GlobalVariableCheck(key))
      return CTN_FinancialLedgerValidateCycle(magic,symbol,cycle_id);
   datetime started=TimeCurrent();
   if(started<=0) return false;
   if(!CTN_FinancialWrite(key,(double)started)) return false;
   // До подтверждения T1 постоянный журнал старого цикла не трогаем.
   // NEW_CYCLE_T1_CONFIRMED записывается RecoveryManager только после
   // подтверждения двух рыночных позиций и четырёх pending-ордеров.
   return true;
}

bool CTN_FinancialLedgerFixInitialLoss(const ulong magic,const string symbol,
                                       const ulong cycle_id,const ulong loser_id)
{
   if(!CTN_FinancialLedgerValidateCycle(magic,symbol,cycle_id) || loser_id==0)
      return false;
   string p=CTN_FinancialPrefix(magic,symbol,cycle_id);
   string ready_key=p+".ready",loss_key=p+".loss",base_key=p+".base";
   string loser_key=p+".loser."+StringFormat("%I64u",loser_id);
   if(GlobalVariableCheck(ready_key))
      return GlobalVariableGet(ready_key)==1.0 &&
             GlobalVariableCheck(loss_key) && GlobalVariableGet(loss_key)>0.0 &&
             GlobalVariableCheck(base_key) && GlobalVariableGet(base_key)>0.0 &&
             GlobalVariableCheck(loser_key);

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

   // Данные пишутся до ready-маркера. При сбое до ready повторная попытка
   // сверяет уже существующие значения и не принимает неполную фиксацию.
   if(!CTN_FinancialWrite(loser_key,1.0) ||
      !CTN_FinancialWrite(loss_key,MathAbs(gross)) ||
      !CTN_FinancialWrite(base_key,(double)latest_msc)) return false;
   GlobalVariablesFlush();
   if(!CTN_FinancialWrite(ready_key,1.0)) return false;
   CTN_RecoveryLogEvent("INITIAL_T2_LOSS_FIXED",cycle_id,3,
                        StringFormat("position_id=%I64u gross_loss=%.8f baseline_msc=%I64d",
                                     loser_id,MathAbs(gross),latest_msc));
   return true;
}

bool CTN_FinancialLedgerRefresh(const ulong magic,const string symbol,
                                const ulong cycle_id,double &accumulated,
                                double &target)
{
   accumulated=0.0;
   target=0.0;
   if(!CTN_FinancialLedgerValidateCycle(magic,symbol,cycle_id)) return false;
   string p=CTN_FinancialPrefix(magic,symbol,cycle_id);
   string ready_key=p+".ready",loss_key=p+".loss",base_key=p+".base";
   if(!GlobalVariableCheck(ready_key) || GlobalVariableGet(ready_key)!=1.0 ||
      !GlobalVariableCheck(loss_key) || !GlobalVariableCheck(base_key))
      return false;
   double loss=GlobalVariableGet(loss_key),baseline=GlobalVariableGet(base_key);
   if(!MathIsValidNumber(loss) || loss<=0.0 ||
      !MathIsValidNumber(baseline) || baseline<=0.0) return false;
   ulong loser_id=0;
   string loser_prefix=p+".loser.";
   for(int k=GlobalVariablesTotal()-1;k>=0;k--)
   {
      string n=GlobalVariableName(k);
      if(StringFind(n,loser_prefix)!=0) continue;
      long parsed=StringToInteger(StringSubstr(n,StringLen(loser_prefix)));
      if(parsed<=0 || loser_id!=0) return false;
      loser_id=(ulong)parsed;
   }
   if(loser_id==0) return false;

   double start_raw=GlobalVariableGet(p+".start");
   datetime start=(datetime)start_raw;
   if(!HistorySelect(start,TimeCurrent())) return false;

   // Сначала проверяем принадлежность каждого закрывающего deal к позиции,
   // открытой в пределах этого Cycle ID. INOUT в hedging ledger неоднозначен.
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
      if(position_id==loser_id || time_msc<= (long)baseline) continue;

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
            HistoryDealGetInteger(opening,DEAL_TIME)>= (long)start)
         {
            has_cycle_entry=true;
            break;
         }
      }
      if(!has_cycle_entry) return false;

      double profit=HistoryDealGetDouble(deal,DEAL_PROFIT);
      string marker=p+".d."+StringFormat("%I64u",deal);
      if(GlobalVariableCheck(marker))
      {
         if(GlobalVariableGet(marker)!=profit) return false;
      }
      else if(!CTN_FinancialWrite(marker,profit))
         return false;
   }

   GlobalVariablesFlush();
   string deal_prefix=p+".d.";
   double sum=0.0;
   for(int m=GlobalVariablesTotal()-1;m>=0;m--)
   {
      string name=GlobalVariableName(m);
      if(StringFind(name,deal_prefix)!=0) continue;
      double value=GlobalVariableGet(name);
      if(!MathIsValidNumber(value)) return false;
      sum+=value;
   }
   accumulated=sum;
   target=2.0*MathAbs(loss);
   CTN_RecoveryLogEvent("FINANCIAL_LEDGER_REFRESHED",cycle_id,4,
                        StringFormat("P_ACCUMULATED=%.8f P_TARGET=%.8f",
                                     accumulated,target));
   return true;
}

#endif // CTN_FINANCIAL_LEDGER_MQH
