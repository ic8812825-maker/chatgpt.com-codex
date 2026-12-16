#ifndef CTN_ROTATION_MQH
#define CTN_ROTATION_MQH

#include "CTNMarket.mqh"
#include "CTNInventory.mqh"
#include "CTNIdentity.mqh"
#include "CTNPositionBook.mqh"

// Функция контрольного сохранения объявлена в основном EA-файле.
// Локальный прототип делает зависимость явной при отдельной проверке заголовка.
bool SaveState();

// Ротация адресуется сохранёнными POSITION_IDENTIFIER.
// В каждой тройке INITIAL_SURVIVOR хранит Carry к закрытию на следующем переходе,
// BIG хранит LIMIT, который сохраняется на один переход, SMALL хранит STOP к закрытию.

string CTN_RolePrefix(const ulong magic,const string symbol,
                      const int generation,const string role)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   string identity=CTN_KeyFingerprint(StringFormat("%I64u|%s|%I64u|%d|%s",
                                                    magic,symbol,sequence,generation,role));
   return StringFormat("CTN.R.%s.%s.",CTN_InventoryScopeToken(magic,symbol),identity);
}

string CTN_LegacyRolePrefix(const ulong magic,const string symbol,
                            const int generation,const string role)
{
   return StringFormat("CTN.%I64u.%s.role.%d.%s.",
                       magic,symbol,generation,role);
}

bool CTN_PositionRoleRegistryPresent(const ulong magic,const string symbol,
                                           const int generation)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return false;
   string roles[3]={"INITIAL_SURVIVOR","BIG","SMALL"};
   string prefixes[6];
   for(int r=0;r<3;r++)
   {
      prefixes[r]=CTN_RolePrefix(magic,symbol,generation,roles[r]);
      prefixes[r+3]=(sequence==1 ? CTN_LegacyRolePrefix(magic,symbol,generation,roles[r]) : "");
   }
   for(int p=0;p<6;p++)
   {
      if(prefixes[p]=="") continue;
      for(int i=GlobalVariablesTotal()-1;i>=0;--i)
         if(StringFind(GlobalVariableName(i),prefixes[p])==0) return true;
   }
   return false;
}

ulong CTN_LoadPositionRoleIdentifier(const ulong magic,const string symbol,
                                     const int generation,const string role)
{
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return 0;
   string prefixes[2]={CTN_RolePrefix(magic,symbol,generation,role),
                       (sequence==1 ? CTN_LegacyRolePrefix(magic,symbol,generation,role) : "")};
   ulong found=0;
   for(int p=0;p<2;++p)
   {
      if(prefixes[p]=="") continue;
      int prefix_len=StringLen(prefixes[p]);
      for(int i=GlobalVariablesTotal()-1;i>=0;--i)
      {
         string name=GlobalVariableName(i);
         if(StringFind(name,prefixes[p])!=0) continue;
         string suffix=StringSubstr(name,prefix_len);
         long parsed=StringToInteger(suffix);
         if(parsed<=0) continue;
         ulong id=(ulong)parsed;
         if(found!=0 && found!=id) return 0;
         found=id;
      }
   }
   return found;
}

string CTN_CloseIntentKey(const ulong magic,const string symbol,
                           const ulong position_id)
{
   // Одна операция закрытия на POSITION_IDENTIFIER. Полный 64-битный ID
   // остаётся строковым суффиксом; метаданные операции хранятся отдельными GV.
   ulong sequence=CTN_GetCycleSequenceContext();
   if(sequence==0) return "";
   // Для первого цикла сохраняем старый ключ: ранее записанный intent
   // должен блокировать повторную отправку запроса после обновления EA.
   if(sequence==1)
      return StringFormat("CTN.X.%I64u.%u.%I64u",
                          magic,CTN_KeyHash(symbol),position_id);
   uint scope=CTN_KeyHash(StringFormat("%I64u|%s|%I64u",magic,symbol,sequence));
   return StringFormat("CTN.X.%08X.%I64u.%I64u",scope,sequence,position_id);
}

string CTN_CloseIntentGenerationKey(const ulong magic,const string symbol,
                                    const ulong position_id)
{
   string key=CTN_CloseIntentKey(magic,symbol,position_id);
   return (key=="" ? "" : key+".g");
}

string CTN_CloseIntentVolumeKey(const ulong magic,const string symbol,
                                const ulong position_id)
{
   string key=CTN_CloseIntentKey(magic,symbol,position_id);
   return (key=="" ? "" : key+".v");
}

