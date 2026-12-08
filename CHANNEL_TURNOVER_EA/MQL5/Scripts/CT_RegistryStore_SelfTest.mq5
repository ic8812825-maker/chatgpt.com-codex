#property strict
#property script_show_inputs
#include "../Experts/ChannelTurnoverEA/Include/CT_Types.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_PositionRegistry.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_RegistryStore.mqh"

int g_pass=0,g_fail=0;
void Check(const bool condition,const string label)
{
   if(condition) { g_pass++; Print("[PASS] ",label); }
   else { g_fail++; Print("[FAIL] ",label); }
}

void MakeRecord(CT_LogicalPosition &r,const string id,const ulong identifier,
                const ulong ticket,const bool active)
{
   r.logical_id=id; r.cycle_id=7; r.generation=3; r.origin_point=2; r.open_point=4;
   r.role=(active ? CT_ROLE_NEW_MAIN : CT_ROLE_INITIAL_SELL);
   r.direction=(active ? CT_DIRECTION_BUY : CT_DIRECTION_SELL);
   r.initial_volume=(active ? 1.0 : 0.5); r.current_volume=(active ? 0.75 : 0.0);
   r.position_identifier=identifier; r.current_ticket=(active ? ticket : 0);
   r.origin_order_ticket=identifier+100; r.origin_deal_ticket=identifier+200;
   r.created_at=(datetime)1700000000; r.last_reconciled_at=(datetime)1700000100;
   r.survivor=!active; r.active=active; r.identity_confirmed=true;
}

void OnStart()
{
   const long test_magic=81726354;
   CT_LogicalPosition source[];
   CT_RegistryTicketHistory source_history[];
   CT_LogicalPosition restored[];
   CT_RegistryTicketHistory restored_history[];
   ArrayResize(source,2);
   MakeRecord(source[0],"STORE-ACTIVE",710001,810002,true);
   MakeRecord(source[1],"STORE-CLOSED",710002,0,false);
   ArrayResize(source_history,2);
   source_history[0].logical_id="STORE-ACTIVE";
   source_history[0].position_identifier=710001;
   source_history[0].previous_ticket=810000;
   source_history[0].current_ticket=810001;
   source_history[0].observed_at=(datetime)1700000200;
   source_history[1].logical_id="STORE-ACTIVE";
   source_history[1].position_identifier=710001;
   source_history[1].previous_ticket=810001;
   source_history[1].current_ticket=810002;
   source_history[1].observed_at=(datetime)1700000300;

   bool saved=CT_RegistryStoreSave(_Symbol,test_magic,source,source_history);
   Check(saved,"two-slot Registry snapshot saved and read-back verified");
   bool loaded=CT_RegistryStoreLoad(_Symbol,test_magic,restored,restored_history);
   Check(loaded,"Registry snapshot loaded");
   Check(loaded && ArraySize(restored)==2 && ArraySize(restored_history)==2,
         "active, closed and ticket-history record counts preserved");
   if(loaded && ArraySize(restored)==2 && ArraySize(restored_history)==1)
   {
      Check(restored[0].logical_id=="STORE-ACTIVE" && restored[0].active &&
            restored[0].current_volume==0.75 && restored[0].position_identifier==710001,
            "active logical identity and volume preserved");
      Check(restored[1].logical_id=="STORE-CLOSED" && !restored[1].active &&
            restored[1].current_ticket==0 && restored[1].current_volume==0.0,
            "closed logical record preserved");
      Check(restored_history[0].previous_ticket==810000 &&
            restored_history[0].current_ticket==810001 &&
            restored_history[1].previous_ticket==810001 &&
            restored_history[1].current_ticket==810002 &&
            restored_history[0].logical_id=="STORE-ACTIVE",
            "mutable ticket history preserved");
   }
   PrintFormat("CT Registry Store self-test: PASS=%d FAIL=%d",g_pass,g_fail);
}
