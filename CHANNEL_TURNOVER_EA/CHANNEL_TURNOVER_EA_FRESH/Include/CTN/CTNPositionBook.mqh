#ifndef CTN_POSITION_BOOK_MQH
#define CTN_POSITION_BOOK_MQH

#include "CTNIdentity.mqh"
#include "CTNInventory.mqh"

// Реестр связывает логическую роль с неизменяемым POSITION_IDENTIFIER.
// Идентификатор включён в имя Global Variable строкой, а не хранится как double,
// поэтому 64-битное значение не теряет точность.

string CTN_RoleBindingKey(const ulong magic,const string symbol,
                          const int generation,const string role,
                          const ulong position_id)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   string identity=CTN_KeyFingerprint(StringFormat("%I64u|%s|%I64u|%d|%s",
                                                    magic,symbol,sequence,generation,role));
   return StringFormat("CTN.R.%s.%s.%I64u",
                       CTN_InventoryScopeToken(magic,symbol),identity,position_id);
}

// Явный индекс POSITION_IDENTIFIER текущего Cycle ID. В отличие от
// role-binding с хешированным поколением/ролью, этот индекс перечислим
// напрямую и пригоден как основа точной инвентаризации без cycle_start.
string CTN_CyclePositionIndexKey(const ulong magic,const string symbol,
                                const ulong position_id)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0 || magic==0 || symbol=="" || position_id==0)
      return "";
   return StringFormat("CTN.PX.%s.%I64u.%I64u",
                       CTN_InventoryScopeToken(magic,symbol),
                       sequence,position_id);
}

bool CTN_StoreCyclePositionIndex(const ulong magic,const string symbol,
                                 const ulong position_id)
{
   string key=CTN_CyclePositionIndexKey(magic,symbol,position_id);
   if(key=="" || StringLen(key)>63) return false;
   if(GlobalVariableCheck(key))
      return (GlobalVariableGet(key)==1.0);
   if(GlobalVariableSet(key,1.0)==0) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==1.0);
}

bool CTN_StorePositionRole(const ulong magic,const string symbol,
                           const int generation,const string role,
                           const ulong position_id)
{
   if(position_id==0 || role=="") return false;
   string key=CTN_RoleBindingKey(magic,symbol,generation,role,position_id);
   if(key=="" || StringLen(key)>63 || GlobalVariableSet(key,1.0)==0)
      return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=1.0)
      return false;
   // Публикуем индекс только после подтверждения исходной role-binding.
   // Если индекс не записался, регистрация роли считается неуспешной:
   // вызывающий код обязан заблокировать переход/восстановление.
   return CTN_StoreCyclePositionIndex(magic,symbol,position_id);
}

ulong CTN_FindPositionTicketByIdentifier(const string symbol,const ulong magic,
                                         const ulong position_id)
{
   ulong found=0;
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=magic) continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=position_id) continue;
      if(found!=0) return 0;
      found=ticket;
   }
   return found;
}

ulong CTN_PositionIdentifierByComment(const string symbol,const ulong magic,
                                      const string comment)
{
   ulong ticket=CTN_FindPositionByComment(symbol,magic,comment);
   if(ticket==0 || !PositionSelectByTicket(ticket)) return 0;
   return (ulong)PositionGetInteger(POSITION_IDENTIFIER);
}

// Один order ticket должен соответствовать ровно одному логическому
// POSITION_IDENTIFIER. Несколько identifiers после fills считаются recovery,
// а не объединяются в одну выдуманную позицию.
ulong CTN_SinglePositionIdentifierForOrder(const ulong order_ticket)
{
   if(order_ticket==0) return 0;
   if(!HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return 0;
   }

   ulong found=0;
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if((ulong)HistoryDealGetInteger(deal,DEAL_ORDER)!=order_ticket) continue;

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0;
      }
      if(entry!=DEAL_ENTRY_IN) continue;

      ulong id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      if(id==0 || (found!=0 && found!=id))
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0;
      }
      if(found==0) found=id;
   }
   return found;
}

double CTN_PositionVolumeByIdentifier(const string symbol,const ulong magic,
                                      const ulong position_id)
{
   ulong ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,position_id);
   if(ticket==0 || !PositionSelectByTicket(ticket)) return 0.0;
   return PositionGetDouble(POSITION_VOLUME);
}

int CTN_CountStrategyPositions(const string symbol,const ulong magic)
{
   int count=0;
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==magic)
         count++;
   }
   return count;
}

