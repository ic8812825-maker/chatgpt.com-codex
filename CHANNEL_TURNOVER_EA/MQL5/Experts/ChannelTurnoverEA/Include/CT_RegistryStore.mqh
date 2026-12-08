#ifndef CHANNEL_TURNOVER_CT_REGISTRY_STORE_MQH
#define CHANNEL_TURNOVER_CT_REGISTRY_STORE_MQH
#include "CT_PositionRegistry.mqh"

// Durable Registry snapshot. Two file slots are used; the active pointer is
// switched only after flush, read-back and validation. FileMove is not claimed
// to be an atomic filesystem transaction. Broker history remains authoritative.
#define CT_REGISTRY_STORE_VERSION 1

uint CT_RegistryStoreHash(const string value)
{
   uint h=2166136261;
   for(int i=0;i<StringLen(value);i++)
      h=(h^(uint)StringGetCharacter(value,i))*16777619;
   return h;
}

string CT_RegistryOwnerToken(const string symbol,const long magic)
{
   string safe=symbol;
   StringReplace(safe,"\\","_");
   StringReplace(safe,"/","_");
   StringReplace(safe,":","_");
   StringReplace(safe,"*","_");
   StringReplace(safe,"?","_");
   StringReplace(safe,"\"","_");
   StringReplace(safe,"<","_");
   StringReplace(safe,">","_");
   StringReplace(safe,"|","_");
   return StringFormat("%I64d_%s",magic,safe);
}

string CT_RegistrySlotFile(const string symbol,const long magic,const int slot)
{
   return StringFormat("CTEA_REG_%s_S%d.dat",CT_RegistryOwnerToken(symbol,magic),slot);
}

string CT_RegistryActiveKey(const string symbol,const long magic)
{
   return StringFormat("CR_%s_ACTIVE",CT_RegistryOwnerToken(symbol,magic));
}

bool CT_RegistryStoreSafeId(const string value)
{
   return (value!="" && StringFind(value,"|")<0 &&
           StringFind(value,"\t")<0 && StringFind(value,"\n")<0 &&
           StringFind(value,"\r")<0);
}

bool CT_RegistryStoreValidate(const CT_LogicalPosition &items[],
                              const CT_RegistryTicketHistory &history[])
{
   for(int i=0;i<ArraySize(items);i++)
   {
      CT_LogicalPosition r;
      r=items[i];
      if(!CT_RegistryStoreSafeId(r.logical_id) || r.cycle_id<0 || r.generation<0 ||
         r.origin_point<1 || r.open_point<1 || !CT_RegistryValidRole(r.role) ||
         r.direction==CT_DIRECTION_NONE || r.position_identifier==0 ||
         !r.identity_confirmed || !MathIsValidNumber(r.initial_volume) ||
         r.initial_volume<=0.0 || !MathIsValidNumber(r.current_volume) ||
         r.current_volume<0.0) return false;
      if(r.active)
      {
         if(r.current_ticket==0 || r.current_volume<=0.0) return false;
      }
      else if(r.current_ticket!=0 || r.current_volume!=0.0) return false;
      for(int j=i+1;j<ArraySize(items);j++)
         if(items[i].logical_id==items[j].logical_id ||
            items[i].position_identifier==items[j].position_identifier) return false;
   }
   for(int i=0;i<ArraySize(history);i++)
   {
      if(!CT_RegistryStoreSafeId(history[i].logical_id) ||
         history[i].position_identifier==0 || history[i].previous_ticket==0 ||
         history[i].current_ticket==0 ||
         history[i].previous_ticket==history[i].current_ticket) return false;
      int owner=CT_RegistryFindByLogicalId(items,history[i].logical_id);
      if(owner<0 || items[owner].position_identifier!=history[i].position_identifier) return false;
      for(int j=i+1;j<ArraySize(history);j++)
         if(history[i].logical_id==history[j].logical_id)
         {
            if(history[i].current_ticket!=history[j].previous_ticket) return false;
            break;
         }
   }
   for(int i=0;i<ArraySize(items);i++)
   {
      ulong last_ticket=0;
      bool has_ticket_history=false;
      for(int j=0;j<ArraySize(history);j++)
         if(history[j].logical_id==items[i].logical_id)
         {
            last_ticket=history[j].current_ticket;
            has_ticket_history=true;
         }
      if(has_ticket_history && items[i].active && items[i].current_ticket!=last_ticket) return false;
   }
   return true;
}

