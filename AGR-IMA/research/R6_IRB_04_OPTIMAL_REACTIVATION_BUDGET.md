# R6-IRB-04 — Exact finite horizon and partial recovery budget
Research only. Continuous exact first passage, flat net between attempts, no carry/gaps/funding. Let d=k/v >=0 be effective round-trip tariff in points, Q monetary exposure cap, B strict BE limit, F favorable distance cap. Attempt loss l>0, target net gain g>0, exposure q. a=l/q-d>0, f=g/q+d<=F. Current basket full recovery BE from A is (U+l)/q<B even when target is partial. Therefore q>=g/(F-d), q>(U+l)/B, q<=Q, q<l/d for d>0. F>d required. No partial target removes the full BE constraint.

## Exact full recovery minimum token
For g=U and d>0, feasibility iff U/(F-d)<=Q, U+l<BQ, l>d*U/(F-d), and l>d*U/(B-d) with B>d. Derive last inequality by combining q>(U+l)/B with q<l/d. Thus infimum l_min=gamma*U, gamma=max(d/(F-d),d/(B-d)); strict inequality, not attained. Also l<BQ-U. If d=0 the lower infimum is zero, with U/F<=Q and U+l<BQ. These conditions are sufficient by intersecting the intervals; no grid rounding assumed.

## All-A horizon
For d>0, every failed attempt yields U_next>(1+gamma)*U. For N attempts, including the final attempt's adverse reserve, total budget must strictly exceed U0*((1+gamma)^N-1). Also U0*(1+gamma)^N<BQ and U0*(1+gamma)^(N-1)<=(F-d)*Q are necessary. The latter non-strict bound must be strict for N>1 because earlier tokens are strictly above infima. Together these are sufficient for unrestricted tokens by selecting all l=(gamma+epsilon)*U with sufficiently small epsilon>0 (N=1 allows equality in initial F cap). This construction increases losses, so it is NOT a strict-decreasing IR solution. For strict decreasing tokens, each l_i>gamma*U_i and l_i>l_(i+1). For N>=1, last token l_N>gamma*(U0+sum earlier l)>= gamma*(U0+(N-1)*l_N), hence (N-1)*gamma<1 and total budget > N*gamma*U0/(1-(N-1)*gamma). This is a necessary bound; no sufficiency claim with Q/BE caps. Index attempts 1..N. For fixed N, nearly equal strictly decreasing tokens approaching this bound from above satisfy cost inequalities; check Q/BE separately.

## Control
U0=467.20,b=2,F=500,B=600,Q=1,v=1,k=1. gamma=1/499; first token infimum 0.9362725451 USD. Two attempts infimum total 467.20*((500/499)^2-1)=1.874421... USD (formula authoritative). Three exceed 2. Strict decreasing two attempts possible: l1=.95,l2=.94, q1=.937,q2=.939; f1=467.2/.937+1<500, f2=468.15/.939+1<500; a1=.95/.937-1>0, a2=.94/.939-1>0; both BE<600. Sum 1.89. This improves the geometric half-budget schedule, which permits only one attempt at this tariff. These are analytical checks, not executed tests.

## Partial target distinction
If g=theta*U, 0<theta<1, favorable completion yields U_next=(1-theta)*U. The full BE constraint still implies l>d*U/(B-d). If full BE is explicitly relaxed, partial target lowers the minimum token to d*theta*U/(F-d). Such relaxation is counterfactual, not normative. No claim that partial gains occur on all paths.

TEST_EXECUTION=BLOCKED_EXECUTION; TESTS_PASSED=NOT_RUN; TESTS_FAILED=NOT_RUN. LIVE_TRADING_APPROVAL=CLOSED.
