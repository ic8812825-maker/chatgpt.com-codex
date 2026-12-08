#ifndef CHANNEL_TURNOVER_CT_CHECKPOINT_SERIALIZER_MQH
#define CHANNEL_TURNOVER_CT_CHECKPOINT_SERIALIZER_MQH
#include "CT_SystemCheckpoint.mqh"

#define CT_CHECKPOINT_SERIALIZER_VERSION 1
#define CT_CP_MAX_PAYLOAD_CHARS 16777216

void CT_CP_Add(string &out,const string token) { out+=token+";"; }
void CT_CP_AddLong(string &out,const long value) { CT_CP_Add(out,StringFormat("%I64d",value)); }
void CT_CP_AddULong(string &out,const ulong value) { CT_CP_Add(out,StringFormat("%I64u",value)); }
void CT_CP_AddInt(string &out,const int value) { CT_CP_Add(out,IntegerToString(value)); }
void CT_CP_AddDouble(string &out,const double value) { CT_CP_Add(out,StringFormat("%.17g",value)); }
void CT_CP_AddBool(string &out,const bool value) { CT_CP_Add(out,(value ? "1" : "0")); }

string CT_CP_HexEncode(const string value)
{
   uchar bytes[];
   int n=StringToCharArray(value,bytes,0,WHOLE_ARRAY,CP_UTF8);
   if(n<=0) return "";
   string out="";
   for(int i=0;i<n-1;i++) out+=StringFormat("%02X",(int)bytes[i]);
   return out;
}
int CT_CP_HexNibble(const ushort c)
{
   if(c>='0' && c<='9') return (int)c-'0';
   if(c>='A' && c<='F') return (int)c-'A'+10;
   if(c>='a' && c<='f') return (int)c-'a'+10;
   return -1;
}
bool CT_CP_HexDecode(const string hex,string &value)
{
   int n=StringLen(hex);
   if((n%2)!=0 || n>8192) return false;
   uchar bytes[];
   if(ArrayResize(bytes,n/2)!=n/2) return false;
   for(int i=0;i<n;i+=2)
   {
      int a=CT_CP_HexNibble(StringGetCharacter(hex,i));
      int b=CT_CP_HexNibble(StringGetCharacter(hex,i+1));
      if(a<0 || b<0) return false;
      bytes[i/2]=(uchar)(a*16+b);
   }
   value=CharArrayToString(bytes,0,ArraySize(bytes),CP_UTF8);
   return true;
}
void CT_CP_AddString(string &out,const string value) { CT_CP_Add(out,CT_CP_HexEncode(value)); }

uint CT_CP_Checksum(const string payload)
{
   uint crc=0xFFFFFFFF;
   for(int i=0;i<StringLen(payload);i++)
   {
      crc^=(uint)StringGetCharacter(payload,i);
      for(int bit=0;bit<8;bit++)
         crc=((crc&1)!=0 ? (crc>>1)^0xEDB88320 : crc>>1);
   }
   return ~crc;
}

bool CT_CP_Next(const string &payload,int &offset,string &token)
{
   if(offset<0 || offset>=StringLen(payload)) return false;
   int end=StringFind(payload,";",offset);
   if(end<offset) return false;
   token=StringSubstr(payload,offset,end-offset);
   offset=end+1;
   return true;
}
bool CT_CP_ReadLong(const string &p,int &o,long &v)
{
   string t; if(!CT_CP_Next(p,o,t) || t=="") return false;
   v=StringToInteger(t); return (StringFormat("%I64d",v)==t);
}
bool CT_CP_ReadULong(const string &p,int &o,ulong &v)
{
   string t; if(!CT_CP_Next(p,o,t) || t=="") return false;
   long signed_value=StringToInteger(t);
   if(signed_value<0) return false;
   v=(ulong)signed_value;
   return (StringFormat("%I64u",v)==t);
}
bool CT_CP_ReadInt(const string &p,int &o,int &v)
{
   long x; if(!CT_CP_ReadLong(p,o,x) || x<-2147483647 || x>2147483647) return false;
   v=(int)x; return true;
}
bool CT_CP_ReadDouble(const string &p,int &o,double &v)
{
   string t; if(!CT_CP_Next(p,o,t) || t=="") return false;
   v=StringToDouble(t); return MathIsValidNumber(v);
}
bool CT_CP_ReadBool(const string &p,int &o,bool &v)
{
   string t; if(!CT_CP_Next(p,o,t)) return false;
   if(t=="0") {v=false;return true;}
   if(t=="1") {v=true;return true;}
   return false;
}
bool CT_CP_ReadString(const string &p,int &o,string &v)
{
   string t; if(!CT_CP_Next(p,o,t)) return false;
   return CT_CP_HexDecode(t,v);
}

