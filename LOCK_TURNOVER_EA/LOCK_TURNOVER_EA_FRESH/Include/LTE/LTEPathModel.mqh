#ifndef LTE_PATH_MODEL_MQH
#define LTE_PATH_MODEL_MQH

// Scenario P/L model for an initial BUY/SELL lock, asymmetric partial closes,
// and one flip position in the direction of the trigger. Calculation only.

struct LTE_PathScenario
{
   double displacement_points;
   double realized_result;
   double floating_result;
   double total_result;
   double net_buy_volume;
   double net_sell_volume;
};

double LTE_PositionMoveResult(const bool is_buy,
                              const double volume,
                              const double move_points,
                              const double buy_profit_per_point,
                              const double buy_loss_per_point,
                              const double sell_profit_per_point,
                              const double sell_loss_per_point)
{
   if(volume <= 0.0 || move_points == 0.0)
      return 0.0;

   if(is_buy)
   {
      if(move_points > 0.0)
         return volume * move_points * buy_profit_per_point;
      return -volume * MathAbs(move_points) * buy_loss_per_point;
   }

   if(move_points < 0.0)
      return volume * MathAbs(move_points) * sell_profit_per_point;
   return -volume * move_points * sell_loss_per_point;
}

bool LTE_EvaluateFlipPathScenario(const double initial_buy_volume,
                                  const double initial_sell_volume,
                                  const double profit_close_volume,
                                  const double loss_close_volume,
                                  const double trigger_points,
                                  const int trigger_direction,
                                  const double flip_volume,
                                  const double displacement_points,
                                  const double buy_profit_per_point,
                                  const double buy_loss_per_point,
                                  const double sell_profit_per_point,
                                  const double sell_loss_per_point,
                                  LTE_PathScenario &scenario,
                                  string &error_message)
{
   scenario.displacement_points = displacement_points;
   scenario.realized_result = 0.0;
   scenario.floating_result = 0.0;
   scenario.total_result = 0.0;
   scenario.net_buy_volume = 0.0;
   scenario.net_sell_volume = 0.0;
   error_message = "";

   if(trigger_direction != 1 && trigger_direction != -1)
   {
      error_message = "Trigger direction must be +1 (up) or -1 (down).";
      return false;
   }

   if(!MathIsValidNumber(initial_buy_volume) ||
      !MathIsValidNumber(initial_sell_volume) ||
      !MathIsValidNumber(profit_close_volume) ||
      !MathIsValidNumber(loss_close_volume) ||
      !MathIsValidNumber(trigger_points) ||
      !MathIsValidNumber(flip_volume) ||
      !MathIsValidNumber(displacement_points) ||
      !MathIsValidNumber(buy_profit_per_point) ||
      !MathIsValidNumber(buy_loss_per_point) ||
      !MathIsValidNumber(sell_profit_per_point) ||
      !MathIsValidNumber(sell_loss_per_point) ||
      initial_buy_volume <= 0.0 || initial_sell_volume <= 0.0 ||
      profit_close_volume < 0.0 || loss_close_volume < 0.0 ||
      profit_close_volume >= initial_buy_volume ||
      loss_close_volume >= initial_sell_volume ||
      trigger_points <= 0.0 || flip_volume < 0.0 ||
      buy_profit_per_point <= 0.0 || buy_loss_per_point <= 0.0 ||
      sell_profit_per_point <= 0.0 || sell_loss_per_point <= 0.0)
   {
      error_message = "Invalid path-model inputs or partial-close volumes.";
      return false;
   }

   double remaining_buy = initial_buy_volume;
   double remaining_sell = initial_sell_volume;

   if(trigger_direction > 0)
   {
      // Upward trigger: close part of profitable BUY and losing SELL.
      remaining_buy -= profit_close_volume;
      remaining_sell -= loss_close_volume;
      scenario.realized_result =
         LTE_PositionMoveResult(true, profit_close_volume, trigger_points,
                                buy_profit_per_point, buy_loss_per_point,
                                sell_profit_per_point, sell_loss_per_point) +
         LTE_PositionMoveResult(false, loss_close_volume, trigger_points,
                                buy_profit_per_point, buy_loss_per_point,
                                sell_profit_per_point, sell_loss_per_point);
      scenario.net_buy_volume = remaining_buy + flip_volume;
      scenario.net_sell_volume = remaining_sell;
   }
   else
   {
      // Downward trigger: close part of profitable SELL and losing BUY.
      remaining_sell -= profit_close_volume;
      remaining_buy -= loss_close_volume;
      scenario.realized_result =
         LTE_PositionMoveResult(false, profit_close_volume, -trigger_points,
                                buy_profit_per_point, buy_loss_per_point,
                                sell_profit_per_point, sell_loss_per_point) +
         LTE_PositionMoveResult(true, loss_close_volume, -trigger_points,
                                buy_profit_per_point, buy_loss_per_point,
                                sell_profit_per_point, sell_loss_per_point);
      scenario.net_buy_volume = remaining_buy;
      scenario.net_sell_volume = remaining_sell + flip_volume;
   }

   scenario.floating_result =
      LTE_PositionMoveResult(true, remaining_buy, displacement_points,
                             buy_profit_per_point, buy_loss_per_point,
                             sell_profit_per_point, sell_loss_per_point) +
      LTE_PositionMoveResult(false, remaining_sell, displacement_points,
                             buy_profit_per_point, buy_loss_per_point,
                             sell_profit_per_point, sell_loss_per_point);

   double flip_entry_displacement = trigger_direction * trigger_points;
   double flip_move = displacement_points - flip_entry_displacement;
   bool flip_is_buy = (trigger_direction > 0);
   scenario.floating_result +=
      LTE_PositionMoveResult(flip_is_buy, flip_volume, flip_move,
                             buy_profit_per_point, buy_loss_per_point,
                             sell_profit_per_point, sell_loss_per_point);

   scenario.total_result = scenario.realized_result +
                           scenario.floating_result;
   if(!MathIsValidNumber(scenario.total_result))
   {
      error_message = "Path-model result is not finite.";
      return false;
   }

   return true;
}


