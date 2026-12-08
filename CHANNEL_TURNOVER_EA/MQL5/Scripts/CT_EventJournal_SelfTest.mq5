#property strict
#property script_show_inputs
#include "../Experts/ChannelTurnoverEA/Include/CT_EventJournal.mqh"

int g_failures=0;
void Check(const bool condition,const string label)
{
   if(!condition) { Print("[CT EVENT TEST] FAIL: ",label); g_failures++; }
   else Print("[CT EVENT TEST] PASS: ",label);
}

void OnStart()
{
   CT_EventRecord seed[];
   ArrayResize(seed,2);
   seed[0].sequence=11; seed[0].key=7001; seed[0].kind=CT_EVENT_DEAL_ADD;
   seed[0].order_ticket=6001; seed[0].deal_ticket=7001; seed[0].position_ticket=8001;
   seed[0].time_msc=10001;
   seed[1].sequence=12; seed[1].key=6002; seed[1].kind=CT_EVENT_ORDER_UPDATE;
   seed[1].order_ticket=6002; seed[1].deal_ticket=0; seed[1].position_ticket=0;
   seed[1].time_msc=10002;

   Check(CT_EventJournalRestore(seed,13,10),"restore monotonic pending sequence");
   CT_EventRecord exported[];
   Check(CT_EventJournalExport(exported),"export pending events");
   Check(ArraySize(exported)==2 && exported[0].deal_ticket==7001 &&
         exported[1].order_ticket==6002,"export preserves complete event payload");
   Check(!CT_EventJournalMarkCommittedThrough(13),"reject commit sequence not yet allocated");
   Check(CT_EventJournalMarkCommittedThrough(11),"acknowledge only checkpointed prefix");
   Check(CT_EventJournalExport(exported) && ArraySize(exported)==1 &&
         exported[0].sequence==12,"retain events beyond committed prefix");
   Check(!CT_EventJournalRestore(seed,12,12),"reject impossible next/committed sequence");
   Check(CT_EventJournalRestore(seed,13,10),"restore valid sequence again");
   seed[1].sequence=11;
   Check(!CT_EventJournalRestore(seed,13,10),"reject non-monotonic sequence");
   PrintFormat("[CT EVENT TEST] failures=%d",g_failures);
   if(g_failures>0) Print("[CT EVENT TEST] RESULT=FAIL");
   else Print("[CT EVENT TEST] RESULT=PASS");
}
