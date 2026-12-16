#ifndef CTN_INVENTORY_MQH
#define CTN_INVENTORY_MQH

// Identity helpers are defined in CTNIdentity.mqh, included after Inventory
// by the EA. Forward declarations keep the shared Cycle ID guards type-safe.
bool CTN_IdentityValidateCompletedMarker(const ulong magic,const string symbol,
                                         const ulong sequence);
bool CTN_IdentityNameCycleSequence(const string name,const string prefix,
                                   ulong &sequence);

// Флаг различает подтверждённое отсутствие событий и временную невозможность
// прочитать историю. При неопределённости восстановление ждёт повторной сверки.
// Общий диагностический канал: Experts log + постоянный append-only recovery log.
bool CTN_RecoveryLogEvent(const string event_name,const ulong cycle_id,
                          const int state,const string details,
                          const uint retcode=0);
string CTN_ErrorDescription(const int error_code);
ulong CTN_GetCycleSequenceContext();

// Короткая перегрузка для диагностических событий без серверного retcode.
void CTN_LogDiagnostic(const string severity,const string module,
                       const string stage,const string reason,
                       const ulong magic,const string symbol,
                       const ulong cycle_id,const int generation,
                       const ulong order_ticket,const ulong position_id,
                       const string details);
void CTN_LogDiagnostic(const string severity,const string module,
                       const string stage,const string reason,
                       const ulong magic,const string symbol,
                       const ulong cycle_id,const int generation,
                       const ulong order_ticket,const ulong position_id,
                       const string details,const uint retcode,
                       const string retcode_text);

bool g_ctn_history_access_uncertain=false;
bool g_ctn_order_inventory_ambiguous=false;
bool g_ctn_order_intent_unresolved=false;
bool g_ctn_order_candidate_ambiguous=false;

// Единый контекст цикла для журналов операций, ticket и order-intent.
// Контекст задаётся только после проверки checkpoint и Cycle ID.
ulong g_ctn_cycle_sequence_context=0;

bool CTN_SetCycleSequenceContext(const ulong sequence)
{
   if(sequence==0 || sequence>9007199254740991.0) return false;
   if(g_ctn_cycle_sequence_context!=0 &&
      g_ctn_cycle_sequence_context!=sequence)
      return false;
   g_ctn_cycle_sequence_context=sequence;
   return true;
}

ulong CTN_GetCycleSequenceContext()
{
   return g_ctn_cycle_sequence_context;
}
bool CTN_ClearCycleSequenceContext(const ulong expected_sequence)
{
   if(expected_sequence==0 ||
      g_ctn_cycle_sequence_context!=expected_sequence)
      return false;
   g_ctn_cycle_sequence_context=0;
   return (g_ctn_cycle_sequence_context==0);
}

void CTN_ResetHistoryAccessStatus()
{
   g_ctn_history_access_uncertain=false;
   g_ctn_order_inventory_ambiguous=false;
   g_ctn_order_intent_unresolved=false;
   g_ctn_order_candidate_ambiguous=false;
}
bool CTN_HistoryAccessUncertain(){ return g_ctn_history_access_uncertain; }
bool CTN_OrderInventoryAmbiguous(){ return g_ctn_order_inventory_ambiguous; }

// Global Variables ограничивают имя 63 символами. Полные tag/symbol
// поэтому хешируются, а 64-битный ticket остаётся точным десятичным суффиксом.
uint CTN_KeyHash(const string value)
{
   uint hash=(uint)2166136261;
   for(int i=0;i<StringLen(value);++i)
   {
      hash^=(uint)StringGetCharacter(value,i);
      hash*=(uint)16777619;
   }
   if(hash==0) hash=1;
   return hash;
}

// Второй независимый 32-битный отпечаток снижает риск совпадения ключей
// разных symbol/tag/role при хранении в Global Variables терминала.
uint CTN_KeyHashSecondary(const string value)
{
   uint hash=(uint)2654435769;
   for(int i=0;i<StringLen(value);++i)
   {
      hash^=(uint)StringGetCharacter(value,i);
      hash*=(uint)2246822519;
   }
   if(hash==0) hash=1;
   return hash;
}