string CT_RegistryStorePositionRow(const CT_LogicalPosition &r)
{
   return StringFormat("P|%s|%d|%d|%d|%d|%d|%d|%.16g|%.16g|%I64u|%I64u|%I64u|%I64u|%I64d|%I64d|%d|%d|%d",
      r.logical_id,r.cycle_id,r.generation,r.origin_point,r.open_point,(int)r.role,
      (int)r.direction,r.initial_volume,r.current_volume,r.position_identifier,
      r.current_ticket,r.origin_order_ticket,r.origin_deal_ticket,(long)r.created_at,
      (long)r.last_reconciled_at,(int)r.survivor,(int)r.active,(int)r.identity_confirmed);
}

string CT_RegistryStoreTicketRow(const CT_RegistryTicketHistory &r)
{
   return StringFormat("T|%s|%I64u|%I64u|%I64u|%I64d",r.logical_id,
      r.position_identifier,r.previous_ticket,r.current_ticket,(long)r.observed_at);
}

bool CT_RegistryStoreParsePosition(const string line,CT_LogicalPosition &r)
{
   string f[];
   if(StringSplit(line,'|',f)!=19 || f[0]!="P") return false;
   r.logical_id=f[1]; r.cycle_id=(int)StringToInteger(f[2]);
   r.generation=(int)StringToInteger(f[3]); r.origin_point=(int)StringToInteger(f[4]);
   r.open_point=(int)StringToInteger(f[5]); r.role=(CT_PositionRole)(int)StringToInteger(f[6]);
   r.direction=(CT_Direction)(int)StringToInteger(f[7]);
   r.initial_volume=StringToDouble(f[8]); r.current_volume=StringToDouble(f[9]);
   r.position_identifier=(ulong)StringToInteger(f[10]); r.current_ticket=(ulong)StringToInteger(f[11]);
   r.origin_order_ticket=(ulong)StringToInteger(f[12]); r.origin_deal_ticket=(ulong)StringToInteger(f[13]);
   r.created_at=(datetime)StringToInteger(f[14]); r.last_reconciled_at=(datetime)StringToInteger(f[15]);
   r.survivor=(StringToInteger(f[16])!=0); r.active=(StringToInteger(f[17])!=0);
   r.identity_confirmed=(StringToInteger(f[18])!=0);
   return true;
}

bool CT_RegistryStoreParseTicket(const string line,CT_RegistryTicketHistory &r)
{
   string f[];
   if(StringSplit(line,'|',f)!=6 || f[0]!="T") return false;
   r.logical_id=f[1]; r.position_identifier=(ulong)StringToInteger(f[2]);
   r.previous_ticket=(ulong)StringToInteger(f[3]); r.current_ticket=(ulong)StringToInteger(f[4]);
   r.observed_at=(datetime)StringToInteger(f[5]);
   return true;
}

bool CT_RegistryStoreReadSlot(const string file_name,CT_LogicalPosition &items[],
                              CT_RegistryTicketHistory &history[])
{
   int h=FileOpen(file_name,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON,0,CP_UTF8);
   if(h==INVALID_HANDLE) return false;
   string header=FileReadString(h),hf[];
   if(StringSplit(header,'|',hf)!=5 || hf[0]!="CTREG" ||
      (int)StringToInteger(hf[1])!=CT_REGISTRY_STORE_VERSION)
   { FileClose(h); return false; }
   int positions=(int)StringToInteger(hf[2]),tickets=(int)StringToInteger(hf[3]);
   uint expected=(uint)StringToInteger(hf[4]);
   if(positions<0 || tickets<0 || positions>10000 || tickets>50000)
   { FileClose(h); return false; }
   ArrayResize(items,0); ArrayResize(history,0);
   string payload="";
   for(int i=0;i<positions+tickets;i++)
   {
      if(FileIsEnding(h)) { FileClose(h); return false; }
      string line=FileReadString(h);
      if(line=="") { FileClose(h); return false; }
      payload+=line+"\n";
      if(i<positions)
      {
         CT_LogicalPosition r;
         if(!CT_RegistryStoreParsePosition(line,r)) { FileClose(h); return false; }
         int n=ArraySize(items); if(ArrayResize(items,n+1)!=n+1) { FileClose(h); return false; }
         items[n]=r;
      }
      else
      {
         CT_RegistryTicketHistory r;
         if(!CT_RegistryStoreParseTicket(line,r)) { FileClose(h); return false; }
         int n=ArraySize(history); if(ArrayResize(history,n+1)!=n+1) { FileClose(h); return false; }
         history[n]=r;
      }
   }
   bool no_extra=FileIsEnding(h);
   FileClose(h);
   if(!no_extra || CT_RegistryStoreHash(payload)!=expected) return false;
   return CT_RegistryStoreValidate(items,history);
}