// Восстанавливает полный набор POSITION_IDENTIFIER, открытых в текущем
// финансовом цикле. История является источником истины: это включает уже
// закрытые позиции, а не только три позиции последнего поколения.
// В hedging-режиме один открывающий order должен однозначно вести к одному
// POSITION_IDENTIFIER; неоднозначное соответствие блокирует восстановление.
bool CTN_CollectCyclePositionInventory(const string symbol,const ulong magic,
                                       const datetime cycle_start,
                                       ulong &position_ids[],
                                       ulong &opening_orders[],
                                       int &position_count)
{
   ArrayResize(position_ids,0);
   ArrayResize(opening_orders,0);
   position_count=0;
   if(symbol=="" || magic==0 || cycle_start<=0)
      return false;
   if(!HistorySelect(cycle_start,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   long start_msc=(long)cycle_start*1000;
   for(int i=0;i<HistoryDealsTotal();++i)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic)
         continue;

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         // INOUT не является обычным входом в hedging-модели. Его наличие
         // внутри текущего цикла делает связь order/position неоднозначной;
         // выставляем общие флаги, чтобы все вызывающие уровни блокировали
         // переходы и восстановление одинаковым fail-closed способом.
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return false;
      }
      if(entry!=DEAL_ENTRY_IN) continue;
      if((long)HistoryDealGetInteger(deal,DEAL_TIME_MSC)<start_msc)
         continue;

      ulong order_ticket=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER);
      ulong position_id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
      if(order_ticket==0 || position_id==0) return false;

      int order_index=-1;
      int position_index=-1;
      for(int j=0;j<position_count;++j)
      {
         if(opening_orders[j]==order_ticket) order_index=j;
         if(position_ids[j]==position_id) position_index=j;
      }
      // Один ордер не может породить несколько разных позиций; также
      // один identifier не должен быть приписан двум независимым ордерам.
      if((order_index>=0 && position_ids[order_index]!=position_id) ||
         (position_index>=0 && opening_orders[position_index]!=order_ticket))
         return false;
      if(order_index>=0) continue;
      if(position_index>=0) return false;

      int next=position_count+1;
      if(ArrayResize(position_ids,next)!=next ||
         ArrayResize(opening_orders,next)!=next)
         return false;
      position_ids[position_count]=position_id;
      opening_orders[position_count]=order_ticket;
      position_count=next;
   }

   // Ни одна открытая позиция данного экземпляра не может существовать
   // вне восстановленного набора сделок текущего Cycle ID.
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=magic)
         continue;
      ulong live_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(live_id==0) return false;
      bool found=false;
      for(int j=0;j<position_count;++j)
         if(position_ids[j]==live_id) { found=true; break; }
      if(!found) return false;
   }
   return true;
}

