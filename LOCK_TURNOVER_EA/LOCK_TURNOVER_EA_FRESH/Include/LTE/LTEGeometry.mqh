#ifndef LTE_GEOMETRY_MQH
#define LTE_GEOMETRY_MQH

// Analytical model for a BUY/SELL lock followed by asymmetric partial closes
// and one same-direction flip entry. This module is calculation-only:
// it never sends, modifies or closes a trade.

struct LTE_GeometryResult
{
   bool   valid;
   double realized_close_result;
   double remaining_buy_volume;
   double remaining_sell_volume;
   double return_break_even_flip_volume;
   double continuation_profit_per_point;
   double return_result_at_break_even_volume;
   double return_result_at_selected_volume;
   double continuation_result_per_point_at_selected_volume;
};

bool LTE_CalculatePartialFlipGeometry(const double initial_buy_volume,
                                      const double initial_sell_volume,
                                      const double profit_close_volume,
                                      const double loss_close_volume,
                                      const double trigger_points,
                                      const double selected_flip_volume,
                                      const double money_per_point_buy_profit,
                                      const double money_per_point_buy_loss,
                                      const double money_per_point_sell_loss,
                                      LTE_GeometryResult &model,
                                      string &error_message)
{
   model.valid = false;
   model.realized_close_result = 0.0;
   model.remaining_buy_volume = 0.0;
   model.remaining_sell_volume = 0.0;
   model.return_break_even_flip_volume = 0.0;
   model.continuation_profit_per_point = 0.0;
   model.return_result_at_break_even_volume = 0.0;
   model.return_result_at_selected_volume = 0.0;
   model.continuation_result_per_point_at_selected_volume = 0.0;
   error_message = "";

   if(!MathIsValidNumber(initial_buy_volume) ||
      !MathIsValidNumber(initial_sell_volume) ||
      !MathIsValidNumber(profit_close_volume) ||
      !MathIsValidNumber(loss_close_volume) ||
      !MathIsValidNumber(trigger_points) ||
      !MathIsValidNumber(selected_flip_volume) ||
      !MathIsValidNumber(money_per_point_buy_profit) ||
      !MathIsValidNumber(money_per_point_buy_loss) ||
      !MathIsValidNumber(money_per_point_sell_loss) ||
      initial_buy_volume <= 0.0 || initial_sell_volume <= 0.0 ||
      profit_close_volume < 0.0 || loss_close_volume < 0.0 ||
      trigger_points <= 0.0 || selected_flip_volume < 0.0 ||
      money_per_point_buy_profit <= 0.0 ||
      money_per_point_buy_loss <= 0.0 ||
      money_per_point_sell_loss <= 0.0)
   {
      error_message = "Geometry inputs contain invalid, non-finite or non-positive values.";
      return false;
   }

   if(profit_close_volume >= initial_buy_volume ||
      loss_close_volume >= initial_sell_volume)
   {
      error_message = "Partial-close volumes must leave positive residual BUY and SELL volumes.";
      return false;
   }

   model.remaining_buy_volume = initial_buy_volume - profit_close_volume;
   model.remaining_sell_volume = initial_sell_volume - loss_close_volume;

   model.realized_close_result =
      profit_close_volume * trigger_points * money_per_point_buy_profit -
      loss_close_volume * trigger_points * money_per_point_sell_loss;

   double loss_per_flip_lot_at_return =
      trigger_points * money_per_point_buy_loss;
   if(loss_per_flip_lot_at_return <= 0.0)
   {
      error_message = "Cannot calculate return loss per flip lot.";
      return false;
   }

   // A BUY flip is assumed after an upward trigger; its loss on a full
   // retracement is measured with the broker's loss tick value.
   model.return_break_even_flip_volume =
      model.realized_close_result / loss_per_flip_lot_at_return;

   model.return_result_at_break_even_volume =
      model.realized_close_result -
      model.return_break_even_flip_volume * loss_per_flip_lot_at_return;

   // Slope of total P/L for each additional point of upward continuation.
   model.continuation_profit_per_point =
      model.remaining_buy_volume * money_per_point_buy_profit -
      model.remaining_sell_volume * money_per_point_sell_loss;

   model.continuation_result_per_point_at_selected_volume =
      model.continuation_profit_per_point +
      selected_flip_volume * money_per_point_buy_profit;

   model.return_result_at_selected_volume =
      model.realized_close_result -
      selected_flip_volume * loss_per_flip_lot_at_return;

   model.valid = true;
   return true;
}


