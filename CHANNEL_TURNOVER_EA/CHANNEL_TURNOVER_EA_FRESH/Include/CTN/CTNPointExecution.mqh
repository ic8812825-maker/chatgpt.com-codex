#ifndef CTN_POINT_EXECUTION_MQH
#define CTN_POINT_EXECUTION_MQH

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

bool CTN_CancelNewPointOrder(CTrade &trade,const ulong ticket)
{
   if(ticket==0) return false;
   bool has_fill=CTN_OrderHasAnyFill(ticket);
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous || has_fill)
      return false;
   if(!CTN_OrderIsActive(ticket))
      return CTN_OrderIsAlreadyCancelled(ticket);

   if(!trade.OrderDelete(ticket) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
      return false;

   return (!CTN_OrderIsActive(ticket) &&
           CTN_OrderIsAlreadyCancelled(ticket) &&
           !CTN_OrderHasAnyFill(ticket));
}

bool CTN_PlaceNextPointPair(CTrade &trade,const string symbol,
                            const ulong magic,const int next_generation,
                            const double current_point,const double target_point,
                            const double small_lots,const double big_lots)
{
   if(next_generation<3 || MathAbs(target_point-current_point)<=0.0 ||
      small_lots<=0.0 || big_lots<=0.0) return false;

   MqlTick tick;
   if(!SymbolInfoTick(symbol,tick) || tick.ask<=0.0 || tick.bid<=0.0)
      return false;

   double price=CTN_NormalizePrice(symbol,target_point);
   bool upward=(target_point>current_point);
   ENUM_ORDER_TYPE small_type=(upward ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP);
   ENUM_ORDER_TYPE big_type=(upward ? ORDER_TYPE_SELL_LIMIT : ORDER_TYPE_BUY_LIMIT);

   // Не допускаем размещение заявок на неверной стороне рынка.
   if(upward && price<=tick.ask) return false;
   if(!upward && price>=tick.bid) return false;

   string small_tag=CTN_PointSmallTag(next_generation);
   string big_tag=CTN_PointBigTag(next_generation);
   ulong existing_small=CTN_LoadOrderTicket(magic,symbol,small_tag);
   ulong existing_big=CTN_LoadOrderTicket(magic,symbol,big_tag);
   if(g_ctn_history_access_uncertain || g_ctn_order_inventory_ambiguous) return false;
   if(existing_small!=0 || existing_big!=0) return false;

   // Уже существующее намерение при отсутствии восстановленного ticket означает,
   // что запрос мог быть отправлен до аварии. Его нельзя считать "неотправленным":
   // только первая запись намерения в этом вызове разрешает отправку пары.
   bool small_intent_exists=CTN_OrderIntentExists(magic,symbol,small_tag);
   bool big_intent_exists=CTN_OrderIntentExists(magic,symbol,big_tag);
   if(small_intent_exists || big_intent_exists)
   {
      PrintFormat("RECOVERY: намерение пары поколения %d уже существует, но tickets не восстановлены; повторная отправка запрещена.",
                  next_generation);
      return false;
   }

   // Оба намерения устойчиво сохраняются и подтверждаются до первой отправки.
   if(!CTN_StoreOrderIntent(magic,symbol,small_tag) ||
      !CTN_StoreOrderIntent(magic,symbol,big_tag))
      return false;

   bool small_ok=false;
   if(small_type==ORDER_TYPE_BUY_STOP)
      small_ok=trade.BuyStop(small_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,small_tag);
   else
      small_ok=trade.SellStop(small_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,small_tag);

   if(!small_ok || !CTN_TradeResultAccepted(trade) || trade.ResultOrder()==0)
      return false;
   ulong small_ticket=trade.ResultOrder();
   if(!CTN_StoreOrderTicket(magic,symbol,small_tag,small_ticket))
   {
      // Ticket не сохранён: не оставляем первую заявку без управления.
      if(!CTN_CancelNewPointOrder(trade,small_ticket))
         PrintFormat("RECOVERY: не удалось подтвердить отмену STOP ticket=%I64u после ошибки сохранения",small_ticket);
      return false;
   }

   bool big_ok=false;
   if(big_type==ORDER_TYPE_SELL_LIMIT)
      big_ok=trade.SellLimit(big_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,big_tag);
   else
      big_ok=trade.BuyLimit(big_lots,price,symbol,0.0,0.0,ORDER_TIME_GTC,0,big_tag);

   if(!big_ok || !CTN_TradeResultAccepted(trade) || trade.ResultOrder()==0)
   {
      // Вторая заявка не создана: первая должна быть снята и это должно быть подтверждено.
      if(!CTN_CancelNewPointOrder(trade,small_ticket))
         PrintFormat("RECOVERY: STOP ticket=%I64u остался активным/исполненным после отказа LIMIT",small_ticket);
      return false;
   }

   ulong big_ticket=trade.ResultOrder();
   if(!CTN_StoreOrderTicket(magic,symbol,big_tag,big_ticket))
   {
      // Ошибка учёта второй заявки: отменяем обе и требуем подтверждения обеих отмен.
      bool big_cancelled=CTN_CancelNewPointOrder(trade,big_ticket);
      bool small_cancelled=CTN_CancelNewPointOrder(trade,small_ticket);
      if(!big_cancelled || !small_cancelled)
         PrintFormat("RECOVERY: неполный откат пары; BIG ticket=%I64u cancelled=%s, SMALL ticket=%I64u cancelled=%s",
                     big_ticket,(big_cancelled ? "true" : "false"),
                     small_ticket,(small_cancelled ? "true" : "false"));
      return false;
   }

   return true;
}

bool CTN_NextPointPairFullyFilled(const string symbol,const ulong magic,
                                  const int generation,
                                  const double small_lots,const double big_lots)
{
   ulong small_ticket=CTN_LoadOrderTicket(magic,symbol,CTN_PointSmallTag(generation));
   ulong big_ticket=CTN_LoadOrderTicket(magic,symbol,CTN_PointBigTag(generation));
   if(small_ticket==0 || big_ticket==0) return false;
   return (CTN_OrderIsFullyFilled(small_ticket,small_lots,symbol) &&
           CTN_OrderIsFullyFilled(big_ticket,big_lots,symbol));
}

#endif
