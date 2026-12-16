#ifndef LTE_STATE_MACHINE_MQH
#define LTE_STATE_MACHINE_MQH

// Logical state machine only. No trading requests are issued here.

enum LTE_ENGINE_STATE
{
   LTE_ENGINE_IDLE = 0,
   LTE_ENGINE_LOCK_BUILDING,
   LTE_ENGINE_LOCK_ACTIVE,
   LTE_ENGINE_PARTIAL_CLOSE,
   LTE_ENGINE_PARTIAL_VERIFY,
   LTE_ENGINE_FLIP_BUILDING,
   LTE_ENGINE_FLIP_ACTIVE,
   LTE_ENGINE_PROTECTION,
   LTE_ENGINE_TREND_MANAGEMENT,
   LTE_ENGINE_FLAT_WAIT,
   LTE_ENGINE_REENTRY_WAIT,
   LTE_ENGINE_ENTRY_BUILDING,
   LTE_ENGINE_ENTRY_ACTIVE,
   LTE_ENGINE_LOCKED,
   LTE_ENGINE_RECOVERY
};

bool LTE_IsKnownEngineState(const LTE_ENGINE_STATE state)
{
   return (state >= LTE_ENGINE_IDLE && state <= LTE_ENGINE_RECOVERY);
}

bool LTE_IsAllowedStateTransition(const LTE_ENGINE_STATE from_state,
                                  const LTE_ENGINE_STATE to_state)
{
   if(!LTE_IsKnownEngineState(from_state) ||
      !LTE_IsKnownEngineState(to_state) ||
      from_state == to_state)
      return false;

   // Recovery is the universal safe destination for uncertain conditions.
   if(to_state == LTE_ENGINE_RECOVERY)
      return true;

   // Recovery can only leave after an external reconciliation explicitly
   // authorizes a known state. The caller must pass reconciliation_complete.
   if(from_state == LTE_ENGINE_RECOVERY)
      return false;

   switch(from_state)
   {
      case LTE_ENGINE_IDLE:
         return (to_state == LTE_ENGINE_LOCK_BUILDING);

      case LTE_ENGINE_LOCK_BUILDING:
         return (to_state == LTE_ENGINE_LOCK_ACTIVE);

      case LTE_ENGINE_LOCK_ACTIVE:
         return (to_state == LTE_ENGINE_PARTIAL_CLOSE ||
                 to_state == LTE_ENGINE_PROTECTION);

      case LTE_ENGINE_PARTIAL_CLOSE:
         return (to_state == LTE_ENGINE_PARTIAL_VERIFY);

      case LTE_ENGINE_PARTIAL_VERIFY:
         return (to_state == LTE_ENGINE_FLIP_BUILDING ||
                 to_state == LTE_ENGINE_PROTECTION);

      case LTE_ENGINE_FLIP_BUILDING:
         return (to_state == LTE_ENGINE_FLIP_ACTIVE);

      case LTE_ENGINE_FLIP_ACTIVE:
         return (to_state == LTE_ENGINE_PROTECTION ||
                 to_state == LTE_ENGINE_TREND_MANAGEMENT);

      case LTE_ENGINE_PROTECTION:
         return (to_state == LTE_ENGINE_TREND_MANAGEMENT ||
                 to_state == LTE_ENGINE_FLAT_WAIT ||
                 to_state == LTE_ENGINE_LOCKED);

      case LTE_ENGINE_TREND_MANAGEMENT:
         return (to_state == LTE_ENGINE_FLAT_WAIT ||
                 to_state == LTE_ENGINE_REENTRY_WAIT ||
                 to_state == LTE_ENGINE_PROTECTION);

      case LTE_ENGINE_FLAT_WAIT:
         return (to_state == LTE_ENGINE_IDLE ||
                 to_state == LTE_ENGINE_LOCKED);

      case LTE_ENGINE_REENTRY_WAIT:
         return (to_state == LTE_ENGINE_ENTRY_BUILDING ||
                 to_state == LTE_ENGINE_LOCKED ||
                 to_state == LTE_ENGINE_FLAT_WAIT);

      case LTE_ENGINE_ENTRY_BUILDING:
         return (to_state == LTE_ENGINE_ENTRY_ACTIVE);

      case LTE_ENGINE_ENTRY_ACTIVE:
         return (to_state == LTE_ENGINE_PROTECTION ||
                 to_state == LTE_ENGINE_TREND_MANAGEMENT);

      case LTE_ENGINE_LOCKED:
         return (to_state == LTE_ENGINE_IDLE);

      default:
         return false;
   }
}

bool LTE_TransitionEngineState(const LTE_ENGINE_STATE current_state,
                               const LTE_ENGINE_STATE next_state,
                               const bool reconciliation_complete,
                               LTE_ENGINE_STATE &result_state,
                               string &error_message)
{
   error_message = "";
   result_state = current_state;

   if(!LTE_IsKnownEngineState(current_state) ||
      !LTE_IsKnownEngineState(next_state))
   {
      error_message = "Unknown state value.";
      return false;
   }

   if(current_state == LTE_ENGINE_RECOVERY)
   {
      if(!reconciliation_complete)
      {
         error_message = "Recovery exit denied: reconciliation is not complete.";
         return false;
      }
      // Recovery may resume only at a stable, already-reconciled state.
      // Intermediate BUILDING/CLOSE states are deliberately excluded because
      // replaying an in-flight action could duplicate or compound execution.
      bool stable_resume_state =
         (next_state == LTE_ENGINE_IDLE ||
          next_state == LTE_ENGINE_LOCK_ACTIVE ||
          next_state == LTE_ENGINE_PARTIAL_VERIFY ||
          next_state == LTE_ENGINE_FLIP_ACTIVE ||
          next_state == LTE_ENGINE_PROTECTION ||
          next_state == LTE_ENGINE_TREND_MANAGEMENT ||
          next_state == LTE_ENGINE_FLAT_WAIT ||
          next_state == LTE_ENGINE_REENTRY_WAIT ||
          next_state == LTE_ENGINE_ENTRY_ACTIVE ||
          next_state == LTE_ENGINE_LOCKED);

      if(!stable_resume_state)
      {
         error_message = "Recovery may resume only at a stable reconciled state; in-flight states are prohibited.";
         return false;
      }
      result_state = next_state;
      return true;
   }

   if(!LTE_IsAllowedStateTransition(current_state, next_state))
   {
      error_message = "State transition is not permitted by the transition table.";
      return false;
   }

   result_state = next_state;
   return true;
}

#endif // LTE_STATE_MACHINE_MQH