string CTN_KeyFingerprint(const string value)
{
   return StringFormat("%u.%u",CTN_KeyHash(value),CTN_KeyHashSecondary(value));
}

string CTN_InventoryScopeToken(const ulong magic,const string symbol)
{
   return StringFormat("%08X",CTN_KeyHash(StringFormat("%I64u|%s",magic,symbol)));
}
string CTN_InventoryTagToken(const string tag)
{
   return StringFormat("%08X",CTN_KeyHash(tag));
}
string CTN_InventoryIdentityPrefix(const ulong magic,const string symbol,
                                   const string tag,const ulong sequence)
{
   return StringFormat("CTN.OX%s.%I64u.%s",
                       CTN_InventoryScopeToken(magic,symbol),sequence,
                       CTN_InventoryTagToken(tag));
}
bool CTN_InventoryWriteImmutable(const string key,const double value)
{
   if(StringLen(key)>63 || !MathIsValidNumber(value)) return false;
   if(GlobalVariableCheck(key)) return (GlobalVariableGet(key)==value);
   if(GlobalVariableSet(key,value)==0) return false;
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==value);
}
bool CTN_InventoryEnsureIdentity(const ulong magic,const string symbol,
                                 const string tag,const ulong sequence)
{
   if(sequence==0 || symbol=="" || tag=="" ||
      StringLen(symbol)>31 || StringLen(tag)>31) return false;
   string base=CTN_InventoryIdentityPrefix(magic,symbol,tag,sequence);
   ulong high=(magic>>32),low=(magic & 0xFFFFFFFF);
   bool sealed=(GlobalVariableCheck(base+".ok") &&
                GlobalVariableGet(base+".ok")==1.0);
   if(sealed)
   {
      if(!GlobalVariableCheck(base+".mh") || !GlobalVariableCheck(base+".ml") ||
         !GlobalVariableCheck(base+".sl") || !GlobalVariableCheck(base+".tl") ||
         GlobalVariableGet(base+".mh")!=(double)high ||
         GlobalVariableGet(base+".ml")!=(double)low ||
         GlobalVariableGet(base+".sl")!=(double)StringLen(symbol) ||
         GlobalVariableGet(base+".tl")!=(double)StringLen(tag)) return false;
      for(int i=0;i<StringLen(symbol);i++)
         if(!GlobalVariableCheck(base+".s.c"+IntegerToString(i)) ||
            GlobalVariableGet(base+".s.c"+IntegerToString(i))!=
            (double)StringGetCharacter(symbol,i)) return false;
      for(int i=0;i<StringLen(tag);i++)
         if(!GlobalVariableCheck(base+".t.c"+IntegerToString(i)) ||
            GlobalVariableGet(base+".t.c"+IntegerToString(i))!=
            (double)StringGetCharacter(tag,i)) return false;
      return true;
   }
   if(GlobalVariableCheck(base+".ok")) return false;
   string ticket_prefix=StringFormat("CTN.O%s.%I64u.%s.",
                                     CTN_InventoryScopeToken(magic,symbol),sequence,
                                     CTN_InventoryTagToken(tag));
   string intent_key=StringFormat("CTN.I%s.%I64u.%s",
                                  CTN_InventoryScopeToken(magic,symbol),sequence,
                                  CTN_InventoryTagToken(tag));
   for(int n=GlobalVariablesTotal()-1;n>=0;--n)
   {
      string existing_name=GlobalVariableName(n);
      if(StringFind(existing_name,ticket_prefix)==0 || existing_name==intent_key)
         return false;
   }
   if(!CTN_InventoryWriteImmutable(base+".mh",(double)high) ||
      !CTN_InventoryWriteImmutable(base+".ml",(double)low) ||
      !CTN_InventoryWriteImmutable(base+".sl",(double)StringLen(symbol)) ||
      !CTN_InventoryWriteImmutable(base+".tl",(double)StringLen(tag))) return false;
   for(int i=0;i<StringLen(symbol);i++)
      if(!CTN_InventoryWriteImmutable(base+".s.c"+IntegerToString(i),
                                      (double)StringGetCharacter(symbol,i))) return false;
   for(int i=0;i<StringLen(tag);i++)
      if(!CTN_InventoryWriteImmutable(base+".t.c"+IntegerToString(i),
                                      (double)StringGetCharacter(tag,i))) return false;
   GlobalVariablesFlush();
   if(!CTN_InventoryWriteImmutable(base+".ok",1.0)) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(base+".ok") && GlobalVariableGet(base+".ok")==1.0);
}

