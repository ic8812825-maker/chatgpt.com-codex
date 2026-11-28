# R6-IRB-03 — Repeated reversal and finite-turnover obstruction

Research only. Consider causal signed monetary exposure e(t), bounded variation on finite intervals, self-financing liquidation wealth W, nonnegative effective expenses, continuous piecewise linear prices, no funding. Assume uniform finite total exposure variation V on every admissible path (equivalently net-changing turnover <=V/v), uniform lower wealth bound W>=B0-Ucap, and a persistent positive deficit U>=u*>0 on the constructed nonrecovered path. Define recovery requirement R: from every such reachable state at least one of the two monotone price continuations of length Fcap recovers, without knowledge of future. This theorem concerns a uniform bound, not a path-dependent finite turnover claim.

## Adversarial construction
At each state with |e|>=eta, move price against sign(e) until either |e|<=eta/2 or adverse travel H is completed. Choose H>2*Ucap/eta (assuming initial W<=B0). If exposure remains above eta/2 with unchanged sign, loss exceeds Ucap, contradiction. Thus a low-exposure state must be reached, spending variation at least eta/2. For rigorous event handling assume right-continuous exposure with left limits and permit jumps in exposure at fixed price; any crossing of sign or threshold counts in variation. If initial exposure is already low, skip this leg.

Choose eta=u*/(2Fcap). From a low-exposure state |e|<=eta/2, R implies a monotone favorable continuation on which exposure reaches magnitude >=u*/Fcap=2eta (or arbitrarily close; use threshold eta). Otherwise gain <=eta*Fcap=u*/2, insufficient. Follow that continuation only until |e| first reaches eta. At most Fcap price travel is needed; before threshold gross gain <=u*/2. If starting deficit >=u*, recovery cannot occur before this threshold, including a jump of exposure at fixed price with nonnegative costs. Now repeat adverse leg.

## Important limitation
The positive deficit floor must hold on the entire repeated construction. The favorable prefixes may generate real gains, so it is NOT automatically invariant. The theorem is conditional on persistent deficit, e.g. a model where such prefixes are funded by subsequent losses, or a separately proved invariant. Without that premise no global impossibility is claimed. For each completed low-high-low round variation >=eta. Uniform V bounds the number of rounds by floor(V/eta). If persistent deficit and R are both required indefinitely on this admissible construction, contradiction. Positive proportional turnover tariff additionally implies a finite number of rounds under finite gross expense budget.

## Stronger zero-gain prefix alternative (open)
Investigate whether an adversarial price choice can maintain U>=u* without sacrificing trigger reachability. This is a separate proof obligation; do not assume it. Also investigate history-dependent reactivation with declining deficit and finite turnover, where eta_n=U_n/(2Fcap) may be summable.

## Control
u*=467.20, Fcap=600 => eta=.389333333 USD/point. Each completed round costs at least .389333333 lot of net-changing turnover at v=1. At a hypothetical tariff 50 USD/lot, lower expense bound 19.4666667 USD per round, excluding other expenses. This bound is conditional and is not a broker tariff claim.

Status: CONDITIONAL obstruction; global theorem UNPROVEN. No production changes. TEST_EXECUTION=BLOCKED_EXECUTION; TESTS_PASSED=NOT_RUN; TESTS_FAILED=NOT_RUN. LIVE_TRADING_APPROVAL=CLOSED.
