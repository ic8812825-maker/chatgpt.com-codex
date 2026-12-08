#ifndef CHANNEL_TURNOVER_CT_EVENT_JOURNAL_MQH
#define CHANNEL_TURNOVER_CT_EVENT_JOURNAL_MQH
#include "CT_Types.mqh"
#define CT_EVENT_JOURNAL_CAPACITY 512
struct CT_EventRecord { ulong key; CT_ServerEventKind kind; ulong order_ticket; ulong deal_ticket; long time_msc; };
CT_EventRecord g_ct_events[CT_EVENT_JOURNAL_CAPACITY];
int g_ct_event_count=0;
// Persistent dedup is local event-ingestion protection, not server-side exactly-once execution.
bool CT_RegisterServerEvent(const MqlTradeTransaction &trans,const long magic,CT_EventRecord &record)
{
 record.key=0;record.kind=CT_EVENT_NONE;record.order_ticket=trans.order;
 record.deal_ticket=trans.deal;record.time_msc=(long)trans.time_msc;
 if(trans.type==TRADE_TRANSACTION_DEAL_ADD) {record.kind=CT_EVENT_DEAL_ADD;record.key=trans.deal;}
 else if(trans.type==TRADE_TRANSACTION_ORDER_ADD) {record.kind=CT_EVENT_ORDER_ADD;record.key=trans.order;}
 else if(trans.type==TRADE_TRANSACTION_ORDER_UPDATE) {record.kind=CT_EVENT_ORDER_UPDATE;record.key=trans.order;}
 else if(trans.type==TRADE_TRANSACTION_ORDER_DELETE) {record.kind=CT_EVENT_ORDER_DELETE;record.key=trans.order;}
 else if(trans.type==TRADE_TRANSACTION_POSITION) {record.kind=CT_EVENT_POSITION;record.key=(ulong)trans.position;}
 if(record.kind==CT_EVENT_NONE||record.key==0) return false;
 for(int i=0;i<g_ct_event_count;i++)
  if(g_ct_events[i].key==record.key&&g_ct_events[i].kind==record.kind&&g_ct_events[i].time_msc==record.time_msc) return false;
 if(g_ct_event_count>=CT_EVENT_JOURNAL_CAPACITY) return false;
 string durable_key=StringFormat("CTEV_%d_%d_%I64u_%I64d",(int)(magic%1000000),(int)record.kind,record.key,record.time_msc);
 if(GlobalVariableCheck(durable_key)) return false;
 if(GlobalVariableSet(durable_key,(double)record.time_msc)<=0) return false;
 GlobalVariablesFlush();
 g_ct_events[g_ct_event_count++]=record;
 return true;
}
#endif
