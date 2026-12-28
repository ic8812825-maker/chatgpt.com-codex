#ifndef NPA_ECONOMIC_GENERATION_STATE_ENGINE_MQH
#define NPA_ECONOMIC_GENERATION_STATE_ENGINE_MQH

#include "NPAPositionBook.mqh"

struct NPAEconomicGenerationState
{
   long   strategy_generation_id;
   int    position_count;
   int    buy_count;
   int    sell_count;
   double buy_volume;
   double sell_volume;
   double net_volume;
   double realized_net;
   double floating_profit;
   double floating_swap;
   double lifecycle_net;
};

struct NPAUnassignedPositionState
{
   int    position_count;
   int    buy_count;
   int    sell_count;
   double buy_volume;
   double sell_volume;
   double realized_net;
   double floating_profit;
   double floating_swap;
   double lifecycle_net;
};

void NPAResetUnassignedPositionState(NPAUnassignedPositionState &state)
{
   state.position_count = 0;
   state.buy_count = 0;
   state.sell_count = 0;
   state.buy_volume = 0.0;
   state.sell_volume = 0.0;
   state.realized_net = 0.0;
   state.floating_profit = 0.0;
   state.floating_swap = 0.0;
   state.lifecycle_net = 0.0;
}

int NPAFindEconomicGenerationState(
   const NPAEconomicGenerationState &states[],
   const long generation_id)
{
   for(int i = 0; i < ArraySize(states); ++i)
      if(states[i].strategy_generation_id == generation_id)
         return i;
   return -1;
}

void NPAAccumulateEconomicPosition(
   const NPAPositionRecord &position,
   NPAEconomicGenerationState &state)
{
   state.position_count++;
   if(position.side == POSITION_TYPE_BUY)
   {
      state.buy_count++;
      state.buy_volume += position.volume;
   }
   else if(position.side == POSITION_TYPE_SELL)
   {
      state.sell_count++;
      state.sell_volume += position.volume;
   }
   state.net_volume = state.buy_volume - state.sell_volume;
   state.realized_net += position.realized_net;
   state.floating_profit += position.floating_profit;
   state.floating_swap += position.floating_swap;
   state.lifecycle_net += position.lifecycle_net;
}

void NPAAccumulateUnassignedPosition(
   const NPAPositionRecord &position,
   NPAUnassignedPositionState &state)
{
   state.position_count++;
   if(position.side == POSITION_TYPE_BUY)
   {
      state.buy_count++;
      state.buy_volume += position.volume;
   }
   else if(position.side == POSITION_TYPE_SELL)
   {
      state.sell_count++;
      state.sell_volume += position.volume;
   }
   state.realized_net += position.realized_net;
   state.floating_profit += position.floating_profit;
   state.floating_swap += position.floating_swap;
   state.lifecycle_net += position.lifecycle_net;
}

// Builds an attribution-only projection. It does not create financial
// postings and never adds generation totals to the portfolio totals.
bool NPABuildEconomicGenerationStates(
   const NPAPositionRecord &positions[],
   NPAEconomicGenerationState &states[],
   NPAUnassignedPositionState &unassigned)
{
   ArrayResize(states, 0);
   NPAResetUnassignedPositionState(unassigned);

   for(int i = 0; i < ArraySize(positions); ++i)
   {
      const long generation_id = positions[i].strategy_generation_id;
      if(generation_id <= 0)
      {
         NPAAccumulateUnassignedPosition(positions[i], unassigned);
         continue;
      }

      int index = NPAFindEconomicGenerationState(states, generation_id);
      if(index < 0)
      {
         index = ArraySize(states);
         if(ArrayResize(states, index + 1) != index + 1)
            return false;

         states[index].strategy_generation_id = generation_id;
         states[index].position_count = 0;
         states[index].buy_count = 0;
         states[index].sell_count = 0;
         states[index].buy_volume = 0.0;
         states[index].sell_volume = 0.0;
         states[index].net_volume = 0.0;
         states[index].realized_net = 0.0;
         states[index].floating_profit = 0.0;
         states[index].floating_swap = 0.0;
         states[index].lifecycle_net = 0.0;
      }
      NPAAccumulateEconomicPosition(positions[i], states[index]);
   }
   return true;
}

bool NPAEconomicStatesReconcile(
   const NPAPositionRecord &positions[],
   const NPAEconomicGenerationState &states[],
   const NPAUnassignedPositionState &unassigned,
   const double tolerance)
{
   int count = unassigned.position_count;
   double buy_volume = unassigned.buy_volume;
   double sell_volume = unassigned.sell_volume;
   double realized = unassigned.realized_net;
   double floating_profit = unassigned.floating_profit;
   double floating_swap = unassigned.floating_swap;
   double lifecycle_net = unassigned.lifecycle_net;

   for(int i = 0; i < ArraySize(states); ++i)
   {
      count += states[i].position_count;
      buy_volume += states[i].buy_volume;
      sell_volume += states[i].sell_volume;
      realized += states[i].realized_net;
      floating_profit += states[i].floating_profit;
      floating_swap += states[i].floating_swap;
      lifecycle_net += states[i].lifecycle_net;
   }

   int expected_buy_count = 0;
   int expected_sell_count = 0;
   double expected_buy_volume = 0.0;
   double expected_sell_volume = 0.0;
   double expected_realized = 0.0;
   double expected_floating_profit = 0.0;
   double expected_floating_swap = 0.0;
   double expected_lifecycle_net = 0.0;

   for(int i = 0; i < ArraySize(positions); ++i)
   {
      if(positions[i].side == POSITION_TYPE_BUY)
      {
         expected_buy_count++;
         expected_buy_volume += positions[i].volume;
      }
      else if(positions[i].side == POSITION_TYPE_SELL)
      {
         expected_sell_count++;
         expected_sell_volume += positions[i].volume;
      }
      expected_realized += positions[i].realized_net;
      expected_floating_profit += positions[i].floating_profit;
      expected_floating_swap += positions[i].floating_swap;
      expected_lifecycle_net += positions[i].lifecycle_net;
   }

   if(count != ArraySize(positions) ||
      unassigned.buy_count + unassigned.sell_count +
         (unassigned.position_count - unassigned.buy_count - unassigned.sell_count) < 0)
      return false;

   if(MathAbs(buy_volume - expected_buy_volume) > tolerance ||
      MathAbs(sell_volume - expected_sell_volume) > tolerance ||
      MathAbs(realized - expected_realized) > tolerance ||
      MathAbs(floating_profit - expected_floating_profit) > tolerance ||
      MathAbs(floating_swap - expected_floating_swap) > tolerance ||
      MathAbs(lifecycle_net - expected_lifecycle_net) > tolerance)
      return false;

   if(unassigned.buy_count + unassigned.sell_count > unassigned.position_count ||
      expected_buy_count + expected_sell_count > ArraySize(positions))
      return false;

   return true;
}

#endif // NPA_ECONOMIC_GENERATION_STATE_ENGINE_MQH
