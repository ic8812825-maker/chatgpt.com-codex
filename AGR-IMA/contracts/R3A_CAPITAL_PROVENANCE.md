# R3A-01 — capital provenance and expense lifecycle contract

Baseline: bd36c2f3014f146fbb50cf1e6935ceb12bdd9913. Normative refinement of R3, not a change to lot or price constraints.

## 1. Coordinates and provenance

All monetary coordinates are exact cents. B=start+g-a; E=B+v; W=E-k; U=base-W. Reserve is a partition of B, not an additive asset. Base and start are immutable within an accounting epoch.

Distinguish IMPORTED_UNVERIFIED, IMPORTED_ATTESTED and EVENT_DERIVED. Imported snapshots require source identifier, observation boundary and explicit opening coordinates; attestation does not prove historical execution. EVENT_DERIVED means validated transitions from a declared root, not verification of the root itself. Preserve root provenance across transitions. Missing historical evidence must not become verified by revaluation. Synthetic fixtures must be labeled synthetic.

## 2. Transition proof obligations

For common mark p0 to p1 with unchanged positions, delta(g+v)=n*(p1-p0). At a fill f, first revalue all existing positions to f, then close or open at f. Closing transfers exactly the closed leg's marked value to g; opening has zero initial marked value. No other change to g is permitted. For differing execution and mark prices, explicitly decompose price movement and execution-price adjustment; never count embedded spread/slippage again as cash.

For a sequence of common-mark intervals and fills at those marks:
delta E=sum(n_i*delta p_i)-delta a;
delta W=delta E-delta k.
Any external cash flow is outside the original model. Reserve changes have delta E=delta W=0. Releasing an estimate increases W by its former amount but leaves E unchanged: this is valuation relief, not earned funding.

Observe is a low-level snapshot operation in R3, not a validated event API. R3A implementation must either restrict it to revaluation or explicitly separate it from validated transitions. Event-derived transitions must derive realized PnL and position changes from typed events, not accept arbitrary caller-provided totals. Invalid transitions are atomic refusals.

## 3. Expense lifecycle

Key=(basket,identifier), with stable category and position owner. States ABSENT, ESTIMATED, REALIZED, RELEASED. Allowed transitions:
- ABSENT -> ESTIMATED (nonnegative future cash estimate);
- ABSENT -> REALIZED (direct expense);
- ESTIMATED -> ESTIMATED (explicit revision, prior and new amount recorded);
- ESTIMATED -> REALIZED (remove estimate and post actual once);
- ESTIMATED -> RELEASED (explicit reason and remove estimate).
REALIZED and RELEASED are terminal for that key. A genuinely new obligation requires a new key. Revision cannot change owner or category. Estimated amounts cannot be embedded in price. Actual embedded expenses record zero cash debit. Each lifecycle event has a unique event-record identity; replay must reproduce both journals exactly. Imported opaque historical journals require an explicit opening checkpoint, not invented history. Active pending entries in event-derived reversal must have attributable owner and amount. Basket-level obligations must be resolved by FLAT; position-level obligations by closure of that position.

## 4. Exact local identities

At fixed price, with estimate e and actual cash cost c:
estimate creation: delta E=0, delta W=-e;
revision e->e2: delta E=0, delta W=e-e2;
realization: delta E=-c, delta W=e-c;
release: delta E=0, delta W=e.
Example e=40, c=60 cents: realization changes E by -60 and W by -20, not -100. If c=20, W increases 20 while E decreases 20; no earned profit. Across estimate and realization total delta W=-c. An embedded actual expense uses c=0 in this identity; any execution-price effect is accounted separately.

## 5. Acceptance cases for R3A-02/03

Reject orphan pending, duplicate realization, reuse after release, owner/category mutation, fabricated realized gain, unaccounted position replacement, historical peak reset, and cost removal without lifecycle evidence. Verify estimate revision, actual smaller/equal/larger than estimate, direct expense, release, embedded expense, reserve neutrality, mirrored fills, and different fill prices. Replay must match recognized/pending exactly, with explicit opening checkpoint if imported. Maintain D=max(0,previous peak-W) using updated peak and preserve maximum observed D.

No claim of code implementation or test execution in this contract. R3A-D01/D02/D03 remain open pending implementation and verification. R4_APPROVAL=CLOSED; LIVE_TRADING_APPROVAL=CLOSED; TEST_EXECUTION=BLOCKED_EXECUTION.