void CT_CP_AddLeg(string &p,const CT_TrackedLeg &l)
{
   CT_CP_AddULong(p,l.order_ticket); CT_CP_AddInt(p,(int)l.direction);
   CT_CP_AddInt(p,(int)l.kind); CT_CP_AddDouble(p,l.requested_volume);
   CT_CP_AddDouble(p,l.filled_volume); CT_CP_AddDouble(p,l.remaining_volume);
   CT_CP_AddInt(p,(int)l.status); CT_CP_AddInt(p,l.deals_count);
}
bool CT_CP_ReadLeg(const string &p,int &o,CT_TrackedLeg &l)
{
   int direction,kind,status;
   if(!CT_CP_ReadULong(p,o,l.order_ticket) ||
      !CT_CP_ReadInt(p,o,direction) || !CT_CP_ReadInt(p,o,kind) ||
      !CT_CP_ReadDouble(p,o,l.requested_volume) ||
      !CT_CP_ReadDouble(p,o,l.filled_volume) ||
      !CT_CP_ReadDouble(p,o,l.remaining_volume) ||
      !CT_CP_ReadInt(p,o,status) || !CT_CP_ReadInt(p,o,l.deals_count)) return false;
   l.direction=(CT_Direction)direction; l.kind=(CT_PendingKind)kind;
   l.status=(CT_ExecutionStatus)status; return true;
}

