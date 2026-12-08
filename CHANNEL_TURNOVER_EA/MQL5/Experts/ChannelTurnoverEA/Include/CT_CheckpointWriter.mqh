#ifndef CHANNEL_TURNOVER_CT_CHECKPOINT_WRITER_MQH
#define CHANNEL_TURNOVER_CT_CHECKPOINT_WRITER_MQH
#include "CT_CheckpointLoader.mqh"

bool g_ct_checkpoint_writer_busy=false;

bool CT_CheckpointWrite(CT_SystemCheckpoint &candidate,string &reason)
{
   reason="";
   if(g_ct_checkpoint_writer_busy)
   { reason="Checkpoint writer is already active."; return false; }
   g_ct_checkpoint_writer_busy=true;

   if(candidate.checkpoint_id=="")
      candidate.checkpoint_id=StringFormat("%I64d-%I64d-%I64u",AccountInfoInteger(ACCOUNT_LOGIN),(long)TimeLocal(),candidate.sequence);
   if(!CT_SystemCheckpointValidate(candidate))
   { reason="Candidate SystemCheckpoint failed validation."; g_ct_checkpoint_writer_busy=false; return false; }

   CT_SystemCheckpoint previous;
   int previous_slot=0;
   int existing=CT_CheckpointFindLatest(candidate.symbol,candidate.magic,previous,previous_slot);
   if(existing<0)
   { reason="Existing checkpoint storage is corrupt or ambiguous; refusing to overwrite either generation."; g_ct_checkpoint_writer_busy=false; return false; }

   int target_slot=1;
   if(existing==1)
   {
      if(previous.sequence==(ulong)-1 || previous.generation==2147483647)
      { reason="Checkpoint sequence/generation exhausted."; g_ct_checkpoint_writer_busy=false; return false; }
      candidate.sequence=previous.sequence+1;
      candidate.generation=previous.generation+1;
      target_slot=(previous_slot==1 ? 2 : 1);
   }
   else
   {
      candidate.sequence=1;
      candidate.generation=0;
      target_slot=1;
   }
   if(candidate.checkpoint_id=="")
      candidate.checkpoint_id=StringFormat("%I64d-%I64d-%I64u",
         AccountInfoInteger(ACCOUNT_LOGIN),(long)TimeLocal(),candidate.sequence);
   candidate.checkpoint_id=StringFormat("%I64d-%I64d-%I64u-%I64u",
      AccountInfoInteger(ACCOUNT_LOGIN),(long)TimeLocal(),GetTickCount64(),candidate.sequence);
   if(!CT_SystemCheckpointValidate(candidate))
   { reason="Candidate failed validation after assigning generation metadata."; g_ct_checkpoint_writer_busy=false; return false; }

   string payload;
   uint checksum;
   if(!CT_CheckpointSerialize(candidate,payload,checksum))
   { reason="Checkpoint serialization failed."; g_ct_checkpoint_writer_busy=false; return false; }

   string id_hex=CT_CP_HexEncode(candidate.checkpoint_id);
   string data_header=StringFormat("CTCPFILE|1|%d|%I64u|%s|%d|%u\n",
      candidate.generation,candidate.sequence,id_hex,StringLen(payload),checksum);
   string data_file=CT_CP_DataFile(candidate.symbol,candidate.magic,target_slot);
   string commit_file=CT_CP_CommitFile(candidate.symbol,candidate.magic,target_slot);
   if(!CT_CP_WriteBytes(data_file,data_header+payload))
   { reason="Candidate payload write/flush failed; previous committed slot retained."; g_ct_checkpoint_writer_busy=false; return false; }

   CT_SystemCheckpoint readback;
   if(!CT_CP_ReadPayload(data_file,candidate.generation,candidate.sequence,
                         candidate.checkpoint_id,StringLen(payload),checksum,readback))
   { reason="Candidate payload read-back/deserialization/validation failed."; g_ct_checkpoint_writer_busy=false; return false; }

   string commit_body=StringFormat("CTCOMMIT|1|%d|%I64u|%s|%d|%u",
      candidate.generation,candidate.sequence,id_hex,StringLen(payload),checksum);
   string commit_record=commit_body+"|"+StringFormat("%u",CT_CP_CommitHash(commit_body));
   if(!CT_CP_WriteBytes(commit_file,commit_record))
   { reason="Commit evidence write/flush failed; candidate remains uncommitted."; g_ct_checkpoint_writer_busy=false; return false; }

   int rg,rsz; ulong rseq; string rid; uint rsum;
   if(!CT_CP_ReadCommit(commit_file,rg,rseq,rid,rsz,rsum) ||
      rg!=candidate.generation || rseq!=candidate.sequence ||
      rid!=candidate.checkpoint_id || rsz!=StringLen(payload) || rsum!=checksum)
   { reason="Commit evidence read-back failed; candidate is not confirmed."; g_ct_checkpoint_writer_busy=false; return false; }

   CT_SystemCheckpoint confirmed;
   if(!CT_CheckpointReadCommittedSlot(candidate.symbol,candidate.magic,target_slot,confirmed) ||
      confirmed.checkpoint_id!=candidate.checkpoint_id ||
      confirmed.sequence!=candidate.sequence)
   { reason="Full committed generation verification failed."; g_ct_checkpoint_writer_busy=false; return false; }

   reason=StringFormat("Committed and read-back verified generation %d sequence %I64u in slot %d.",
                       candidate.generation,candidate.sequence,target_slot);
   g_ct_checkpoint_writer_busy=false;
   return true;
}
#endif
