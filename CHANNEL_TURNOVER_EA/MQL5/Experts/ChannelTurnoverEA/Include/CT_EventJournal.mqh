#ifndef CHANNEL_TURNOVER_CT_EVENT_JOURNAL_MQH
#define CHANNEL_TURNOVER_CT_EVENT_JOURNAL_MQH
#include "CT_Types.mqh"
#define CT_EVENT_JOURNAL_CAPACITY 4096

struct CT_EventRecord { ulong key; CT_ServerEventKind kind; ulong order_ticket; ulong deal_ticket; long time_msc; };
CT_EventRecord g_ct_events[CT_EVENT_JOURNAL_CAPACITY];
int g_ct_event_count=0;
bool g_ct_event_journal_degraded=false;

uint CT_EventOwnerHash(const string symbol,const long magic)
{
   uint h=2166136261;
   string owner=symbol+"#"+StringFormat("%I64d",magic);
   for(int i=0;i<StringLen(owner);i++)
      h=(h^(uint)StringGetCharacter(owner,i))*16777619;
   return h;
}

bool CT_EventOwnedByExpert(const MqlTradeTransaction &trans,const string symbol,const long magic,
                           const CT_ServerEventKind kind)
{
   if(symbol=="" || trans.symbol!=symbol) return false;
   if(kind==CT_EVENT_DEAL_ADD)
   {
      if(trans.deal==0 || !HistoryDealSelect(trans.deal)) return false;
      return (HistoryDealGetString(trans.deal,DEAL_SYMBOL)==symbol &&
              HistoryDealGetInteger(trans.deal,DEAL_MAGIC)==magic);
   }
   if(kind==CT_EVENT_ORDER_ADD || kind==CT_EVENT_ORDER_UPDATE || kind==CT_EVENT_ORDER_DELETE)
   {
      ulong ticket=trans.order;
      if(ticket==0) return false;
      if(OrderSelect(ticket))
         return (OrderGetString(ORDER_SYMBOL)==symbol && OrderGetInteger(ORDER_MAGIC)==magic);
      if(HistoryOrderSelect(ticket))
         return (HistoryOrderGetString(ticket,ORDER_SYMBOL)==symbol &&
                 HistoryOrderGetInteger(ticket,ORDER_MAGIC)==magic);
      return false;
   }
   if(kind==CT_EVENT_POSITION)
   {
      ulong ticket=trans.position;
      if(ticket==0 || !PositionSelectByTicket(ticket)) return false;
      return (PositionGetString(POSITION_SYMBOL)==symbol &&
              PositionGetInteger(POSITION_MAGIC)==magic);
   }
   return false;
}

// Only events whose symbol AND ownership have been verified enter this journal.
// This is an ingestion filter, not a substitute for subsequent history/book reconciliation.
bool CT_RegisterServerEvent(const MqlTradeTransaction &trans,const string symbol,const long magic,
                            CT_EventRecord &record)
{
   record.key=0; record.kind=CT_EVENT_NONE; record.order_ticket=trans.order;
   record.deal_ticket=trans.deal; record.time_msc=(long)trans.time_msc;
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD) {record.kind=CT_EVENT_DEAL_ADD;record.key=trans.deal;}
   else if(trans.type==TRADE_TRANSACTION_ORDER_ADD) {record.kind=CT_EVENT_ORDER_ADD;record.key=trans.order;}
   else if(trans.type==TRADE_TRANSACTION_ORDER_UPDATE) {record.kind=CT_EVENT_ORDER_UPDATE;record.key=trans.order;}
   else if(trans.type==TRADE_TRANSACTION_ORDER_DELETE) {record.kind=CT_EVENT_ORDER_DELETE;record.key=trans.order;}
   else if(trans.type==TRADE_TRANSACTION_POSITION) {record.kind=CT_EVENT_POSITION;record.key=trans.position;}
   if(record.kind==CT_EVENT_NONE || record.key==0 ||
      !CT_EventOwnedByExpert(trans,symbol,magic,record.kind)) return false;

   for(int i=0;i<g_ct_event_count;i++)
      if(g_ct_events[i].key==record.key && g_ct_events[i].kind==record.kind &&
         g_ct_events[i].time_msc==record.time_msc) return false;

   // Check capacity before writing the durable dedup key. Otherwise a full
   // in-memory journal could mark an event as handled without retaining it.
   if(g_ct_event_count>=CT_EVENT_JOURNAL_CAPACITY)
   {
      g_ct_event_journal_degraded=true;
      return false;
   }
   string durable_key=StringFormat("CTEV_%u_%d_%I64u_%I64d",CT_EventOwnerHash(symbol,magic),
                                   (int)record.kind,record.key,record.time_msc);
   if(GlobalVariableCheck(durable_key)) return false;
   g_ct_events[g_ct_event_count++]=record;
   if(GlobalVariableSet(durable_key,(double)record.time_msc)<=0)
   {
      g_ct_event_count--;
      g_ct_event_journal_degraded=true;
      return false;
   }
   GlobalVariablesFlush();
   return true;
}

bool CT_EventJournalHealthy()
{
   return (!g_ct_event_journal_degraded);
}
#endif
