#ifndef NPA_EXECUTION_COST_MODEL_MQH
#define NPA_EXECUTION_COST_MODEL_MQH

// Все значения — пользовательские допущения, не тарифы брокера.
// Комиссия задаётся в валюте счёта на 1.0 лота за одну сторону закрытия.
struct NPAExecutionCostAssumptions
{
   double close_commission_per_lot;
   double adverse_slippage_points;
   double additional_liquidation_spread_points;
};

void NPAResetExecutionCostAssumptions(NPAExecutionCostAssumptions &assumptions)
{
   assumptions.close_commission_per_lot = 0.0;
   assumptions.adverse_slippage_points = 0.0;
   assumptions.additional_liquidation_spread_points = 0.0;
}

bool NPAValidateExecutionCostAssumptions(
   const NPAExecutionCostAssumptions &assumptions)
{
   if(!MathIsValidNumber(assumptions.close_commission_per_lot) ||
      !MathIsValidNumber(assumptions.adverse_slippage_points) ||
      !MathIsValidNumber(assumptions.additional_liquidation_spread_points) ||
      assumptions.close_commission_per_lot < 0.0 ||
      assumptions.adverse_slippage_points < 0.0 ||
      assumptions.additional_liquidation_spread_points < 0.0)
      return false;
   return true;
}

#endif // NPA_EXECUTION_COST_MODEL_MQH
