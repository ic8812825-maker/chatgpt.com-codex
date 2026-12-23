#ifndef NPA_BASKET_STATE_ENGINE_MQH
#define NPA_BASKET_STATE_ENGINE_MQH

#include "NPAPositionBook.mqh"
#include "NPAGenerationManager.mqh"

struct NPAGenerationState
{
   long   generation_id;
   int    position_count;
   int    buy_count;
   int    sell_count;
   double buy_volume;
   double sell_volume;
   double net_volume;
   double realized_net_open_positions;
   double floating_profit;
   double floating_swap;
   double lifecycle_net_open_positions;
};

struct NPABasketState
{
   datetime snapshot_time;
   string   symbol;
   ulong    magic;
   int      open_positions;
   int      open_generations;
   int      buy_positions;
   int      sell_positions;
   double   buy_volume;
   double   sell_volume;
   double   net_volume;
   double   gross_volume;
   double   realized_net_history;
   datetime history_window_from;
   datetime history_window_to;
   bool     history_selection_succeeded;
   bool     history_window_starts_at_zero;
   bool     history_coverage_complete;
   int      positions_opened_before_window;
   double   floating_profit;
   double   floating_swap;
   double   floating_net;
   double   open_position_lifecycle_net;
   double   total_equity_effect;
};

void NPAResetBasketState(NPABasketState &state)
{
   state.snapshot_time = 0;
   state.symbol = "";
   state.magic = 0;
   state.open_positions = 0;
   state.open_generations = 0;
   state.buy_positions = 0;
   state.sell_positions = 0;
   state.buy_volume = 0.0;
   state.sell_volume = 0.0;
   state.net_volume = 0.0;
   state.gross_volume = 0.0;
   state.realized_net_history = 0.0;
   state.history_window_from = 0;
   state.history_window_to = 0;
   state.history_selection_succeeded = false;
   state.history_window_starts_at_zero = false;
   state.history_coverage_complete = false;
   state.positions_opened_before_window = 0;
   state.floating_profit = 0.0;
   state.floating_swap = 0.0;
   state.floating_net = 0.0;
   state.open_position_lifecycle_net = 0.0;
   state.total_equity_effect = 0.0;
}

void NPAResetGenerationStates(NPAGenerationState &states[])
{
   ArrayResize(states, 0);
}

int NPAFindGenerationState(const NPAGenerationState &states[],
                           const long generation_id)
{
   for(int i = 0; i < ArraySize(states); ++i)
   {
      if(states[i].generation_id == generation_id)
         return i;
   }
   return -1;
}

bool NPABuildBasketState(const string symbol,
                         const ulong magic,
                         const NPARealizedLedger &realized_ledger,
                         NPAPositionRecord &positions[],
                         NPABasketState &basket,
                         NPAGenerationState &generations[])
{
   NPAResetBasketState(basket);
   NPAResetGenerationStates(generations);

   basket.snapshot_time = TimeCurrent();
   basket.symbol = symbol;
   basket.magic = magic;
   basket.open_positions = ArraySize(positions);
   basket.realized_net_history = realized_ledger.net;
   basket.history_window_from = realized_ledger.history_window_from;
   basket.history_window_to = realized_ledger.history_window_to;
   basket.history_selection_succeeded = realized_ledger.history_selection_succeeded;
   basket.history_window_starts_at_zero = realized_ledger.history_window_starts_at_zero;
   basket.history_coverage_complete = realized_ledger.history_coverage_complete;
   basket.positions_opened_before_window = realized_ledger.positions_opened_before_window;

   for(int i = 0; i < ArraySize(positions); ++i)
   {
      const long generation_id = positions[i].generation_id;
      if(generation_id <= 0)
         return false; // Не строим сводку с неидентифицированными позициями.

      int generation_index =
         NPAFindGenerationState(generations, generation_id);

      if(generation_index < 0)
      {
         generation_index = ArraySize(generations);
         if(ArrayResize(generations, generation_index + 1) != generation_index + 1)
            return false;

         generations[generation_index].generation_id = generation_id;
         generations[generation_index].position_count = 0;
         generations[generation_index].buy_count = 0;
         generations[generation_index].sell_count = 0;
         generations[generation_index].buy_volume = 0.0;
         generations[generation_index].sell_volume = 0.0;
         generations[generation_index].net_volume = 0.0;
         generations[generation_index].realized_net_open_positions = 0.0;
         generations[generation_index].floating_profit = 0.0;
         generations[generation_index].floating_swap = 0.0;
         generations[generation_index].lifecycle_net_open_positions = 0.0;
      }

      generations[generation_index].position_count++;
      if(positions[i].side == POSITION_TYPE_BUY)
      {
         generations[generation_index].buy_count++;
         generations[generation_index].buy_volume += positions[i].volume;
         basket.buy_positions++;
         basket.buy_volume += positions[i].volume;
      }
      else if(positions[i].side == POSITION_TYPE_SELL)
      {
         generations[generation_index].sell_count++;
         generations[generation_index].sell_volume += positions[i].volume;
         basket.sell_positions++;
         basket.sell_volume += positions[i].volume;
      }

      generations[generation_index].realized_net_open_positions +=
         positions[i].realized_net;
      generations[generation_index].floating_profit +=
         positions[i].floating_profit;
      generations[generation_index].floating_swap +=
         positions[i].floating_swap;
      generations[generation_index].lifecycle_net_open_positions +=
         positions[i].lifecycle_net;

      basket.floating_profit += positions[i].floating_profit;
      basket.floating_swap += positions[i].floating_swap;
      basket.open_position_lifecycle_net += positions[i].lifecycle_net;
   }

   basket.open_generations = ArraySize(generations);
   basket.net_volume = basket.buy_volume - basket.sell_volume;
   basket.gross_volume = basket.buy_volume + basket.sell_volume;
   basket.floating_net = basket.floating_profit + basket.floating_swap;

   // Не складываем realized history и open lifecycle вместе:
   // open lifecycle уже содержит realized часть открытых Position ID.
   // Этот показатель — лишь совокупное влияние выбранной истории и
   // текущего floating по открытым позициям.
   basket.total_equity_effect =
      basket.realized_net_history + basket.floating_profit
      + basket.floating_swap;

   return true;
}

#endif // NPA_BASKET_STATE_ENGINE_MQH
