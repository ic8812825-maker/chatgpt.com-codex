# Verification workspace

This directory is reserved for reproducible scenario fixtures, expected state transitions, ledger snapshots, and test reports.

Required scenario set:
- S01: initial rise, then reversal.
- S02: initial rise, then continuation.
- S03: initial fall, then reversal.
- S04: initial fall, then continuation.

Required transition checks:
- T2 loser closed / winner preserved.
- Two alternative branches exist only at T2.
- T3 activates one branch, cancels the other, preserves old main.
- Next pair is installed immediately after T3 at T4.
- At T4 and later, far big + near small are closed regardless of PnL sign; third position survives.
- Three open positions and two pending orders after a successful rebuild.
- Realized/Floating ledger is not double-counted.

No verification result is claimed until fixtures and executable tests are committed and run. REAL_TRADING_ALLOWED=NO.
