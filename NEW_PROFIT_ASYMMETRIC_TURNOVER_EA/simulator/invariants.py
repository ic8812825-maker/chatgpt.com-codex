"""Deterministic mathematical invariant checks for the basket simulator.

These checks validate accounting identities and state-transition properties.
They do not select a trading strategy and do not imply profitability.
Run from the repository root:
python -m NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.invariants
"""
from __future__ import annotations

from dataclasses import dataclass
from math import isclose
from typing import Callable, List

from ..Simulator.core import BUY, SELL, Basket, Position, exposure_after_closes, exposure_after_open
from ..Simulator.candidates import (Candidate, CloseAction, OpenAction, generate_candidates, generate_open_bundles)
from ..Simulator.engine import ExecutionConfig, apply_candidate
from ..Simulator.candidate_evaluation import evaluate_candidates, pareto_candidate_ids
from ..Simulator.scenario import Quote
from ..Simulator.search import SearchLimits, search_scenario


@dataclass(frozen=True)
class CheckResult:
    name: str
    passed: bool
    detail: str


def _close(actual: float, expected: float, *, tol: float = 1e-9) -> bool:
    return isclose(actual, expected, rel_tol=tol, abs_tol=tol)


def _sample_basket() -> Basket:
    basket = Basket()
    basket.add_initial(Position("B1", 1, BUY, 100.0, 1.0))
    basket.add_initial(Position("S1", 1, SELL, 99.0, 0.7))
    basket.add_initial(Position("B2", 2, BUY, 98.0, 0.3))
    return basket


def _check_exposure_identity() -> None:
    basket = _sample_basket()
    expected = sum(p.direction * p.volume for p in basket.positions.values())
    assert _close(basket.exposure, expected), (basket.exposure, expected)
    assert _close(basket.exposure, 0.6)


def _check_floating_identity_single_price() -> None:
    basket = _sample_basket()
    price = 101.25
    expected = sum(
        p.direction * p.volume * (price - p.entry_price)
        for p in basket.positions.values()
    )
    actual = basket.floating_gross(price, price)
    assert _close(actual, expected), (actual, expected)


def _check_partial_close_exposure_delta() -> None:
    basket = _sample_basket()
    before = basket.exposure
    expected = before - BUY * 0.4
    projected = exposure_after_closes(basket, [("B1", 0.4)])
    assert _close(projected, expected), (projected, expected)
    basket.close("B1", 0.4, 101.0)
    assert _close(basket.exposure, expected), (basket.exposure, expected)


def _check_close_conserves_equity_without_costs() -> None:
    # Single-price, zero-cost model: closing transfers floating P/L to
    # realized P/L; it must not create or destroy gross account value.
    basket = _sample_basket()
    price = 102.0
    before = basket.realized_gross + basket.floating_gross(price, price)
    basket.close("B1", 0.25, price, cost=0.0)
    after = basket.realized_gross + basket.floating_gross(price, price)
    assert _close(before, after), (before, after)


def _check_open_exposure_delta() -> None:
    basket = _sample_basket()
    before = basket.exposure
    projected = exposure_after_open(before, SELL, 0.2)
    basket.open("S2", 3, SELL, 0.2, 101.0)
    assert _close(basket.exposure, projected)
    assert _close(basket.exposure, before - 0.2)


def _check_execution_costs_counted_once() -> None:
    basket = Basket()
    basket.add_initial(Position("B", 1, BUY, 100.0, 1.0))
    candidate = Candidate(
        "COST-CHECK",
        closes=(CloseAction("B", 0.5),),
        opens=(OpenAction(SELL, 0.25, 2),),
    )
    config = ExecutionConfig(
        slippage_price=0.0,
        open_cost_per_lot=2.0,
        close_cost_per_lot=3.0,
        estimated_exit_cost_per_lot=0.0,
    )
    result = apply_candidate(
        basket, candidate, bid=101.0, ask=101.0, config=config
    )
    expected_paid_costs = 0.5 * 3.0 + 0.25 * 2.0
    assert _close(result.basket.paid_costs, expected_paid_costs), (
        result.basket.paid_costs,
        expected_paid_costs,
    )
    assert _close(basket.paid_costs, 0.0), "source basket was mutated"


def _check_candidate_execution_is_isolated() -> None:
    basket = _sample_basket()
    before_ids = set(basket.positions)
    before_volumes = {key: p.volume for key, p in basket.positions.items()}
    candidate = Candidate(
        "ISOLATION",
        closes=(CloseAction("B1", 0.2),),
        opens=(OpenAction(SELL, 0.1, 3),),
    )
    result = apply_candidate(
        basket,
        candidate,
        bid=100.5,
        ask=100.5,
        config=ExecutionConfig(),
    )
    assert set(basket.positions) == before_ids
    assert {key: p.volume for key, p in basket.positions.items()} == before_volumes
    assert result.basket is not basket
    assert not _close(result.basket.exposure, basket.exposure)



def _check_multi_open_bundle_generation_and_execution() -> None:
    basket = _sample_basket()
    bundle = (
        OpenAction(SELL, 0.2, 3),
        OpenAction(BUY, 0.1, 4),
    )
    candidates = generate_candidates(
        basket,
        max_positions_to_close=1,
        close_fractions=(1.0,),
        open_bundles=(bundle,),
        max_open_positions=2,
    )
    candidate = next(
        item for item in candidates
        if len(item.closes) == 1 and len(item.opens) == 2
    )
    result = apply_candidate(
        basket,
        candidate,
        bid=100.0,
        ask=100.0,
        config=ExecutionConfig(),
    )
    assert len(result.basket.positions) == len(basket.positions) + 1
    assert _close(result.opened_volume, 0.3)
    assert len(candidate.opens) == 2
    assert len(candidate.closes) == 1