bool CTN_StoreCloseIntent(const ulong magic,const string symbol,
                          const ulong position_id,const int generation,
                          const double expected_volume)
{
   if(position_id==0 || generation<1 || expected_volume<=0.0) return false;
   string key=CTN_CloseIntentKey(magic,symbol,position_id);
   string generation_key=CTN_CloseIntentGenerationKey(magic,symbol,position_id);
   string volume_key=CTN_CloseIntentVolumeKey(magic,symbol,position_id);
   if(key=="" || generation_key=="" || volume_key=="" ||
      StringLen(volume_key)>63)
      return false;

   // Повторное закрытие той же позиции разрешено только для полностью
   // совпадающего intent. Это позволяет продолжить закрытие остатка после
   // частичного/отклонённого запроса, не меняя POSITION_IDENTIFIER/объём.
   bool marker_exists=GlobalVariableCheck(key);
   bool generation_exists=GlobalVariableCheck(generation_key);
   bool volume_exists=GlobalVariableCheck(volume_key);
   if(marker_exists || generation_exists || volume_exists)
   {
      if(!marker_exists || !generation_exists || !volume_exists ||
         GlobalVariableGet(key)!=1.0 ||
         GlobalVariableGet(generation_key)!=(double)generation ||
         GlobalVariableGet(volume_key)!=expected_volume)
         return false;
      return true;
   }

   if(GlobalVariableSet(generation_key,(double)generation)==0 ||
      GlobalVariableSet(volume_key,expected_volume)==0)
      return false;
   GlobalVariablesFlush();
   if(!GlobalVariableCheck(generation_key) ||
      GlobalVariableGet(generation_key)!=(double)generation ||
      !GlobalVariableCheck(volume_key) ||
      GlobalVariableGet(volume_key)!=expected_volume)
      return false;

   // Главный marker публикуется последним: его наличие означает, что metadata
   // поколения и ожидаемого объёма уже записаны и прошли readback.
   if(GlobalVariableSet(key,1.0)==0) return false;
   GlobalVariablesFlush();
   return (GlobalVariableCheck(key) && GlobalVariableGet(key)==1.0);
}

bool CTN_CloseIdentifierDetailed(CTrade &trade_context,const string symbol,
                                 const ulong magic,const ulong position_id,
                                 const int generation,const double expected_volume,
                                 bool &request_attempted,bool &request_ok,uint &retcode,uint &request_id,
                                 ulong &result_order,ulong &result_deal,
                                 double &result_volume,double &before_volume,
                                 double &remaining_volume)
{
   request_attempted=false; request_ok=false; retcode=0; request_id=0; result_order=0; result_deal=0;
   result_volume=0.0; before_volume=0.0; remaining_volume=0.0;
   if(!CTN_RealTradingAllowed()) return false;
   if(position_id==0) return false;

   ulong ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,position_id);
   if(ticket==0) return true;
   if(!PositionSelectByTicket(ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL)!=symbol ||
      (ulong)PositionGetInteger(POSITION_MAGIC)!=magic)
      return false;

   double volume_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   before_volume=PositionGetDouble(POSITION_VOLUME);
   if(before_volume<=tolerance || expected_volume<=0.0 ||
      before_volume>expected_volume+tolerance)
      return false;

   if(!CTN_StoreCloseIntent(magic,symbol,position_id,generation,expected_volume))
   {
      CTN_LogDiagnostic("CRITICAL","Rotation","CloseIdentifier","CLOSE_INTENT_STORE_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),generation,0,position_id,
                        StringFormat("ticket=%I64u expected_volume=%.8f",ticket,expected_volume));
      PrintFormat("RECOVERY: для POSITION_IDENTIFIER=%I64u уже есть/не удалось сохранить намерение закрытия; повторный запрос запрещён.",
                  position_id);
      return false;
   }
   if(!SaveState())
   {
      CTN_LogDiagnostic("CRITICAL","Rotation","CloseIdentifier","CHECKPOINT_SAVE_BEFORE_CLOSE_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),generation,0,position_id,
                        StringFormat("ticket=%I64u expected_volume=%.8f before_volume=%.8f",
                                     ticket,expected_volume,before_volume));
      return false;
   }

   request_attempted=true;
   request_ok=trade_context.PositionClose(ticket);
   retcode=trade_context.ResultRetcode();
   result_order=trade_context.ResultOrder();
   result_deal=trade_context.ResultDeal();
   result_volume=trade_context.ResultVolume();
   MqlTradeResult trade_result;
   trade_context.Result(trade_result);
   request_id=trade_result.request_id;

   ulong remaining_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,position_id);
   if(remaining_ticket==0) return true;
   if(!PositionSelectByTicket(remaining_ticket)) return false;

   remaining_volume=PositionGetDouble(POSITION_VOLUME);
   if(remaining_volume<=tolerance) return false;
   CTN_LogDiagnostic("CRITICAL","Rotation","CloseIdentifier","POSITION_CLOSE_NOT_CONFIRMED",
                     magic,symbol,CTN_GetCycleSequenceContext(),generation,
                     result_order,position_id,
                     StringFormat("position_ticket=%I64u request_ok=%s request_attempted=%s request_id=%u deal=%I64u result_volume=%.8f before_volume=%.8f remaining_volume=%.8f",
                                  remaining_ticket,(request_ok ? "true" : "false"),
                                  (request_attempted ? "true" : "false"),request_id,
                                  result_deal,result_volume,before_volume,remaining_volume),
                     retcode,trade_context.ResultRetcodeDescription());
   PrintFormat("Закрытие POSITION_IDENTIFIER=%I64u требует сверки: request=%s retcode=%u order=%I64u deal=%I64u result_volume=%.8f before=%.8f remaining=%.8f. Автоповтор запрещён.",
               position_id,(request_ok ? "true" : "false"),retcode,
               result_order,result_deal,result_volume,before_volume,remaining_volume);
   return false;
}