bool LTE_CalculateReturnBreakEvenFlip(const double profit_close_volume,
                                      const double loss_close_volume,
                                      const double trigger_points,
                                      const int trigger_direction,
                                      const double buy_profit_per_point,
                                      const double buy_loss_per_point,
                                      const double sell_profit_per_point,
                                      const double sell_loss_per_point,
                                      double &realized_close_result,
                                      double &break_even_flip_volume,
                                      string &error_message)
{
   realized_close_result = 0.0;
   break_even_flip_volume = 0.0;
   error_message = "";

   if((trigger_direction != 1 && trigger_direction != -1) ||
      !MathIsValidNumber(profit_close_volume) ||
      !MathIsValidNumber(loss_close_volume) ||
      !MathIsValidNumber(trigger_points) ||
      profit_close_volume <= 0.0 || loss_close_volume <= 0.0 ||
      trigger_points <= 0.0 ||
      buy_profit_per_point <= 0.0 || buy_loss_per_point <= 0.0 ||
      sell_profit_per_point <= 0.0 || sell_loss_per_point <= 0.0)
   {
      error_message = "Invalid inputs for directional break-even flip calculation.";
      return false;
   }

   if(trigger_direction > 0)
   {
      realized_close_result =
         profit_close_volume * trigger_points * buy_profit_per_point -
         loss_close_volume * trigger_points * sell_loss_per_point;
      break_even_flip_volume =
         realized_close_result / (trigger_points * buy_loss_per_point);
   }
   else
   {
      realized_close_result =
         profit_close_volume * trigger_points * sell_profit_per_point -
         loss_close_volume * trigger_points * buy_loss_per_point;
      break_even_flip_volume =
         realized_close_result / (trigger_points * sell_loss_per_point);
   }

   if(!MathIsValidNumber(realized_close_result) ||
      !MathIsValidNumber(break_even_flip_volume) ||
      realized_close_result <= 0.0 ||
      break_even_flip_volume <= 0.0)
   {
      error_message = "Partial-close realization is not positive; a positive break-even flip volume does not exist.";
      return false;
   }

   return true;
}

#endif // LTE_PATH_MODEL_MQH
