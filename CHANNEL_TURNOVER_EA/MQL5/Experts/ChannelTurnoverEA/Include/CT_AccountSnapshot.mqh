#ifndef CHANNEL_TURNOVER_CT_ACCOUNT_SNAPSHOT_MQH
#define CHANNEL_TURNOVER_CT_ACCOUNT_SNAPSHOT_MQH
#include "CT_Types.mqh"

// Read-only terminal inspection. All same-symbol records with another magic are surfaced as unmanaged.
bool CT_ReadAccountSnapshot(const string symbol,const long magic,CT_AccountSnapshot &s,
                            CT_PositionRecord &positions[],CT_PendingRecord &pending[])
{
   s.valid=false; s.hedging_account=false; s.symbol=symbol; s.magic=magic;
   s.positions_total=PositionsTotal(); s.pending_total=OrdersTotal();
   s.matching_positions=0; s.matching_pending=0; s.unmanaged_positions=0; s.unmanaged_pending=0;
   s.bid=0.0; s.ask=0.0; s.point=0.0; s.tick_size=0.0;
   if(symbol=="") return false;
   s.hedging_account=((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   MqlTick tick; if(!SymbolInfoTick(symbol,tick)) return false;
   s.bid=tick.bid; s.ask=tick.ask;
   s.point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   s.tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   ArrayResize(positions,0); ArrayResize(pending,0);
   for(int i=0;i<s.positions_total;i++)
   {
      ulong ticket=PositionGetTicket(i); if(ticket==0 || !PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=magic) {s.unmanaged_positions++;continue;}
      int n=ArraySize(positions); if(ArrayResize(positions,n+1)!=n+1) return false;
      positions[n].ticket=ticket; positions[n].identifier=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      positions[n].symbol=symbol; positions[n].magic=magic;
      positions[n].direction=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY ? CT_DIRECTION_BUY : CT_DIRECTION_SELL);
      positions[n].volume=PositionGetDouble(POSITION_VOLUME);
      positions[n].open_price=PositionGetDouble(POSITION_PRICE_OPEN);
      positions[n].profit=PositionGetDouble(POSITION_PROFIT);
      positions[n].swap=PositionGetDouble(POSITION_SWAP);
      positions[n].origin_point=0; positions[n].generation=0; positions[n].role=CT_ROLE_UNASSIGNED;
   }
   for(int j=0;j<s.pending_total;j++)
   {
      ulong ticket=OrderGetTicket(j); if(ticket==0 || !OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL)!=symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC)!=magic) {s.unmanaged_pending++;continue;}
      ENUM_ORDER_TYPE ot=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      CT_PendingKind kind=CT_PENDING_NONE; CT_Direction dir=CT_DIRECTION_NONE;
      if(ot==ORDER_TYPE_BUY_STOP) {kind=CT_PENDING_STOP;dir=CT_DIRECTION_BUY;}
      else if(ot==ORDER_TYPE_SELL_STOP) {kind=CT_PENDING_STOP;dir=CT_DIRECTION_SELL;}
      else if(ot==ORDER_TYPE_BUY_LIMIT) {kind=CT_PENDING_LIMIT;dir=CT_DIRECTION_BUY;}
      else if(ot==ORDER_TYPE_SELL_LIMIT) {kind=CT_PENDING_LIMIT;dir=CT_DIRECTION_SELL;}
      else
      {
         // Same-symbol/same-magic order with an unsupported type is not silently ignored.
         // Surface it as unmanaged so the controller fails closed.
         s.unmanaged_pending++;
         continue;
      }
      int k=ArraySize(pending); if(ArrayResize(pending,k+1)!=k+1) return false;
      pending[k].ticket=ticket; pending[k].symbol=symbol; pending[k].magic=magic;
      pending[k].direction=dir; pending[k].kind=kind;
      pending[k].volume=OrderGetDouble(ORDER_VOLUME_CURRENT);
      pending[k].price=OrderGetDouble(ORDER_PRICE_OPEN);
      pending[k].target_point=0; pending[k].generation=0; pending[k].branch=CT_BRANCH_UNSELECTED;
   }
   s.matching_positions=ArraySize(positions); s.matching_pending=ArraySize(pending);
   s.valid=true;
   return true;
}
#endif
