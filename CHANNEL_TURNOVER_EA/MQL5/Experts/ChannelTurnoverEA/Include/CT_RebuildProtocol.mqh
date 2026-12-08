#ifndef CHANNEL_TURNOVER_CT_REBUILD_PROTOCOL_MQH
#define CHANNEL_TURNOVER_CT_REBUILD_PROTOCOL_MQH
#include "CT_Types.mqh"

enum CT_RebuildStage {
   CT_REBUILD_IDLE=0, CT_REBUILD_POINT_CONFIRMED, CT_REBUILD_PAIR_VERIFIED,
   CT_REBUILD_CLOSE_FIRST_PENDING, CT_REBUILD_FIRST_CLOSED,
   CT_REBUILD_CLOSE_SECOND_PENDING, CT_REBUILD_SECOND_CLOSED,
   CT_REBUILD_SURVIVOR_VERIFIED, CT_REBUILD_BOOK_VERIFIED,
   CT_REBUILD_COMPLETE, CT_REBUILD_RECOVERY
};

struct CT_RebuildRecord {
   string operation_id;
   int cycle_id;
   int from_generation;
   int to_generation;
   CT_RebuildStage stage;
   string survivor_logical_id;
   string first_close_logical_id;
   string second_close_logical_id;
   bool pair_stop_filled;
   bool pair_limit_filled;
   bool first_close_confirmed;
   bool second_close_confirmed;
   bool survivor_present;
   bool target_book_confirmed;
};

bool CT_RebuildInit(CT_RebuildRecord &r,const string operation_id,const int cycle_id,
                    const int generation,const string survivor_id,
                    const string first_close_id,const string second_close_id)
{
   if(operation_id=="" || cycle_id<0 || generation<0 || survivor_id=="" ||
      first_close_id=="" || second_close_id=="" || survivor_id==first_close_id ||
      survivor_id==second_close_id || first_close_id==second_close_id) return false;
   r.operation_id=operation_id; r.cycle_id=cycle_id; r.from_generation=generation;
   r.to_generation=generation+1; r.stage=CT_REBUILD_IDLE;
   r.survivor_logical_id=survivor_id; r.first_close_logical_id=first_close_id;
   r.second_close_logical_id=second_close_id; r.pair_stop_filled=false;
   r.pair_limit_filled=false; r.first_close_confirmed=false;
   r.second_close_confirmed=false; r.survivor_present=false; r.target_book_confirmed=false;
   return true;
}

bool CT_RebuildConfirmPoint(CT_RebuildRecord &r)
{
   if(r.stage!=CT_REBUILD_IDLE) return false;
   r.stage=CT_REBUILD_POINT_CONFIRMED; return true;
}

bool CT_RebuildConfirmPair(CT_RebuildRecord &r,const bool stop_filled,const bool limit_filled)
{
   if(r.stage!=CT_REBUILD_POINT_CONFIRMED || !stop_filled || !limit_filled) return false;
   r.pair_stop_filled=true; r.pair_limit_filled=true;
   r.stage=CT_REBUILD_PAIR_VERIFIED; return true;
}

bool CT_RebuildRequestFirstClose(CT_RebuildRecord &r)
{
   if(r.stage!=CT_REBUILD_PAIR_VERIFIED) return false;
   r.stage=CT_REBUILD_CLOSE_FIRST_PENDING; return true;
}
bool CT_RebuildConfirmFirstClose(CT_RebuildRecord &r,const bool server_confirms_closed)
{
   if(r.stage!=CT_REBUILD_CLOSE_FIRST_PENDING || !server_confirms_closed) return false;
   r.first_close_confirmed=true; r.stage=CT_REBUILD_FIRST_CLOSED; return true;
}
bool CT_RebuildRequestSecondClose(CT_RebuildRecord &r)
{
   if(r.stage!=CT_REBUILD_FIRST_CLOSED) return false;
   r.stage=CT_REBUILD_CLOSE_SECOND_PENDING; return true;
}
bool CT_RebuildConfirmSecondClose(CT_RebuildRecord &r,const bool server_confirms_closed)
{
   if(r.stage!=CT_REBUILD_CLOSE_SECOND_PENDING || !server_confirms_closed) return false;
   r.second_close_confirmed=true; r.stage=CT_REBUILD_SECOND_CLOSED; return true;
}
bool CT_RebuildConfirmSurvivor(CT_RebuildRecord &r,const bool present)
{
   if(r.stage!=CT_REBUILD_SECOND_CLOSED || !present) return false;
   r.survivor_present=true; r.stage=CT_REBUILD_SURVIVOR_VERIFIED; return true;
}
bool CT_RebuildConfirmTargetBook(CT_RebuildRecord &r,const bool exact_target_book)
{
   if(r.stage!=CT_REBUILD_SURVIVOR_VERIFIED || !exact_target_book) return false;
   r.target_book_confirmed=true; r.stage=CT_REBUILD_BOOK_VERIFIED; return true;
}
bool CT_RebuildComplete(CT_RebuildRecord &r)
{
   if(r.stage!=CT_REBUILD_BOOK_VERIFIED || !r.pair_stop_filled || !r.pair_limit_filled ||
      !r.first_close_confirmed || !r.second_close_confirmed ||
      !r.survivor_present || !r.target_book_confirmed) return false;
   r.stage=CT_REBUILD_COMPLETE; return true;
}
void CT_RebuildForceRecovery(CT_RebuildRecord &r) { r.stage=CT_REBUILD_RECOVERY; }

#endif
