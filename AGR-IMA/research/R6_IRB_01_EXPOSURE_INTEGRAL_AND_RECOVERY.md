# R6-IRB-01 — Exposure integral versus bounded recovery distance

Research continuation of R6-IRB-00. All results counterfactual, exact continuous execution, no external funding.

## Theorem 1: bounded adverse travel loss requires integrable exposure
Let x>=0 be adverse travel from a fixed origin, q(x)>=0 monetary exposure with unchanged sign, locally integrable, causal on the monotone adverse path. Market loss is integral_0^X q(x) dx. Uniform boundedness for all X>=0 is equivalent to integrability on [0,infinity). Nonnegative fees cannot improve this bound. A positive exposure floor is impossible. Integrability alone does not imply pointwise convergence to zero, but monotone nonincreasing q does converge to zero.

## Theorem 2: fixed-sign static profile cannot preserve bounded recovery distance
Suppose U0>0, no funding, nonnegative costs, and exposure is a single-valued nonnegative function q(x) of adverse coordinate, used identically on return. For every fixed finite Fcap, the maximum gross gain on a monotone favorable return of length <=Fcap from X>Fcap is integral_(X-Fcap)^X q(x) dx. If q is integrable on [0,infinity), this tends to zero as X tends to infinity. U(X)>=U0, hence for sufficiently large X no such return can recover U(X). This holds without assuming q monotone. No universal finite Fcap for this class. It does not cover causal history-dependent reactivation, sign reversal, external funding or unbounded favorable travel.

## Candidate D — integrable retained exposure
Let q(x)=q0 exp(-x/a), a>0. Total adverse market loss=q0*a. Reduce Main continuously, retain hedge, q=v(M-H). Reduction turnover up to X=(q0-q(X))/v, bounded by q0/v. At effective proportional reduction tariff k>=0 USD/lot, additional cost <=k*q0/v; actual tariff must follow liquidation ledger, not double count reserved exit. Thus total incremental adverse deficit <=q0*a+k*q0/v. This is a true arbitrary-distance adverse-path bound, unlike B's finite anchor. But static retracement cannot restore positive initial deficit merely by returning to origin, even without costs. It must travel beyond origin or use a different causal recovery policy. D is not a solution to all original goals.

## Candidate E — reactivation with risk tokens
After reducing exposure, a controller may increase it on observed favorable confirmation. Each reactivation must have a separate adverse-return budget and account for full turnover. For a finite recovery window Fcap and deficit >=u*>0, a successful favorable path must have average exposure >=u*/Fcap before fees. If the starting exposure tends to zero, reaching that average requires an increase of at least u*/Fcap-q_start. If an adversary can repeatedly trigger this increase and force a return to the low-exposure state without funding, each such round trip has turnover >=2*(u*/Fcap-q_start)/v. A positive proportional tariff makes infinitely many such rounds incompatible with a finite gross expense budget. This is a conditional obstruction, not a theorem for every history-dependent policy. A rigorous next step must define trigger reachability and quantify the adversarial repeated rounds.

## Control case
q0=.94, a=1 point, v=1. Adverse market loss <=.94 USD, reduction turnover <=.94 lot. At k=50 USD/lot, reduction expense alone can reach 47 USD if not already reserved; budget 2 USD is insufficient. At zero incremental reduction expense, adverse loss remains <=.94 USD, but the fixed 600-point recovery requirement fails far enough along the adverse path. A full reversal is not assumed.

## Status
D: CONDITIONAL bounded adverse travel, REFUTED universal fixed Fcap for static profile. E: UNPROVEN, conditional turnover obstruction. No claim of global impossibility for all adaptive policies. TEST_EXECUTION=BLOCKED_EXECUTION; TESTS_PASSED=NOT_RUN; TESTS_FAILED=NOT_RUN. No production changes. LIVE_TRADING_APPROVAL=CLOSED.