// Точная инвентаризация Cycle ID по перечислимому индексу POSITION_IDENTIFIER.
// Для каждого ID история выбирается отдельно: открывающие сделки обязаны
// принадлежать этому symbol/magic и вести к одному opening order. Partial fills
// одного order допускаются; несколько разных opening orders для одного ID — нет.
bool CTN_CollectCyclePositionInventoryExact(const string symbol,const ulong magic,
                                            ulong &position_ids[],
                                            ulong &opening_orders[],
                                            int &position_count,
                                            const bool verify_live_inventory=true)
{
   ArrayResize(position_ids,0);
   ArrayResize(opening_orders,0);
   position_count=0;
   ulong sequence=CTN_GetCycleSequenceContext();
   if(symbol=="" || magic==0 || sequence==0)
   {
      CTN_LogDiagnostic("ERROR","PositionBook","CollectCycleInventoryExact","INVALID_SCOPE_OR_SEQUENCE",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("symbol_empty=%s magic=%I64u sequence=%I64u",
                                     (symbol=="" ? "true" : "false"),magic,sequence));
      return false;
   }

   string prefix=StringFormat("CTN.PX.%s.%I64u.",
                             CTN_InventoryScopeToken(magic,symbol),sequence);
   int prefix_len=StringLen(prefix);
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string key=GlobalVariableName(i);
      if(StringFind(key,prefix)!=0) continue;
      string suffix=StringSubstr(key,prefix_len);
      long parsed=StringToInteger(suffix);
      if(parsed<=0)
      {
         CTN_LogDiagnostic("CRITICAL","PositionBook","CollectCycleInventoryExact","INVALID_POSITION_INDEX_SUFFIX",
                           magic,symbol,sequence,0,0,0,
                           StringFormat("key='%s' suffix='%s' parsed=%I64d",key,suffix,parsed));
         return false;
      }
      ulong position_id=(ulong)parsed;
      double index_marker=GlobalVariableGet(key);
      if(StringFormat("%I64u",position_id)!=suffix || index_marker!=1.0)
      {
         CTN_LogDiagnostic("CRITICAL","PositionBook","CollectCycleInventoryExact","POSITION_INDEX_MARKER_INVALID",
                           magic,symbol,sequence,0,0,position_id,
                           StringFormat("key='%s' suffix='%s' marker=%.16f expected=1",
                                        key,suffix,index_marker));
         return false;
      }

      // Индекс не должен содержать дубликатов, даже если его состояние
      // было повреждено внешним изменением терминальных Global Variables.
      for(int j=0;j<position_count;j++)
         if(position_ids[j]==position_id) return false;

      if(!HistorySelectByPosition(position_id))
      {
         int err=GetLastError();
         g_ctn_history_access_uncertain=true;
         CTN_LogDiagnostic("CRITICAL","PositionBook","CollectCycleInventoryExact","HISTORY_SELECT_BY_POSITION_FAILED",
                           magic,symbol,sequence,0,0,position_id,
                           StringFormat("error=%d description='%s'",err,CTN_ErrorDescription(err)));
         return false;
      }

      ulong opening_order=0;
      bool opening_found=false;
      for(int deal_index=0;deal_index<HistoryDealsTotal();deal_index++)
      {
         ulong deal=HistoryDealGetTicket(deal_index);
         if(deal==0) return false;
         if((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=position_id)
            return false;
         if(HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol)
            return false;

         ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
         if(entry==DEAL_ENTRY_INOUT)
         {
            g_ctn_order_inventory_ambiguous=true;
            g_ctn_order_candidate_ambiguous=true;
            return false;
         }
         if(entry!=DEAL_ENTRY_IN) continue;

         if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic)
            return false;
         ulong order_ticket=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER);
         if(order_ticket==0 || (opening_found && opening_order!=order_ticket))
         {
            g_ctn_order_inventory_ambiguous=true;
            g_ctn_order_candidate_ambiguous=true;
            return false;
         }
         opening_order=order_ticket;
         opening_found=true;
      }
      if(!opening_found || opening_order==0)
      {
         CTN_LogDiagnostic("CRITICAL","PositionBook","CollectCycleInventoryExact","OPENING_ORDER_NOT_FOUND",
                           magic,symbol,sequence,0,0,position_id,
                           StringFormat("opening_found=%s opening_order=%I64u deals=%d",
                                        (opening_found ? "true" : "false"),opening_order,
                                        HistoryDealsTotal()));
         return false;
      }
      // Обратная однозначность: один opening order не может создавать
      // несколько разных POSITION_IDENTIFIER в hedging-инвентаре.
      for(int j=0;j<position_count;j++)
      {
         if(opening_orders[j]==opening_order && position_ids[j]!=position_id)
         {
            g_ctn_order_inventory_ambiguous=true;
            g_ctn_order_candidate_ambiguous=true;
            return false;
         }
      }

      int next=position_count+1;
      if(ArrayResize(position_ids,next)!=next ||
         ArrayResize(opening_orders,next)!=next)
         return false;
      position_ids[position_count]=position_id;
      opening_orders[position_count]=opening_order;
      position_count=next;
   }

   if(position_count<=0)
   {
      CTN_LogDiagnostic("ERROR","PositionBook","CollectCycleInventoryExact","EMPTY_CYCLE_POSITION_INDEX",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("index_prefix='%s' global_variables=%d",
                                     prefix,GlobalVariablesTotal()));
      return false;
   }

   // Любая открытая позиция этого экземпляра должна иметь индекс текущего
   // Cycle ID. В close-out эта проверка выполняется вызывающей функцией после
   // добавления fills незавершённой пары по точным order tickets.
   if(verify_live_inventory)
   {
      for(int position_index=PositionsTotal()-1;position_index>=0;--position_index)
      {
         ulong ticket=PositionGetTicket(position_index);
         if(ticket==0) continue;
         if(PositionGetString(POSITION_SYMBOL)!=symbol ||
            (ulong)PositionGetInteger(POSITION_MAGIC)!=magic)
            continue;
         ulong live_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         bool indexed=false;
         if(live_id==0) return false;
         for(int j=0;j<position_count;j++)
            if(position_ids[j]==live_id) { indexed=true; break; }
         if(!indexed) return false;
      }
   }
   // Восстанавливаем общий набор истории для последующих проверок main/ledger.
   ResetLastError();
   if(!HistorySelect(0,TimeCurrent()))
   {
      int err=GetLastError();
      g_ctn_history_access_uncertain=true;
      CTN_LogDiagnostic("CRITICAL","PositionBook","CollectCycleInventoryExact","RESTORE_FULL_HISTORY_FAILED",
                        magic,symbol,sequence,0,0,0,
                        StringFormat("error=%d description='%s' positions=%d",
                                     err,CTN_ErrorDescription(err),position_count));
      return false;
   }
   CTN_LogDiagnostic("INFO","PositionBook","CollectCycleInventoryExact","INVENTORY_CONFIRMED",
                     magic,symbol,sequence,0,0,0,
                     StringFormat("positions=%d verify_live_inventory=%s",
                                  position_count,(verify_live_inventory ? "true" : "false")));
   return true;
}

