#ifndef NPA_OPERATION_PLANNER_MQH
#define NPA_OPERATION_PLANNER_MQH

#include "NPAPositionBook.mqh"

// Кандидат — только расчётный сценарий. Структура не содержит MqlTradeRequest
// и модуль не вызывает торговые функции.
enum ENUM_NPA_OPERATION_KIND
{
   NPA_OPERATION_NO_ACTION = 0,
   NPA_OPERATION_CLOSE_POSITION = 1
};

struct NPAOperationCandidate
{
   ENUM_NPA_OPERATION_KIND kind;
   ulong  target_ticket;
   ulong  target_position_id;
   ENUM_POSITION_TYPE target_side;
   double requested_close_volume;
   double normalized_close_volume;
   double remaining_position_volume;
   bool   closes_position_completely;

   double closed_estimated_profit;
   double closed_estimated_swap;
   double remaining_floating_profit;
   double remaining_floating_swap;

   double remaining_buy_volume;
   double remaining_sell_volume;
   double remaining_net_volume;
   double remaining_gross_volume;
   int    remaining_position_count;
};

// Возвращает объём, округлённый вниз к брокерскому шагу.
// Полное закрытие распознаётся отдельно, чтобы не оставить технический остаток.
double NPAPlannerNormalizeCloseVolume(const string symbol,
                                      const double position_volume,
                                      const double requested_volume,
                                      bool &close_all)
{
   close_all = false;
   if(position_volume <= 0.0 || requested_volume <= 0.0)
      return 0.0;

   const double min_volume = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   const double max_volume = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   const double step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(min_volume <= 0.0 || max_volume <= 0.0 || step <= 0.0)
      return 0.0;

   if(requested_volume >= position_volume - step * 0.000001)
   {
      close_all = true;
      return position_volume;
   }

   double volume = MathFloor(requested_volume / step + 0.0000001) * step;
   volume = MathMin(volume, max_volume);
   const double remainder = position_volume - volume;

   if(volume < min_volume || remainder < min_volume - step * 0.000001)
      return 0.0;

   return NormalizeDouble(volume, 8);
}

void NPAPlannerResetCandidate(NPAOperationCandidate &candidate)
{
   candidate.kind = NPA_OPERATION_NO_ACTION;
   candidate.target_ticket = 0;
   candidate.target_position_id = 0;
   candidate.target_side = POSITION_TYPE_BUY;
   candidate.requested_close_volume = 0.0;
   candidate.normalized_close_volume = 0.0;
   candidate.remaining_position_volume = 0.0;
   candidate.closes_position_completely = false;
   candidate.closed_estimated_profit = 0.0;
   candidate.closed_estimated_swap = 0.0;
   candidate.remaining_floating_profit = 0.0;
   candidate.remaining_floating_swap = 0.0;
   candidate.remaining_buy_volume = 0.0;
   candidate.remaining_sell_volume = 0.0;
   candidate.remaining_net_volume = 0.0;
   candidate.remaining_gross_volume = 0.0;
   candidate.remaining_position_count = 0;
}

void NPAPlannerBuildNoAction(const NPAPositionRecord &positions[],
                             NPAOperationCandidate &candidate)
{
   NPAPlannerResetCandidate(candidate);

   for(int i = 0; i < ArraySize(positions); ++i)
   {
      candidate.remaining_position_count++;
      if(positions[i].side == POSITION_TYPE_BUY)
         candidate.remaining_buy_volume += positions[i].volume;
      else if(positions[i].side == POSITION_TYPE_SELL)
         candidate.remaining_sell_volume += positions[i].volume;

      candidate.remaining_floating_profit += positions[i].floating_profit;
      candidate.remaining_floating_swap += positions[i].floating_swap;
   }

   candidate.remaining_net_volume =
      candidate.remaining_buy_volume - candidate.remaining_sell_volume;
   candidate.remaining_gross_volume =
      candidate.remaining_buy_volume + candidate.remaining_sell_volume;
}