def _check_open_bundle_grid_constraints() -> None:
    bundles = generate_open_bundles(
        allowed_directions=(BUY, SELL),
        volume_values=(0.1, 0.2),
        generations=(3,),
        max_legs=2,
        lot_step=0.1,
        max_total_volume=0.3,
        max_abs_net_exposure=0.2,
        max_bundle_count=100,
    )
    assert bundles
    keys = [
        tuple((leg.direction, leg.volume, leg.generation) for leg in bundle)
        for bundle in bundles
    ]
    assert len(keys) == len(set(keys)), "duplicate bundles generated"
    for bundle in bundles:
        assert 1 <= len(bundle) <= 2
        assert sum(leg.volume for leg in bundle) <= 0.3 + 1e-10
        assert abs(sum(leg.direction * leg.volume for leg in bundle)) <= 0.2 + 1e-10
        assert all(_close(leg.volume / 0.1, round(leg.volume / 0.1)) for leg in bundle)



def _check_candidate_evaluation_uses_each_path_and_keeps_source_isolated() -> None:
    basket = Basket()
    basket.add_initial(Position("B", 1, BUY, 100.0, 1.0))
    candidate = Candidate(
        "OPEN_SELL",
        opens=(OpenAction(SELL, 0.5, 2),),
        label="test",
    )
    scenarios = {
        "rise": (Quote(100.0, 100.2), Quote(101.0, 101.2)),
        "fall": (Quote(100.0, 100.2), Quote(99.0, 99.2)),
    }
    report = evaluate_candidates(
        basket,
        (candidate,),
        scenarios,
        execution=ExecutionConfig(),
    )
    assert len(report.rows) == 2
    rise = next(row for row in report.rows if row.scenario_name == "rise")
    fall = next(row for row in report.rows if row.scenario_name == "fall")
    assert rise.final_liquidation_equity != fall.final_liquidation_equity
    assert _close(basket.exposure, 1.0), "source basket was mutated"
    assert rise.open_positions == 2
    assert not rise.fully_closed
    assert rise.completed_cycle_net is None
    assert pareto_candidate_ids(report, "rise") == ["OPEN_SELL"]



def _check_bounded_search_isolated_and_step_scoped() -> None:
    basket = Basket()
    basket.add_initial(Position("BASE", 1, BUY, 100.0, 1.0))
    observed_steps: list[int] = []

    def provider(current: Basket, bid: float, ask: float, step: int):
        observed_steps.append(step)
        return [Candidate(
            "ADD_SELL",
            opens=(OpenAction(SELL, 0.1, 2),),
            label="bounded-search-check",
        )]

    report = search_scenario(
        basket,
        (Quote(100.0, 100.1), Quote(101.0, 101.1)),
        provider,
        scenario_name="two_step",
        limits=SearchLimits(beam_width=5, max_nodes=10, max_depth=2),
    )
    assert report.depth == 2
    assert report.generated_branches == 2
    assert len(report.results) == 1
    result = report.results[0]
    assert len(result.candidate_ids) == 2
    assert result.candidate_ids[0] != result.candidate_ids[1]
    assert result.open_positions == 3
    assert observed_steps == [0, 1]
    assert len(basket.positions) == 1, "search mutated source basket"
    assert report.classification == "PATH_SPECIFIC_HINDSIGHT_ORACLE_NOT_DEPLOYABLE"


def run_invariant_checks() -> List[CheckResult]:
    checks: List[tuple[str, Callable[[], None]]] = [
        ("exposure_equals_signed_volume_sum", _check_exposure_identity),
        ("floating_matches_single_price_formula", _check_floating_identity_single_price),
        ("partial_close_changes_exposure_exactly", _check_partial_close_exposure_delta),
        ("close_conserves_gross_equity_without_costs", _check_close_conserves_equity_without_costs),
        ("open_changes_exposure_exactly", _check_open_exposure_delta),
        ("execution_costs_are_counted_once", _check_execution_costs_counted_once),
        ("candidate_execution_does_not_mutate_source", _check_candidate_execution_is_isolated),
        ("multi_open_bundle_generation_and_execution", _check_multi_open_bundle_generation_and_execution),
        ("open_bundle_grid_respects_constraints", _check_open_bundle_grid_constraints),
        ("candidate_evaluation_across_scenarios", _check_candidate_evaluation_uses_each_path_and_keeps_source_isolated),
        ("bounded_search_is_isolated_and_step_scoped", _check_bounded_search_isolated_and_step_scoped),
    ]
    results: List[CheckResult] = []
    for name, check in checks:
        try:
            check()
            results.append(CheckResult(name, True, "OK"))
        except Exception as exc:  # report every failed invariant in one run
            results.append(CheckResult(name, False, f"{type(exc).__name__}: {exc}"))
    return results


def main() -> int:
    results = run_invariant_checks()
    for result in results:
        status = "PASS" if result.passed else "FAIL"
        print(f"{status} {result.name}: {result.detail}")
    passed = sum(result.passed for result in results)
    print(f"ИТОГО: {passed}/{len(results)} проверок пройдено")
    return 0 if passed == len(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
