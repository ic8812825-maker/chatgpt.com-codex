#ifndef CHANNEL_TURNOVER_CT_CHECKPOINT_LOADER_MQH
#define CHANNEL_TURNOVER_CT_CHECKPOINT_LOADER_MQH
#include "CT_CheckpointSerializer.mqh"

enum CT_CheckpointLoadStatus
{
   CT_CP_LOAD_ERROR=-1,
   CT_CP_LOAD_NOT_FOUND=0,
   CT_CP_LOAD_OK=1,
   CT_CP_LOAD_RECOVERY_REQUIRED=2
};

string CT_CP_OwnerToken(const string symbol,const long magic)
{
   string s=symbol;
   StringReplace(s,"\\","_"); StringReplace(s,"/","_");
   StringReplace(s,":","_"); StringReplace(s,"*","_");
   StringReplace(s,"?","_"); StringReplace(s,"\"","_");
   StringReplace(s,"<","_"); StringReplace(s,">","_");
   StringReplace(s,"|","_");
   return StringFormat("%I64d_%s",magic,s);
}
string CT_CP_DataFile(const string symbol,const long magic,const int slot)
{ return StringFormat("CTEA_SYS_%s_S%d.dat",CT_CP_OwnerToken(symbol,magic),slot); }
string CT_CP_CommitFile(const string symbol,const long magic,const int slot)
{ return StringFormat("CTEA_SYS_%s_S%d.commit",CT_CP_OwnerToken(symbol,magic),slot); }

bool CT_CP_WriteBytes(const string filename,const string value)
{
   uchar bytes[];
   int n=StringToCharArray(value,bytes,0,WHOLE_ARRAY,CP_UTF8);
   if(n<=0) return false;
   int count=n-1;
   int h=FileOpen(filename,FILE_WRITE|FILE_BIN|FILE_COMMON);
   if(h==INVALID_HANDLE) return false;
   ResetLastError();
   uint written=FileWriteArray(h,bytes,0,count);
   int write_error=GetLastError();
   ResetLastError();
   FileFlush(h);
   int flush_error=GetLastError();
   FileClose(h);
   return (written==(uint)count && write_error==0 && flush_error==0);
}
bool CT_CP_ReadBytes(const string filename,string &value)
{
   int h=FileOpen(filename,FILE_READ|FILE_BIN|FILE_COMMON);
   if(h==INVALID_HANDLE) return false;
   long size=FileSize(h);
   if(size<1 || size>CT_CP_MAX_PAYLOAD_CHARS+2048)
   { FileClose(h); return false; }
   uchar bytes[];
   if(ArrayResize(bytes,(int)size)!=(int)size)
   { FileClose(h); return false; }
   uint read=FileReadArray(h,bytes,0,(uint)size);
   FileClose(h);
   if(read!=(uint)size) return false;
   value=CharArrayToString(bytes,0,(int)size,CP_UTF8);
   return (StringLen(value)==(int)size);
}

uint CT_CP_CommitHash(const string body)
{
   return CT_CP_Checksum(body);
}

bool CT_CP_ReadCommit(const string filename,int &generation,ulong &sequence,
                      string &checkpoint_id,int &payload_size,uint &checksum)
{
   string raw;
   if(!CT_CP_ReadBytes(filename,raw)) return false;
   string f[];
   if(StringSplit(raw,'|',f)!=8 || f[0]!="CTCOMMIT" || f[1]!="1") return false;
   generation=(int)StringToInteger(f[2]);
   long seq=StringToInteger(f[3]);
   if(seq<=0) return false;
   sequence=(ulong)seq;
   if(!CT_CP_HexDecode(f[4],checkpoint_id) || checkpoint_id=="") return false;
   payload_size=(int)StringToInteger(f[5]);
   long sum=StringToInteger(f[6]);
   long commit_sum=StringToInteger(f[7]);
   string body=StringFormat("CTCOMMIT|1|%d|%I64u|%s|%d|%u",generation,sequence,f[4],payload_size,(uint)sum);
   if(generation<0 || sequence!=(ulong)generation+1 ||
      payload_size<1 || payload_size>CT_CP_MAX_PAYLOAD_CHARS ||
      sum<0 || commit_sum<0 || (uint)commit_sum!=CT_CP_CommitHash(body)) return false;
   checksum=(uint)sum;
   return true;
}