// Строит сценарий закрытия заданного объёма одной позиции.
// requested_volume=полный объём — сценарий полного закрытия.
// Функция только рассчитывает оценку и не исполняет операцию.
bool NPAPlannerBuildCloseCandidate(const string symbol,
                                   const NPAPositionRecord &positions[],
                                   const int position_index,
                                   const double requested_volume,
                                   NPAOperationCandidate &candidate)
{
   NPAPlannerResetCandidate(candidate);

   if(position_index < 0 || position_index >= ArraySize(positions))
      return false;

   const NPAPositionRecord target = positions[position_index];
   bool close_all = false;
   const double close_volume = NPAPlannerNormalizeCloseVolume(
      symbol, target.volume, requested_volume, close_all);
   if(close_volume <= 0.0)
      return false;

   const double ratio = close_volume / target.volume;
   const double remaining_volume = close_all ? 0.0 : target.volume - close_volume;

   candidate.kind = NPA_OPERATION_CLOSE_POSITION;
   candidate.target_ticket = target.ticket;
   candidate.target_position_id = target.position_id;
   candidate.target_side = target.side;
   candidate.requested_close_volume = requested_volume;
   candidate.normalized_close_volume = close_volume;
   candidate.remaining_position_volume = remaining_volume;
   candidate.closes_position_completely = close_all;

   // Пропорциональная оценка по текущему плавающему результату.
   // Это не гарантия фактической цены исполнения и не включает будущие
   // комиссию, проскальзывание и дополнительный спред.
   candidate.closed_estimated_profit = target.floating_profit * ratio;
   candidate.closed_estimated_swap = target.floating_swap * ratio;

   for(int i = 0; i < ArraySize(positions); ++i)
   {
      const bool is_target = (i == position_index);
      double volume = positions[i].volume;
      double floating_profit = positions[i].floating_profit;
      double floating_swap = positions[i].floating_swap;

      if(is_target)
      {
         volume = remaining_volume;
         floating_profit -= candidate.closed_estimated_profit;
         floating_swap -= candidate.closed_estimated_swap;
      }

      if(volume > 0.000000001)
      {
         candidate.remaining_position_count++;
         if(positions[i].side == POSITION_TYPE_BUY)
            candidate.remaining_buy_volume += volume;
         else if(positions[i].side == POSITION_TYPE_SELL)
            candidate.remaining_sell_volume += volume;
      }

      candidate.remaining_floating_profit += floating_profit;
      candidate.remaining_floating_swap += floating_swap;
   }

   candidate.remaining_net_volume =
      candidate.remaining_buy_volume - candidate.remaining_sell_volume;
   candidate.remaining_gross_volume =
      candidate.remaining_buy_volume + candidate.remaining_sell_volume;
   return true;
}

// Базовый набор сценариев: NO_ACTION и полное закрытие каждой позиции.
// Частичные сценарии добавляются вызывающей стороной через
// NPAPlannerBuildCloseCandidate с конкретным requested_volume.
bool NPAPlannerBuildBaseCandidates(const string symbol,
                                   const NPAPositionRecord &positions[],
                                   NPAOperationCandidate &candidates[])
{
   ArrayResize(candidates, 0);

   NPAOperationCandidate no_action;
   NPAPlannerBuildNoAction(positions, no_action);
   if(ArrayResize(candidates, 1) != 1)
      return false;
   candidates[0] = no_action;

   for(int i = 0; i < ArraySize(positions); ++i)
   {
      NPAOperationCandidate candidate;
      if(!NPAPlannerBuildCloseCandidate(symbol, positions, i,
                                        positions[i].volume, candidate))
         continue;

      const int next = ArraySize(candidates);
      if(ArrayResize(candidates, next + 1) != next + 1)
         return false;
      candidates[next] = candidate;
   }
   return true;
}

string NPAOperationKindToString(const ENUM_NPA_OPERATION_KIND kind)
{
   if(kind == NPA_OPERATION_NO_ACTION)
      return "NO_ACTION";
   if(kind == NPA_OPERATION_CLOSE_POSITION)
      return "CLOSE_POSITION";
   return "UNKNOWN";
}

#endif // NPA_OPERATION_PLANNER_MQH