// Читает единственный identifier для роли T1 текущего Cycle ID.
// Несколько различных identifiers для одной роли означают неоднозначность.
ulong CTN_LoadT1PositionRoleIdentifier(const ulong magic,const string symbol,
                                       const string role)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0 || role=="") return 0;
   string identity=CTN_KeyFingerprint(StringFormat("%I64u|%s|%I64u|1|%s",
                                                    magic,symbol,sequence,role));
   string prefix=StringFormat("CTN.R.%s.%s.",
                              CTN_InventoryScopeToken(magic,symbol),identity);
   ulong found=0;
   int prefix_len=StringLen(prefix);
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string name=GlobalVariableName(i);
      if(StringFind(name,prefix)!=0) continue;
      string suffix=StringSubstr(name,prefix_len);
      long parsed=StringToInteger(suffix);
      if(parsed<=0) return 0;
      ulong id=(ulong)parsed;
      if(found!=0 && found!=id) return 0;
      found=id;
   }
   return found;
}

// Неизменяемое происхождение позиции: поколение (точка открытия),
// исходный order ticket, полный набор opening deal tickets, направление и
// исходный объём. 64-битные tickets хранятся строками в именах GV, не double.
string CTN_PositionOriginHash(const ulong magic,const string symbol)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0 || magic==0 || symbol=="") return "";
   return StringSubstr(CTN_KeyFingerprint(StringFormat("%I64u|%s|%I64u|POSITION_ORIGIN",
                                                        magic,symbol,sequence)),0,12);
}

string CTN_PositionOriginScalarKey(const string field,const ulong magic,
                                   const string symbol,const ulong position_id)
{
   string hash=CTN_PositionOriginHash(magic,symbol);
   if(hash=="" || position_id==0) return "";
   return StringFormat("CTN.P%s.%s.%I64u",field,hash,position_id);
}

string CTN_PositionOriginOrderPrefix(const ulong magic,const string symbol,
                                     const ulong position_id)
{
   string hash=CTN_PositionOriginHash(magic,symbol);
   if(hash=="" || position_id==0) return "";
   return StringFormat("CTN.PO.%s.%I64u.",hash,position_id);
}

string CTN_PositionOriginDealPrefix(const ulong magic,const string symbol,
                                    const ulong position_id)
{
   string hash=CTN_PositionOriginHash(magic,symbol);
   if(hash=="" || position_id==0) return "";
   return StringFormat("CTN.PD.%s.%I64u.",hash,position_id);
}

bool CTN_PositionOriginStoreTicketSet(const string prefix,const ulong &tickets[],
                                      const int count)
{
   if(prefix=="" || count<=0) return false;
   for(int i=0;i<count;i++)
   {
      if(tickets[i]==0) return false;
      for(int j=0;j<i;j++) if(tickets[j]==tickets[i]) return false;
      string key=prefix+StringFormat("%I64u",tickets[i]);
      if(StringLen(key)>63) return false;
      if(GlobalVariableCheck(key))
      {
         if(GlobalVariableGet(key)!=1.0) return false;
      }
      else if(GlobalVariableSet(key,1.0)==0) return false;
   }
   int stored=0;
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string key=GlobalVariableName(i);
      if(StringFind(key,prefix)!=0) continue;
      string suffix=StringSubstr(key,StringLen(prefix));
      long parsed=StringToInteger(suffix);
      if(parsed<=0 || StringFormat("%I64u",(ulong)parsed)!=suffix ||
         GlobalVariableGet(key)!=1.0) return false;
      bool found=false;
      for(int j=0;j<count;j++) if(tickets[j]==(ulong)parsed) { found=true; break; }
      if(!found) return false;
      stored++;
   }
   return stored==count;
}

bool CTN_PositionOriginReadHistory(const string symbol,const ulong magic,
                                   const ulong position_id,
                                   ulong &opening_order,ulong &opening_deals[],
                                   int &opening_count,ENUM_POSITION_TYPE &direction,
                                   double &initial_volume,double &exit_volume)
{
   opening_order=0;
   ArrayResize(opening_deals,0);
   opening_count=0;
   initial_volume=0.0;
   exit_volume=0.0;
   if(symbol=="" || magic==0 || position_id==0)
      return false;
   if(!HistorySelectByPosition(position_id))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   bool valid=true;
   bool direction_set=false;
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0 ||
         (ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=position_id ||
         HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol)
      {
         valid=false;
         break;
      }
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
      if(!MathIsValidNumber(volume) || volume<=0.0)
      {
         valid=false;
         break;
      }
      if(entry==DEAL_ENTRY_IN)
      {
         if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic)
         {
            valid=false;
            break;
         }
         ENUM_DEAL_TYPE deal_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         ENUM_POSITION_TYPE deal_direction;
         if(deal_type==DEAL_TYPE_BUY) deal_direction=POSITION_TYPE_BUY;
         else if(deal_type==DEAL_TYPE_SELL) deal_direction=POSITION_TYPE_SELL;
         else
         {
            valid=false;
            break;
         }
         if(direction_set && direction!=deal_direction)
         {
            valid=false;
            break;
         }
         direction=deal_direction;
         direction_set=true;
         ulong order=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER);
         if(order==0 || (opening_order!=0 && opening_order!=order))
         {
            valid=false;
            break;
         }
         opening_order=order;
         int next=opening_count+1;
         if(ArrayResize(opening_deals,next)!=next)
         {
            valid=false;
            break;
         }
         opening_deals[opening_count]=deal;
         opening_count=next;
         initial_volume+=volume;
      }
      else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
      {
         if((ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic)
         {
            valid=false;
            break;
         }
         ENUM_DEAL_TYPE close_type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         if((direction_set && direction==POSITION_TYPE_BUY && close_type!=DEAL_TYPE_SELL) ||
            (direction_set && direction==POSITION_TYPE_SELL && close_type!=DEAL_TYPE_BUY))
         {
            valid=false;
            break;
         }
         exit_volume+=volume;
      }
      else
      {
         valid=false;
         break;
      }
   }

   bool restored=HistorySelect(0,TimeCurrent());
   if(!restored) g_ctn_history_access_uncertain=true;
   return (valid && restored && direction_set && opening_order!=0 && opening_count>0 &&
           initial_volume>0.0 && MathIsValidNumber(initial_volume) &&
           MathIsValidNumber(exit_volume) && exit_volume<=initial_volume+1.0e-8);
}

