"""Independent interval-transition oracle for AGR-IMA research.

This module is deliberately outside research_core. It evaluates a finite,
caller-supplied scenario set with Decimal arithmetic. It does NOT prove that
the supplied scenario/candidate sets are complete, that a risk bound is
contractually enforceable, or that a broker can execute an exit.

Run:
    python -m unittest experiments.independent_oracle.interval_transition_oracle
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal
from typing import Iterable, Sequence

ZERO = Decimal("0")


@dataclass(frozen=True)
class Scenario:
    name: str
    # (signed net exposure, price change) for each interval between actual fills.
    exposure_segments: tuple[tuple[Decimal, Decimal], ...]
    transition_cost: Decimal
    # Non-negative worst-case future loss from the old/new book, respectively.
    old_future_loss: Decimal
    new_future_loss: Decimal
    old_future_cost: Decimal = ZERO
    new_future_cost: Decimal = ZERO
    # Each tuple is (available margin, required margin, mandatory buffer).
    margin_states: tuple[tuple[Decimal, Decimal, Decimal], ...] = ()
    # Position count at every intermediate and final execution state.
    position_counts: tuple[int, ...] = ()
    execution_known: bool = True


@dataclass(frozen=True)
class Assessment:
    decision: str
    d_pre: Decimal
    d_post_worst: Decimal
    delta_d_worst: Decimal
    l_pre_star: Decimal
    l_post_star: Decimal
    delta_l_worst: Decimal
    budget_remaining_pre: Decimal
    budget_remaining_post: Decimal
    minimum_margin_headroom: Decimal
    maximum_positions: int
    scenario_results: tuple[dict[str, Decimal], ...]


def _finite(value: Decimal, field: str) -> None:
    if not value.is_finite():
        raise ValueError(f"{field} must be finite")


def _nonnegative(value: Decimal, field: str) -> None:
    _finite(value, field)
    if value < ZERO:
        raise ValueError(f"{field} must be non-negative")


def evaluate_candidate(
    *,
    d_pre: Decimal,
    scenarios: Sequence[Scenario],
    epsilon: Decimal,
    delta: Decimal,
    budget: Decimal,
    scenario_set_verified: bool,
    candidate_set_verified: bool,
    immediate_liquidation_in_scenarios: bool = True,
) -> Assessment | dict[str, str]:
    """Evaluate one candidate against every supplied execution/path scenario.

    Actual interval accounting:
        market_pnl(w) = sum(net_exposure_k * price_delta_k)
        D_post(w) = D_pre - market_pnl(w) + transition_cost(w)

    transition_cost must include every debit not already represented in
    exposure-segment PnL: commissions, fees, unbooked swap/FX costs, and any
    immediate liquidation mark (including entry-side spread) not already
    embedded in the supplied fill/mark arithmetic. Never count an item twice.

    Absolute terminal loss:
        L_pre(w)  = D_pre + old_future_loss(w) + old_future_cost(w)
        L_post(w) = D_post(w) + new_future_loss(w) + new_future_cost(w)

    The robust criteria use maxima over the SAME finite scenario set:
        max_w D_post(w) <= D_pre - epsilon
        max_w L_post(w) <= max_w L_pre(w) - delta
        max_w L_post(w) <= budget

    Completeness flags are declarations supplied by the caller, not proofs
    produced by this oracle. A passing result is therefore conditional.
    """
    for value, field in ((d_pre, "d_pre"), (epsilon, "epsilon"),
                         (delta, "delta"), (budget, "budget")):
        _finite(value, field)
    if not scenarios:
        return {"decision": "STOP_NEW_TRANSITIONS", "reason": "EMPTY_SCENARIO_SET"}
    if not scenario_set_verified or not candidate_set_verified:
        return {
            "decision": "STOP_NEW_TRANSITIONS",
            "reason": "SCENARIO_OR_CANDIDATE_COMPLETENESS_NOT_VERIFIED",
        }
    if epsilon <= ZERO or delta <= ZERO or budget <= ZERO:
        return {"decision": "INVALID_INPUT", "reason": "NONPOSITIVE_THRESHOLD_OR_BUDGET"}
    if any(not scenario.execution_known for scenario in scenarios):
        return {"decision": "SAFE_HALT", "reason": "UNKNOWN_EXECUTION_STATE"}

    _nonnegative(d_pre, "d_pre")
    rows: list[dict[str, Decimal]] = []
    min_margin_headroom: Decimal | None = None
    max_positions = 0

    for scenario in scenarios:
        if not scenario.exposure_segments:
            return {"decision": "STOP_NEW_TRANSITIONS", "reason": "TRANSITION_PRICE_TRACE_INCOMPLETE"}
        if not scenario.margin_states:
            return {"decision": "STOP_NEW_TRANSITIONS", "reason": "MARGIN_TRACE_INCOMPLETE"}
        if not scenario.position_counts:
            return {"decision": "STOP_NEW_TRANSITIONS", "reason": "POSITION_TRACE_INCOMPLETE"}
        _nonnegative(scenario.transition_cost, "transition_cost")
        _nonnegative(scenario.old_future_loss, "old_future_loss")
        _nonnegative(scenario.new_future_loss, "new_future_loss")
        _nonnegative(scenario.old_future_cost, "old_future_cost")
        _nonnegative(scenario.new_future_cost, "new_future_cost")

        for net_exposure, price_delta in scenario.exposure_segments:
            _finite(net_exposure, "net_exposure")
            _finite(price_delta, "price_delta")
        for available, required, buffer in scenario.margin_states:
            _nonnegative(available, "available_margin")
            _nonnegative(required, "required_margin")
            _nonnegative(buffer, "margin_buffer")
        market_pnl = sum(
            (net_exposure * price_delta
             for net_exposure, price_delta in scenario.exposure_segments),
            ZERO,
        )
        d_post = d_pre - market_pnl + scenario.transition_cost
        l_pre = d_pre + scenario.old_future_loss + scenario.old_future_cost
        l_post = d_post + scenario.new_future_loss + scenario.new_future_cost
        rows.append({
            "market_pnl": market_pnl,
            "transition_cost": scenario.transition_cost,
            "d_post": d_post,
            "l_pre": l_pre,
            "l_post": l_post,
        })

        for available, required, buffer in scenario.margin_states:
            headroom = available - required - buffer
            min_margin_headroom = (
                headroom if min_margin_headroom is None
                else min(min_margin_headroom, headroom)
            )
        if any(count < 0 for count in scenario.position_counts):
            raise ValueError("position counts must be non-negative")
        if scenario.position_counts:
            max_positions = max(max_positions, max(scenario.position_counts))

    d_post_worst = max(row["d_post"] for row in rows)
    l_pre_star = max(row["l_pre"] for row in rows)
    l_post_star = max(row["l_post"] for row in rows)

    # If immediate liquidation is an admissible terminal outcome, the
    # absolute worst-case loss cannot be lower than the current liquidation
    # deficit. This catches incompatible D/B/L* inputs before any approval.
    if immediate_liquidation_in_scenarios and l_pre_star < d_pre:
        return {
            "decision": "INVALID_RISK_MODEL",
            "reason": "L_PRE_BELOW_CURRENT_LIQUIDATION_DEFICIT",
        }

    if min_margin_headroom is not None and min_margin_headroom < ZERO:
        return {"decision": "STOP_NEW_TRANSITIONS", "reason": "MARGIN_PATH_UNCOVERED"}
    if max_positions > 5:
        return {"decision": "STOP_NEW_TRANSITIONS", "reason": "POSITION_LIMIT_EXCEEDED"}

    budget_remaining_pre = budget - l_pre_star
    budget_remaining_post = budget - l_post_star
    if budget_remaining_pre < ZERO:
        return {"decision": "STOP_NEW_TRANSITIONS", "reason": "PRE_TRANSITION_BUDGET_EXCEEDED"}

    delta_d_worst = d_post_worst - d_pre
    if delta_d_worst > -epsilon:
        return {"decision": "HOLD", "reason": "ROBUST_EPS_NOT_MET"}
    if l_post_star > l_pre_star - delta:
        return {"decision": "HOLD", "reason": "ROBUST_DELTA_NOT_MET"}
    if budget_remaining_post < ZERO:
        return {"decision": "STOP_NEW_TRANSITIONS", "reason": "POST_TRANSITION_BUDGET_EXCEEDED"}

    return Assessment(
        decision="CONDITIONAL_RECOVERY_PASS",
        d_pre=d_pre,
        d_post_worst=d_post_worst,
        delta_d_worst=delta_d_worst,
        l_pre_star=l_pre_star,
        l_post_star=l_post_star,
        delta_l_worst=l_post_star - l_pre_star,
        budget_remaining_pre=budget_remaining_pre,
        budget_remaining_post=budget_remaining_post,
        minimum_margin_headroom=min_margin_headroom or ZERO,
        maximum_positions=max_positions,
        scenario_results=tuple(rows),
    )


# The tests are intentionally synthetic. They test arithmetic and fail-closed
# rules, not market assumptions, scenario completeness, or broker execution.
if __name__ == "__main__":
    import unittest

    class IntervalOracleTests(unittest.TestCase):
        def scenario(self, name, move, cost, old_future, new_future,
                     margin=((Decimal("100"), Decimal("25"), Decimal("5")),),
                     positions=(1,)):
            return Scenario(
                name=name,
                exposure_segments=((Decimal("1"), Decimal(str(move))),),
                transition_cost=Decimal(str(cost)),
                old_future_loss=Decimal(str(old_future)),
                new_future_loss=Decimal(str(new_future)),
                margin_states=margin,
                position_counts=positions,
            )

        def evaluate(self, scenario, budget="20", d_pre="10"):
            return evaluate_candidate(
                d_pre=Decimal(d_pre),
                scenarios=[scenario],
                epsilon=Decimal("0.5"),
                delta=Decimal("0.5"),
                budget=Decimal(budget),
                scenario_set_verified=True,
                candidate_set_verified=True,
            )

        def test_plateau_fails_economic_epsilon(self):
            result = self.evaluate(self.scenario("plateau", 0, "0.2", 1, 0))
            self.assertEqual(result["decision"], "HOLD")

        def test_adverse_path_fails_economic_epsilon(self):
            result = self.evaluate(self.scenario("adverse", -1, "0.2", 1, 0))
            self.assertEqual(result["decision"], "HOLD")

        def test_bounded_favorable_path_can_pass_both_criteria(self):
            result = self.evaluate(self.scenario("favorable", 1, "0.2", "1.1", "0.9"))
            self.assertEqual(result.decision, "CONDITIONAL_RECOVERY_PASS")
            self.assertEqual(result.delta_d_worst, Decimal("-0.8"))
            self.assertEqual(result.l_pre_star, Decimal("11.1"))
            self.assertEqual(result.l_post_star, Decimal("10.1"))

        def test_favorable_plus_plateau_mixture_fails_robust_epsilon(self):
            scenarios = [
                self.scenario("favorable", 1, "0.2", "1.1", "0.9"),
                self.scenario("plateau", 0, "0.2", "1.1", "0.9"),
            ]
            result = evaluate_candidate(
                d_pre=Decimal("10"),
                scenarios=scenarios,
                epsilon=Decimal("0.5"),
                delta=Decimal("0.5"),
                budget=Decimal("20"),
                scenario_set_verified=True,
                candidate_set_verified=True,
            )
            self.assertEqual(result["decision"], "HOLD")
            self.assertEqual(result["reason"], "ROBUST_EPS_NOT_MET")

        def test_old_inconsistent_example_cannot_be_encoded(self):
            # D_pre=10 and absolute L*_pre=2.1 are incompatible when
            # immediate liquidation is an admissible outcome. The model
            # rejects the negative "future loss" needed to force L*_pre down.
            with self.assertRaises(ValueError):
                self.evaluate(self.scenario("bad-example", 1, "0.2", "-7.9", "0"))

        def test_unknown_execution_safe_halts(self):
            base = self.scenario("unknown", 1, "0.2", 1, 0)
            unknown = Scenario(**{**base.__dict__, "execution_known": False})
            self.assertEqual(self.evaluate(unknown)["decision"], "SAFE_HALT")

        def test_six_positions_are_rejected(self):
            result = self.evaluate(self.scenario("six", 1, "0.1", 1, 0, positions=(6,)))
            self.assertEqual(result["decision"], "STOP_NEW_TRANSITIONS")

        def test_intermediate_margin_shortfall_is_rejected(self):
            margin = ((Decimal("20"), Decimal("15"), Decimal("6")),)
            result = self.evaluate(self.scenario("margin", 1, "0.1", 1, 0, margin=margin))
            self.assertEqual(result["decision"], "STOP_NEW_TRANSITIONS")

        def test_unverified_scenario_set_fails_closed(self):
            scenario = self.scenario("unverified", 1, "0.1", 1, 0)
            result = evaluate_candidate(
                d_pre=Decimal("1"),
                scenarios=[scenario],
                epsilon=Decimal("0.1"),
                delta=Decimal("0.1"),
                budget=Decimal("5"),
                scenario_set_verified=False,
                candidate_set_verified=True,
            )
            self.assertEqual(result["decision"], "STOP_NEW_TRANSITIONS")

        def test_missing_transition_price_trace_fails_closed(self):
            scenario = Scenario(
                name="no-price-trace",
                exposure_segments=(),
                transition_cost=Decimal("0.1"),
                old_future_loss=Decimal("1"),
                new_future_loss=Decimal("0"),
                margin_states=((Decimal("100"), Decimal("25"), Decimal("5")),),
                position_counts=(1,),
            )
            self.assertEqual(self.evaluate(scenario)["decision"], "STOP_NEW_TRANSITIONS")

        def test_missing_margin_trace_fails_closed(self):
            scenario = self.scenario("no-margin", 1, "0.1", 1, 0, margin=())
            self.assertEqual(self.evaluate(scenario)["decision"], "STOP_NEW_TRANSITIONS")

        def test_missing_position_trace_fails_closed(self):
            scenario = self.scenario("no-position-trace", 1, "0.1", 1, 0, positions=())
            self.assertEqual(self.evaluate(scenario)["decision"], "STOP_NEW_TRANSITIONS")

    unittest.main()
