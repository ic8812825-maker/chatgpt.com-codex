#ifndef CHANNEL_TURNOVER_CT_CHANNEL_MQH
#define CHANNEL_TURNOVER_CT_CHANNEL_MQH

// Pure geometric helpers. They do not place or modify orders.

bool CT_IsValidChannelStep(const double step)
{
   return (step > 0.0);
}

bool CT_TryCalculateNextPoint(const double current_price,
                              const int direction,
                              const double step,
                              double &next_price)
{
   if(step <= 0.0)
      return false;

   if(direction != -1 && direction != 1)
      return false;

   next_price = current_price + (double)direction * step;
   return true;
}

bool CT_IsEqualAdjacentDistance(const double previous_price,
                                const double current_price,
                                const double expected_step,
                                const double tolerance)
{
   if(expected_step <= 0.0 || tolerance < 0.0)
      return false;

   return (MathAbs(MathAbs(current_price - previous_price) - expected_step) <= tolerance);
}

#endif // CHANNEL_TURNOVER_CT_CHANNEL_MQH
