#ifndef LTE_ADAPTIVE_PLAN_STORE_MQH
#define LTE_ADAPTIVE_PLAN_STORE_MQH

#include "LTEIdentity.mqh"
#include "LTEOperationJournal.mqh"
#include "LTEAdaptiveLadder.mqh"
#include "LTECycleSnapshot.mqh"

// Durable archive of a completed virtual plan. This module never reads the
// archive as an execution instruction and never sends broker requests.

uint LTE_AdaptivePlanChecksum(const string payload)
{
   uint hash=2166136261;
   for(int i=0;i<StringLen(payload);i++)
   {
      hash^=(uint)StringGetCharacter(payload,i);
      hash*=16777619;
   }
   return hash;
}

string LTE_AdaptiveSnapshotFingerprint(const LTE_CycleLadderSnapshot &snapshot)
{
   if(!snapshot.verified || snapshot.position_count<0 ||
      ArraySize(snapshot.positions)<snapshot.position_count ||
      !MathIsValidNumber(snapshot.realized_net))
      return "";

   uint sum_hash=0;
   uint xor_hash=0;
   for(int i=0;i<snapshot.position_count;i++)
   {
      const LTE_LadderPosition position=snapshot.positions[i];
      if(position.position_identifier==0 ||
         !MathIsValidNumber(position.volume) || position.volume<=0.0 ||
         !MathIsValidNumber(position.entry_price) || position.entry_price<=0.0)
         return "";
      string record=(string)position.position_identifier+"|"+
                    (string)(int)position.side+"|"+
                    DoubleToString(position.volume,8)+"|"+
                    DoubleToString(position.entry_price,12)+"|"+
                    DoubleToString(position.accrued_swap,8);
      uint item_hash=LTE_AdaptivePlanChecksum(record);
      sum_hash+=item_hash;
      xor_hash^=item_hash;
   }
   return (string)snapshot.position_count+":"+
          DoubleToString(snapshot.realized_net,8)+":"+
          (string)sum_hash+":"+(string)xor_hash;
}


string LTE_AdaptivePlanFileName(const LTE_CycleIdentity &identity)
{
   string scope=LTE_OperationJournalAccountScope(identity);
   if(scope=="" || !identity.valid)
      return "";
   return "LTE_ADAPTIVE_PLAN_V1_"+scope+"_"+(string)identity.magic+"_"+
          identity.cycle_id+".log";
}

