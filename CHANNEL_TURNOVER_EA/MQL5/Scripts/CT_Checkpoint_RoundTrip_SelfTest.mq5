#property strict
#property script_show_inputs
#include "../Experts/ChannelTurnoverEA/Include/CT_CheckpointSerializer.mqh"

int g_failures=0;
void Check(const bool condition,const string label)
{
   if(!condition) { Print("[CT CHECKPOINT ROUNDTRIP] FAIL: ",label); g_failures++; }
   else Print("[CT CHECKPOINT ROUNDTRIP] PASS: ",label);
}

void InitLeg(CT_TrackedLeg &l,const ulong ticket,const CT_Direction direction,
             const CT_PendingKind kind,const double requested,const double filled,
             const CT_ExecutionStatus status,const int deals)
{
   l.order_ticket=ticket; l.direction=direction; l.kind=kind;
   l.requested_volume=requested; l.filled_volume=filled;
   l.remaining_volume=requested-filled; l.status=status; l.deals_count=deals;
}
void InitPosition(CT_LogicalPosition &r,const string id,const ulong identifier,
                  const ulong ticket,const CT_PositionRole role,const bool survivor)
{
   r.logical_id=id; r.cycle_id=7; r.generation=3; r.origin_point=1; r.open_point=2;
   r.role=role; r.direction=CT_DIRECTION_BUY;
   r.initial_volume=1.0; r.current_volume=0.8;
   r.position_identifier=identifier; r.current_ticket=ticket;
   r.origin_order_ticket=ticket+100; r.origin_deal_ticket=ticket+200;
   r.created_at=(datetime)1700000000; r.last_reconciled_at=(datetime)1700000100;
   r.survivor=survivor; r.active=true; r.identity_confirmed=true;
}