bool CTN_CloseIdentifier(CTrade &trade_context,const string symbol,
                         const ulong magic,const ulong position_id,
                         const int generation,const double expected_volume)
{
   bool request_attempted=false,request_ok=false;
   uint retcode=0,request_id=0;
   ulong result_order=0,result_deal=0;
   double result_volume=0.0,before_volume=0.0,remaining_volume=0.0;
   return CTN_CloseIdentifierDetailed(trade_context,symbol,magic,position_id,
                                      generation,expected_volume,
                                      request_attempted,request_ok,retcode,request_id,result_order,result_deal,
                                      result_volume,before_volume,remaining_volume);
}

// До закрытия старых позиций проверяет, что новый POSITION_IDENTIFIER
// действительно создан нужным ордером и имеет ожидаемые направление и объём.
bool CTN_RotationPositionMatchesOrder(const string symbol,const ulong magic,
                                      const ulong position_id,const ulong order_ticket,
                                      const double expected_volume,
                                      const double volume_step)
{
   if(position_id==0 || order_ticket==0 || expected_volume<=0.0) return false;
   ulong position_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,position_id);
   if(position_ticket==0 || !PositionSelectByTicket(position_ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL)!=symbol ||
      (ulong)PositionGetInteger(POSITION_MAGIC)!=magic ||
      !CTN_PositionOriginMatchesOrder(symbol,magic,position_id,order_ticket))
      return false;

   ENUM_ORDER_TYPE order_type=(ENUM_ORDER_TYPE)-1;
   if(OrderSelect(order_ticket))
      order_type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
   else if(HistoryOrderSelect(order_ticket))
      order_type=(ENUM_ORDER_TYPE)HistoryOrderGetInteger(order_ticket,ORDER_TYPE);
   else
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   ENUM_POSITION_TYPE expected_type;
   if(order_type==ORDER_TYPE_BUY_STOP || order_type==ORDER_TYPE_BUY_LIMIT)
      expected_type=POSITION_TYPE_BUY;
   else if(order_type==ORDER_TYPE_SELL_STOP || order_type==ORDER_TYPE_SELL_LIMIT)
      expected_type=POSITION_TYPE_SELL;
   else
      return false;

   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   return ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)==expected_type &&
           MathAbs(PositionGetDouble(POSITION_VOLUME)-expected_volume)<=tolerance);
}

