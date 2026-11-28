# R4-00 — exact nominal adverse viability bound

Baseline: 77627c8f2b198d3198d8b5deaf8b15fa222035f4. Owner instruction to continue is interpreted as limited mathematical research only, not full R4 or live approval. No normative stress policy selected: this certificate is conditional on FULL_ADVERSE or FULL_BIDIRECTIONAL BE, nominal costs, full reversal and no interphase price movement. No production changes. Tests NOT_RUN.

## Exact reduction

At FLAT before new cycle cost, U is deficit in cents. q=m-h in hundredths of lot (cents/point). For fixed q the cheapest admissible pair has h=max(50,100-q), m=h+q. Its cost c(q)=1200-4q for q<=50, otherwise 800+4q. Any other pair at same q has higher cost and cannot improve the adverse successor or BE. For continuous strict own and aggregate BE at the adverse endpoint require c(q)<300q and U+c(q)<300q. For integer point grid replace both strict inequalities by <=299q. These are separate research policies, not interchangeable.

Adverse successor T(U,q)=U+c(q)+300q. Both branches of c(q)+300q strictly increase with q. For each q feasibility is downward closed in U; hence the minimum feasible q gives the minimum adverse successor. By induction the greedy minimum-deficit path dominates every other all-A path in deficit at each depth. For fixed initial drawdown D>=0, adverse increments are positive and D_n=D_0+U_n-U_0, so it also minimizes drawdown on this path. This dominance does not assert optimality for recovery after F, mixed outcomes, event phases, reserve constraints or alternate objectives.

## Hand-derived certificate: U0=0, D0=0, continuous strict BE

| step | m | h | q | cost cents | U before | U after |
|---|---:|---:|---:|---:|---:|---:|
|1|100|96|4|1184|0|2384|
|2|100|88|12|1152|2384|7136|
|3|100|72|28|1088|7136|16624|
|4|109|50|59|1036|16624|35360|

For q<=50 the aggregate condition is 304q>U+1200; for q>=50 it is 296q>U+800. Own condition independently excludes q<=3. At U=35360 no q can enter: maximum permissible integer U is 28799. Thus exactly four complete adverse legs are possible from zero under these conditions without additional guards; fifth entry impossible. All four fit illustrative drawdown cap 60000 cents, but this cap is not a normative approval. This is a stronger bound than the constant minimum loss estimate.

For integer price step 1, the first three choices are unchanged; fourth requires q=60 (m=110,h=50,c=1040), U4=35664. Maximum entry U=28699. Again fifth entry impossible. For fixed anchors 0 and 300 and mandatory direction reversal, s and displacement both change sign, so A/F sign persists. The all-A certificate therefore applies to the fixed adverse orientation as well as an adversarial all-A branch of ABSTRACT_AF.

## Limits and next step

No claim that four legs recover capital, or that greedy is optimal for mixed paths. Initial U=46720 is already above both entry limits; historical provenance remains BLOCKED_SOURCE_MISSING. For arbitrary U,D and finite horizon derive a causal Bellman recurrence with explicit STOP, recovery terminal, survival terminal and dead-end terminal, separate fixed and abstract outcomes, and separate BE/stress policies. Do not equate STOP with recovery. Test execution remains BLOCKED_EXECUTION; arithmetic above is hand-derived, not an executed regression. LIVE_TRADING_APPROVAL=CLOSED.
