# R3A — independent baseline audit

Base: 87c980fcf7fa1b7aedf5a85771217c592581a3e8.
Scope: AGR-IMA only; no local execution. R4 and live trading remain closed pending review.

## Findings (static, not executed)

- R3A-D01 HIGH: Ledger accepts pending keys without ExpenseRecord attribution. A closed hedge's unattributed pending key can survive while the main remains open. Example: old BUY100/SELL50, mark 0, balance 1000, pending hedge fee 40, peak 1000, max D40, empty expense history. Close hedge at 0 without release; pending survives because phase_transition checks only keys in latest. Require explicit provenance or reject unattributed pending in event-derived reversal.
- R3A-D02 HIGH: Ledger.observe accepts arbitrary realized and position replacements; it is a low-level snapshot constructor, not a proof of event conservation. At FLAT, observe with realized increased by 100 and no price or expense changes increases wealth by 100. Separate trusted snapshot import from validated event transitions; do not claim arbitrary observe calls conserve capital.
- R3A-D03 MEDIUM: ExpenseRecord boolean cannot represent release/revision. A release followed by reuse of the key loses lifecycle evidence. Define explicit lifecycle and replay validation, including owner/category continuity and release evidence.
- R3A-D04 MEDIUM: eligibility combines reachable endpoints with modeled_marks. Correction to earlier review: the fixed branch DOES overwrite ends before union; both signs are not always included. For fixed F with BE_FULL_ADVERSE_SEGMENT, the adverse endpoint is intentionally included by current contract. This is a policy ambiguity, not a proven arithmetic bug. Separate actual reachability, BE scenarios and independently declared monetary stress. Preserve existing behavior until contract is explicit.
- R3A-D05 MEDIUM: nominal expense is recognized at NEW_PAIR_ACTIVE, while the initial OLD_PAIR_ACTIVE snapshot may lack evidence of its prior nominal cost. Require explicit imported attribution or documented pre-cost basis; never silently charge twice.
- R3A-D06 MEDIUM: 15300 planned combinations cover nominal transitions, not all phase and expense histories. Add targeted state-machine regressions.

## Acceptance order

1. Expense lifecycle and snapshot provenance contract.
2. Enforce event-derived invariants and test negative examples.
3. Explicit reachability/stress policy; preserve nominal BE thresholds.
4. Reconcile initial nominal cost and phase boundary.
5. Independent static review and permitted execution evidence.

TEST_EXECUTION=BLOCKED_EXECUTION; TESTS_PASSED=NOT_RUN; TESTS_FAILED=NOT_RUN.
No historical archive restored. No production changes. No broker simulator.