bool LTE_SaveAdaptivePlan(const LTE_CycleIdentity &identity,
                          const string symbol,
                          const double lower_price,
                          const double upper_price,
                          const int level_count,
                          const double estimated_close_cost_per_lot,
                          const double volume_step,
                          const double spread_price,
                          const string snapshot_fingerprint,
                          const double &stage_triggers[],
                          const double &scenario_prices[],
                          const double &close_volumes[],
                          const int &close_offsets[],
                          const int &position_counts[],
                          const double &flip_volumes[],
                          const LTE_LadderStageScore &scores[],
                          const LTE_LadderSelection &selections[],
                          const int stage_count,
                          string &error_message)
{
   error_message="";
   if(!identity.valid || symbol!=identity.symbol || snapshot_fingerprint=="" || stage_count<=0 ||
      level_count!=stage_count+1 ||
      ArraySize(stage_triggers)<stage_count ||
      ArraySize(scenario_prices)<stage_count*2 ||
      ArraySize(close_offsets)<stage_count ||
      ArraySize(position_counts)<stage_count ||
      ArraySize(flip_volumes)<stage_count ||
      ArraySize(scores)<stage_count ||
      ArraySize(selections)<stage_count)
   {
      error_message="Adaptive plan arrays or cycle identity are incomplete.";
      return false;
   }

   string filename=LTE_AdaptivePlanFileName(identity);
   if(filename=="")
   {
      error_message="Cannot create account-scoped adaptive-plan filename.";
      return false;
   }

   string lock_name=filename+".lck";
   ResetLastError();
   int lock_handle=FileOpen(lock_name,FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON);
   if(lock_handle==INVALID_HANDLE)
   {
      error_message="Adaptive-plan archive is locked or unavailable. Error="+IntegerToString(GetLastError());
      return false;
   }

   string plan_id=(string)TimeLocal()+"_"+(string)GetTickCount();
   string payload="";
   payload+="PLAN\t3\t"+LTE_OperationJournalIdentityToken(identity)+"\t"+
            symbol+"\t"+plan_id+"\t"+(string)TimeCurrent()+"\t"+
            DoubleToString(lower_price,12)+"\t"+DoubleToString(upper_price,12)+"\t"+
            (string)level_count+"\t"+DoubleToString(estimated_close_cost_per_lot,8)+"\t"+
            DoubleToString(volume_step,8)+"\t"+snapshot_fingerprint+"\t"+
            DoubleToString(spread_price,12)+"\r\n";

   for(int stage=0;stage<stage_count;stage++)
   {
      int offset=close_offsets[stage];
      int count=position_counts[stage];
      if(offset<0 || count<0 || offset>ArraySize(close_volumes) ||
         count>ArraySize(close_volumes)-offset)
      {
         FileClose(lock_handle);
         error_message="Stage close-volume vector points outside the calculated plan.";
         return false;
      }

      string close_vector="";
      for(int p=0;p<count;p++)
      {
         if(p>0) close_vector+=",";
         close_vector+=DoubleToString(close_volumes[offset+p],8);
      }

      payload+="STAGE\t"+(string)(stage+2)+"\t"+
               DoubleToString(stage_triggers[stage],12)+"\t"+
               DoubleToString(scenario_prices[stage*2],12)+"\t"+
               DoubleToString(scenario_prices[stage*2+1],12)+"\t"+
               DoubleToString(flip_volumes[stage],8)+"\t"+
               DoubleToString(scores[stage].profitable_close_volume,8)+"\t"+
               DoubleToString(scores[stage].losing_close_volume,8)+"\t"+
               DoubleToString(scores[stage].realized_close_gross,8)+"\t"+
               DoubleToString(scores[stage].estimated_close_cost,8)+"\t"+
               DoubleToString(scores[stage].realized_close_net,8)+"\t"+
               DoubleToString(scores[stage].reversal_equity,8)+"\t"+
               DoubleToString(scores[stage].continuation_equity,8)+"\t"+
               (string)selections[stage].candidates_examined+"\t"+
               (string)selections[stage].feasible_candidates+"\t"+
               close_vector+"\r\n";
   }

   uint checksum=LTE_AdaptivePlanChecksum(payload);
   string commit="COMMIT\t"+plan_id+"\t"+(string)checksum+"\r\n";

   int handle=FileOpen(filename,FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle==INVALID_HANDLE)
   {
      FileClose(lock_handle);
      error_message="Cannot open adaptive-plan archive. Error="+IntegerToString(GetLastError());
      return false;
   }
   if(!FileSeek(handle,0,SEEK_END))
   {
      FileClose(handle);
      FileClose(lock_handle);
      error_message="Cannot seek adaptive-plan archive to end.";
      return false;
   }

   uint written=FileWriteString(handle,payload+commit);
   FileFlush(handle);
   FileClose(handle);
   FileClose(lock_handle);

   if(written!=StringLen(payload+commit))
   {
      error_message="Adaptive-plan archive write was incomplete.";
      return false;
   }
   return true;
}