bool CTN_PositionOriginMatches(const string symbol,const ulong magic,
                               const ulong position_id,const int expected_generation,
                               const ulong expected_order_ticket)
{
   if(expected_generation<=0 || position_id==0) return false;
   string generation_key=CTN_PositionOriginScalarKey("G",magic,symbol,position_id);
   string direction_key=CTN_PositionOriginScalarKey("T",magic,symbol,position_id);
   string volume_key=CTN_PositionOriginScalarKey("V",magic,symbol,position_id);
   if(generation_key=="" || direction_key=="" || volume_key=="" ||
      !GlobalVariableCheck(generation_key) ||
      !GlobalVariableCheck(direction_key) || !GlobalVariableCheck(volume_key))
      return false;
   ulong order=0;
   ulong deals[];
   int deal_count=0;
   ENUM_POSITION_TYPE direction=POSITION_TYPE_BUY;
   double initial_volume=0.0,exit_volume=0.0;
   if(!CTN_PositionOriginReadHistory(symbol,magic,position_id,order,deals,
                                     deal_count,direction,initial_volume,exit_volume))
      return false;
   double tolerance=MathMax(1.0e-8,SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP)*0.25);
   if((int)GlobalVariableGet(generation_key)!=expected_generation ||
      (int)GlobalVariableGet(direction_key)!=(int)direction ||
      MathAbs(GlobalVariableGet(volume_key)-initial_volume)>tolerance ||
      (expected_order_ticket!=0 && order!=expected_order_ticket))
      return false;
   string order_prefix=CTN_PositionOriginOrderPrefix(magic,symbol,position_id);
   string order_key=order_prefix+StringFormat("%I64u",order);
   if(StringLen(order_key)>63 || !GlobalVariableCheck(order_key) ||
      GlobalVariableGet(order_key)!=1.0)
      return false;
   int stored_order_count=0;
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string key=GlobalVariableName(i);
      if(StringFind(key,order_prefix)!=0) continue;
      string suffix=StringSubstr(key,StringLen(order_prefix));
      long parsed=StringToInteger(suffix);
      if(parsed<=0 || StringFormat("%I64u",(ulong)parsed)!=suffix ||
         (ulong)parsed!=order || GlobalVariableGet(key)!=1.0)
         return false;
      stored_order_count++;
   }
   if(stored_order_count!=1) return false;
   if(!CTN_PositionOriginStoreTicketSet(CTN_PositionOriginDealPrefix(magic,symbol,position_id),
                                        deals,deal_count))
      return false;
   GlobalVariablesFlush();
   ulong live_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,position_id);
   if(live_ticket!=0)
   {
      if(!PositionSelectByTicket(live_ticket) ||
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=direction ||
         MathAbs(PositionGetDouble(POSITION_VOLUME)-(initial_volume-exit_volume))>tolerance)
         return false;
   }
   else if(MathAbs(initial_volume-exit_volume)>tolerance)
      return false;
   return true;
}

bool CTN_PositionOriginMatchesOrder(const string symbol,const ulong magic,
                                        const ulong position_id,const ulong order_ticket)
{
   if(position_id==0 || order_ticket==0) return false;
   string generation_key=CTN_PositionOriginScalarKey("G",magic,symbol,position_id);
   if(generation_key=="" || !GlobalVariableCheck(generation_key)) return false;
   int generation=(int)GlobalVariableGet(generation_key);
   return CTN_PositionOriginMatches(symbol,magic,position_id,generation,order_ticket);
}

