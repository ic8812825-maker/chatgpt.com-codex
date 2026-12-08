#ifndef CHANNEL_TURNOVER_CT_EVENT_JOURNAL_MQH
#define CHANNEL_TURNOVER_CT_EVENT_JOURNAL_MQH
#include "CT_Types.mqh"
#define CT_EVENT_JOURNAL_CAPACITY 4096

// Event records remain pending in memory until a unified system checkpoint
// containing their effects and sequence has been fully committed.
struct CT_EventRecord {
   ulong sequence;
   ulong key;
   CT_ServerEventKind kind;
   ulong order_ticket;
   ulong deal_ticket;
   ulong position_ticket;
   long time_msc;
};
CT_EventRecord g_ct_events[CT_EVENT_JOURNAL_CAPACITY];
int g_ct_event_count=0;
ulong g_ct_event_next_sequence=1;
ulong g_ct_event_committed_sequence=0;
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

// Ingestion only. No independent Global Variable dedup marker is written:
// an event is durable only when its effects and sequence share a committed system checkpoint.
bool CT_RegisterServerEvent(const MqlTradeTransaction &trans,const string symbol,const long magic,
                            CT_EventRecord &record)
{
   record.sequence=0;
   record.key=0;
   record.kind=CT_EVENT_NONE;
   record.order_ticket=trans.order;
   record.deal_ticket=trans.deal;
   record.position_ticket=trans.position;
   record.time_msc=(long)trans.time_msc;
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD) {record.kind=CT_EVENT_DEAL_ADD;record.key=trans.deal;}
   else if(trans.type==TRADE_TRANSACTION_ORDER_ADD) {record.kind=CT_EVENT_ORDER_ADD;record.key=trans.order;}
   else if(trans.type==TRADE_TRANSACTION_ORDER_UPDATE) {record.kind=CT_EVENT_ORDER_UPDATE;record.key=trans.order;}
   else if(trans.type==TRADE_TRANSACTION_ORDER_DELETE) {record.kind=CT_EVENT_ORDER_DELETE;record.key=trans.order;}
   else if(trans.type==TRADE_TRANSACTION_POSITION) {record.kind=CT_EVENT_POSITION;record.key=trans.position;}
   if(record.kind==CT_EVENT_NONE || record.key==0 ||
      !CT_EventOwnedByExpert(trans,symbol,magic,record.kind)) return false;

   for(int i=0;i<g_ct_event_count;i++)
   {
      if(record.kind==CT_EVENT_DEAL_ADD &&
         g_ct_events[i].kind==CT_EVENT_DEAL_ADD &&
         g_ct_events[i].deal_ticket==record.deal_ticket)
      {
         bool exact=(g_ct_events[i].key==record.key &&
                     g_ct_events[i].order_ticket==record.order_ticket &&
                     g_ct_events[i].position_ticket==record.position_ticket &&
                     g_ct_events[i].time_msc==record.time_msc);
         if(!exact) g_ct_event_journal_degraded=true;
         return false;
      }
      if(g_ct_events[i].key==record.key && g_ct_events[i].kind==record.kind &&
         g_ct_events[i].time_msc==record.time_msc)
      {
         bool exact=(g_ct_events[i].order_ticket==record.order_ticket &&
                     g_ct_events[i].deal_ticket==record.deal_ticket &&
                     g_ct_events[i].position_ticket==record.position_ticket);
         if(!exact) g_ct_event_journal_degraded=true;
         return false;
      }
   }
   if(g_ct_event_count>=CT_EVENT_JOURNAL_CAPACITY ||
      g_ct_event_next_sequence==0 || g_ct_event_next_sequence==(ulong)-1)
   {
      g_ct_event_journal_degraded=true;
      return false;
   }
   record.sequence=g_ct_event_next_sequence++;
   g_ct_events[g_ct_event_count++]=record;
   return true;
}

bool CT_EventJournalExport(CT_EventRecord &pending[])
{
   if(g_ct_event_journal_degraded) return false;
   if(ArrayResize(pending,g_ct_event_count)!=g_ct_event_count) return false;
   for(int i=0;i<g_ct_event_count;i++) pending[i]=g_ct_events[i];
   return true;
}

// Call only after a unified checkpoint containing these events AND their effects
// has completed flush, read-back, validation and commit-selector verification.
bool CT_EventJournalMarkCommittedThrough(const ulong sequence)
{
   if(sequence<g_ct_event_committed_sequence || sequence>=g_ct_event_next_sequence)
      return false;
   int remove_count=0;
   while(remove_count<g_ct_event_count && g_ct_events[remove_count].sequence<=sequence)
      remove_count++;
   for(int i=0;i<remove_count;i++)
      if(g_ct_events[i].sequence>sequence) return false;
   for(int i=remove_count;i<g_ct_event_count;i++)
      g_ct_events[i-remove_count]=g_ct_events[i];
   g_ct_event_count-=remove_count;
   g_ct_event_committed_sequence=sequence;
   return true;
}

bool CT_EventJournalRestore(const CT_EventRecord &pending[],const ulong next_sequence,
                            const ulong committed_sequence)
{
   if(ArraySize(pending)>CT_EVENT_JOURNAL_CAPACITY || next_sequence==0 ||
      committed_sequence>=next_sequence) return false;
   ulong previous=committed_sequence;
   for(int i=0;i<ArraySize(pending);i++)
   {
      if(pending[i].sequence!=previous+1 || pending[i].sequence>=next_sequence ||
         pending[i].key==0 || pending[i].kind==CT_EVENT_NONE) return false;
      previous=pending[i].sequence;
      if(pending[i].kind==CT_EVENT_DEAL_ADD)
         for(int j=0;j<i;j++)
            if(pending[j].kind==CT_EVENT_DEAL_ADD &&
               pending[j].deal_ticket==pending[i].deal_ticket) return false;
   }
   if(previous+1!=next_sequence) return false;
   g_ct_event_count=ArraySize(pending);
   for(int i=0;i<g_ct_event_count;i++) g_ct_events[i]=pending[i];
   g_ct_event_next_sequence=next_sequence;
   g_ct_event_committed_sequence=committed_sequence;
   g_ct_event_journal_degraded=false;
   return true;
}

bool CT_EventJournalHealthy()
{
   return (!g_ct_event_journal_degraded);
}
#endif
