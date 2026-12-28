#ifndef NPA_ACCOUNT_BALANCE_RECONCILIATION_MQH
#define NPA_ACCOUNT_BALANCE_RECONCILIATION_MQH

enum NPAAccountBalanceReconciliationStatus
{
   NPA_BALANCE_RECONCILIATION_DISABLED = 0,
   NPA_BALANCE_RECONCILIATION_INCOMPLETE = 1,
   NPA_BALANCE_RECONCILIATION_MISMATCH = 2,
   NPA_BALANCE_RECONCILIATION_BALANCED = 3
};

struct NPAAccountBalanceCheckpoint
{
   datetime checkpoint_time;
   double   checkpoint_balance;
   double   checkpoint_credit;
   string   deposit_currency;
   bool     operator_confirmed_history_complete;
};

struct NPAAccountBalanceReconciliation
{
   NPAAccountBalanceReconciliationStatus status;
   datetime from_time_exclusive;
   datetime to_time;
   double checkpoint_balance;
   double current_balance;
   double balance_delta;
   double balance_deal_net;
   double balance_residual;
   double checkpoint_credit;
   double current_credit;
   double credit_delta;
   double credit_deal_net;
   double credit_residual;
   double residual;
   double tolerance;
   bool history_classification_ok;
   bool history_completeness_confirmed;
   bool unknown_deal_types_absent;
   bool currency_matches;
};

string NPAAccountBalanceStatusToString(
   const NPAAccountBalanceReconciliationStatus status)
{
   switch(status)
   {
      case NPA_BALANCE_RECONCILIATION_DISABLED: return "DISABLED";
      case NPA_BALANCE_RECONCILIATION_INCOMPLETE: return "INCOMPLETE";
      case NPA_BALANCE_RECONCILIATION_MISMATCH: return "MISMATCH";
      case NPA_BALANCE_RECONCILIATION_BALANCED: return "BALANCED";
   }
   return "UNKNOWN";
}

// The caller must pass a deal classification collected for the interval
// strictly AFTER checkpoint_time. MT5 history APIs do not expose a proof
// that the server returned every historical deal; completeness therefore
// requires an explicit operator attestation and external statement review.
bool NPAReconcileAccountBalance(
   const NPAAccountBalanceCheckpoint &checkpoint,
   const NPAAccountDealClassification &deals,
   const double current_balance,
   const double current_credit,
   const string current_deposit_currency,
   const datetime now,
   const double money_tolerance,
   NPAAccountBalanceReconciliation &result)
{
   result.status = NPA_BALANCE_RECONCILIATION_INCOMPLETE;
   result.from_time_exclusive = checkpoint.checkpoint_time;
   result.to_time = now;
   result.checkpoint_balance = checkpoint.checkpoint_balance;
   result.current_balance = current_balance;
   result.balance_delta = 0.0;
   result.balance_deal_net = 0.0;
   result.balance_residual = 0.0;
   result.checkpoint_credit = checkpoint.checkpoint_credit;
   result.current_credit = current_credit;
   result.credit_delta = 0.0;
   result.credit_deal_net = 0.0;
   result.credit_residual = 0.0;
   result.residual = 0.0;
   result.tolerance = money_tolerance;
   result.history_classification_ok = false;
   result.history_completeness_confirmed =
      checkpoint.operator_confirmed_history_complete;
   result.unknown_deal_types_absent = false;
   result.currency_matches =
      (checkpoint.deposit_currency == current_deposit_currency);

   if(checkpoint.checkpoint_time <= 0 ||
      checkpoint.checkpoint_time >= now ||
      !MathIsValidNumber(checkpoint.checkpoint_balance) ||
      checkpoint.checkpoint_balance < 0.0 ||
      !MathIsValidNumber(current_balance) ||
      current_balance < 0.0 ||
      !MathIsValidNumber(checkpoint.checkpoint_credit) ||
      !MathIsValidNumber(current_credit) ||
      !MathIsValidNumber(money_tolerance) ||
      money_tolerance < 0.0 ||
      checkpoint.deposit_currency == "" ||
      current_deposit_currency == "" ||
      !result.currency_matches)
      return true;

   if(!deals.history_selection_succeeded ||
      deals.from_time <= checkpoint.checkpoint_time ||
      deals.to_time > now)
      return true;

   result.history_classification_ok = true;
   result.balance_deal_net = deals.balance_deal_net;
   result.credit_deal_net = deals.credit_deal_net;
   result.balance_delta = current_balance - checkpoint.checkpoint_balance;
   result.credit_delta = current_credit - checkpoint.checkpoint_credit;
   result.balance_residual = result.balance_delta - result.balance_deal_net;
   result.credit_residual = result.credit_delta - result.credit_deal_net;
   // Legacy aggregate residual is retained for concise overall status.
   result.residual = result.balance_residual + result.credit_residual;
   result.unknown_deal_types_absent =
      (deals.unknown_deal_type_count == 0);

   if(!checkpoint.operator_confirmed_history_complete ||
      !result.unknown_deal_types_absent)
   {
      result.status = NPA_BALANCE_RECONCILIATION_INCOMPLETE;
      return true;
   }

   if(MathAbs(result.balance_residual) <= money_tolerance &&
      MathAbs(result.credit_residual) <= money_tolerance)
      result.status = NPA_BALANCE_RECONCILIATION_BALANCED;
   else
      result.status = NPA_BALANCE_RECONCILIATION_MISMATCH;

   return true;
}

#endif // NPA_ACCOUNT_BALANCE_RECONCILIATION_MQH
