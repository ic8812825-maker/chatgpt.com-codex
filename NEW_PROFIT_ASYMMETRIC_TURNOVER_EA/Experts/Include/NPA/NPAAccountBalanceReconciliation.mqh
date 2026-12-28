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
   double account_deal_net;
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
   result.account_deal_net = 0.0;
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
   result.account_deal_net = deals.total_net;
   result.balance_delta = current_balance - checkpoint.checkpoint_balance;
   result.residual = result.balance_delta - result.account_deal_net;
   result.unknown_deal_types_absent =
      (deals.unknown_deal_type_count == 0);

   if(!checkpoint.operator_confirmed_history_complete ||
      !result.unknown_deal_types_absent)
   {
      result.status = NPA_BALANCE_RECONCILIATION_INCOMPLETE;
      return true;
   }

   if(MathAbs(result.residual) <= money_tolerance)
      result.status = NPA_BALANCE_RECONCILIATION_BALANCED;
   else
      result.status = NPA_BALANCE_RECONCILIATION_MISMATCH;

   return true;
}

#endif // NPA_ACCOUNT_BALANCE_RECONCILIATION_MQH
