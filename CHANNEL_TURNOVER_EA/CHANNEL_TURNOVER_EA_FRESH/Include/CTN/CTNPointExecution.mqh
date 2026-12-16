#ifndef CTN_POINT_EXECUTION_MQH
#define CTN_POINT_EXECUTION_MQH

#include "CTNMarket.mqh"
#include "CTNOperationJournal.mqh"

// На следующую подтверждённую точку выставляется одна пара:
// STOP — малая позиция продолжения 0.70;
// LIMIT — большая позиция разворота 1.00.
// Направление задаётся геометрией уже выбранной точки, а не PnL.
string CTN_PointSmallTag(const int generation)
{
   return StringFormat("CTN:G%d:POINT:SMALL",generation);
}
string CTN_PointBigTag(const int generation)
{
   return StringFormat("CTN:G%d:POINT:BIG",generation);
}

bool CTN_CancelNewPointOrder(CTrade &trade_context,const ulong ticket)
{
   if(!CTN_RealTradingAllowed()) return false;
   if(ticket==0) return false;
   bool has_fill=CTN_OrderHasAnyFill(ticket);
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous || has_fill)
      return false;
   if(!CTN_OrderIsActive(ticket))
      return CTN_OrderIsAlreadyCancelled(ticket);

   MqlTick tick;
   if(!OrderSelect(ticket) || !SymbolInfoTick(OrderGetString(ORDER_SYMBOL),tick) ||
      CTN_PendingOrderInsideFreezeLevel(OrderGetString(ORDER_SYMBOL),
         (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE),
         OrderGetDouble(ORDER_PRICE_OPEN),tick))
      return false;

   if(!trade_context.OrderDelete(ticket) || trade_context.ResultRetcode()!=TRADE_RETCODE_DONE)
      return false;

   return (!CTN_OrderIsActive(ticket) &&
           CTN_OrderIsAlreadyCancelled(ticket) &&
           !CTN_OrderHasAnyFill(ticket));
}

bool CTN_PointOrderRejectedDefinitively(const uint retcode)
{
   return (retcode==TRADE_RETCODE_REJECT ||
           retcode==TRADE_RETCODE_INVALID ||
           retcode==TRADE_RETCODE_INVALID_VOLUME ||
           retcode==TRADE_RETCODE_INVALID_PRICE ||
           retcode==TRADE_RETCODE_INVALID_STOPS ||
           retcode==TRADE_RETCODE_TRADE_DISABLED ||
           retcode==TRADE_RETCODE_MARKET_CLOSED ||
           retcode==TRADE_RETCODE_NO_MONEY ||
           retcode==TRADE_RETCODE_INVALID_EXPIRATION ||
           retcode==TRADE_RETCODE_INVALID_FILL ||
           retcode==TRADE_RETCODE_ONLY_REAL ||
           retcode==TRADE_RETCODE_LIMIT_ORDERS ||
           retcode==TRADE_RETCODE_LIMIT_VOLUME ||
           retcode==TRADE_RETCODE_INVALID_ORDER ||
           retcode==TRADE_RETCODE_LIMIT_POSITIONS ||
           retcode==TRADE_RETCODE_LONG_ONLY ||
           retcode==TRADE_RETCODE_SHORT_ONLY ||
           retcode==TRADE_RETCODE_CLOSE_ONLY ||
           retcode==TRADE_RETCODE_HEDGE_PROHIBITED);
}

