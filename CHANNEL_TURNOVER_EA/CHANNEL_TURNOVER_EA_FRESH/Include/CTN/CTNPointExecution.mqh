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
      PrintFormat("Точка %d не размещена: торговля запрещена терминалом/аккаунтом или режимом символа.",next_generation);
      return false;
   }

   // Проверяем брокерскую минимальную дистанцию и маржу до записи/отправки пары.
   string distance_reason="";
   if(!CTN_PendingPriceAllowed(symbol,small_type,price,tick,distance_reason) ||
      !CTN_PendingPriceAllowed(symbol,big_type,price,tick,distance_reason))
   {
      PrintFormat("Следующая точка не размещена: нарушен stop level: %s",distance_reason);
      return false;
   }

   string small_tag=CTN_PointSmallTag(next_generation);
   string big_tag=CTN_PointBigTag(next_generation);
   string cycle_id,point_id,pair_id,small_operation_id,big_operation_id;
   if(!CTN_IdentityEnsurePair(magic,symbol,next_generation,small_tag,big_tag,
                              cycle_id,point_id,pair_id,
                              small_operation_id,big_operation_id))
      return false;
   // SMALL и BIG обрабатываются независимо. Найденная заявка не отправляется
   // повторно; отсутствующая может быть отправлена только из PREPARED.
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous ||
      !intents_checkpointed ||
      !CTN_OrderIntentExists(magic,symbol,small_tag) ||
      !CTN_OrderIntentExists(magic,symbol,big_tag))
      return false;

   int small_state=CTN_OP_ABSENT;
   int big_state=CTN_OP_ABSENT;
   if(!CTN_OperationPrepare(magic,symbol,small_tag,1,small_type,
                            small_lots,price,small_state) ||
      !CTN_OperationPrepare(magic,symbol,big_tag,2,big_type,
                            big_lots,price,big_state))
      return false;

   ulong small_ticket=CTN_LoadOrderTicket(magic,symbol,small_tag);
   bool small_missing=(small_ticket==0);
   if(g_ctn_history_access_uncertain || (g_ctn_order_inventory_ambiguous &&
                                         !g_ctn_order_intent_unresolved))
      return false;
   if(!small_missing &&
      !CTN_IdentityBindOrderTicket(magic,symbol,next_generation,1,small_tag,small_ticket))
      return false;
   if(small_missing)
   {
      if(small_state!=CTN_OP_PREPARED) return false;
      // CTN_LoadOrderTicket выставляет intent-unresolved только если серверная
      // инвентаризация доступна, но ticket/comment пока не обнаружены.
      if(g_ctn_order_intent_unresolved)
      {
         g_ctn_order_inventory_ambiguous=false;
         g_ctn_order_intent_unresolved=false;
         g_ctn_order_candidate_ambiguous=false;
      }
      MqlTick send_tick;
      string send_distance_reason="";
      if(!SymbolInfoTick(symbol,send_tick) ||
         !CTN_PendingPriceAllowed(symbol,small_type,price,send_tick,send_distance_reason))
      {
         PrintFormat("Заявка SMALL точки %d не отправлена: stop level изменился: %s",
                     next_generation,send_distance_reason);
         return false;
      }
      if(!CTN_OrderMarginFitsFree(symbol,small_type,small_lots,price))
      {
         PrintFormat("Заявка SMALL точки %d не отправлена: маржа не рассчитана или недостаточна.",
                     next_generation);
         return false;
      }
      if(!CTN_TradeEnvironmentAllowed() || !CTN_SymbolOrderAllowed(symbol,small_type) ||
         !CTN_VolumeLimitFits(symbol,
            (small_type==ORDER_TYPE_BUY_STOP ? small_lots : 0.0),
            (small_type==ORDER_TYPE_SELL_STOP ? small_lots : 0.0)))
         return false;
      if(!CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SENT))
         return false;
      bool ok=false;
      if(small_type==ORDER_TYPE_BUY_STOP)
         ok=trade_context.BuyStop(small_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,small_tag);
      else
         ok=trade_context.SellStop(small_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,small_tag);
      if(!ok || !CTN_TradeResultAccepted(trade_context) || trade_context.ResultOrder()==0)
      {
         CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_RESULT_UNKNOWN);
         return false;
      }
      small_ticket=trade_context.ResultOrder();
      if(!CTN_StoreOrderTicket(magic,symbol,small_tag,small_ticket) ||
         !CTN_IdentityBindOrderTicket(magic,symbol,next_generation,1,small_tag,small_ticket) ||
         !CTN_OrderMatchesPlan(small_ticket,symbol,magic,small_type,price,small_lots))
      {
         CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_RESULT_UNKNOWN);
         return false;
      }
      if(!CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SERVER_ACCEPTED))
         return false;
   }
   else
   {
      if(!CTN_OrderMatchesPlan(small_ticket,symbol,magic,small_type,price,small_lots))
         return false;
      if(small_state==CTN_OP_PREPARED)
      {
         if(!CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SENT)) return false;
         small_state=CTN_OP_SENT;
      }
      if(small_state==CTN_OP_SENT || small_state==CTN_OP_RESULT_UNKNOWN)
      {
         if(!CTN_OperationSetState(magic,symbol,small_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
      }
   }

   ulong big_ticket=CTN_LoadOrderTicket(magic,symbol,big_tag);
   bool big_missing=(big_ticket==0);
   if(g_ctn_history_access_uncertain || (g_ctn_order_inventory_ambiguous &&
                                         !g_ctn_order_intent_unresolved))
      return false;
   if(!big_missing &&
      !CTN_IdentityBindOrderTicket(magic,symbol,next_generation,2,big_tag,big_ticket))
      return false;
   if(big_missing)
   {
      if(big_state!=CTN_OP_PREPARED) return false;
      if(g_ctn_order_intent_unresolved)
      {
         g_ctn_order_inventory_ambiguous=false;
         g_ctn_order_intent_unresolved=false;
         g_ctn_order_candidate_ambiguous=false;
      }
      MqlTick send_tick;
      string send_distance_reason="";
      if(!SymbolInfoTick(symbol,send_tick) ||
         !CTN_PendingPriceAllowed(symbol,big_type,price,send_tick,send_distance_reason))
      {
         PrintFormat("Заявка BIG точки %d не отправлена: stop level изменился: %s",
                     next_generation,send_distance_reason);
         return false;
      }
      if(!CTN_OrderMarginFitsFree(symbol,big_type,big_lots,price))
      {
         PrintFormat("Заявка BIG точки %d не отправлена: маржа не рассчитана или недостаточна.",
                     next_generation);
         return false;
      }
      if(!CTN_TradeEnvironmentAllowed() || !CTN_SymbolOrderAllowed(symbol,big_type) ||
         !CTN_VolumeLimitFits(symbol,
            (big_type==ORDER_TYPE_BUY_LIMIT ? big_lots : 0.0),
            (big_type==ORDER_TYPE_SELL_LIMIT ? big_lots : 0.0)))
         return false;
      if(!CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SENT))
         return false;
      bool ok=false;
      if(big_type==ORDER_TYPE_SELL_LIMIT)
         ok=trade_context.SellLimit(big_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,big_tag);
      else
         ok=trade_context.BuyLimit(big_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,big_tag);
      if(!ok || !CTN_TradeResultAccepted(trade_context) || trade_context.ResultOrder()==0)
      {
         CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_RESULT_UNKNOWN);
         return false;
      }
      big_ticket=trade_context.ResultOrder();
      if(!CTN_StoreOrderTicket(magic,symbol,big_tag,big_ticket) ||
         !CTN_IdentityBindOrderTicket(magic,symbol,next_generation,2,big_tag,big_ticket) ||
         !CTN_OrderMatchesPlan(big_ticket,symbol,magic,big_type,price,big_lots))
      {
         CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_RESULT_UNKNOWN);
         return false;
      }
      if(!CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SERVER_ACCEPTED))
         return false;
   }
   else
   {
      if(!CTN_OrderMatchesPlan(big_ticket,symbol,magic,big_type,price,big_lots))
         return false;
      if(big_state==CTN_OP_PREPARED)
      {
         if(!CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SENT)) return false;
         big_state=CTN_OP_SENT;
      }
      if(big_state==CTN_OP_SENT || big_state==CTN_OP_RESULT_UNKNOWN)
      {
         if(!CTN_OperationSetState(magic,symbol,big_tag,CTN_OP_SERVER_ACCEPTED))
            return false;
      }
   }
   return true;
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
