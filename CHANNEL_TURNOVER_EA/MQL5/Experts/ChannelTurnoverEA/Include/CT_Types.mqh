#ifndef CHANNEL_TURNOVER_CT_TYPES_MQH
#define CHANNEL_TURNOVER_CT_TYPES_MQH

// Domain types only. No trading operations in this header.

enum CT_Direction
{
   CT_DIRECTION_SELL = -1,
   CT_DIRECTION_NONE = 0,
   CT_DIRECTION_BUY  = 1
};

enum CT_PositionRole
{
   CT_ROLE_UNASSIGNED = 0,
   CT_ROLE_OLD_MAIN,
   CT_ROLE_NEW_MAIN,
   CT_ROLE_NEW_SMALL,
   CT_ROLE_FAR_BIG_TO_CLOSE,
   CT_ROLE_NEAR_SMALL_TO_CLOSE,
   CT_ROLE_SURVIVOR
};

enum CT_Branch
{
   CT_BRANCH_UNSELECTED = 0,
   CT_BRANCH_CONTINUATION,
   CT_BRANCH_REVERSAL
};

enum CT_State
{
   CT_STATE_IDLE = 0,
   CT_STATE_T1_LOCK_PENDING,
   CT_STATE_T1_LOCKED,
   CT_STATE_T2_CLASSIFY,
   CT_STATE_T2_BRANCHES_PENDING,
   CT_STATE_T3_BRANCH_EXECUTING,
   CT_STATE_T3_THREE_OPEN,
   CT_STATE_NEXT_POINT_PENDING,
   CT_STATE_POINT_EXECUTING,
   CT_STATE_REBUILT,
   CT_STATE_ERROR_RECOVERY
};

struct CT_PositionRecord
{
   ulong ticket;
   string symbol;
   long magic;
   CT_Direction direction;
   double volume;
   double open_price;
   int origin_point;
   CT_PositionRole role;
};

struct CT_PendingRecord
{
   ulong ticket;
   string symbol;
   long magic;
   CT_Direction direction;
   double volume;
   int target_point;
   CT_Branch branch;
};

struct CT_Point
{
   int number;
   double price;
   double step_from_previous;
   CT_Direction direction_from_previous;
};

#endif // CHANNEL_TURNOVER_CT_TYPES_MQH
