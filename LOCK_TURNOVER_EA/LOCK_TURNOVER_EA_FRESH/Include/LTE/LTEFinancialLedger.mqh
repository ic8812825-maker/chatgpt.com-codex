#ifndef LTE_FINANCIAL_LEDGER_MQH
#define LTE_FINANCIAL_LEDGER_MQH

#include "LTEInventory.mqh"

// Deterministic financial aggregation from one inventory snapshot.
// Monetary values are in the account deposit currency as reported by MT5.
// This module does not place or modify trading requests.

struct LTE_FinancialSnapshot
{
   double realized_gross;
   double commission;
   double closed_swap;
   double fee;
   double net_closed_result;
   double floating_gross;
   double floating_swap;
   double net_floating_result;
   double net_equity;
   double peak_net_equity;
   double drawdown_money;
   double max_drawdown_money;
   double drawdown_percent;
   double max_drawdown_percent;
};

void LTE_ResetFinancialSnapshot(LTE_FinancialSnapshot &ledger)
{
   ledger.realized_gross = 0.0;
   ledger.commission = 0.0;
   ledger.closed_swap = 0.0;
   ledger.fee = 0.0;
   ledger.net_closed_result = 0.0;
   ledger.floating_gross = 0.0;
   ledger.floating_swap = 0.0;
   ledger.net_floating_result = 0.0;
   ledger.net_equity = 0.0;
   ledger.peak_net_equity = 0.0;
   ledger.drawdown_money = 0.0;
   ledger.max_drawdown_money = 0.0;
   ledger.drawdown_percent = 0.0;
   ledger.max_drawdown_percent = 0.0;
}

bool LTE_CalculateFinancialSnapshot(
   const LTE_InventorySnapshot &inventory,
   const double previous_peak_net_equity,
   const double previous_max_drawdown_money,
   const double previous_max_drawdown_percent,
   LTE_FinancialSnapshot &ledger,
   string &error_message)
{
   LTE_ResetFinancialSnapshot(ledger);
   error_message = "";

   if(!inventory.history_loaded)
   {
      error_message = "Cannot calculate cycle ledger: deal history is not confirmed as loaded.";
      return false;
   }

   if(previous_max_drawdown_money < 0.0 ||
      previous_max_drawdown_percent < 0.0)
   {
      error_message = "Previous maximum drawdown values cannot be negative.";
      return false;
   }

   ledger.realized_gross = inventory.realized_gross;
   ledger.commission = inventory.commission;
   ledger.closed_swap = inventory.swap;
   ledger.fee = inventory.fee;

   // Commission, swap and fee are signed platform values. Add them exactly
   // as reported; do not subtract a negative expense a second time.
   ledger.net_closed_result =
      ledger.realized_gross +
      ledger.commission +
      ledger.closed_swap +
      ledger.fee;

   ledger.floating_gross = inventory.floating_profit;
   ledger.floating_swap = inventory.floating_swap;
   ledger.net_floating_result =
      ledger.floating_gross + ledger.floating_swap;

   ledger.net_equity =
      ledger.net_closed_result + ledger.net_floating_result;

   ledger.peak_net_equity =
      MathMax(previous_peak_net_equity, ledger.net_equity);

   ledger.drawdown_money =
      MathMax(0.0, ledger.peak_net_equity - ledger.net_equity);

   ledger.max_drawdown_money =
      MathMax(previous_max_drawdown_money, ledger.drawdown_money);

   if(ledger.peak_net_equity > 0.0)
      ledger.drawdown_percent =
         100.0 * ledger.drawdown_money / ledger.peak_net_equity;
   else
      ledger.drawdown_percent = 0.0;

   ledger.max_drawdown_percent =
      MathMax(previous_max_drawdown_percent, ledger.drawdown_percent);

   return true;
}

#endif // LTE_FINANCIAL_LEDGER_MQH
