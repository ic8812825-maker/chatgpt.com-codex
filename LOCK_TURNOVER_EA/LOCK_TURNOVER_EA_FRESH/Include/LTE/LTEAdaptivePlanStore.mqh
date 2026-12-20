#ifndef LTE_ADAPTIVE_PLAN_STORE_MQH
#define LTE_ADAPTIVE_PLAN_STORE_MQH

#include "LTEIdentity.mqh"
#include "LTEOperationJournal.mqh"
#include "LTEAdaptiveLadder.mqh"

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
   if(!identity.valid || symbol!=identity.symbol || stage_count<=0 ||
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
   payload+="PLAN\t1\t"+LTE_OperationJournalIdentityToken(identity)+"\t"+
            symbol+"\t"+plan_id+"\t"+(string)TimeCurrent()+"\t"+
            DoubleToString(lower_price,12)+"\t"+DoubleToString(upper_price,12)+"\t"+
            (string)level_count+"\t"+DoubleToString(estimated_close_cost_per_lot,8)+"\t"+
            DoubleToString(volume_step,8)+"\r\n";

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

#endif // LTE_ADAPTIVE_PLAN_STORE_MQH