// Подтверждает, что старая позиция закрыта именно после исполнения обеих
// новых заявок текущей точки. Одного отсутствия POSITION_IDENTIFIER недостаточно:
// позиция могла исчезнуть до ротации по внешней причине.
bool CTN_PositionExitConfirmedAfterOrders(const string symbol,const ulong magic,
                                           const ulong position_id,
                                           const ulong first_order,
                                           const ulong second_order,
                                           const double expected_volume,
                                           const double volume_step)
{
   if(position_id==0 || first_order==0 || second_order==0 ||
      first_order==second_order || expected_volume<=0.0 ||
      !HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   long latest_fill_msc=0;
   ulong latest_fill_deal=0;
   for(int i=0;i<HistoryDealsTotal();++i)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      ulong order=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER);
      if(order!=first_order && order!=second_order) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return false;
      }
      if(entry!=DEAL_ENTRY_IN) continue;
      long time_msc=(long)HistoryDealGetInteger(deal,DEAL_TIME_MSC);
      if(time_msc>latest_fill_msc ||
         (time_msc==latest_fill_msc && deal>latest_fill_deal))
      {
         latest_fill_msc=time_msc;
         latest_fill_deal=deal;
      }
   }
   if(latest_fill_msc==0 || latest_fill_deal==0) return false;
   if(!HistorySelectByPosition(position_id))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   double exited_volume=0.0;
   ulong latest_exit_deal=0;
   for(int i=0;i<HistoryDealsTotal();++i)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      // В зачёт ротации входят только выходы, созданные этим экземпляром EA.
      // Ручное закрытие или действие другого советника не может подтвердить ротацию.
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic ||
         (ENUM_DEAL_REASON)HistoryDealGetInteger(deal,DEAL_REASON)!=DEAL_REASON_EXPERT)
         continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return false;
      }
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY)
         continue;
      long time_msc=(long)HistoryDealGetInteger(deal,DEAL_TIME_MSC);
      // Время сделки имеет точность до миллисекунды. При равной метке
      // используем возрастающий deal ticket, чтобы не отвергать закрытие,
      // фактически зарегистрированное после исполнения новой пары.
      bool after_latest_fill=(time_msc>latest_fill_msc ||
                              (time_msc==latest_fill_msc && deal>latest_fill_deal));
      if(!after_latest_fill) continue;
      exited_volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
      if(deal>latest_exit_deal) latest_exit_deal=deal;
   }

   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   return (latest_exit_deal>latest_fill_deal &&
           MathAbs(exited_volume-expected_volume)<=tolerance);
}

// До любого нового закрытия проверяет сохранность объёма старой позиции
// после исполнения обеих новых заявок: текущий остаток + подтверждённые
// выходы после последнего fill должны равняться исходному объёму.
// Это не позволяет закрыть изменённую извне позицию и обнаружить конфликт
// лишь после закрытия второй старой позиции.
bool CTN_PositionRemainingVolumeMatchesOrders(const string symbol,const ulong magic,
                                               const ulong position_id,
                                               const ulong first_order,
                                               const ulong second_order,
                                               const double expected_volume,
                                               const double volume_step)
{
   if(position_id==0 || first_order==0 || second_order==0 ||
      first_order==second_order || expected_volume<=0.0)
      return false;

   if(!HistorySelect(0,TimeCurrent()))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   long latest_fill_msc=0;
   ulong latest_fill_deal=0;
   for(int i=0;i<HistoryDealsTotal();++i)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      ulong order=(ulong)HistoryDealGetInteger(deal,DEAL_ORDER);
      if(order!=first_order && order!=second_order) continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return false;
      }
      if(entry!=DEAL_ENTRY_IN) continue;
      long time_msc=(long)HistoryDealGetInteger(deal,DEAL_TIME_MSC);
      if(time_msc>latest_fill_msc ||
         (time_msc==latest_fill_msc && deal>latest_fill_deal))
      {
         latest_fill_msc=time_msc;
         latest_fill_deal=deal;
      }
   }
   if(latest_fill_msc==0 || latest_fill_deal==0) return false;

   if(!HistorySelectByPosition(position_id))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }

   double exited_after_fill=0.0;
   for(int i=0;i<HistoryDealsTotal();++i)
   {
      ulong deal=HistoryDealGetTicket(i);
      if(deal==0) continue;
      // Проверяем происхождение частичного выхода до расчёта остатка:
      // внешнее/ручное уменьшение позиции не разрешает EA продолжать ротацию.
      if(HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=magic ||
         (ENUM_DEAL_REASON)HistoryDealGetInteger(deal,DEAL_REASON)!=DEAL_REASON_EXPERT)
         continue;
      ENUM_DEAL_ENTRY entry=(ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_INOUT)
      {
         g_ctn_order_inventory_ambiguous=true;
         g_ctn_order_candidate_ambiguous=true;
         return false;
      }
      if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY)
         continue;
      long time_msc=(long)HistoryDealGetInteger(deal,DEAL_TIME_MSC);
      if(time_msc>latest_fill_msc ||
         (time_msc==latest_fill_msc && deal>latest_fill_deal))
         exited_after_fill+=HistoryDealGetDouble(deal,DEAL_VOLUME);
   }

   ulong ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,position_id);
   if(ticket==0 || !PositionSelectByTicket(ticket)) return false;
   double current_volume=PositionGetDouble(POSITION_VOLUME);
   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   return (MathAbs(current_volume+exited_after_fill-expected_volume)<=tolerance);
}