bool CTN_RegisterPositionOrigin(const string symbol,const ulong magic,
                                const ulong position_id,const int generation,
                                const ulong expected_order_ticket)
{
   if(position_id==0 || generation<=0) return false;
   ulong order=0;
   ulong deals[];
   int deal_count=0;
   ENUM_POSITION_TYPE direction=POSITION_TYPE_BUY;
   double initial_volume=0.0,exit_volume=0.0;
   if(!CTN_PositionOriginReadHistory(symbol,magic,position_id,order,deals,
                                     deal_count,direction,initial_volume,exit_volume))
      return false;
   if(expected_order_ticket!=0 && order!=expected_order_ticket) return false;

   string generation_key=CTN_PositionOriginScalarKey("G",magic,symbol,position_id);
   string direction_key=CTN_PositionOriginScalarKey("T",magic,symbol,position_id);
   string volume_key=CTN_PositionOriginScalarKey("V",magic,symbol,position_id);
   if(generation_key=="" || direction_key=="" || volume_key=="") return false;
   double tolerance=MathMax(1.0e-8,SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP)*0.25);
   bool generation_exists=GlobalVariableCheck(generation_key);
   bool direction_exists=GlobalVariableCheck(direction_key);
   bool volume_exists=GlobalVariableCheck(volume_key);
   if(generation_exists || direction_exists || volume_exists)
   {
      if(!generation_exists || !direction_exists || !volume_exists ||
         (int)GlobalVariableGet(generation_key)!=generation ||
         (int)GlobalVariableGet(direction_key)!=(int)direction ||
         MathAbs(GlobalVariableGet(volume_key)-initial_volume)>tolerance)
         return false;
   }
   else
   {
      if(GlobalVariableSet(generation_key,(double)generation)==0 ||
         GlobalVariableSet(direction_key,(double)direction)==0 ||
         GlobalVariableSet(volume_key,initial_volume)==0)
         return false;
   }
   string order_key=CTN_PositionOriginOrderPrefix(magic,symbol,position_id)+
                    StringFormat("%I64u",order);
   if(StringLen(order_key)>63) return false;
   if(!GlobalVariableCheck(order_key) && GlobalVariableSet(order_key,1.0)==0)
      return false;
   if(GlobalVariableGet(order_key)!=1.0 ||
      !CTN_PositionOriginStoreTicketSet(CTN_PositionOriginDealPrefix(magic,symbol,position_id),
                                        deals,deal_count))
      return false;
   GlobalVariablesFlush();
   return CTN_PositionOriginMatches(symbol,magic,position_id,generation,order);
}

