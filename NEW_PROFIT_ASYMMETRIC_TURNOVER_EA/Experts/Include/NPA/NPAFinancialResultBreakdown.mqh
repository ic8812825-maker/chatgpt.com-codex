#ifndef NPA_FINANCIAL_RESULT_BREAKDOWN_MQH
#define NPA_FINANCIAL_RESULT_BREAKDOWN_MQH

// Explicit accounting layers. Values are in deposit currency.
// Realized components come from deal history; floating components come from
// the currently open position. Liquidation estimate is an alternative
// valuation of the open remainder, not an amount to add to floating P/L.
struct NPAFinancialResultBreakdown
{
   double realized_profit;
   double realized_commission;
   double realized_swap;
   double realized_fee;
   double realized_net;
   double floating_profit;
   double floating_swap;
   double open_mark_to_market_net;
   double liquidation_execution_profit;
   double future_swap_estimate;
   double estimated_close_commission;
   double liquidation_net_estimate;
};

void NPAResetFinancialResultBreakdown(NPAFinancialResultBreakdown &value)
{
   value.realized_profit = 0.0;
   value.realized_commission = 0.0;
   value.realized_swap = 0.0;
   value.realized_fee = 0.0;
   value.realized_net = 0.0;
   value.floating_profit = 0.0;
   value.floating_swap = 0.0;
   value.open_mark_to_market_net = 0.0;
   value.liquidation_execution_profit = 0.0;
   value.future_swap_estimate = 0.0;
   value.estimated_close_commission = 0.0;
   value.liquidation_net_estimate = 0.0;
}

bool NPAFinalizeFinancialResultBreakdown(NPAFinancialResultBreakdown &value)
{
   if(!MathIsValidNumber(value.realized_profit) ||
      !MathIsValidNumber(value.realized_commission) ||
      !MathIsValidNumber(value.realized_swap) ||
      !MathIsValidNumber(value.realized_fee) ||
      !MathIsValidNumber(value.floating_profit) ||
      !MathIsValidNumber(value.floating_swap) ||
      !MathIsValidNumber(value.liquidation_execution_profit) ||
      !MathIsValidNumber(value.future_swap_estimate) ||
      !MathIsValidNumber(value.estimated_close_commission) ||
      value.estimated_close_commission < 0.0)
      return false;

   value.realized_net = value.realized_profit +
                        value.realized_commission +
                        value.realized_swap + value.realized_fee;
   value.open_mark_to_market_net = value.realized_net +
                                   value.floating_profit +
                                   value.floating_swap;

   // Execution profit already uses the executable liquidation price.
   // Do not add floating_profit here: that would count the same open P/L twice.
   value.liquidation_net_estimate = value.realized_net +
                                    value.liquidation_execution_profit +
                                    value.floating_swap +
                                    value.future_swap_estimate -
                                    value.estimated_close_commission;
   return MathIsValidNumber(value.realized_net) &&
          MathIsValidNumber(value.open_mark_to_market_net) &&
          MathIsValidNumber(value.liquidation_net_estimate);
}

#endif // NPA_FINANCIAL_RESULT_BREAKDOWN_MQH