// Вызывается только после полного исполнения обеих заявок очередной точки.
// Закрываются Carry и SMALL/STOP; BIG/LIMIT сохраняется.
// Новые роли регистрируются лишь после подтверждения конечной тройки.
// Возвращает исходный объём позиции по её точному POSITION_IDENTIFIER.
// Объём берётся из истории входящих сделок, а не угадывается по BIG/SMALL.
bool CTN_PositionInitialVolumeForRotation(const string symbol,const ulong magic,
                                          const ulong position_id,double &initial_volume)
{
   initial_volume=0.0;
   double exit_volume=0.0;
   if(!CTN_PositionIdentifierDealVolumes(symbol,magic,position_id,
                                         initial_volume,exit_volume))
      return false;
   double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);
   return (initial_volume>tolerance && exit_volume<=initial_volume+tolerance);
}

// Модель ротации по точкам:
// - INITIAL_SURVIVOR — carry-позиция предыдущего поколения, которую теперь закрываем;
// - BIG — LIMIT-позиция предыдущего поколения, которую сохраняем;
// - SMALL — STOP-позиция предыдущего поколения, которую закрываем.
// После исполнения новой пары закрываются carry + SMALL, сохраняется BIG,
// а новая тройка получает carry=старый BIG, BIG=новый LIMIT, SMALL=новый STOP.
bool CTN_ExecutePositionRotation(CTrade &trade_context,
                                 const string symbol,const ulong magic,
                                 const int current_generation,
                                 const ulong new_big_order,
                                 const ulong new_small_order,
                                 const double expected_big,
                                 const double expected_small,
                                 const double volume_step)
{
   if(current_generation<2) return false;

   ulong carry_id=CTN_LoadPositionRoleIdentifier(magic,symbol,
                                                  current_generation,"INITIAL_SURVIVOR");
   ulong retained_big_id=CTN_LoadPositionRoleIdentifier(magic,symbol,
                                                        current_generation,"BIG");
   ulong old_small_id=CTN_LoadPositionRoleIdentifier(magic,symbol,
                                                      current_generation,"SMALL");
   ulong new_big_id=CTN_SinglePositionIdentifierForOrder(new_big_order);
   ulong new_small_id=CTN_SinglePositionIdentifierForOrder(new_small_order);
   if(carry_id==0 || retained_big_id==0 || old_small_id==0 ||
      new_big_id==0 || new_small_id==0) return false;
   if(carry_id==retained_big_id || carry_id==old_small_id ||
      retained_big_id==old_small_id || new_big_id==new_small_id ||
      new_big_id==carry_id || new_small_id==carry_id ||
      new_big_id==retained_big_id || new_big_id==old_small_id ||
      new_small_id==retained_big_id || new_small_id==old_small_id) return false;

   // Проверяем происхождение каждой старой позиции по точке открытия.
   // Carry поколения 2 — исходная нога T1; далее Carry пришла из LIMIT
   // предыдущего поколения. BIG и SMALL всегда открыты в current_generation.
   int carry_origin_generation=(current_generation==2 ? 1 : current_generation-1);
   if(!CTN_PositionOriginMatches(symbol,magic,carry_id,carry_origin_generation,0) ||
      !CTN_PositionOriginMatches(symbol,magic,retained_big_id,current_generation,0) ||
      !CTN_PositionOriginMatches(symbol,magic,old_small_id,current_generation,0))
      return false;

   // Оба новых входа должны быть зарегистрированы именно как позиции
   // следующей точки до начала закрытия старых позиций.
   if(!CTN_RegisterPositionOrigin(symbol,magic,new_big_id,current_generation+1,new_big_order) ||
      !CTN_RegisterPositionOrigin(symbol,magic,new_small_id,current_generation+1,new_small_order))
      return false;

   // Позиция BIG предыдущей точки должна сохраниться; обе новые позиции
   // должны существовать до начала закрытия старых.
   ulong retained_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,retained_big_id);
   ulong new_big_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,new_big_id);
   ulong new_small_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,new_small_id);
   if(retained_ticket==0 || new_big_ticket==0 || new_small_ticket==0)
      return false;

   int positions_before=CTN_CountStrategyPositions(symbol,magic);
   if(positions_before<3 || positions_before>5) return false;

   double tolerance=(volume_step>0.0 ? volume_step*0.25 : 0.0000001);
   double carry_initial_volume=0.0;
   double small_initial_volume=0.0;
   if(!CTN_PositionInitialVolumeForRotation(symbol,magic,carry_id,
                                            carry_initial_volume) ||
      !CTN_PositionInitialVolumeForRotation(symbol,magic,old_small_id,
                                            small_initial_volume))
      return false;
   if(MathAbs(small_initial_volume-expected_small)>tolerance ||
      carry_initial_volume<=tolerance)
      return false;

   if(!PositionSelectByTicket(retained_ticket) ||
      MathAbs(PositionGetDouble(POSITION_VOLUME)-expected_big)>tolerance)
      return false;

   if(!CTN_RotationPositionMatchesOrder(symbol,magic,new_big_id,new_big_order,
                                         expected_big,volume_step) ||
      !CTN_RotationPositionMatchesOrder(symbol,magic,new_small_id,new_small_order,
                                         expected_small,volume_step))
      return false;

   ulong carry_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,carry_id);
   ulong old_small_ticket=CTN_FindPositionTicketByIdentifier(symbol,magic,old_small_id);

   // До первого закрытия проверяем обе позиции, которые должны быть удалены.
   if(carry_ticket!=0)
   {
      if(!PositionSelectByTicket(carry_ticket)) return false;
      double remaining=PositionGetDouble(POSITION_VOLUME);
      if(remaining<=tolerance || remaining>carry_initial_volume+tolerance)
         return false;
      if(!CTN_PositionRemainingVolumeMatchesOrders(symbol,magic,carry_id,
                                                    new_big_order,new_small_order,
                                                    carry_initial_volume,volume_step))
         return false;
   }
   else if(!CTN_PositionExitConfirmedAfterOrders(symbol,magic,carry_id,
                                                  new_big_order,new_small_order,
                                                  carry_initial_volume,volume_step))
      return false;

   if(old_small_ticket!=0)
   {
      if(!PositionSelectByTicket(old_small_ticket)) return false;
      double remaining=PositionGetDouble(POSITION_VOLUME);
      if(remaining<=tolerance || remaining>small_initial_volume+tolerance)
         return false;
      if(!CTN_PositionRemainingVolumeMatchesOrders(symbol,magic,old_small_id,
                                                    new_big_order,new_small_order,
                                                    small_initial_volume,volume_step))
         return false;
   }
   else if(!CTN_PositionExitConfirmedAfterOrders(symbol,magic,old_small_id,
                                                  new_big_order,new_small_order,
                                                  small_initial_volume,volume_step))
      return false;

   // Закрываем только две позиции, названные правилом ротации: carry и STOP.
   // Старую LIMIT/BIG позицию предыдущей точки сохраняем.
   if(carry_ticket!=0 &&
      !CTN_CloseIdentifier(trade_context,symbol,magic,carry_id,
                           current_generation,carry_initial_volume))
      return false;
   if(old_small_ticket!=0 &&
      !CTN_CloseIdentifier(trade_context,symbol,magic,old_small_id,
                           current_generation,small_initial_volume))
      return false;

   if(!CTN_PositionExitConfirmedAfterOrders(symbol,magic,carry_id,
                                             new_big_order,new_small_order,
                                             carry_initial_volume,volume_step) ||
      !CTN_PositionExitConfirmedAfterOrders(symbol,magic,old_small_id,
                                             new_big_order,new_small_order,
                                             small_initial_volume,volume_step))
      return false;

   if(CTN_CountStrategyPositions(symbol,magic)!=3) return false;
   if(CTN_FindPositionTicketByIdentifier(symbol,magic,retained_big_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,new_big_id)==0 ||
      CTN_FindPositionTicketByIdentifier(symbol,magic,new_small_id)==0)
      return false;

   int next_generation=current_generation+1;
   if(!CTN_StorePositionRole(magic,symbol,next_generation,
                             "INITIAL_SURVIVOR",retained_big_id)) return false;
   if(!CTN_StorePositionRole(magic,symbol,next_generation,"BIG",new_big_id)) return false;
   if(!CTN_StorePositionRole(magic,symbol,next_generation,"SMALL",new_small_id)) return false;
   return true;
}

#endif