// Сохраняет неизменяемые POSITION_IDENTIFIER двух исходных ног T1.
// Повторная регистрация разрешена только для тех же самых identifiers;
// конфликт или неоднозначность существующего реестра блокирует цикл.
bool CTN_RegisterT1PositionBook(const string symbol,const ulong magic,
                                const string buy_comment,const string sell_comment,
                                const double expected_buy_volume,
                                const double expected_sell_volume,
                                const double volume_step)
{
   if(symbol=="" || magic==0 || buy_comment=="" || sell_comment=="" ||
      buy_comment==sell_comment || CTN_GetCycleSequenceContext()==0 ||
      CTN_CountStrategyPositions(symbol,magic)!=2)
      return false;

   ulong buy_ticket=CTN_FindPositionByComment(symbol,magic,buy_comment);
   ulong sell_ticket=CTN_FindPositionByComment(symbol,magic,sell_comment);
   if(buy_ticket==0 || sell_ticket==0 || buy_ticket==sell_ticket ||
      !PositionSelectByTicket(buy_ticket))
      return false;

   ulong buy_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   if(buy_id==0 || PositionGetString(POSITION_COMMENT)!=buy_comment ||
      (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=POSITION_TYPE_BUY ||
      MathAbs(PositionGetDouble(POSITION_VOLUME)-expected_buy_volume)>tolerance ||
      !PositionSelectByTicket(sell_ticket))
      return false;

   ulong sell_id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
   if(sell_id==0 || sell_id==buy_id ||
      PositionGetString(POSITION_COMMENT)!=sell_comment ||
      (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=POSITION_TYPE_SELL ||
      MathAbs(PositionGetDouble(POSITION_VOLUME)-expected_sell_volume)>tolerance)
      return false;

   ulong saved_buy=CTN_LoadT1PositionRoleIdentifier(magic,symbol,"T1_BUY");
   ulong saved_sell=CTN_LoadT1PositionRoleIdentifier(magic,symbol,"T1_SELL");
   if((saved_buy!=0 && saved_buy!=buy_id) ||
      (saved_sell!=0 && saved_sell!=sell_id))
      return false;

   if(!CTN_StorePositionRole(magic,symbol,1,"T1_BUY",buy_id) ||
      !CTN_StorePositionRole(magic,symbol,1,"T1_SELL",sell_id) ||
      !CTN_RegisterPositionOrigin(symbol,magic,buy_id,1,0) ||
      !CTN_RegisterPositionOrigin(symbol,magic,sell_id,1,0))
      return false;

   return (CTN_LoadT1PositionRoleIdentifier(magic,symbol,"T1_BUY")==buy_id &&
           CTN_LoadT1PositionRoleIdentifier(magic,symbol,"T1_SELL")==sell_id &&
           CTN_PositionOriginMatches(symbol,magic,buy_id,1,0) &&
           CTN_PositionOriginMatches(symbol,magic,sell_id,1,0));
}

bool CTN_RegisterT2PositionBook(const string symbol,const ulong magic,
                               const string survivor_comment,
                               const ulong selected_big_order,
                               const ulong selected_small_order,
                               const double expected_big,
                               const double expected_small,
                               const double volume_step)
{
   if(CTN_CountStrategyPositions(symbol,magic)!=3) return false;

   ulong survivor_id=CTN_PositionIdentifierByComment(symbol,magic,survivor_comment);
   ulong big_id=CTN_SinglePositionIdentifierForOrder(selected_big_order);
   ulong small_id=CTN_SinglePositionIdentifierForOrder(selected_small_order);
   if(survivor_id==0 || big_id==0 || small_id==0) return false;
   if(survivor_id==big_id || survivor_id==small_id || big_id==small_id) return false;

   if(CTN_FindPositionTicketByIdentifier(symbol,magic,survivor_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,big_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,small_id)==0)
      return false;

   double big_volume=CTN_PositionVolumeByIdentifier(symbol,magic,big_id);
   double small_volume=CTN_PositionVolumeByIdentifier(symbol,magic,small_id);
   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   if(MathAbs(big_volume-expected_big)>tolerance ||
      MathAbs(small_volume-expected_small)>tolerance)
      return false;

   if(!CTN_PositionOriginMatches(symbol,magic,survivor_id,1,0) ||
      !CTN_RegisterPositionOrigin(symbol,magic,big_id,2,selected_big_order) ||
      !CTN_RegisterPositionOrigin(symbol,magic,small_id,2,selected_small_order))
      return false;
   if(!CTN_StorePositionRole(magic,symbol,2,"INITIAL_SURVIVOR",survivor_id) ||
      !CTN_StorePositionRole(magic,symbol,2,"BIG",big_id) ||
      !CTN_StorePositionRole(magic,symbol,2,"SMALL",small_id))
      return false;
   return (CTN_PositionOriginMatches(symbol,magic,survivor_id,1,0) &&
           CTN_PositionOriginMatches(symbol,magic,big_id,2,selected_big_order) &&
           CTN_PositionOriginMatches(symbol,magic,small_id,2,selected_small_order));
}


// Регистрация T2 с предварительной проверкой направления и объёма
// каждой из трёх позиций. Не записывает роли, если серверная конструкция
// отличается от подтверждённой пары и исходной сохранённой позиции.
bool CTN_RegisterT2PositionBookValidated(const string symbol,const ulong magic,
                                          const string survivor_comment,
                                          const ulong selected_big_order,
                                          const ulong selected_small_order,
                                          const ENUM_POSITION_TYPE expected_survivor_type,
                                          const double expected_survivor_volume,
                                          const ENUM_POSITION_TYPE expected_big_type,
                                          const double expected_big_volume,
                                          const ENUM_POSITION_TYPE expected_small_type,
                                          const double expected_small_volume,
                                          const double volume_step)
{
   if(CTN_CountStrategyPositions(symbol,magic)!=3) return false;

   ulong survivor_id=CTN_PositionIdentifierByComment(symbol,magic,survivor_comment);
   ulong big_id=CTN_SinglePositionIdentifierForOrder(selected_big_order);
   ulong small_id=CTN_SinglePositionIdentifierForOrder(selected_small_order);
   if(survivor_id==0 || big_id==0 || small_id==0 ||
      survivor_id==big_id || survivor_id==small_id || big_id==small_id)
      return false;

   ulong ids[3]={survivor_id,big_id,small_id};
   ENUM_POSITION_TYPE types[3]={expected_survivor_type,expected_big_type,expected_small_type};
   double volumes[3]={expected_survivor_volume,expected_big_volume,expected_small_volume};
   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   for(int i=0;i<3;i++)
   {
      ulong ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,ids[i]);
      if(ticket==0 || !PositionSelectByTicket(ticket)) return false;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)!=types[i] ||
         MathAbs(PositionGetDouble(POSITION_VOLUME)-volumes[i])>tolerance)
         return false;
   }

   return CTN_RegisterT2PositionBook(symbol,magic,survivor_comment,
                                     selected_big_order,selected_small_order,
                                     expected_big_volume,expected_small_volume,
                                     volume_step);
}

string CTN_T2LosingIdentifierPrefix(const ulong magic,const string symbol)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   string identity=CTN_KeyFingerprint(StringFormat("%I64u|%s|%I64u|T2_LOSER",
                                                    magic,symbol,sequence));
   return StringFormat("CTN.L.%s.%s.",CTN_InventoryScopeToken(magic,symbol),identity);
}