string CTN_OrderTicketPrefix(const ulong magic,const string symbol,const string tag)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   return StringFormat("CTN.O%s.%I64u.%s.",
                       CTN_InventoryScopeToken(magic,symbol),sequence,
                       CTN_InventoryTagToken(tag));
}

string CTN_LegacyScopedOrderTicketPrefix(const ulong magic,const string symbol,
                                         const string tag)
{
   string identity=CTN_KeyFingerprint(symbol+"|"+tag);
   return StringFormat("CTN.O.%I64u.%s.",magic,identity);
}

string CTN_LegacyOrderTicketPrefix(const ulong magic,const string symbol,const string tag)
{
   return StringFormat("CTN.%I64u.%s.order.%s.",magic,symbol,tag);
}

string CTN_OrderIntentKey(const ulong magic,const string symbol,const string tag)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   return StringFormat("CTN.I%s.%I64u.%s",
                       CTN_InventoryScopeToken(magic,symbol),sequence,
                       CTN_InventoryTagToken(tag));
}

string CTN_LegacyOrderIntentKey(const ulong magic,const string symbol,const string tag)
{
   return StringFormat("CTN.I.%I64u.%s",magic,CTN_KeyFingerprint(symbol+"|"+tag));
}

bool CTN_StoreOrderIntent(const ulong magic,const string symbol,const string tag)
{
   string key=CTN_OrderIntentKey(magic,symbol,tag);
   if(key=="" || StringLen(key)>63 ||
      !CTN_InventoryEnsureIdentity(magic,symbol,tag,CTN_GetCycleSequenceContext()) ||
      GlobalVariableSet(key,1.0)==0) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==1.0);
}


bool CTN_LegacyInventoryDataExists(const ulong magic,const string symbol)
{
   // Старые ключи без sequence нельзя безопасно отнести к завершённому циклу.
   string legacy_prefixes[3];
   legacy_prefixes[0]=StringFormat("CTN.O.%I64u.",magic);
   legacy_prefixes[1]=StringFormat("CTN.I.%I64u.",magic);
   legacy_prefixes[2]=StringFormat("CTN.%I64u.%s.order.",magic,symbol);
   string scope=CTN_InventoryScopeToken(magic,symbol);
   string prefixes[3];
   prefixes[0]="CTN.O"+scope+".";
   prefixes[1]="CTN.OX"+scope+".";
   prefixes[2]="CTN.I"+scope+".";
   for(int i=GlobalVariablesTotal()-1;i>=0;--i)
   {
      string name=GlobalVariableName(i);
      for(int p=0;p<3;p++)
         if(StringFind(name,legacy_prefixes[p])==0) return true;
      for(int p=0;p<3;p++)
      {
         if(StringFind(name,prefixes[p])!=0) continue;
         ulong sequence=0;
         if(!CTN_IdentityNameCycleSequence(name,prefixes[p],sequence) ||
            !CTN_IdentityValidateCompletedMarker(magic,symbol,sequence))
            return true;
         break;
      }
   }
   return false;
}

bool CTN_OrderIntentExists(const ulong magic,const string symbol,const string tag)
{
   string key=CTN_OrderIntentKey(magic,symbol,tag);
   if(key=="" || StringLen(key)>63 ||
      !CTN_InventoryEnsureIdentity(magic,symbol,tag,CTN_GetCycleSequenceContext()))
      return false;
   if(GlobalVariableCheck(key)) return (GlobalVariableGet(key)==1.0);
   // Ограниченная миграция старого журнала разрешена только Cycle #1:
   // старые неразделённые записи не могут подтверждать последующие циклы.
   if(CTN_GetCycleSequenceContext()==1)
   {
      string legacy=CTN_LegacyOrderIntentKey(magic,symbol,tag);
      if(GlobalVariableCheck(legacy) && GlobalVariableGet(legacy)==1.0)
      {
         if(GlobalVariableSet(key,1.0)==0) return false;
         GlobalVariablesFlush();
         return (GlobalVariableCheck(key) && GlobalVariableGet(key)==1.0);
      }
   }
   return false;
}

