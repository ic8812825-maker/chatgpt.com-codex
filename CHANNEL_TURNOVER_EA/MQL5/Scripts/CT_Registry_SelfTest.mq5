#property strict
#include "../Experts/ChannelTurnoverEA/Include/CT_Types.mqh"
#include "../Experts/ChannelTurnoverEA/Include/CT_PositionRegistry.mqh"

int g_pass=0,g_fail=0;
void Check(const bool condition,const string name)
{
   if(condition) {g_pass++;Print("[PASS] ",name);}
   else {g_fail++;Print("[FAIL] ",name);}
}

void MakeLogical(CT_LogicalPosition &r,const string id,const ulong identifier,const ulong ticket)
{
   r.logical_id=id; r.cycle_id=1; r.generation=1; r.origin_point=1; r.open_point=2;
   r.role=CT_ROLE_NEW_MAIN; r.direction=CT_DIRECTION_BUY;
   r.initial_volume=1.0; r.current_volume=1.0;
   r.position_identifier=identifier; r.current_ticket=ticket;
   r.origin_order_ticket=100; r.origin_deal_ticket=200;
   r.created_at=TimeCurrent(); r.last_reconciled_at=0;
   r.survivor=false; r.active=true; r.identity_confirmed=true;
}

void MakeServer(CT_PositionRecord &p,const ulong identifier,const ulong ticket,
                const CT_Direction direction,const double volume)
{
   p.ticket=ticket; p.identifier=identifier; p.symbol=_Symbol; p.magic=1;
   p.direction=direction; p.volume=volume; p.open_price=1.0; p.profit=0.0;
   p.swap=0.0; p.origin_point=0; p.generation=0; p.role=CT_ROLE_UNASSIGNED;
}

void OnStart()
{
   CT_LogicalPosition registry[];
   CT_PositionRecord server[];
   CT_RegistryTicketHistory ticket_history[];
   CT_RegistryConflict conflicts[];
   ArrayResize(registry,1); MakeLogical(registry[0],"LP-1",7001,9001);
   ArrayResize(server,1); MakeServer(server[0],7001,9001,CT_DIRECTION_BUY,1.0);
   Check(CT_RegistryReconcileSnapshot(registry,server,ticket_history,conflicts,0.00001),
         "exact identifier/direction/volume mapping accepted");

   server[0].ticket=9002;
   Check(CT_RegistryReconcileSnapshot(registry,server,ticket_history,conflicts,0.00001) &&
         registry[0].current_ticket==9002 && ArraySize(ticket_history)==1 &&
         ticket_history[0].previous_ticket==9001 && ticket_history[0].current_ticket==9002,
         "ticket replacement recorded against stable POSITION_IDENTIFIER");

   server[0].identifier=7999;
   Check(!CT_RegistryReconcileSnapshot(registry,server,ticket_history,conflicts,0.00001) &&
         ArraySize(conflicts)>0,"unknown live position rejected");

   server[0].identifier=7001; server[0].direction=CT_DIRECTION_SELL;
   Check(!CT_RegistryReconcileSnapshot(registry,server,ticket_history,conflicts,0.00001),
         "direction mismatch rejected");

   server[0].direction=CT_DIRECTION_BUY; server[0].volume=0.5;
   Check(!CT_RegistryReconcileSnapshot(registry,server,ticket_history,conflicts,0.00001),
         "unreconciled partial volume rejected");

   server[0].volume=1.0; ArrayResize(server,2); server[1]=server[0];
   server[1].ticket=9003;
   Check(!CT_RegistryReconcileSnapshot(registry,server,ticket_history,conflicts,0.00001) &&
         ArraySize(conflicts)>0 &&
         conflicts[0].kind==CT_REGISTRY_DUPLICATE_SERVER_IDENTIFIER,
         "duplicate server identifier rejected with the declared conflict kind");

   ArrayResize(server,0);
   Check(!CT_RegistryReconcileSnapshot(registry,server,ticket_history,conflicts,0.00001),
         "missing active logical position rejected");

   PrintFormat("CT Registry self-test: PASS=%d FAIL=%d",g_pass,g_fail);
}
