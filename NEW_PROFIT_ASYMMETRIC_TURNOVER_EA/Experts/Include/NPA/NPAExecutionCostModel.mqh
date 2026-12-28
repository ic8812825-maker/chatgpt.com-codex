#ifndef NPA_EXECUTION_COST_MODEL_MQH
#define NPA_EXECUTION_COST_MODEL_MQH

// Режим округления комиссии задаётся явно: правила брокера не угадываются.
enum NPACommissionRoundingMode
{
   NPA_COMMISSION_ROUND_NONE = 0,
   NPA_COMMISSION_ROUND_NEAREST = 1,
   NPA_COMMISSION_ROUND_UP = 2,
   NPA_COMMISSION_ROUND_DOWN = 3
};

// Все значения — пользовательские допущения в валюте счёта.
// close_commission_per_lot — ставка за 1.0 лота на одну операцию закрытия.
// minimum_close_commission_per_order — минимум для одной операции закрытия.
// rounding_step — шаг округления денежной суммы; 0 только при ROUND_NONE.
struct NPAExecutionCostAssumptions
{
   double close_commission_per_lot;
   double minimum_close_commission_per_order;
   double commission_rounding_step;
   NPACommissionRoundingMode commission_rounding_mode;
   double adverse_slippage_points;
   double additional_liquidation_spread_points;
};

void NPAResetExecutionCostAssumptions(NPAExecutionCostAssumptions &assumptions)
{
   assumptions.close_commission_per_lot = 0.0;
   assumptions.minimum_close_commission_per_order = 0.0;
   assumptions.commission_rounding_step = 0.0;
   assumptions.commission_rounding_mode = NPA_COMMISSION_ROUND_NONE;
   assumptions.adverse_slippage_points = 0.0;
   assumptions.additional_liquidation_spread_points = 0.0;
}

bool NPAValidateExecutionCostAssumptions(
   const NPAExecutionCostAssumptions &assumptions)
{
   if(!MathIsValidNumber(assumptions.close_commission_per_lot) ||
      !MathIsValidNumber(assumptions.minimum_close_commission_per_order) ||
      !MathIsValidNumber(assumptions.commission_rounding_step) ||
      !MathIsValidNumber(assumptions.adverse_slippage_points) ||
      !MathIsValidNumber(assumptions.additional_liquidation_spread_points) ||
      assumptions.close_commission_per_lot < 0.0 ||
      assumptions.minimum_close_commission_per_order < 0.0 ||
      assumptions.commission_rounding_step < 0.0 ||
      assumptions.adverse_slippage_points < 0.0 ||
      assumptions.additional_liquidation_spread_points < 0.0 ||
      assumptions.commission_rounding_mode < NPA_COMMISSION_ROUND_NONE ||
      assumptions.commission_rounding_mode > NPA_COMMISSION_ROUND_DOWN)
      return false;

   if(assumptions.commission_rounding_mode == NPA_COMMISSION_ROUND_NONE)
      return (assumptions.commission_rounding_step == 0.0);

   return (assumptions.commission_rounding_step > 0.0);
}

// Оценка комиссии одной операции закрытия, а не одного fill.
// Несколько fills одной заявки агрегируются в один volume; отдельные
// заявки/закрытия оцениваются отдельными вызовами функции.
bool NPAEstimateCloseCommission(
   const double volume,
   const NPAExecutionCostAssumptions &assumptions,
   double &commission)
{
   commission = 0.0;
   if(!MathIsValidNumber(volume) || volume <= 0.0 ||
      !NPAValidateExecutionCostAssumptions(assumptions))
      return false;

   const double linear_amount = volume * assumptions.close_commission_per_lot;
   double amount = MathMax(linear_amount,
                           assumptions.minimum_close_commission_per_order);
   if(!MathIsValidNumber(amount) || amount < 0.0)
      return false;

   if(assumptions.commission_rounding_mode != NPA_COMMISSION_ROUND_NONE)
   {
      const double step = assumptions.commission_rounding_step;
      const double units = amount / step;
      if(!MathIsValidNumber(units))
         return false;

      if(assumptions.commission_rounding_mode == NPA_COMMISSION_ROUND_NEAREST)
         amount = MathRound(units) * step;
      else if(assumptions.commission_rounding_mode == NPA_COMMISSION_ROUND_UP)
         amount = MathCeil(units - 0.0000000001) * step;
      else if(assumptions.commission_rounding_mode == NPA_COMMISSION_ROUND_DOWN)
         amount = MathFloor(units + 0.0000000001) * step;

      // Округление вниз не должно нарушать заданный минимум комиссии.
      amount = MathMax(amount,
                       assumptions.minimum_close_commission_per_order);
   }

   if(!MathIsValidNumber(amount) || amount < 0.0)
      return false;
   commission = amount;
   return true;
}

#endif // NPA_EXECUTION_COST_MODEL_MQH