bool CT_CheckpointSerialize(const CT_SystemCheckpoint &cp,string &payload,uint &checksum)
{
   if(!CT_SystemCheckpointValidate(cp)) return false;
   payload="";
   CT_CP_Add(payload,"CTCP"); CT_CP_AddInt(payload,CT_CHECKPOINT_SERIALIZER_VERSION);
   CT_CP_AddInt(payload,cp.schema_version); CT_CP_AddULong(payload,cp.sequence);
   CT_CP_AddInt(payload,cp.generation); CT_CP_AddString(payload,cp.checkpoint_id);
   CT_CP_AddString(payload,cp.symbol); CT_CP_AddLong(payload,cp.magic);
   CT_CP_AddLong(payload,cp.account_login); CT_CP_AddString(payload,cp.account_server);
   CT_CP_AddString(payload,cp.account_company); CT_CP_AddLong(payload,(long)cp.created_at);
   CT_CP_AddInt(payload,(int)cp.controller_state); CT_CP_AddInt(payload,cp.cycle_id);
   CT_CP_AddDouble(payload,cp.t1); CT_CP_AddDouble(payload,cp.t2); CT_CP_AddDouble(payload,cp.t3);
   CT_CP_AddBool(payload,cp.t2_evidence.branch_selected);
   CT_CP_AddBool(payload,cp.t2_evidence.selected_stop_filled);
   CT_CP_AddBool(payload,cp.t2_evidence.selected_limit_filled);
   CT_CP_AddBool(payload,cp.t2_evidence.initial_loser_closed);
   CT_CP_AddBool(payload,cp.t2_evidence.opposite_pair_cancelled);
   CT_CP_AddBool(payload,cp.t2_evidence.initial_survivor_present);
   CT_CP_AddBool(payload,cp.role_decision_approved);
   CT_CP_AddString(payload,cp.tracker.pair_id);
   CT_CP_AddLeg(payload,cp.tracker.stop_leg); CT_CP_AddLeg(payload,cp.tracker.limit_leg);
   CT_CP_AddBool(payload,cp.tracker.recovery_required);
   CT_CP_AddString(payload,cp.rebuild.operation_id);
   CT_CP_AddInt(payload,cp.rebuild.cycle_id); CT_CP_AddInt(payload,cp.rebuild.from_generation);
   CT_CP_AddInt(payload,cp.rebuild.to_generation); CT_CP_AddInt(payload,(int)cp.rebuild.stage);
   CT_CP_AddString(payload,cp.rebuild.survivor_logical_id);
   CT_CP_AddString(payload,cp.rebuild.first_close_logical_id);
   CT_CP_AddString(payload,cp.rebuild.second_close_logical_id);
   CT_CP_AddBool(payload,cp.rebuild.pair_stop_filled);
   CT_CP_AddBool(payload,cp.rebuild.pair_limit_filled);
   CT_CP_AddBool(payload,cp.rebuild.first_close_confirmed);
   CT_CP_AddBool(payload,cp.rebuild.second_close_confirmed);
   CT_CP_AddBool(payload,cp.rebuild.survivor_present);
   CT_CP_AddBool(payload,cp.rebuild.target_book_confirmed);
   CT_CP_AddULong(payload,cp.event_next_sequence);
   CT_CP_AddULong(payload,cp.event_committed_sequence);
   CT_CP_AddInt(payload,ArraySize(cp.registry));
   CT_CP_AddInt(payload,ArraySize(cp.ticket_history));
   CT_CP_AddInt(payload,ArraySize(cp.deals));
   CT_CP_AddInt(payload,ArraySize(cp.events));

   for(int i=0;i<ArraySize(cp.registry);i++)
   {
      CT_LogicalPosition r; r=cp.registry[i];
      CT_CP_AddString(payload,r.logical_id); CT_CP_AddInt(payload,r.cycle_id);
      CT_CP_AddInt(payload,r.generation); CT_CP_AddInt(payload,r.origin_point);
      CT_CP_AddInt(payload,r.open_point); CT_CP_AddInt(payload,(int)r.role);
      CT_CP_AddInt(payload,(int)r.direction); CT_CP_AddDouble(payload,r.initial_volume);
      CT_CP_AddDouble(payload,r.current_volume); CT_CP_AddULong(payload,r.position_identifier);
      CT_CP_AddULong(payload,r.current_ticket); CT_CP_AddULong(payload,r.origin_order_ticket);
      CT_CP_AddULong(payload,r.origin_deal_ticket); CT_CP_AddLong(payload,(long)r.created_at);
      CT_CP_AddLong(payload,(long)r.last_reconciled_at); CT_CP_AddBool(payload,r.survivor);
      CT_CP_AddBool(payload,r.active); CT_CP_AddBool(payload,r.identity_confirmed);
   }
   for(int i=0;i<ArraySize(cp.ticket_history);i++)
   {
      CT_RegistryTicketHistory h; h=cp.ticket_history[i];
      CT_CP_AddString(payload,h.logical_id); CT_CP_AddULong(payload,h.position_identifier);
      CT_CP_AddULong(payload,h.previous_ticket); CT_CP_AddULong(payload,h.current_ticket);
      CT_CP_AddLong(payload,(long)h.observed_at);
   }
   for(int i=0;i<ArraySize(cp.deals);i++)
   {
      CT_TrackedDeal d; d=cp.deals[i];
      CT_CP_AddULong(payload,d.deal_ticket); CT_CP_AddULong(payload,d.order_ticket);
      CT_CP_AddULong(payload,d.position_identifier); CT_CP_AddDouble(payload,d.volume);
   }
   for(int i=0;i<ArraySize(cp.events);i++)
   {
      CT_EventRecord e; e=cp.events[i];
      CT_CP_AddULong(payload,e.sequence); CT_CP_AddULong(payload,e.key);
      CT_CP_AddInt(payload,(int)e.kind); CT_CP_AddULong(payload,e.order_ticket);
      CT_CP_AddULong(payload,e.deal_ticket); CT_CP_AddULong(payload,e.position_ticket);
      CT_CP_AddLong(payload,e.time_msc);
   }
   if(StringLen(payload)<=0 || StringLen(payload)>CT_CP_MAX_PAYLOAD_CHARS) return false;
   checksum=CT_CP_Checksum(payload);
   return true;
}

