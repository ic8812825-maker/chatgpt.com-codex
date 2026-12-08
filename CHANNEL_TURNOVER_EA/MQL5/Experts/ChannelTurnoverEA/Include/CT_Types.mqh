#ifndef CHANNEL_TURNOVER_CT_TYPES_MQH
#define CHANNEL_TURNOVER_CT_TYPES_MQH
// Domain-only declarations. No trade operations.
enum CT_Direction { CT_DIRECTION_SELL=-1, CT_DIRECTION_NONE=0, CT_DIRECTION_BUY=1 };
enum CT_PositionRole { CT_ROLE_UNASSIGNED=0, CT_ROLE_INITIAL_BUY, CT_ROLE_INITIAL_SELL, CT_ROLE_OLD_MAIN,
 CT_ROLE_NEW_MAIN, CT_ROLE_NEW_SMALL, CT_ROLE_FAR_BIG_TO_CLOSE, CT_ROLE_NEAR_SMALL_TO_CLOSE, CT_ROLE_SURVIVOR };
enum CT_Branch { CT_BRANCH_UNSELECTED=0, CT_BRANCH_CONTINUATION, CT_BRANCH_REVERSAL };
enum CT_PendingKind { CT_PENDING_NONE=0, CT_PENDING_STOP, CT_PENDING_LIMIT };
enum CT_State {
 CT_STATE_IDLE=0, CT_STATE_T1_STARTUP_PENDING, CT_STATE_T1_READY, CT_STATE_T2_BRANCH_TRIGGERED,
 CT_STATE_T2_RESOLUTION, CT_STATE_T2_READY, CT_STATE_T3_PENDING, CT_STATE_T3_EXECUTING,
 CT_STATE_T3_THREE_OPEN, CT_STATE_NEXT_POINT_PENDING, CT_STATE_POINT_EXECUTING,
 CT_STATE_REBUILD_READY, CT_STATE_VERIFY_BOOK, CT_STATE_REBUILT, CT_STATE_ERROR_RECOVERY,
 CT_STATE_T1_LOCK_PENDING=CT_STATE_T1_STARTUP_PENDING, CT_STATE_T1_LOCKED=CT_STATE_T1_READY,
 CT_STATE_T2_CLASSIFY=CT_STATE_T2_BRANCH_TRIGGERED, CT_STATE_T2_BRANCHES_PENDING=CT_STATE_T2_RESOLUTION,
 CT_STATE_T3_BRANCH_EXECUTING=CT_STATE_T3_EXECUTING
};
enum CT_PlanAction { CT_PLAN_NONE=0, CT_PLAN_OPEN_MARKET, CT_PLAN_PLACE_PENDING, CT_PLAN_CLOSE_POSITION, CT_PLAN_CANCEL_PENDING };
enum CT_ServerEventKind { CT_EVENT_NONE=0, CT_EVENT_ORDER_ADD, CT_EVENT_ORDER_UPDATE, CT_EVENT_ORDER_DELETE, CT_EVENT_DEAL_ADD, CT_EVENT_POSITION };
struct CT_PositionRecord {
 ulong ticket; ulong identifier; string symbol; long magic; CT_Direction direction;
 double volume; double open_price; double profit; double swap; int origin_point; int generation; CT_PositionRole role;
};
struct CT_PendingRecord {
 ulong ticket; string symbol; long magic; CT_Direction direction; CT_PendingKind kind;
 double volume; double price; int target_point; int generation; CT_Branch branch;
};
struct CT_Point { int number; double price; double step_from_previous; CT_Direction direction_from_previous; int generation; };
struct CT_OrderPlan {
 CT_PlanAction action; CT_Direction direction; CT_PendingKind pending_kind; double volume; double price;
 int target_point; CT_Branch branch; CT_PositionRole intended_role; ulong target_ticket; string reason;
};
struct CT_T2Evidence {
 bool branch_selected; bool selected_stop_filled; bool selected_limit_filled;
 bool initial_loser_closed; bool opposite_pair_cancelled; bool initial_survivor_present;
};
struct CT_AccountSnapshot {
 bool valid; bool hedging_account; string symbol; long magic; int positions_total; int pending_total;
 int matching_positions; int matching_pending; int unmanaged_positions; int unmanaged_pending;
 double bid; double ask; double point; double tick_size;
};
struct CT_Ledger {
 double realized_gross; double floating_gross; double costs; double total; int deals_count; bool valid;
};
#endif