bool LTE_LoadLatestAdaptivePlan(const LTE_CycleIdentity &identity,
                                const string symbol,
                                const double expected_lower_price,
                                const double expected_upper_price,
                                const int expected_level_count,
                                const double expected_close_cost_per_lot,
                                const double expected_volume_step,
                                const double expected_spread_price,
                                const string expected_snapshot_fingerprint,
                                string &loaded_plan_id,
                                datetime &loaded_time,
                                int &loaded_stage_count,
                                string &error_message)
{
   loaded_plan_id="";
   loaded_time=0;
   loaded_stage_count=0;
   error_message="";

   string filename=LTE_AdaptivePlanFileName(identity);
   if(filename=="" || !identity.valid || symbol!=identity.symbol)
   {
      error_message="Invalid cycle identity for adaptive-plan restore.";
      return false;
   }

   // Share the same exclusive sidecar lock with the writer so a reader
   // cannot inspect an archive while another instance appends a record.
   string lock_name=filename+".lck";
   ResetLastError();
   int lock_handle=FileOpen(lock_name,FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON);
   if(lock_handle==INVALID_HANDLE)
   {
      error_message="Cannot lock adaptive-plan archive for reading. Error="+IntegerToString(GetLastError());
      return false;
   }

   int handle=FileOpen(filename,FILE_READ|FILE_BIN|FILE_COMMON);
   if(handle==INVALID_HANDLE)
   {
      FileClose(lock_handle);
      error_message="No readable adaptive-plan archive. Error="+IntegerToString(GetLastError());
      return false;
   }

   string raw="";
   while(!FileIsEnding(handle))
   {
      int byte_value=FileReadInteger(handle,CHAR_VALUE);
      if(byte_value<0)
         break;
      raw+=ShortToString((ushort)byte_value);
   }
   FileClose(handle);
   FileClose(lock_handle);

   if(raw=="")
   {
      error_message="Adaptive-plan archive is empty.";
      return false;
   }

   string lines[];
   int line_count=StringSplit(raw,10,lines);
   if(line_count<=0)
   {
      error_message="Adaptive-plan archive has no complete text records.";
      return false;
   }

   string candidate_payload="";
   string candidate_id="";
   int candidate_stages=0;
   bool candidate_header_ok=false;
   string best_id="";
   datetime best_time=0;
   int best_stages=0;
   string expected_token=LTE_OperationJournalIdentityToken(identity);

   for(int i=0;i<line_count;i++)
   {
      string raw_line=lines[i];
      string line=raw_line;
      StringReplace(line,"\r","");
      if(line=="")
         continue;

      string fields[];
      int field_count=StringSplit(line,9,fields);
      if(field_count<=0)
         continue;

      if(fields[0]=="PLAN")
      {
         candidate_payload=raw_line+"\n";
         candidate_id="";
         candidate_stages=0;
         candidate_header_ok=false;
         if(field_count==13 && fields[1]=="3" &&
            fields[2]==expected_token && fields[3]==symbol)
         {
            double lower=StringToDouble(fields[6]);
            double upper=StringToDouble(fields[7]);
            int levels=(int)StringToInteger(fields[8]);
            double close_cost=StringToDouble(fields[9]);
            double volume_step=StringToDouble(fields[10]);
            string snapshot_fingerprint=fields[11];
            double spread_price=StringToDouble(fields[12]);
            bool same_parameters=
               MathAbs(lower-expected_lower_price)<=1e-10 &&
               MathAbs(upper-expected_upper_price)<=1e-10 &&
               levels==expected_level_count &&
               MathAbs(close_cost-expected_close_cost_per_lot)<=1e-8 &&
               MathAbs(volume_step-expected_volume_step)<=1e-8 &&
               snapshot_fingerprint==expected_snapshot_fingerprint &&
               MathAbs(spread_price-expected_spread_price)<=1e-10;
            if(same_parameters)
            {
               candidate_id=fields[4];
               candidate_header_ok=(candidate_id!="");
            }
         }
         continue;
      }

      if(fields[0]=="STAGE")
      {
         if(candidate_payload!="")
         {
            candidate_payload+=raw_line+"\n";
            if(field_count==16)
            {
               int stage_number=(int)StringToInteger(fields[1]);
               if(stage_number==candidate_stages+2)
                  candidate_stages++;
               else
                  candidate_header_ok=false;
            }
            else
               candidate_header_ok=false;
         }
         continue;
      }

      if(fields[0]=="COMMIT")
      {
         if(candidate_payload!="" && field_count==3 &&
            fields[1]==candidate_id && candidate_header_ok)
         {
            uint stored_checksum=(uint)StringToInteger(fields[2]);
            uint actual_checksum=LTE_AdaptivePlanChecksum(candidate_payload);
            if(stored_checksum==actual_checksum &&
               candidate_stages==expected_level_count-1)
            {
               datetime record_time=0;
               // The archive timestamp is stored in the PLAN header.
               string header_fields[];
               string header_line=lines[i-candidate_stages-1];
               StringReplace(header_line,"\r","");
               int header_count=StringSplit(header_line,9,header_fields);
               if(header_count==13)
                  record_time=(datetime)StringToInteger(header_fields[5]);
               if(record_time>=best_time)
               {
                  best_time=record_time;
                  best_id=candidate_id;
                  best_stages=candidate_stages;
               }
            }
         }
         candidate_payload="";
         candidate_id="";
         candidate_stages=0;
         candidate_header_ok=false;
         continue;
      }

      if(candidate_payload!="")
      {
         candidate_payload+=raw_line+"\n";
         candidate_header_ok=false;
      }
   }

   if(best_id=="")
   {
      error_message="No complete matching adaptive-plan record passed identity, parameter, stage-sequence and checksum validation.";
      return false;
   }

   loaded_plan_id=best_id;
   loaded_time=best_time;
   loaded_stage_count=best_stages;
   return true;
}

#endif // LTE_ADAPTIVE_PLAN_STORE_MQH