void OnStart()
{
   CT_SystemCheckpoint source;
   source.schema_version=CT_SYSTEM_CHECKPOINT_SCHEMA;
   source.sequence=22; source.generation=3; source.checkpoint_id="roundtrip-22";
   source.symbol="TEST_SYMBOL"; source.magic=123456;
   source.account_login=123456; source.account_server="TEST-SERVER";
   source.account_company="TEST-BROKER"; source.created_at=(datetime)1700000200;
   source.controller_state=CT_STATE_T2_READY; source.cycle_id=7;
   source.t1=1.234567890123; source.t2=1.345678901234; source.t3=1.456789012345;
   source.t2_evidence.branch_selected=true;
   source.t2_evidence.selected_stop_filled=true;
   source.t2_evidence.selected_limit_filled=true;
   source.t2_evidence.initial_loser_closed=true;
   source.t2_evidence.opposite_pair_cancelled=true;
   source.t2_evidence.initial_survivor_present=true;
   source.role_decision_approved=true;

   source.tracker.pair_id="pair-α-7";
   InitLeg(source.tracker.stop_leg,1001,CT_DIRECTION_BUY,CT_PENDING_STOP,1.0,0.2,CT_EXEC_PARTIALLY_FILLED,1);
   InitLeg(source.tracker.limit_leg,1002,CT_DIRECTION_SELL,CT_PENDING_LIMIT,1.0,0.0,CT_EXEC_WORKING,0);
   source.tracker.recovery_required=false;

   source.rebuild.operation_id="rebuild-7-3";
   source.rebuild.cycle_id=7; source.rebuild.from_generation=2;
   source.rebuild.to_generation=3; source.rebuild.stage=CT_REBUILD_POINT_CONFIRMED;
   source.rebuild.survivor_logical_id="survivor-α";
   source.rebuild.first_close_logical_id="far-big";
   source.rebuild.second_close_logical_id="near-small";
   source.rebuild.pair_stop_filled=true; source.rebuild.pair_limit_filled=true;
   source.rebuild.first_close_confirmed=false; source.rebuild.second_close_confirmed=false;
   source.rebuild.survivor_present=true; source.rebuild.target_book_confirmed=false;

   ArrayResize(source.registry,3);
   InitPosition(source.registry[0],"survivor-α",9001,8001,CT_ROLE_SURVIVOR,true);
   InitPosition(source.registry[1],"far-big",9002,8002,CT_ROLE_FAR_BIG_TO_CLOSE,false);
   InitPosition(source.registry[2],"near-small",9003,8003,CT_ROLE_NEAR_SMALL_TO_CLOSE,false);
   ArrayResize(source.ticket_history,1);
   source.ticket_history[0].logical_id="survivor-α";
   source.ticket_history[0].position_identifier=9001;
   source.ticket_history[0].previous_ticket=7999;
   source.ticket_history[0].current_ticket=8001;
   source.ticket_history[0].observed_at=(datetime)1700000150;

   ArrayResize(source.deals,1);
   source.deals[0].deal_ticket=7001; source.deals[0].order_ticket=1001;
   source.deals[0].position_identifier=9001; source.deals[0].volume=0.2;

   ArrayResize(source.events,1);
   source.events[0].sequence=22; source.events[0].key=7002;
   source.events[0].kind=CT_EVENT_ORDER_UPDATE; source.events[0].order_ticket=1002;
   source.events[0].deal_ticket=0; source.events[0].position_ticket=9003;
   source.events[0].time_msc=1700000199999;
   source.event_next_sequence=23; source.event_committed_sequence=21;

   Check(CT_SystemCheckpointValidate(source),"source checkpoint validates");
   string payload; uint checksum=0;
   Check(CT_CheckpointSerialize(source,payload,checksum),"serialize full checkpoint");
   CT_SystemCheckpoint restored; uint restored_checksum=0;
   Check(CT_CheckpointDeserialize(payload,restored,restored_checksum),"deserialize serialized checkpoint");
   Check(checksum==restored_checksum,"checksum is stable across round-trip");
   Check(restored.checkpoint_id==source.checkpoint_id &&
         restored.symbol==source.symbol && restored.account_server==source.account_server,
         "owner and identity fields round-trip");
   Check(restored.controller_state==source.controller_state &&
         restored.cycle_id==source.cycle_id && restored.t1==source.t1 &&
         restored.t2==source.t2 && restored.t3==source.t3 &&
         restored.role_decision_approved==source.role_decision_approved,
         "controller state and evidence round-trip");
   Check(restored.tracker.pair_id==source.tracker.pair_id &&
         restored.tracker.stop_leg.order_ticket==source.tracker.stop_leg.order_ticket &&
         restored.tracker.stop_leg.filled_volume==source.tracker.stop_leg.filled_volume &&
         restored.tracker.limit_leg.status==source.tracker.limit_leg.status,
         "execution tracker nested fields round-trip");
   Check(restored.rebuild.operation_id==source.rebuild.operation_id &&
         restored.rebuild.stage==source.rebuild.stage &&
         restored.rebuild.survivor_logical_id==source.rebuild.survivor_logical_id &&
         restored.rebuild.target_book_confirmed==source.rebuild.target_book_confirmed,
         "rebuild protocol fields round-trip");
   Check(ArraySize(restored.registry)==3 &&
         restored.registry[0].logical_id==source.registry[0].logical_id &&
         restored.registry[1].current_ticket==source.registry[1].current_ticket &&
         restored.registry[2].origin_deal_ticket==source.registry[2].origin_deal_ticket,
         "Registry records round-trip");
   Check(ArraySize(restored.ticket_history)==1 &&
         restored.ticket_history[0].previous_ticket==7999 &&
         restored.ticket_history[0].observed_at==source.ticket_history[0].observed_at,
         "ticket history round-trip");
   Check(ArraySize(restored.deals)==1 &&
         restored.deals[0].deal_ticket==7001 &&
         restored.deals[0].volume==0.2,
         "deal collection round-trip");
   Check(ArraySize(restored.events)==1 &&
         restored.events[0].sequence==22 &&
         restored.events[0].position_ticket==9003 &&
         restored.event_next_sequence==23 &&
         restored.event_committed_sequence==21,
         "event journal and sequence round-trip");

   string damaged=payload;
   if(StringLen(damaged)>10)
   {
      ushort ch=StringGetCharacter(damaged,10);
      StringSetCharacter(damaged,10,(ch=='A' ? 'B' : 'A'));
   }
   Check(!CT_CheckpointDeserialize(damaged,restored,restored_checksum),
         "reject damaged payload through structural validation (outer checksum is independently checked by writer/loader)");

   PrintFormat("[CT CHECKPOINT ROUNDTRIP] failures=%d",g_failures);
   if(g_failures>0) Print("[CT CHECKPOINT ROUNDTRIP] RESULT=FAIL");
   else Print("[CT CHECKPOINT ROUNDTRIP] RESULT=PASS");
}
