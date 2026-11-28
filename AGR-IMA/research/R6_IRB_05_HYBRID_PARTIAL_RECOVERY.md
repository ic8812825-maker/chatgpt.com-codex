# R6-IRB-05 — Hybrid partial recovery with variable-distance fallback

Counterfactual exact continuous model, no external funding, no gaps/carry, flat net waiting, effective round-trip tariff d=k/v>0 points. At each causal trigger choose q>0, stop a>0, target f>d. Effective A loss l=q(a+d); F net gain g=q(f-d). Partial F closes net and updates U'=max(0,U-g). A closes net and updates U'=U+l. Actual F gain is counted once; no internal cash transfer counts as income.

## 1. Conditional contraction family
Choose q=beta U, a=a0, f=f0>d, beta>0, 0<theta=beta(f0-d)<=1, z=beta(a0+d)>0. Then A multiplies U by 1+z, F multiplies U by 1-theta. For theta<1, after A_count and F_count, U=U0*(1+z)^A_count*(1-theta)^F_count. Current full BE from A=(1+z)/beta; strict B requires beta>1/(B-a0-d), B>a0+d. Exposure cap beta U<=Q. The favorable outcome is an actual price move f0, not assumed funding. On all-F, U_n=U0*(1-theta)^n, sum q=beta U0/theta=U0/(f0-d), turnover=2*sum q/v, expenses=d*sum q. No finite exact recovery unless theta=1 or terminal action is separately chosen. On all-A, deficit and exposure grow; no bounded-loss certificate without budget gate.

## 2. Mixed paths
If for every prefix n, log deficit ratio <= K-cn with c>0, equivalently A_n log(1+z)+F_n log(1-theta)<=K-cn, then sum U_n<=U0 exp(K)/(1-exp(-c)), hence total turnover and gross A loss finite. This is a path condition, not a forecast or guaranteed frequency. Long A runs may breach the budget or exposure cap; require gate before each attempt. A frequency limit alone without prefix control does not certify drawdown. A positive deficit floor cannot coexist with this contraction.

## 3. Fallback with variable F
When fixed-F/full-BE gate fails, choose l=(1-r)b, q=l/(a0+d), a0>0. Then A loss=l, full F=d+U/q, full BE from A=(U+l)/q. All-A budget finite and total turnover <=2*b0/[v*(a0+d)] even with positive proportional tariff. F and BE diverge on all-A with U0>0. Waiting for fixed positive causal confirmation between attempts prevents finite-time accumulation on continuous prices. This fallback is admissible only if owner explicitly relaxes finite F and full BE; it is not normative IR. Otherwise STOP/WAIT_NO_VALID_ACTION, not success. No guarantee that any F occurs.

## 4. Control
U0=467.20, v=1, d=1, a0=1, f0=250, beta=1/500. q0=.9344, theta=.498, z=.004, BE_A=502. First F net gain=232.6656, U'=234.5344; first A loss=1.8688. All-F sum q=467.20/249=1.87630522, turnover=3.75261044 lots, expenses=1.87630522 USD. With b0=2, first A leaves .1312; next contraction attempt is infeasible under remaining budget. Fallback q=.0656 if spending entire remaining budget with a0=1; with r=.5 use q=.0328, l=.0656, F=1+469.0688/.0328, far beyond 600. This demonstrates the tradeoff, not a recommended live configuration.

## 5. Controller
WAIT -> choose certified full recovery if feasible; else partial contraction if permitted and budget/BE/cap gates pass; else variable-F fallback only under explicit research contract; otherwise WAIT_NO_VALID_ACTION or STOP. Debit gross A losses separately from deficit; F gains do not refill gross A budget. Reserve full adverse token before entry. Terminal success only U<=0. Compare candidates lexicographically by constraint validity, recovery target, adverse reserve, turnover; no universal optimum asserted.

Status: conditional contraction and variable-F construction proven algebraically; universal recovery and fixed-BE infinite positive-cost continuation not proven. TEST_EXECUTION=BLOCKED_EXECUTION; TESTS_PASSED=NOT_RUN; TESTS_FAILED=NOT_RUN. LIVE_TRADING_APPROVAL=CLOSED.