bool CTN_StoreOrderTicket(const ulong magic,const string symbol,
                          const string tag,const ulong ticket)
{
   if(ticket==0)
   {
      CTN_LogDiagnostic("ERROR","Inventory","StoreOrderTicket","ZERO_TICKET",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,0,0,
                        StringFormat("tag='%s'",tag));
      return false;
   }
   string prefix=CTN_OrderTicketPrefix(magic,symbol,tag);
   if(prefix=="")
   {
      CTN_LogDiagnostic("ERROR","Inventory","StoreOrderTicket","EMPTY_TICKET_PREFIX",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,ticket,0,
                        StringFormat("tag='%s'",tag));
      return false;
   }
   string key=prefix+StringFormat("%I64u",ticket);
   if(StringLen(key)>63)
   {
      CTN_LogDiagnostic("ERROR","Inventory","StoreOrderTicket","GLOBAL_VARIABLE_KEY_TOO_LONG",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,ticket,0,
                        StringFormat("tag='%s' key='%s' key_length=%d",tag,key,StringLen(key)));
      return false;
   }
   if(!CTN_InventoryEnsureIdentity(magic,symbol,tag,CTN_GetCycleSequenceContext()))
   {
      CTN_LogDiagnostic("CRITICAL","Inventory","StoreOrderTicket","ORDER_IDENTITY_WRITE_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,ticket,0,
                        StringFormat("tag='%s' key='%s' last_error=%d",tag,key,GetLastError()));
      return false;
   }
   ResetLastError();
   datetime modified=GlobalVariableSet(key,1.0);
   int set_error=GetLastError();
   if(modified==0)
   {
      CTN_LogDiagnostic("CRITICAL","Inventory","StoreOrderTicket","TICKET_GLOBAL_VARIABLE_SET_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,ticket,0,
                        StringFormat("tag='%s' key='%s' set_result=%I64d error=%d",
                                     tag,key,(long)modified,set_error));
      return false;
   }
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(key) || GlobalVariableGet(key)!=1.0)
   {
      CTN_LogDiagnostic("CRITICAL","Inventory","StoreOrderTicket","TICKET_GLOBAL_VARIABLE_READBACK_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),0,ticket,0,
                        StringFormat("tag='%s' key='%s' exists=%s actual=%.16f",
                                     tag,key,(GlobalVariableCheck(key) ? "true" : "false"),
                                     (GlobalVariableCheck(key) ? GlobalVariableGet(key) : -1.0)));
      return false;
   }
   return true;
}

ulong CTN_FindOrderTicketByComment(const ulong magic,const string symbol,
                                      const string comment)
{
   ulong found=0;
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      if(OrderGetString(ORDER_SYMBOL)!=symbol ||
         (ulong)OrderGetInteger(ORDER_MAGIC)!=magic ||
         OrderGetString(ORDER_COMMENT)!=comment) continue;
      if(found!=0 && found!=ticket)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0;
      }
      found=ticket;
   }

   // После первого цикла одинаковые торговые комментарии повторяются.
   // Исторический поиск по одному comment для Cycle #2+ мог бы вернуть ticket
   // предыдущего цикла. Для них допускается только текущий активный ордер либо
   // точный ticket из cycle-scoped реестра CTN_LoadOrderTicket.
   if(CTN_GetCycleSequenceContext()>1) return found;

   if(!HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return 0;
   }
   for(int i=HistoryOrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=HistoryOrderGetTicket(i);
      if(ticket==0) continue;
      if(HistoryOrderGetString(ticket,ORDER_SYMBOL)!=symbol ||
         (ulong)HistoryOrderGetInteger(ticket,ORDER_MAGIC)!=magic ||
         HistoryOrderGetString(ticket,ORDER_COMMENT)!=comment) continue;
      if(found!=0 && found!=ticket)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0;
      }
      found=ticket;
   }
   return found;
}