bool CTN_SendNextPointOrder(CTrade &trade_context,const string symbol,
                              const ulong magic,const int generation,
                              const string tag,const int slot,
                              const ENUM_ORDER_TYPE order_type,
                              const double lots,const double price,
                              ulong &ticket)
{
   ticket=0;
   if(!CTN_OperationSetState(magic,symbol,tag,CTN_OP_SENT))
   {
      CTN_LogDiagnostic("ERROR","PointExecution","SendNextPointOrder","JOURNAL_SENT_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),generation,0,0,
                        StringFormat("tag='%s' slot=%d type=%d volume=%.8f price=%.*f",
                                     tag,slot,(int)order_type,lots,
                                     (int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price));
      return false;
   }

   bool ok=false;
   if(order_type==ORDER_TYPE_BUY_STOP)
      ok=trade_context.BuyStop(lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);
   else if(order_type==ORDER_TYPE_SELL_STOP)
      ok=trade_context.SellStop(lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);
   else if(order_type==ORDER_TYPE_SELL_LIMIT)
      ok=trade_context.SellLimit(lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);
   else if(order_type==ORDER_TYPE_BUY_LIMIT)
      ok=trade_context.BuyLimit(lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,tag);
   else
   {
      CTN_LogDiagnostic("ERROR","PointExecution","SendNextPointOrder","UNSUPPORTED_ORDER_TYPE",
                        magic,symbol,CTN_GetCycleSequenceContext(),generation,0,0,
                        StringFormat("tag='%s' slot=%d type=%d volume=%.8f price=%.*f",
                                     tag,slot,(int)order_type,lots,
                                     (int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price));
      return false;
   }

   uint retcode=trade_context.ResultRetcode();
   ulong result_ticket=trade_context.ResultOrder();
   if(!ok || !CTN_TradeResultAccepted(trade_context) || result_ticket==0)
   {
      CTN_OperationSetState(magic,symbol,tag,CTN_OP_RESULT_UNKNOWN);
      CTN_LogDiagnostic("ERROR","PointExecution","SendNextPointOrder","SERVER_REJECTED_OR_UNKNOWN",
                        magic,symbol,CTN_GetCycleSequenceContext(),generation,result_ticket,0,
                        StringFormat("tag='%s' slot=%d type=%d volume=%.8f price=%.*f bool=%s deal=%I64u",
                                     tag,slot,(int)order_type,lots,
                                     (int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price,
                                     (ok ? "true" : "false"),trade_context.ResultDeal()),
                        retcode,trade_context.ResultRetcodeDescription());
      PrintFormat("ОШИБКА ОТПРАВКИ: T%d %s type=%d volume=%.2f price=%.*f bool=%s retcode=%u (%s) order=%I64u deal=%I64u. Вторая заявка не считается установленной.",
                  generation,(slot==1 ? "SMALL/STOP" : "BIG/LIMIT"),
                  (int)order_type,lots,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),
                  price,(ok ? "true" : "false"),retcode,
                  trade_context.ResultRetcodeDescription(),
                  result_ticket,trade_context.ResultDeal());
      return false;
   }

   ticket=result_ticket;
   bool ticket_stored=CTN_StoreOrderTicket(magic,symbol,tag,ticket);
   bool identity_bound=CTN_IdentityBindOrderTicket(magic,symbol,generation,slot,tag,ticket);
   bool plan_matches=CTN_OrderMatchesPlan(ticket,symbol,magic,order_type,price,lots);
   if(!ticket_stored || !identity_bound || !plan_matches)
   {
      CTN_OperationSetState(magic,symbol,tag,CTN_OP_RESULT_UNKNOWN);
      CTN_LogDiagnostic("CRITICAL","PointExecution","SendNextPointOrder","SERVER_ACCEPTED_LOCAL_REGISTRATION_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),generation,ticket,0,
                        StringFormat("tag='%s' StoreOrderTicket=%s IdentityBind=%s OrderMatchesPlan=%s history_uncertain=%s inventory_ambiguous=%s expected_type=%d expected_volume=%.8f expected_price=%.*f",
                                     tag,(ticket_stored ? "OK" : "FAIL"),
                                     (identity_bound ? "OK" : "FAIL"),
                                     (plan_matches ? "OK" : "FAIL"),
                                     (g_ctn_history_access_uncertain ? "true" : "false"),
                                     (g_ctn_order_inventory_ambiguous ? "true" : "false"),
                                     (int)order_type,lots,
                                     (int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price),
                        retcode,trade_context.ResultRetcodeDescription());
      PrintFormat("T%d %s: сервер принял ордер, но локальная регистрация не завершена. ticket=%I64u; StoreOrderTicket=%s; IdentityBind=%s; OrderMatchesPlan=%s; history_uncertain=%s; inventory_ambiguous=%s; expected_type=%d expected_volume=%.2f expected_price=%.*f. Требуется RECOVERY.",
                  generation,(slot==1 ? "SMALL/STOP" : "BIG/LIMIT"),ticket,
                  (ticket_stored ? "OK" : "FAIL"),
                  (identity_bound ? "OK" : "FAIL"),
                  (plan_matches ? "OK" : "FAIL"),
                  (g_ctn_history_access_uncertain ? "true" : "false"),
                  (g_ctn_order_inventory_ambiguous ? "true" : "false"),
                  (int)order_type,lots,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price);
      return false;
   }
   if(!CTN_OperationSetState(magic,symbol,tag,CTN_OP_SERVER_ACCEPTED))
   {
      CTN_LogDiagnostic("CRITICAL","PointExecution","SendNextPointOrder","JOURNAL_SERVER_ACCEPTED_STATE_FAILED",
                        magic,symbol,CTN_GetCycleSequenceContext(),generation,ticket,0,
                        StringFormat("tag='%s' retcode=%u deal=%I64u",tag,retcode,
                                     trade_context.ResultDeal()),
                        retcode,trade_context.ResultRetcodeDescription());
      return false;
   }

   PrintFormat("T%d: запрос %s отправлен и подтверждён сервером: ticket=%I64u type=%d volume=%.2f price=%.*f retcode=%u (%s).",
               generation,(slot==1 ? "SMALL/STOP" : "BIG/LIMIT"),
               ticket,(int)order_type,lots,
               (int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price,
               retcode,trade_context.ResultRetcodeDescription());
   return true;
}

bool CTN_PlaceNextPointPair(CTrade &trade_context,const string symbol,
                            const ulong magic,const int next_generation,
                            const double current_point,const double planned_target_point,
                            const double small_lots,const double big_lots,
                            const bool intents_checkpointed)
{
   if(!CTN_RealTradingAllowed()) return false;
   if(next_generation<3 || MathAbs(planned_target_point-current_point)<=0.0 ||
      small_lots<=0.0 || big_lots<=0.0) return false;

   MqlTick tick;
   if(!SymbolInfoTick(symbol,tick) || tick.ask<=0.0 || tick.bid<=0.0)
      return false;

   double price=CTN_NormalizePrice(symbol,planned_target_point);
   bool upward=(planned_target_point>current_point);
   ENUM_ORDER_TYPE small_type=(upward ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP);
   ENUM_ORDER_TYPE big_type=(upward ? ORDER_TYPE_SELL_LIMIT : ORDER_TYPE_BUY_LIMIT);
   if(!CTN_TradeEnvironmentAllowed() ||
      !CTN_SymbolOrderAllowed(symbol,small_type) ||
      !CTN_SymbolOrderAllowed(symbol,big_type))
   {
      PrintFormat("T%d: пара не отправлена: торговля запрещена терминалом/аккаунтом или режимом символа; STOP=%d LIMIT=%d.",
                  next_generation,(int)small_type,(int)big_type);
      return false;
   }

   string small_tag=CTN_PointSmallTag(next_generation);
   string big_tag=CTN_PointBigTag(next_generation);
   string cycle_id,point_id,pair_id,small_operation_id,big_operation_id;
   if(!CTN_IdentityEnsurePair(magic,symbol,next_generation,small_tag,big_tag,
                              cycle_id,point_id,pair_id,
                              small_operation_id,big_operation_id))
   {
      PrintFormat("T%d: пара не отправлена: не удалось подготовить Cycle/Point/Pair ID.",next_generation);
      return false;
   }
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous ||
      !intents_checkpointed ||
      !CTN_OrderIntentExists(magic,symbol,small_tag) ||
      !CTN_OrderIntentExists(magic,symbol,big_tag))
   {
      PrintFormat("T%d: пара не отправлена: история/инвентаризация неоднозначна или оба intent/checkpoint не подтверждены.",
                  next_generation);
      return false;
   }

   int small_state=CTN_OP_ABSENT;
   int big_state=CTN_OP_ABSENT;
   if(!CTN_OperationPrepare(magic,symbol,small_tag,1,small_type,
                            small_lots,price,small_state) ||
      !CTN_OperationPrepare(magic,symbol,big_tag,2,big_type,
                            big_lots,price,big_state))
   {
      PrintFormat("T%d: пара не отправлена: не удалось прочитать/подготовить оба operation journal state (STOP=%d LIMIT=%d).",
                  next_generation,small_state,big_state);
      return false;
   }

   // СНАЧАЛА разрешаем и проверяем ОБЕ ноги. Ни один OrderSend не выполняется,
   // пока не установлены ticket/state/intent и все предварительные условия второй ноги.
   ulong small_ticket=CTN_LoadOrderTicket(magic,symbol,small_tag);
   bool small_missing=(small_ticket==0);
   if(g_ctn_history_access_uncertain ||
      (g_ctn_order_inventory_ambiguous && !g_ctn_order_intent_unresolved))
   {
      PrintFormat("T%d: STOP ticket не удалось однозначно восстановить; LIMIT не отправляется.",
                  next_generation);
      return false;
   }
   if(!small_missing &&
      !CTN_IdentityBindOrderTicket(magic,symbol,next_generation,1,small_tag,small_ticket))
      return false;
   if(small_missing && small_state!=CTN_OP_PREPARED)
   {
      PrintFormat("T%d: STOP отсутствует, но его journal state=%d (нужен PREPARED); повторный запрос запрещён.",
                  next_generation,small_state);
      return false;
   }
   if(g_ctn_order_intent_unresolved)
   {
      g_ctn_order_inventory_ambiguous=false;
      g_ctn_order_intent_unresolved=false;
      g_ctn_order_candidate_ambiguous=false;
   }

   ulong big_ticket=CTN_LoadOrderTicket(magic,symbol,big_tag);
   bool big_missing=(big_ticket==0);
   if(g_ctn_history_access_uncertain ||
      (g_ctn_order_inventory_ambiguous && !g_ctn_order_intent_unresolved))
   {
      PrintFormat("T%d: LIMIT ticket не удалось однозначно восстановить; ни один новый запрос не отправляется.",
                  next_generation);
      return false;
   }
   if(!big_missing &&
      !CTN_IdentityBindOrderTicket(magic,symbol,next_generation,2,big_tag,big_ticket))
      return false;
   if(big_missing && big_state!=CTN_OP_PREPARED)
   {
      PrintFormat("T%d: LIMIT отсутствует, но его journal state=%d (нужен PREPARED); повторный запрос запрещён.",
                  next_generation,big_state);
      return false;
   }
   if(g_ctn_order_intent_unresolved)
   {
      g_ctn_order_inventory_ambiguous=false;
      g_ctn_order_intent_unresolved=false;
      g_ctn_order_candidate_ambiguous=false;
   }

   if((!small_missing &&
       !CTN_OrderMatchesPlan(small_ticket,symbol,magic,small_type,price,small_lots)) ||
      (!big_missing &&
       !CTN_OrderMatchesPlan(big_ticket,symbol,magic,big_type,price,big_lots)))
   {
      PrintFormat("T%d: существующий STOP/LIMIT ticket не соответствует плану; отправка заблокирована.",
                  next_generation);
      return false;
   }

   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;

   // Предварительно проверяем обе ещё не существующие заявки ДО первой отправки.
   MqlTick preflight_tick;
   if(!SymbolInfoTick(symbol,preflight_tick) ||
      preflight_tick.ask<=0.0 || preflight_tick.bid<=0.0)
   {
      PrintFormat("T%d: пара не отправлена: не удалось получить свежую котировку для предварительной проверки.",
                  next_generation);
      return false;
   }
   double margin_required=0.0;
   double additional_buy=0.0;
   double additional_sell=0.0;
   string distance_reason="";
   if(small_missing)
   {
      if(!CTN_PendingPriceAllowed(symbol,small_type,price,preflight_tick,distance_reason))
      {
         PrintFormat("T%d: STOP не отправлен: цена вне допустимой дистанции; %s.",
                     next_generation,distance_reason);
         return false;
      }
      double margin_before=margin_required;
      if(!CTN_AddOrderMargin(symbol,small_type,small_lots,price,margin_required))
      {
         PrintFormat("T%d: STOP не отправлен: OrderCalcMargin не смог рассчитать маржу (type=%d volume=%.2f price=%.*f).",
                     next_generation,(int)small_type,small_lots,
                     (int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price);
         return false;
      }
      PrintFormat("T%d: предварительная маржа STOP %.2f.",
                  next_generation,margin_required-margin_before);
      if(small_type==ORDER_TYPE_BUY_STOP) additional_buy+=small_lots;
      else additional_sell+=small_lots;
   }
   if(big_missing)
   {
      if(!CTN_PendingPriceAllowed(symbol,big_type,price,preflight_tick,distance_reason))
      {
         PrintFormat("T%d: LIMIT не отправлен ДО STOP: цена вне допустимой дистанции; %s.",
                     next_generation,distance_reason);
         return false;
      }
      double margin_before=margin_required;
      if(!CTN_AddOrderMargin(symbol,big_type,big_lots,price,margin_required))
      {
         PrintFormat("T%d: LIMIT не отправлен ДО STOP: OrderCalcMargin не смог рассчитать маржу (type=%d volume=%.2f price=%.*f).",
                     next_generation,(int)big_type,big_lots,
                     (int)SymbolInfoInteger(symbol,SYMBOL_DIGITS),price);
         return false;
      }
      PrintFormat("T%d: предварительная маржа LIMIT %.2f.",
                  next_generation,margin_required-margin_before);
      if(big_type==ORDER_TYPE_BUY_LIMIT) additional_buy+=big_lots;
      else additional_sell+=big_lots;
   }

   double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(!MathIsValidNumber(free_margin) || free_margin<0.0 ||
      margin_required>free_margin)
   {
      PrintFormat("T%d: пара не отправлена целиком: суммарная предварительная маржа %.2f превышает свободную %.2f. Ни STOP, ни LIMIT не отправлялись.",
                  next_generation,margin_required,free_margin);
      return false;
   }
   if(!CTN_VolumeLimitFits(symbol,additional_buy,additional_sell))
   {
      PrintFormat("T%d: пара не отправлена: совместная проверка SYMBOL_VOLUME_LIMIT не пройдена (BUY +%.2f, SELL +%.2f).",
                  next_generation,additional_buy,additional_sell);
      return false;
   }

   // Оба journal переводятся в SENT до первого OrderSend. Поэтому отказ
   // подготовить вторую ногу не может произойти после установки первой.
   if(small_missing &&
      !CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SENT))
      return false;
   if(big_missing &&
      !CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SENT))
      return false;

   if(!small_missing)
   {
      if(small_state==CTN_OP_PREPARED)
      {
         if(!CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SENT) ||
            !CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
      }
      else if(small_state==CTN_OP_SENT || small_state==CTN_OP_RESULT_UNKNOWN)
      {
         if(!CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
      }
   }
   if(!big_missing)
   {
      if(big_state==CTN_OP_PREPARED)
      {
         if(!CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SENT) ||
            !CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
      }
      else if(big_state==CTN_OP_SENT || big_state==CTN_OP_RESULT_UNKNOWN)
      {
         if(!CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
      }
   }

   // Сначала устанавливаем LIMIT (позицию разворота), затем STOP
   // (позицию продолжения). Так при сбое первого запроса не остаётся
   // одинокого STOP, который мог бы открыть продолжение без парного LIMIT.
   // Обе ноги уже прошли совместный preflight; между запросами нет повторной
   // проверки маржи/лимитов, которая могла бы заблокировать вторую заявку.
   if(big_missing &&
      !CTN_SendNextPointOrder(trade_context,symbol,magic,next_generation,
                              big_tag,2,big_type,big_lots,price,big_ticket))
   {
      bool limit_neutralized=(big_ticket==0);
      if(big_ticket!=0)
      {
         limit_neutralized=CTN_CancelNewPointOrder(trade_context,big_ticket);
         if(limit_neutralized &&
            !CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_CANCELLED))
            limit_neutralized=false;
      }
      // При восстановлении мог уже существовать STOP от предыдущей попытки.
      // Если LIMIT не удалось установить, такой одиночный STOP тоже снимается,
      // но только после проверки отсутствия fill и подтверждения отмены.
      bool stop_neutralized=true;
      if(!small_missing && small_ticket!=0)
      {
         stop_neutralized=CTN_CancelNewPointOrder(trade_context,small_ticket);
         if(stop_neutralized &&
            !CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_CANCELLED))
            stop_neutralized=false;
      }
      PrintFormat("T%d: LIMIT не установлен; компенсация LIMIT=%s STOP=%s. Продолжение запрещено до полной сверки.",
                  next_generation,(limit_neutralized ? "OK" : "FAIL"),
                  (stop_neutralized ? "OK" : "FAIL"));
      return false;
   }

   if(small_missing &&
      !CTN_SendNextPointOrder(trade_context,symbol,magic,next_generation,
                              small_tag,1,small_type,small_lots,price,small_ticket))
   {
      uint stop_retcode=trade_context.ResultRetcode();
      // При доказанном отказе STOP отменяем уже установленный LIMIT, если
      // он ещё не исполнялся. Неопределённый ответ требует RECOVERY и
      // сверки истории: вслепую отменять потенциально исполненную ногу нельзя.
      if(CTN_PointOrderRejectedDefinitively(stop_retcode))
      {
         CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_REJECTED);
         if(big_ticket!=0 && CTN_CancelNewPointOrder(trade_context,big_ticket))
         {
            if(!CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_CANCELLED))
               PrintFormat("T%d: STOP получил окончательный отказ retcode=%u; LIMIT ticket=%I64u отменён, но journal не подтвердил CANCELLED. Требуется RECOVERY.",
                           next_generation,stop_retcode,big_ticket);
            else
               PrintFormat("T%d: STOP получил окончательный отказ retcode=%u; LIMIT ticket=%I64u отменён и проверен.",
                           next_generation,stop_retcode,big_ticket);
         }
         else
            PrintFormat("T%d: STOP получил окончательный отказ retcode=%u, но LIMIT ticket=%I64u не удалось безопасно отменить; требуется RECOVERY.",
                        next_generation,stop_retcode,big_ticket);
      }
      else
         PrintFormat("T%d: LIMIT ticket=%I64u установлен, STOP не подтверждён (retcode=%u). Ответ не является доказанным отказом; требуется RECOVERY и сверка истории.",
                     next_generation,big_ticket,stop_retcode);
      return false;
   }

   return (small_ticket!=0 && big_ticket!=0);
}