bool CT_CP_ReadPayload(const string filename,const int expected_generation,
                       const ulong expected_sequence,const string expected_id,
                       const int expected_size,const uint expected_checksum,
                       CT_SystemCheckpoint &cp)
{
   string raw;
   if(!CT_CP_ReadBytes(filename,raw)) return false;
   int nl=StringFind(raw,"\n");
   if(nl<0) return false;
   string header=StringSubstr(raw,0,nl),f[];
   if(StringSplit(header,'|',f)!=7 || f[0]!="CTCPFILE" || f[1]!="1") return false;
   int generation=(int)StringToInteger(f[2]);
   long seq=StringToInteger(f[3]);
   string id;
   if(!CT_CP_HexDecode(f[4],id)) return false;
   int size=(int)StringToInteger(f[5]);
   long sum=StringToInteger(f[6]);
   string payload=StringSubstr(raw,nl+1);
   if(generation!=expected_generation || seq<=0 ||
      (ulong)seq!=expected_sequence || id!=expected_id ||
      size!=StringLen(payload) || size!=expected_size ||
      sum<0 || (uint)sum!=expected_checksum ||
      CT_CP_Checksum(payload)!=expected_checksum) return false;
   uint actual;
   if(!CT_CheckpointDeserialize(payload,cp,actual) || actual!=expected_checksum)
      return false;
   return (cp.generation==generation && cp.sequence==expected_sequence &&
           cp.checkpoint_id==expected_id);
}

bool CT_CheckpointReadCommittedSlot(const string symbol,const long magic,const int slot,
                                    CT_SystemCheckpoint &cp)
{
   if(slot!=1 && slot!=2) return false;
   string commit_file=CT_CP_CommitFile(symbol,magic,slot);
   string data_file=CT_CP_DataFile(symbol,magic,slot);
   int generation,payload_size;
   ulong sequence;
   string id;
   uint checksum;
   if(!CT_CP_ReadCommit(commit_file,generation,sequence,id,payload_size,checksum))
      return false;
   return CT_CP_ReadPayload(data_file,generation,sequence,id,payload_size,checksum,cp);
}

// Returns -1 if existing storage is ambiguous/corrupt, 0 if no storage exists,
// and 1 if exactly one newest committed generation can be selected.
int CT_CheckpointFindLatest(const string symbol,const long magic,
                            CT_SystemCheckpoint &latest,int &latest_slot)
{
   string d1=CT_CP_DataFile(symbol,magic,1),d2=CT_CP_DataFile(symbol,magic,2);
   string c1=CT_CP_CommitFile(symbol,magic,1),c2=CT_CP_CommitFile(symbol,magic,2);
   bool any=FileIsExist(d1,FILE_COMMON)||FileIsExist(d2,FILE_COMMON)||
            FileIsExist(c1,FILE_COMMON)||FileIsExist(c2,FILE_COMMON);
   CT_SystemCheckpoint a,b;
   bool va=CT_CheckpointReadCommittedSlot(symbol,magic,1,a);
   bool vb=CT_CheckpointReadCommittedSlot(symbol,magic,2,b);
   if(!va && !vb) return (any ? -1 : 0);
   if(va && vb)
   {
      if(a.sequence==b.sequence)
      {
         if(a.checkpoint_id!=b.checkpoint_id) return -1;
         string pa,pb; uint ca,cb;
         if(!CT_CheckpointSerialize(a,pa,ca) || !CT_CheckpointSerialize(b,pb,cb) || ca!=cb) return -1;
         if(!CT_SystemCheckpointCopy(a,latest)) return -1; latest_slot=1; return 1;
      }
      if((a.sequence>b.sequence && a.sequence-b.sequence!=1) ||
         (b.sequence>a.sequence && b.sequence-a.sequence!=1)) return -1;
      if(a.sequence>b.sequence) {if(!CT_SystemCheckpointCopy(a,latest)) return -1;latest_slot=1;}
      else {if(!CT_SystemCheckpointCopy(b,latest)) return -1;latest_slot=2;}
      return 1;
   }
   if(va) {if(!CT_SystemCheckpointCopy(a,latest)) return -1;latest_slot=1;} else {if(!CT_SystemCheckpointCopy(b,latest)) return -1;latest_slot=2;}
   return 1;
}

CT_CheckpointLoadStatus CT_CheckpointLoad(const string symbol,const long magic,
                                           CT_SystemCheckpoint &staged,
                                           string &reason,int &source_slot)
{
   reason=""; source_slot=0;
   int found=CT_CheckpointFindLatest(symbol,magic,staged,source_slot);
   if(found==0) {reason="No SystemCheckpoint generation exists.";return CT_CP_LOAD_NOT_FOUND;}
   if(found<0) {reason="Checkpoint files exist but no unambiguous committed generation validates.";return CT_CP_LOAD_RECOVERY_REQUIRED;}
   if(staged.symbol!=symbol || staged.magic!=magic)
   {reason="Checkpoint owner symbol/magic mismatch.";return CT_CP_LOAD_RECOVERY_REQUIRED;}
   long login=AccountInfoInteger(ACCOUNT_LOGIN);
   string server=AccountInfoString(ACCOUNT_SERVER);
   string company=AccountInfoString(ACCOUNT_COMPANY);
   if(staged.account_login!=login || staged.account_server!=server ||
      staged.account_company!=company)
   {reason="Checkpoint account fingerprint mismatch.";return CT_CP_LOAD_RECOVERY_REQUIRED;}
   reason="One complete committed generation loaded into isolated staging object.";
   return CT_CP_LOAD_OK;
}
#endif