ulong CTN_LoadOrderTicket(const ulong magic,const string symbol,const string tag)
{
   string current_prefix=CTN_OrderTicketPrefix(magic,symbol,tag);
   if(current_prefix=="" ||
      !CTN_InventoryEnsureIdentity(magic,symbol,tag,CTN_GetCycleSequenceContext()))
      return 0;
   string prefixes[3];
   prefixes[0]=current_prefix;
   prefixes[1]="";
   prefixes[2]="";
   int prefix_count=1;
   bool legacy_saved=false;
   if(CTN_GetCycleSequenceContext()==1)
   {
      prefixes[prefix_count++]=CTN_LegacyScopedOrderTicketPrefix(magic,symbol,tag);
      prefixes[prefix_count++]=CTN_LegacyOrderTicketPrefix(magic,symbol,tag);
   }
   ulong saved=0;
   for(int p=0;p<prefix_count;++p)
   {
      int prefix_len=StringLen(prefixes[p]);
      for(int i=GlobalVariablesTotal()-1;i>=0;--i)
      {
         string name=GlobalVariableName(i);
         if(StringFind(name,prefixes[p])!=0) continue;
         long parsed=StringToInteger(StringSubstr(name,prefix_len));
         if(parsed<=0) continue;
         ulong ticket=(ulong)parsed;
         if(saved!=0 && saved!=ticket)
         {
            g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
            return 0;
         }
         saved=ticket;
         if(p>0) legacy_saved=true;
      }
   }

   // Если терминал остановился после ответа брокера, но до сохранения ticket,
   // восстанавливаем его по уникальному комментарию и фактическому журналу.
   // Несколько совпадений или недоступная история не дают права создавать новую заявку.
   ulong observed=CTN_FindOrderTicketByComment(magic,symbol,tag);
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous) return 0;
   if(observed==0 && saved!=0)
   {
      // Сохранённая связь ticket->tag надёжнее комментария: некоторые серверы
      // могут изменить comment. Проверяем сам ticket, symbol и Magic напрямую.
      if(OrderSelect(saved))
      {
         if(OrderGetString(ORDER_SYMBOL)==symbol &&
            (ulong)OrderGetInteger(ORDER_MAGIC)==magic)
         {
            if(legacy_saved && !CTN_StoreOrderTicket(magic,symbol,tag,saved))
               return 0;
            return saved;
         }
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0;
      }
      if(HistoryOrderSelect(saved))
      {
         if(HistoryOrderGetString(saved,ORDER_SYMBOL)==symbol &&
            (ulong)HistoryOrderGetInteger(saved,ORDER_MAGIC)==magic)
         {
            if(legacy_saved && !CTN_StoreOrderTicket(magic,symbol,tag,saved))
               return 0;
            return saved;
         }
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0;
      }
      g_ctn_history_access_uncertain=true;
      return 0;
   }
   if(observed==0)
   {
      if(GlobalVariableCheck(CTN_OrderIntentKey(magic,symbol,tag)))
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_intent_unresolved=true;
      }
      return 0;
   }
   if(saved!=0 && saved!=observed)
   {
      g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
      return 0;
   }
   if(saved==0 && !CTN_StoreOrderTicket(magic,symbol,tag,observed))
      return 0;
   return observed;
}

ulong CTN_FindPositionByComment(const string symbol,const ulong magic,
                                const string comment)
{
   ulong found=0;
   for(int i=PositionsTotal()-1;i>=0;--i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=magic) continue;
      if(PositionGetString(POSITION_COMMENT)!=comment) continue;
      if(found!=0) return 0; // Неоднозначность: более одной позиции с такой меткой.
      found=ticket;
   }
   return found;
}

bool CTN_PositionExistsByComment(const string symbol,const ulong magic,
                                 const string comment)
{
   return (CTN_FindPositionByComment(symbol,magic,comment)!=0);
}