bool CTN_RefreshPointOperationState(const ulong magic,const string symbol,
                                      const string tag,const ulong ticket,
                                      const double expected_volume)
{
   if(ticket==0 || expected_volume<=0.0) return false;
   double filled=CTN_OrderFilledVolume(ticket);
   if(g_ctn_history_access_uncertain) return false;
   double step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   double tolerance=(step>0.0 ? step*0.25 : 0.0000001);

   if(OrderSelect(ticket))
   {
      if(filled>tolerance)
         return CTN_OperationSetState(magic,symbol,tag,CTN_OP_PARTIALLY_EXECUTED);
      return true; // Активный остаток ожидает исполнения.
   }

   if(!HistoryOrderSelect(ticket))
   {
      g_ctn_history_access_uncertain=true;
      return false;
   }
   ENUM_ORDER_STATE server_state=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
   if(server_state==ORDER_STATE_FILLED)
   {
      if(!CTN_OrderIsFullyFilled(ticket,expected_volume,symbol))
         return false;
      return CTN_OperationSetState(magic,symbol,tag,CTN_OP_EXECUTED);
   }
   if(server_state==ORDER_STATE_CANCELED || server_state==ORDER_STATE_EXPIRED)
   {
      if(filled>tolerance &&
         !CTN_OperationSetState(magic,symbol,tag,CTN_OP_PARTIALLY_EXECUTED))
         return false;
      return CTN_OperationSetState(magic,symbol,tag,CTN_OP_CANCELLED);
   }
   if(server_state==ORDER_STATE_REJECTED)
      return CTN_OperationSetState(magic,symbol,tag,CTN_OP_REJECTED);
   return false;
}

bool CTN_NextPointPairFullyFilled(const string symbol,const ulong magic,
                                  const int generation,
                                  const double small_lots,const double big_lots)
{
   string small_tag=CTN_PointSmallTag(generation);
   string big_tag=CTN_PointBigTag(generation);
   ulong small_ticket=CTN_LoadOrderTicket(magic,symbol,small_tag);
   ulong big_ticket=CTN_LoadOrderTicket(magic,symbol,big_tag);
   if(small_ticket==0 || big_ticket==0 ||
      g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;

   bool small_state_ok=CTN_RefreshPointOperationState(magic,symbol,small_tag,
                                                       small_ticket,small_lots);
   bool big_state_ok=CTN_RefreshPointOperationState(magic,symbol,big_tag,
                                                     big_ticket,big_lots);
   if(!small_state_ok || !big_state_ok ||
      g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous)
      return false;

   // Переход разрешён только при полном исполнении ОБЕИХ заявок.
   return (CTN_OrderIsFullyFilled(small_ticket,small_lots,symbol) &&
           CTN_OrderIsFullyFilled(big_ticket,big_lots,symbol));
}

#endif
