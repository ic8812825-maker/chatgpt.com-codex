#ifndef NPA_SWAP_FORECAST_MQH
#define NPA_SWAP_FORECAST_MQH

// Прогнозные ставки задаются пользователем в валюте счёта
// за 1.0 лота за одну обычную календарную ночь переноса.
struct NPASwapForecastAssumptions
{
   double long_per_lot_per_rollover;
   double short_per_lot_per_rollover;
   int    forecast_calendar_days;
   int    triple_swap_weekday; // 0=воскресенье ... 6=суббота
   double triple_swap_multiplier;
};

void NPAResetSwapForecastAssumptions(NPASwapForecastAssumptions &assumptions)
{
   assumptions.long_per_lot_per_rollover = 0.0;
   assumptions.short_per_lot_per_rollover = 0.0;
   assumptions.forecast_calendar_days = 0;
   assumptions.triple_swap_weekday = 3;
   assumptions.triple_swap_multiplier = 3.0;
}

bool NPAValidateSwapForecastAssumptions(
   const NPASwapForecastAssumptions &assumptions)
{
   if(!MathIsValidNumber(assumptions.long_per_lot_per_rollover) ||
      !MathIsValidNumber(assumptions.short_per_lot_per_rollover) ||
      !MathIsValidNumber(assumptions.triple_swap_multiplier))
      return false;

   if(assumptions.forecast_calendar_days < 0 ||
      assumptions.forecast_calendar_days > 365 ||
      assumptions.triple_swap_weekday < 0 ||
      assumptions.triple_swap_weekday > 6 ||
      assumptions.triple_swap_multiplier < 1.0)
      return false;

   return true;
}

// Считает число обычных rollover-единиц на заданном календарном горизонте.
// День тройного начисления заменяет обычную единицу на multiplier единиц.
bool NPACountSwapRolloverUnits(
   const datetime snapshot_time,
   const NPASwapForecastAssumptions &assumptions,
   double &rollover_units)
{
   rollover_units = 0.0;
   if(!NPAValidateSwapForecastAssumptions(assumptions))
      return false;

   if(assumptions.forecast_calendar_days == 0)
      return true;
   if(snapshot_time <= 0)
      return false;

   MqlDateTime date_parts;
   if(!TimeToStruct(snapshot_time, date_parts))
      return false;

   date_parts.hour = 0;
   date_parts.min = 0;
   date_parts.sec = 0;
   const datetime snapshot_midnight = StructToTime(date_parts);
   if(snapshot_midnight <= 0)
      return false;

   for(int day = 1; day <= assumptions.forecast_calendar_days; ++day)
   {
      const datetime future_date = snapshot_midnight + (datetime)(day * 86400);
      MqlDateTime future_parts;
      if(!TimeToStruct(future_date, future_parts))
         return false;

      // Стандартный FX rollover не начисляется за субботу и воскресенье.
      // Праздники, специальные сессии и индивидуальный календарь брокера
      // этой упрощённой моделью пока не учитываются.
      if(future_parts.day_of_week == 0 || future_parts.day_of_week == 6)
         continue;

      if(future_parts.day_of_week == assumptions.triple_swap_weekday)
         rollover_units += assumptions.triple_swap_multiplier;
      else
         rollover_units += 1.0;
   }

   return true;
}

bool NPACalculateFutureSwap(
   const ENUM_POSITION_TYPE side,
   const double volume,
   const datetime snapshot_time,
   const NPASwapForecastAssumptions &assumptions,
   double &future_swap,
   double &rollover_units)
{
   future_swap = 0.0;
   rollover_units = 0.0;

   if(volume < 0.0 || !MathIsValidNumber(volume))
      return false;
   if(!NPACountSwapRolloverUnits(snapshot_time, assumptions, rollover_units))
      return false;

   double rate = 0.0;
   if(side == POSITION_TYPE_BUY)
      rate = assumptions.long_per_lot_per_rollover;
   else if(side == POSITION_TYPE_SELL)
      rate = assumptions.short_per_lot_per_rollover;
   else
      return false;

   future_swap = rate * volume * rollover_units;
   return MathIsValidNumber(future_swap);
}

#endif // NPA_SWAP_FORECAST_MQH