// Builds the fixed two-price trigger ladder:
// T1/T3/T5/... = lower_price; T2/T4/T6/... = upper_price.
// The continuation scenario is NOT the next alternating trigger. It extends
// one full level gap beyond the current trigger in the direction of arrival.
bool LTE_BuildAlternatingLevelPrices(const double lower_price,
                                     const double upper_price,
                                     const int level_count,
                                     double &level_prices[],
                                     string &error_message)
{
   error_message = "";
   ArrayResize(level_prices, 0);
   if(!MathIsValidNumber(lower_price) ||
      !MathIsValidNumber(upper_price) ||
      lower_price <= 0.0 || upper_price <= lower_price ||
      level_count < 2 || level_count > 50)
   {
      error_message = "Alternating ladder requires 2..50 levels and upper_price > lower_price > 0.";
      return false;
   }

   if(ArrayResize(level_prices, level_count) != level_count)
   {
      error_message = "Cannot allocate alternating level-price array.";
      return false;
   }

   for(int i = 0; i < level_count; i++)
      level_prices[i] = ((i % 2) == 0 ? lower_price : upper_price);

   return true;
}

// Creates the two financial scenarios for T2..Tn.
// At each stage, reversal returns to the preceding alternating trigger.
// Continuation moves one full gap farther in the direction from the previous
// trigger to the current trigger. Example: T1=1.10000, T2=1.13000,
// gap=0.03000 -> T2 reversal=1.10000, continuation=1.16000.
// For T3=1.10000, the mirrored scenarios are 1.13000 and 1.07000.
bool LTE_BuildAlternatingLevelScenarios(const double lower_price,
                                        const double upper_price,
                                        const int level_count,
                                        double &stage_trigger_prices[],
                                        double &stage_step_prices[],
                                        ENUM_POSITION_TYPE &stage_flip_sides[],
                                        string &error_message)
{
   error_message = "";
   ArrayResize(stage_trigger_prices, 0);
   ArrayResize(stage_step_prices, 0);
   ArrayResize(stage_flip_sides, 0);

   double levels[];
   if(!LTE_BuildAlternatingLevelPrices(lower_price, upper_price,
                                       level_count, levels, error_message))
      return false;

   int stage_count = level_count - 1; // T1 establishes the first reference.
   if(ArrayResize(stage_trigger_prices, stage_count) != stage_count ||
      ArrayResize(stage_step_prices, stage_count) != stage_count ||
      ArrayResize(stage_flip_sides, stage_count) != stage_count)
   {
      error_message = "Cannot allocate alternating scenario arrays.";
      ArrayResize(stage_trigger_prices, 0);
      ArrayResize(stage_step_prices, 0);
      ArrayResize(stage_flip_sides, 0);
      return false;
   }

   for(int i = 1; i < level_count; i++)
   {
      double gap = MathAbs(levels[i] - levels[i - 1]);
      if(gap <= 0.0 || !MathIsValidNumber(gap))
      {
         error_message = "Adjacent trigger levels must have a positive finite distance.";
         ArrayResize(stage_trigger_prices, 0);
         ArrayResize(stage_step_prices, 0);
         ArrayResize(stage_flip_sides, 0);
         return false;
      }

      int stage = i - 1;
      stage_trigger_prices[stage] = levels[i];
      stage_step_prices[stage] = gap;
      stage_flip_sides[stage] = (levels[i] > levels[i - 1] ?
                                 POSITION_TYPE_BUY : POSITION_TYPE_SELL);
   }

   return true;
}

#endif // LTE_GEOMETRY_MQH