double CTN_OrderFilledVolume(const ulong order_ticket)
{
   if(order_ticket==0) return 0.0;
   if(!HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return 0.0;
   }

   double volume=0.0;
   int total=HistoryDealsTotal();
   for(int i=0;i<total;i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      if((ulong)HistoryDealGetInteger(deal,DEAL_ORDER)!=order_ticket) continue;

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      // INOUT меняет направление/идентичность позиции и не может быть
      // засчитан как обычный входящий fill в hedging-инвентаризации.
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 0.0;
      }
      if(entry==DEAL_ENTRY_IN)
         volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
   }
   return volume;
}

bool CTN_OrderBelongsToStrategy(const ulong order_ticket,
                                  const string symbol,const ulong magic)
{
   if(order_ticket==0) return false;
   if(OrderSelect(order_ticket))
      return (OrderGetString(ORDER_SYMBOL)==symbol &&
              (ulong)OrderGetInteger(ORDER_MAGIC)==magic);
   if(!HistoryOrderSelect(order_ticket))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   return (HistoryOrderGetString(order_ticket,ORDER_SYMBOL)==symbol &&
           (ulong)HistoryOrderGetInteger(order_ticket,ORDER_MAGIC)==magic);
}


bool CTN_OrderMatchesPlan(const ulong order_ticket,const string symbol,
                          const ulong magic,const ENUM_ORDER_TYPE expected_type,
                          const double expected_price,const double expected_volume)
{
   if(order_ticket==0 || expected_price<=0.0 || expected_volume<=0.0)
      return false;

   string actual_symbol="";
   ulong actual_magic=0;
   ENUM_ORDER_TYPE actual_type=(ENUM_ORDER_TYPE)-1;
   double actual_price=0.0;
   double actual_volume=0.0;

   if(OrderSelect(order_ticket))
   {
      actual_symbol=OrderGetString(ORDER_SYMBOL);
      actual_magic=(ulong)OrderGetInteger(ORDER_MAGIC);
      actual_type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      actual_price=OrderGetDouble(ORDER_PRICE_OPEN);
      actual_volume=OrderGetDouble(ORDER_VOLUME_INITIAL);
   }
   else
   {
      if(!HistoryOrderSelect(order_ticket))
      {
         g_ctn_history_access_uncertain=true;
         return false;
      }
      actual_symbol=HistoryOrderGetString(order_ticket,ORDER_SYMBOL);
      actual_magic=(ulong)HistoryOrderGetInteger(order_ticket,ORDER_MAGIC);
      actual_type=(ENUM_ORDER_TYPE)HistoryOrderGetInteger(order_ticket,ORDER_TYPE);
      actual_price=HistoryOrderGetDouble(order_ticket,ORDER_PRICE_OPEN);
      actual_volume=HistoryOrderGetDouble(order_ticket,ORDER_VOLUME_INITIAL);
   }

   if(actual_symbol!=symbol || actual_magic!=magic || actual_type!=expected_type)
      return false;

   double tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   double volume_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double price_tolerance=(tick_size>0.0 ? tick_size*0.25 : 0.0000001);
   double volume_tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   if(MathAbs(actual_price-expected_price)>price_tolerance) return false;
   if(MathAbs(actual_volume-expected_volume)>volume_tolerance) return false;

   // Заявка должна оставаться управляемой: активной, полностью исполненной
   // либо терминально незавершённой (последняя отдельно приведёт к RECOVERY).
   return true;
}