string CTN_LegacyT2LosingIdentifierPrefix(const ulong magic,const string symbol)
{
   return StringFormat("CTN.%I64u.%s.t2_loser.",magic,symbol);
}

// POSITION_IDENTIFIER сохраняется в имени Global Variable как строка,
// чтобы checkpoint не терял точность 64-битного идентификатора.
bool CTN_StoreT2LosingIdentifier(const ulong magic,const string symbol,
                                 const ulong position_id)
{
   if(position_id==0) return false;
   string prefix=CTN_T2LosingIdentifierPrefix(magic,symbol);
   if(prefix=="") return false;
   string key=prefix+StringFormat("%I64u",position_id);
   if(StringLen(key)>63 || GlobalVariableSet(key,1.0)==0) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==1.0);
}

ulong CTN_LoadT2LosingIdentifier(const ulong magic,const string symbol)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   string current=CTN_T2LosingIdentifierPrefix(magic,symbol);
   if(sequence==0 || current=="") return 0;
   string prefixes[2]={current,
                       (sequence==1 ? CTN_LegacyT2LosingIdentifierPrefix(magic,symbol) : "")};
   ulong found=0;
   for(int p=0;p<2;++p)
   {
      if(prefixes[p]=="") continue;
      int prefix_len=StringLen(prefixes[p]);
      for(int i=GlobalVariablesTotal()-1;i>=0;--i)
      {
         string name=GlobalVariableName(i);
         if(StringFind(name,prefixes[p])!=0) continue;
         long parsed=StringToInteger(StringSubstr(name,prefix_len));
         if(parsed<=0) continue;
         ulong id=(ulong)parsed;
         if(found!=0 && found!=id) return 0;
         found=id;
      }
   }
   return found;
}

// Проверяет факт выхода из позиции по её неизменяемому identifier.
// Вызывающая сторона дополнительно убеждается, что позиция отсутствует
// среди открытых позиций этого экземпляра.
bool CTN_PositionIdentifierHasExitDeal(const ulong position_id)
{
   if(position_id==0) return false;
   if(!HistorySelectByPosition(position_id))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   for(int i=0;i<HistoryDealsTotal();++i)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return false;
      }
      if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
         return true;
   }
   return false;
}

// Суммирует фактически исполненный выходной объём по одному POSITION_IDENTIFIER.
// Используется для подтверждения полного закрытия, а не только наличия
// хотя бы одной выходной сделки.
double CTN_PositionIdentifierExitVolume(const ulong position_id)
{
   if(position_id==0) return 0.0;
   if(!HistorySelectByPosition(position_id))
   {
      g_ctn_history_access_uncertain=true;
      return 0.0;
   }

   double volume=0.0;
   for(int i=0;i<HistoryDealsTotal();++i)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0.0;
      }
      if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
         volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
   }
   return volume;
}


// Сверяет полный объём входов и выходов одной позиции по её неизменяемому ID.
// Для close-out все сделки должны принадлежать тому же symbol/magic; INOUT,
// чужие сделки и неполная история запрещают автоматическое закрытие.
bool CTN_PositionIdentifierDealVolumes(const string symbol,const ulong magic,
                                       const ulong position_id,
                                       double &entry_volume,double &exit_volume)
{
   entry_volume=0.0;
   exit_volume=0.0;
   if(symbol=="" || magic==0 || position_id==0)
      return false;
   if(!HistorySelectByPosition(position_id))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   bool history_valid=true;
   int entry_count=0;
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0)
      {
         g_ctn_history_access_uncertain=true;
         history_valid=false;
         break;
      }
      if((ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID)!=position_id ||
         HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic)
      {
         history_valid=false;
         break;
      }

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      double volume=HistoryDealGetDouble(deal,DEAL_VOLUME);
      if(!MathIsValidNumber(volume) || volume<=0.0)
      {
         history_valid=false;
         break;
      }
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         history_valid=false;
         break;
      }
      if(entry==DEAL_ENTRY_IN)
      {
         entry_volume+=volume;
         entry_count++;
      }
      else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
         exit_volume+=volume;
      else
      {
         history_valid=false;
         break;
      }
   }

   // HistorySelectByPosition меняет глобальную выборку истории. Восстанавливаем
   // полную выборку даже при противоречивой записи, чтобы следующие проверки
   // не работали случайно только с одной позицией.
   bool selection_restored=HistorySelect(0,TimeCurrent());
   if(!selection_restored)
      g_ctn_history_access_uncertain=true;
   if(!history_valid || !selection_restored)
      return false;

   if(entry_count<=0 || entry_volume<=0.0 ||
      !MathIsValidNumber(entry_volume) || !MathIsValidNumber(exit_volume) ||
      exit_volume>entry_volume+1.0e-8)
      return false;
   return true;
}


#endif
