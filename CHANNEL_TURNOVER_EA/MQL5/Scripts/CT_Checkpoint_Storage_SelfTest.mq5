#property strict
#property script_show_inputs
#include "../Experts/ChannelTurnoverEA/Include/CT_CheckpointWriter.mqh"

int g_failures=0;
long g_test_magic=918273645;
void Check(const bool condition,const string label)
{
   if(!condition) { Print("[CT CHECKPOINT STORAGE] FAIL: ",label); g_failures++; }
   else Print("[CT CHECKPOINT STORAGE] PASS: ",label);
}
void MakeCandidate(CT_SystemCheckpoint &cp,const string symbol,const long magic,const double t1)
{
   cp.schema_version=CT_SYSTEM_CHECKPOINT_SCHEMA;
   cp.sequence=1; cp.generation=0; cp.checkpoint_id="";
   cp.symbol=symbol; cp.magic=magic;
   cp.account_login=AccountInfoInteger(ACCOUNT_LOGIN);
   cp.account_server=AccountInfoString(ACCOUNT_SERVER);
   cp.account_company=AccountInfoString(ACCOUNT_COMPANY);
   cp.created_at=TimeCurrent(); cp.controller_state=CT_STATE_IDLE;
   cp.cycle_id=0; cp.t1=t1; cp.t2=0.0; cp.t3=0.0;
   cp.t2_evidence.branch_selected=false;
   cp.t2_evidence.selected_stop_filled=false;
   cp.t2_evidence.selected_limit_filled=false;
   cp.t2_evidence.initial_loser_closed=false;
   cp.t2_evidence.opposite_pair_cancelled=false;
   cp.t2_evidence.initial_survivor_present=false;
   cp.role_decision_approved=false;
   cp.tracker.pair_id="";
   cp.tracker.stop_leg.order_ticket=0; cp.tracker.stop_leg.direction=CT_DIRECTION_NONE;
   cp.tracker.stop_leg.kind=CT_PENDING_NONE; cp.tracker.stop_leg.requested_volume=0.0;
   cp.tracker.stop_leg.filled_volume=0.0; cp.tracker.stop_leg.remaining_volume=0.0;
   cp.tracker.stop_leg.status=CT_EXEC_UNKNOWN; cp.tracker.stop_leg.deals_count=0;
   cp.tracker.limit_leg.order_ticket=0; cp.tracker.limit_leg.direction=CT_DIRECTION_NONE;
   cp.tracker.limit_leg.kind=CT_PENDING_NONE; cp.tracker.limit_leg.requested_volume=0.0;
   cp.tracker.limit_leg.filled_volume=0.0; cp.tracker.limit_leg.remaining_volume=0.0;
   cp.tracker.limit_leg.status=CT_EXEC_UNKNOWN; cp.tracker.limit_leg.deals_count=0;
   cp.tracker.recovery_required=false;
   cp.rebuild.operation_id=""; cp.rebuild.cycle_id=0;
   cp.rebuild.from_generation=0; cp.rebuild.to_generation=0;
   cp.rebuild.stage=CT_REBUILD_IDLE;
   cp.rebuild.survivor_logical_id=""; cp.rebuild.first_close_logical_id="";
   cp.rebuild.second_close_logical_id="";
   cp.rebuild.pair_stop_filled=false; cp.rebuild.pair_limit_filled=false;
   cp.rebuild.first_close_confirmed=false; cp.rebuild.second_close_confirmed=false;
   cp.rebuild.survivor_present=false; cp.rebuild.target_book_confirmed=false;
   ArrayResize(cp.registry,0); ArrayResize(cp.ticket_history,0);
   ArrayResize(cp.deals,0); ArrayResize(cp.events,0);
   cp.event_next_sequence=1; cp.event_committed_sequence=0;
}
bool CorruptFirstByte(const string file_name)
{
   int h=FileOpen(file_name,FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON);
   if(h==INVALID_HANDLE) return false;
   uchar b[];
   if(FileReadArray(h,b,0,1)!=1) {FileClose(h);return false;}
   b[0]=(uchar)(b[0]^0x01);
   FileSeek(h,0,SEEK_SET);
   bool ok=(FileWriteArray(h,b,0,1)==1);
   FileFlush(h); FileClose(h);
   return ok;
}
void OnStart()
{
   string symbol=_Symbol;
   string d1=CT_CP_DataFile(symbol,g_test_magic,1);
   string d2=CT_CP_DataFile(symbol,g_test_magic,2);
   string c1=CT_CP_CommitFile(symbol,g_test_magic,1);
   string c2=CT_CP_CommitFile(symbol,g_test_magic,2);
   FileDelete(d1,FILE_COMMON); FileDelete(d2,FILE_COMMON);
   FileDelete(c1,FILE_COMMON); FileDelete(c2,FILE_COMMON);

   CT_SystemCheckpoint first; string reason;
   MakeCandidate(first,symbol,g_test_magic,1.111);
   Check(CT_CheckpointWrite(first,reason),"writer commits initial generation");
   CT_SystemCheckpoint loaded; int slot=0;
   Check(CT_CheckpointLoad(symbol,g_test_magic,loaded,reason,slot)==CT_CP_LOAD_OK &&
         loaded.t1==1.111 && loaded.sequence==1 && slot==1,
         "loader reads exact first committed generation");

   CT_SystemCheckpoint second;
   MakeCandidate(second,symbol,g_test_magic,2.222);
   Check(CT_CheckpointWrite(second,reason),"writer commits second generation");
   Check(CT_CheckpointLoad(symbol,g_test_magic,loaded,reason,slot)==CT_CP_LOAD_OK &&
         loaded.t1==2.222 && loaded.sequence==2 && slot==2,
         "loader selects latest verified generation");

   Check(CorruptFirstByte(d2),"inject payload corruption in newest slot");
   Check(CT_CheckpointLoad(symbol,g_test_magic,loaded,reason,slot)==CT_CP_LOAD_OK &&
         loaded.t1==1.111 && loaded.sequence==1 && slot==1,
         "fallback to previous confirmed generation after candidate payload corruption");

   Check(CorruptFirstByte(d1),"inject payload corruption in previous slot");
   Check(CT_CheckpointLoad(symbol,g_test_magic,loaded,reason,slot)==CT_CP_LOAD_RECOVERY_REQUIRED,
         "refuse recovery when both payload generations are damaged");

   FileDelete(d1,FILE_COMMON); FileDelete(d2,FILE_COMMON);
   FileDelete(c1,FILE_COMMON); FileDelete(c2,FILE_COMMON);
   PrintFormat("[CT CHECKPOINT STORAGE] failures=%d",g_failures);
   if(g_failures>0) Print("[CT CHECKPOINT STORAGE] RESULT=FAIL");
   else Print("[CT CHECKPOINT STORAGE] RESULT=PASS");
}