bool CTN_OrderIsFullyFilled(const ulong order_ticket,const double expected_volume,
                            const string symbol)
{
   if(order_ticket==0 || expected_volume<=0.0) return false;

   // Суммы сделок недостаточно: при частичном исполнении остаток заявки
   // может ещё находиться на рынке. Проверяем также финальное состояние
   // исторического ордера и его исходный объём.
   // Активная заявка ещё не может быть полностью исполненной; это
   // штатное ожидание, а не недоступность истории.
   if(OrderSelect(order_ticket)) return false;
   if(!HistoryOrderSelect(order_ticket))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   ENUM_ORDER_STATE state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(order_ticket,ORDER_STATE);
   if(state!=ORDER_STATE_FILLED) return false;
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong active_ticket=OrderGetTicket(i);
      if(active_ticket==order_ticket) return false;
   }

   double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   double initial_volume=HistoryOrderGetDouble(order_ticket,ORDER_VOLUME_INITIAL);
   if(MathAbs(initial_volume-expected_volume)>tolerance)
   {
      g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
      return false;
   }

   double filled_volume=CTN_OrderFilledVolume(order_ticket);
   if(g_ctn_history_access_uncertain) return false;
   if(MathAbs(filled_volume-expected_volume)>tolerance)
   {
      // Исторический ордер помечен FILLED, но сумма фактических входящих
      // сделок не равна требуемому объёму: это противоречие, а не ожидание.
      g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
      return false;
   }
   return true;
}

bool CTN_OrderIsTerminalIncomplete(const ulong order_ticket)
{
   if(order_ticket==0) return false;
   if(OrderSelect(order_ticket)) return false;
   if(!HistoryOrderSelect(order_ticket))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   ENUM_ORDER_STATE state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(order_ticket,ORDER_STATE);
   // Терминальное состояние без полного исполнения нельзя трактовать как
   // завершённую точку. Никакой автоматической компенсации здесь не выдумываем.
   return (state==ORDER_STATE_CANCELED ||
           state==ORDER_STATE_EXPIRED ||
           state==ORDER_STATE_REJECTED ||
           state==ORDER_STATE_PARTIAL);
}

bool CTN_OrderHasAnyFill(const ulong order_ticket)
{
   return (CTN_OrderFilledVolume(order_ticket)>0.0000001);
}

bool CTN_OrderIsActive(const ulong order_ticket)
{
   if(order_ticket==0) return false;
   for(int i=OrdersTotal()-1;i>=0;--i)
   {
      ulong ticket=OrderGetTicket(i);
      if(ticket==order_ticket) return true;
   }
   return false;
}

bool CTN_OrderIsAlreadyCancelled(const ulong order_ticket)
{
   if(order_ticket==0) return false;
   if(OrderSelect(order_ticket)) return false;
   if(!HistoryOrderSelect(order_ticket))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   ENUM_ORDER_STATE state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(order_ticket,ORDER_STATE);
   // Истечение срока не подтверждает отмену противоположной заявки.
   // Для этого результата принимается только явное состояние CANCELED.
   return (state==ORDER_STATE_CANCELED);
}

// Находит самое раннее фактическое исполнение одной из четырёх заявок T1.
// Возвращает 1 для верхней пары, -1 для нижней, 0 если исполнений нет,
// 2 если время первого исполнения неоднозначно.
int CTN_DetectFirstBoundary(const ulong up_stop,const ulong up_limit,
                            const ulong down_stop,const ulong down_limit)
{
   ulong tickets[4]={up_stop,up_limit,down_stop,down_limit};
   long first_msc=0;
   int first_side=0;
   bool tied=false;

   if(!HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return 0;
   }
   for(int i=0;i<HistoryDealsTotal();i++)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      ulong order=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER);
      int side=0;
      if(order==tickets[0] || order==tickets[1]) side=1;
      if(order==tickets[2] || order==tickets[3]) side=-1;
      if(side==0) continue;

      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         // INOUT не может выбирать направление T2: его происхождение
         // неоднозначно для hedging-инвентаризации, поэтому переход блокируется.
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return 2;
      }
      // Первое направление определяется только фактическим входящим fill.
      // Выходные события и прочие типы сделок не являются активацией pending.
      if(entry!=DEAL_ENTRY_IN) continue;

      long msc=(long)HistoryDealGetInteger(deal,DEAL_TIME_MSC);
      if(first_msc==0 || msc<first_msc)
      {
         first_msc=msc;
         first_side=side;
         tied=false;
      }
      else if(msc==first_msc && side!=first_side)
         tied=true;
   }
   if(first_msc==0) return 0;
   return (tied ? 2 : first_side);
}

#endif