bool CT_CheckpointDeserialize(const string payload,CT_SystemCheckpoint &cp,uint &checksum)
{
   if(StringLen(payload)<=0 || StringLen(payload)>CT_CP_MAX_PAYLOAD_CHARS) return false;
   checksum=CT_CP_Checksum(payload);
   int o=0,v;
   string marker;
   if(!CT_CP_Next(payload,o,marker) || marker!="CTCP") return false;
   if(!CT_CP_ReadInt(payload,o,v) || v!=CT_CHECKPOINT_SERIALIZER_VERSION) return false;
   if(!CT_CP_ReadInt(payload,o,cp.schema_version) ||
      !CT_CP_ReadULong(payload,o,cp.sequence) ||
      !CT_CP_ReadInt(payload,o,cp.generation) ||
      !CT_CP_ReadString(payload,o,cp.checkpoint_id) ||
      !CT_CP_ReadString(payload,o,cp.symbol) ||
      !CT_CP_ReadLong(payload,o,cp.magic) ||
      !CT_CP_ReadLong(payload,o,cp.account_login) ||
      !CT_CP_ReadString(payload,o,cp.account_server) ||
      !CT_CP_ReadString(payload,o,cp.account_company)) return false;
   long tm;
   if(!CT_CP_ReadLong(payload,o,tm)) return false;
   cp.created_at=(datetime)tm;
   if(!CT_CP_ReadInt(payload,o,v)) return false;
   cp.controller_state=(CT_State)v;
   if(!CT_CP_ReadInt(payload,o,cp.cycle_id) ||
      !CT_CP_ReadDouble(payload,o,cp.t1) ||
      !CT_CP_ReadDouble(payload,o,cp.t2) ||
      !CT_CP_ReadDouble(payload,o,cp.t3) ||
      !CT_CP_ReadBool(payload,o,cp.t2_evidence.branch_selected) ||
      !CT_CP_ReadBool(payload,o,cp.t2_evidence.selected_stop_filled) ||
      !CT_CP_ReadBool(payload,o,cp.t2_evidence.selected_limit_filled) ||
      !CT_CP_ReadBool(payload,o,cp.t2_evidence.initial_loser_closed) ||
      !CT_CP_ReadBool(payload,o,cp.t2_evidence.opposite_pair_cancelled) ||
      !CT_CP_ReadBool(payload,o,cp.t2_evidence.initial_survivor_present) ||
      !CT_CP_ReadBool(payload,o,cp.role_decision_approved) ||
      !CT_CP_ReadString(payload,o,cp.tracker.pair_id) ||
      !CT_CP_ReadLeg(payload,o,cp.tracker.stop_leg) ||
      !CT_CP_ReadLeg(payload,o,cp.tracker.limit_leg) ||
      !CT_CP_ReadBool(payload,o,cp.tracker.recovery_required) ||
      !CT_CP_ReadString(payload,o,cp.rebuild.operation_id) ||
      !CT_CP_ReadInt(payload,o,cp.rebuild.cycle_id) ||
      !CT_CP_ReadInt(payload,o,cp.rebuild.from_generation) ||
      !CT_CP_ReadInt(payload,o,cp.rebuild.to_generation) ||
      !CT_CP_ReadInt(payload,o,v)) return false;
   cp.rebuild.stage=(CT_RebuildStage)v;
   if(!CT_CP_ReadString(payload,o,cp.rebuild.survivor_logical_id) ||
      !CT_CP_ReadString(payload,o,cp.rebuild.first_close_logical_id) ||
      !CT_CP_ReadString(payload,o,cp.rebuild.second_close_logical_id) ||
      !CT_CP_ReadBool(payload,o,cp.rebuild.pair_stop_filled) ||
      !CT_CP_ReadBool(payload,o,cp.rebuild.pair_limit_filled) ||
      !CT_CP_ReadBool(payload,o,cp.rebuild.first_close_confirmed) ||
      !CT_CP_ReadBool(payload,o,cp.rebuild.second_close_confirmed) ||
      !CT_CP_ReadBool(payload,o,cp.rebuild.survivor_present) ||
      !CT_CP_ReadBool(payload,o,cp.rebuild.target_book_confirmed) ||
      !CT_CP_ReadULong(payload,o,cp.event_next_sequence) ||
      !CT_CP_ReadULong(payload,o,cp.event_committed_sequence)) return false;

   int nr,nt,nd,ne;
   if(!CT_CP_ReadInt(payload,o,nr) || !CT_CP_ReadInt(payload,o,nt) ||
      !CT_CP_ReadInt(payload,o,nd) || !CT_CP_ReadInt(payload,o,ne) ||
      nr<0 || nr>CT_SYSTEM_CHECKPOINT_MAX_REGISTRY ||
      nt<0 || nt>CT_SYSTEM_CHECKPOINT_MAX_TICKET_HISTORY ||
      nd<0 || nd>CT_SYSTEM_CHECKPOINT_MAX_DEALS ||
      ne<0 || ne>CT_SYSTEM_CHECKPOINT_MAX_EVENTS) return false;
   if(ArrayResize(cp.registry,nr)!=nr || ArrayResize(cp.ticket_history,nt)!=nt ||
      ArrayResize(cp.deals,nd)!=nd || ArrayResize(cp.events,ne)!=ne) return false;

   for(int i=0;i<nr;i++)
   {
      CT_LogicalPosition r; int role,direction;
      if(!CT_CP_ReadString(payload,o,r.logical_id) ||
         !CT_CP_ReadInt(payload,o,r.cycle_id) ||
         !CT_CP_ReadInt(payload,o,r.generation) ||
         !CT_CP_ReadInt(payload,o,r.origin_point) ||
         !CT_CP_ReadInt(payload,o,r.open_point) ||
         !CT_CP_ReadInt(payload,o,role) || !CT_CP_ReadInt(payload,o,direction) ||
         !CT_CP_ReadDouble(payload,o,r.initial_volume) ||
         !CT_CP_ReadDouble(payload,o,r.current_volume) ||
         !CT_CP_ReadULong(payload,o,r.position_identifier) ||
         !CT_CP_ReadULong(payload,o,r.current_ticket) ||
         !CT_CP_ReadULong(payload,o,r.origin_order_ticket) ||
         !CT_CP_ReadULong(payload,o,r.origin_deal_ticket)) return false;
      r.role=(CT_PositionRole)role; r.direction=(CT_Direction)direction;
      if(!CT_CP_ReadLong(payload,o,tm)) return false; r.created_at=(datetime)tm;
      if(!CT_CP_ReadLong(payload,o,tm)) return false; r.last_reconciled_at=(datetime)tm;
      if(!CT_CP_ReadBool(payload,o,r.survivor) ||
         !CT_CP_ReadBool(payload,o,r.active) ||
         !CT_CP_ReadBool(payload,o,r.identity_confirmed)) return false;
      cp.registry[i]=r;
   }
   for(int i=0;i<nt;i++)
   {
      CT_RegistryTicketHistory h;
      if(!CT_CP_ReadString(payload,o,h.logical_id) ||
         !CT_CP_ReadULong(payload,o,h.position_identifier) ||
         !CT_CP_ReadULong(payload,o,h.previous_ticket) ||
         !CT_CP_ReadULong(payload,o,h.current_ticket) ||
         !CT_CP_ReadLong(payload,o,tm)) return false;
      h.observed_at=(datetime)tm; cp.ticket_history[i]=h;
   }
   for(int i=0;i<nd;i++)
   {
      CT_TrackedDeal d;
      if(!CT_CP_ReadULong(payload,o,d.deal_ticket) ||
         !CT_CP_ReadULong(payload,o,d.order_ticket) ||
         !CT_CP_ReadULong(payload,o,d.position_identifier) ||
         !CT_CP_ReadDouble(payload,o,d.volume)) return false;
      cp.deals[i]=d;
   }
   for(int i=0;i<ne;i++)
   {
      CT_EventRecord e; int kind;
      if(!CT_CP_ReadULong(payload,o,e.sequence) ||
         !CT_CP_ReadULong(payload,o,e.key) ||
         !CT_CP_ReadInt(payload,o,kind) ||
         !CT_CP_ReadULong(payload,o,e.order_ticket) ||
         !CT_CP_ReadULong(payload,o,e.deal_ticket) ||
         !CT_CP_ReadULong(payload,o,e.position_ticket) ||
         !CT_CP_ReadLong(payload,o,e.time_msc)) return false;
      e.kind=(CT_ServerEventKind)kind; cp.events[i]=e;
   }
   if(o!=StringLen(payload)) return false;
   return CT_SystemCheckpointValidate(cp);
}
#endif
