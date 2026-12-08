#property strict
#property script_show_inputs
#include "../Experts/ChannelTurnoverEA/Include/CT_SystemCheckpoint.mqh"

int g_failures=0;
void Check(const bool condition,const string label)
{
   if(!condition) { Print("[CT CHECKPOINT MODEL] FAIL: ",label); g_failures++; }
   else Print("[CT CHECKPOINT MODEL] PASS: ",label);
}

void OnStart()
{
   CT_SystemCheckpoint cp;
   cp.schema_version=CT_SYSTEM_CHECKPOINT_SCHEMA;
   cp.sequence=1;
   cp.generation=0;
   cp.symbol="TEST";
   cp.magic=1;
   cp.account_login=1;
   cp.account_server="TEST-SERVER";
   cp.account_company="TEST-COMPANY";
   cp.created_at=TimeCurrent();
   cp.controller_state=CT_STATE_IDLE;
   cp.cycle_id=0;
   cp.t1=0.0; cp.t2=0.0; cp.t3=0.0;
   cp.role_decision_approved=false;
   cp.tracker.pair_id="";
   cp.rebuild.stage=CT_REBUILD_IDLE;
   cp.event_next_sequence=1;
   cp.event_committed_sequence=0;
   cp.registry_count=0; cp.ticket_history_count=0;
   cp.tracked_deal_count=0; cp.pending_event_count=0;
   CT_LogicalPosition registry[];
   CT_RegistryTicketHistory ticket_history[];
   CT_TrackedDeal deals[];
   CT_EventRecord events[];
   Check(CT_SystemCheckpointValidate(cp,registry,ticket_history,deals,events),
         "accept valid empty idle checkpoint envelope");
   cp.schema_version++;
   Check(!CT_SystemCheckpointValidate(cp,registry,ticket_history,deals,events),
         "reject unsupported schema version");
   cp.schema_version=CT_SYSTEM_CHECKPOINT_SCHEMA;
   cp.event_next_sequence=2;
   Check(!CT_SystemCheckpointValidate(cp,registry,ticket_history,deals,events),
         "reject missing pending event sequence");
   cp.event_next_sequence=1;
   cp.registry_count=1;
   Check(!CT_SystemCheckpointValidate(cp,registry,ticket_history,deals,events),
         "reject component record-count mismatch");
   PrintFormat("[CT CHECKPOINT MODEL] failures=%d",g_failures);
   if(g_failures>0) Print("[CT CHECKPOINT MODEL] RESULT=FAIL");
   else Print("[CT CHECKPOINT MODEL] RESULT=PASS");
}
