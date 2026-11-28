# R6-IRB-00 — Limit anchor, liquidation and continuation obstruction

Baseline: 124240ec69f90291d45f3fd90077473672fffdce. Research only; normative contract unchanged. Source: ../audits/R5_AGF_17_NEW_ARCHITECTURE_PROOFS.md and ../contracts/R5_AGF_RECOMMENDED_ARCHITECTURE.md.

## 1. Exact B recurrence
Use USD, points, lots; v>0 USD/point/lot, kappa>0 USD/lot. U is pre-add liquidation deficit, q is absolute monetary exposure. Assume fixed sign s, exact continuous first passage, no carry, and incremental tariff only. Let L_n=(1-r)b0*r^n, C_n=alpha L_n, deltaM_n=C_n/kappa, q_n=q_prev+v*sum_{j=0}^n deltaM_j. Then q_n=q_prev+v*alpha*b0*(1-r^(n+1))/kappa. A_n=(1-alpha)L_n/q_n; F_n=(U_n+C_n)/q_n. U_n=U0+b0*(1-r^n). On A, P_{n+1}=P_n-s*A_n. On F, U becomes zero under the stated tariff. Retained entries are not reset.

## 2. Limit anchor theorem
For q_prev>0, q_inf=q_prev+v*alpha*b0/kappa, total adverse distance D=sum A_n satisfies (1-alpha)b0/q_inf <= D <= (1-alpha)b0/q_0. Thus P_inf=P0-s*D exists. Example U0=467.20,b0=2,r=alpha=1/2,v=1,kappa=50,q_prev=.93: q_0=.94,q_inf=.95, D in [1/.95,1/.94]=[1.05263158,1.06382979] points. F_0=467.7/.94=497.55319149; F_inf=469.2/.95=493.89473684. Total added lots=.02. Each A loss strictly decreases, U_inf=469.20.

## 3. Quantifier obstruction
On a continuous monotone adverse path with constant speed, infinitely many A thresholds accumulate at finite time D/speed. On a piecewise linear path taking one time unit per A, they instead accumulate only at infinite time. Both realize all finite prefixes. Neither proves safe continuation past P_inf. If the limiting position is retained and price travels another x adverse points, extra loss is q_inf*x before additional costs. For x=100 this is 95 USD in the example. No extension retaining a positive exposure floor on an unbounded adverse monotone path can bound market loss: integral q dx >= q_floor*x. This is not a refutation of the conditional finite-prefix certificate; it refutes its unrestricted pathwise extension. An exact boundary liquidation at P_inf can cap nominal loss but is STOP, not active recovery; finite-time accumulation itself requires a separately defined execution model.

## 4. Liquidation accounting
Let terminal proportional closing tariff lambda USD/lot, gross G=M+H. Define W=E-lambda*G, U=B0-W. On adding deltaM at mark, equity falls kappa*deltaM and liquidation liability grows lambda*deltaM. Thus effective incremental cost C=(kappa+lambda)*deltaM; initial U must already include lambda*G_initial. Choose deltaM=alpha*L/(kappa+lambda). A and F formulas remain valid with effective C. On terminal close at mark, equity falls by the already reserved lambda*G while liability vanishes, so W is unchanged; do not charge twice. If initial U excludes liquidation, first adjust U0 by lambda*G_initial. Total additional turnover is alpha*b0/(kappa+lambda), and actual closing turnover is G_initial plus that amount. This establishes finite total turnover including exit, conditional on exact execution and proportional nonnegative tariffs. Fixed fees and carry are not covered. For lambda=kappa=50, same b0 and alpha, added lots=.01, q_inf=.94; the original .02-lot result cannot be reused.

## 5. Next research gates
R6-IRB-01: causal continuation with bounded adverse exposure integral, versus strict finite recovery distance. R6-IRB-02: compare optional reduction, finite-risk stop and retained positions under identical tariffs. R6-IRB-03: discrete finite optimizer with terminal reserve, not a broker simulator. Explicitly separate mathematical events, economic operations and physical time. No universal recovery claim; constant price is a counterexample under nonnegative costs and no external funding.

TEST_EXECUTION=BLOCKED_EXECUTION; TESTS_PASSED=NOT_RUN; TESTS_FAILED=NOT_RUN. Analytical derivations only. COUNTERFACTUAL_RESEARCH_ONLY. LIVE_TRADING_APPROVAL=CLOSED.