bool CT_RegistryStoreSave(const string symbol,const long magic,
                          const CT_LogicalPosition &items[],
                          const CT_RegistryTicketHistory &history[])
{
   if(symbol=="" || !CT_RegistryStoreValidate(items,history)) return false;
   string active_key=CT_RegistryActiveKey(symbol,magic);
   string slot1=CT_RegistrySlotFile(symbol,magic,1);
   string slot2=CT_RegistrySlotFile(symbol,magic,2);
   int active=0;
   if(GlobalVariableCheck(active_key)) active=(int)GlobalVariableGet(active_key);
   else if(FileIsExist(slot1,FILE_COMMON) || FileIsExist(slot2,FILE_COMMON)) return false;
   if(active!=0 && active!=1 && active!=2) return false;
   int target=(active==1 ? 2 : 1);
   if(active!=0)
   {
      CT_LogicalPosition probe_items[];
      CT_RegistryTicketHistory probe_history[];
      string active_file=(active==1 ? slot1 : slot2);
      string fallback_file=(active==1 ? slot2 : slot1);
      bool active_valid=CT_RegistryStoreReadSlot(active_file,probe_items,probe_history);
      if(!active_valid)
      {
         if(!CT_RegistryStoreReadSlot(fallback_file,probe_items,probe_history)) return false;
         target=active; // overwrite the damaged slot; preserve the valid fallback until pointer switch
      }
   }
   string target_file=(target==1 ? slot1 : slot2);
   string temp_file=target_file+".tmp";
   string payload="";
   for(int i=0;i<ArraySize(items);i++) payload+=CT_RegistryStorePositionRow(items[i])+"\n";
   for(int i=0;i<ArraySize(history);i++) payload+=CT_RegistryStoreTicketRow(history[i])+"\n";
   string header=StringFormat("CTREG|%d|%d|%d|%u\n",CT_REGISTRY_STORE_VERSION,
      ArraySize(items),ArraySize(history),CT_RegistryStoreHash(payload));
   int h=FileOpen(temp_file,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON,0,CP_UTF8);
   if(h==INVALID_HANDLE) return false;
   uint written=FileWriteString(h,header+payload);
   FileFlush(h); FileClose(h);
   if(written==0) return false;
   CT_LogicalPosition temp_items[];
   CT_RegistryTicketHistory temp_history[];
   if(!CT_RegistryStoreReadSlot(temp_file,temp_items,temp_history)) return false;
   if(ArraySize(temp_items)!=ArraySize(items) || ArraySize(temp_history)!=ArraySize(history)) return false;
   if(!FileMove(temp_file,FILE_COMMON,target_file,FILE_REWRITE|FILE_COMMON)) return false;
   CT_LogicalPosition verify_items[];
   CT_RegistryTicketHistory verify_history[];
   if(!CT_RegistryStoreReadSlot(target_file,verify_items,verify_history)) return false;
   if(ArraySize(verify_items)!=ArraySize(items) || ArraySize(verify_history)!=ArraySize(history)) return false;
   if(GlobalVariableSet(active_key,(double)target)<=0) return false;
   GlobalVariablesFlush();
   return true;
}

bool CT_RegistryStoreLoad(const string symbol,const long magic,
                         CT_LogicalPosition &items[],
                         CT_RegistryTicketHistory &history[])
{
   if(symbol=="") return false;
   string active_key=CT_RegistryActiveKey(symbol,magic);
   string slot1=CT_RegistrySlotFile(symbol,magic,1);
   string slot2=CT_RegistrySlotFile(symbol,magic,2);
   bool exists1=FileIsExist(slot1,FILE_COMMON),exists2=FileIsExist(slot2,FILE_COMMON);
   if(!GlobalVariableCheck(active_key))
   {
      ArrayResize(items,0); ArrayResize(history,0);
      return (!exists1 && !exists2);
   }
   int active=(int)GlobalVariableGet(active_key);
   if(active!=1 && active!=2) return false;
   string primary=(active==1 ? slot1 : slot2);
   string fallback=(active==1 ? slot2 : slot1);
   if(CT_RegistryStoreReadSlot(primary,items,history)) return true;
   if(CT_RegistryStoreReadSlot(fallback,items,history)) return true;
   ArrayResize(items,0); ArrayResize(history,0);
   return false;
}
#endif
