"""One-step candidate evaluation across fixed future quote scenarios.

A candidate is executed once at the first quote. The resulting basket is then
held without further operations along each supplied path. This isolates the
impact of the immediate decision; it is not a multi-step optimizer or forecast.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Dict, Mapping, Sequence

from .candidates import Candidate
from .core import Basket
from .engine import ExecutionConfig, apply_candidate
from .metrics import TrajectoryMetrics, calculate_drawdown
from .scenario import Quote


@dataclass(frozen=True)
class CandidateScenarioResult:
    scenario_name: str
    candidate_id: str
    final_liquidation_equity: float
    max_drawdown: float
    minimum_equity: float
    final_realized_net: float
    final_floating_gross: float
    remaining_open_volume: float
    open_positions: int
    fully_closed: bool
    completed_cycle_net: float | None
    paid_costs: float
    metrics: TrajectoryMetrics


@dataclass
class CandidateEvaluationReport:
    rows: list[CandidateScenarioResult]


def evaluate_candidates(
    initial_basket: Basket,
    candidates: Sequence[Candidate],
    scenarios: Mapping[str, Sequence[Quote]],
    *,
    execution: ExecutionConfig | None = None,
) -> CandidateEvaluationReport:
    """Execute each candidate at each path's first quote, then passively hold.

    Every candidate starts from an independent copy of the same initial
    basket. The first quote is the decision/execution quote and is included in
    the equity curve after execution. Subsequent quotes contain no policy
    actions. No candidate can see future quotes during its construction or
    execution.
    """
    if not candidates:
        raise ValueError("at least one candidate is required")
    if not scenarios:
        raise ValueError("at least one scenario is required")

    cfg = execution or ExecutionConfig()
    rows: list[CandidateScenarioResult] = []
    for scenario_name, quotes in scenarios.items():
        if not quotes:
            raise ValueError(f"scenario {scenario_name!r} has no quotes")
        first = quotes[0]
        equity_curve: list[float]
        for candidate in candidates:
            executed = apply_candidate(
                initial_basket,
                candidate,
                bid=first.bid,
                ask=first.ask,
                config=cfg,
            )
            held = executed.basket
            equity_curve = [
                held.liquidation_equity(
                    first.bid, first.ask, cfg.estimated_exit_cost_per_lot
                )
            ]
            for quote in quotes[1:]:
                if quote.bid <= 0 or quote.ask < quote.bid:
                    raise ValueError(f"invalid quote in scenario {scenario_name!r}")
                equity_curve.append(
                    held.liquidation_equity(
                        quote.bid, quote.ask, cfg.estimated_exit_cost_per_lot
                    )
                )

            metrics = calculate_drawdown(equity_curve)
            final_quote = quotes[-1]
            final_equity = held.liquidation_equity(
                final_quote.bid,
                final_quote.ask,
                cfg.estimated_exit_cost_per_lot,
            )
            realized_net = held.realized_gross - held.paid_costs
            is_closed = not held.positions
            rows.append(
                CandidateScenarioResult(
                    scenario_name=scenario_name,
                    candidate_id=candidate.candidate_id,
                    final_liquidation_equity=final_equity,
                    max_drawdown=metrics.max_drawdown,
                    minimum_equity=metrics.minimum_equity,
                    final_realized_net=realized_net,
                    final_floating_gross=held.floating_gross(
                        final_quote.bid, final_quote.ask
                    ),
                    remaining_open_volume=sum(
                        position.volume for position in held.positions.values()
                    ),
                    open_positions=len(held.positions),
                    fully_closed=is_closed,
                    completed_cycle_net=realized_net if is_closed else None,
                    paid_costs=held.paid_costs,
                    metrics=metrics,
                )
            )
    return CandidateEvaluationReport(rows=rows)


def pareto_candidate_ids(
    report: CandidateEvaluationReport,
    scenario_name: str,
) -> list[str]:
    """Return non-dominated candidates for one scenario, without weights.

    Objectives: maximize final liquidation equity, minimize max drawdown,
    and minimize remaining open volume. This is a descriptive frontier only;
    it does not assert that a candidate is profitable or safe.
    """
    from .metrics import pareto_front

    selected = [row for row in report.rows if row.scenario_name == scenario_name]
    if not selected:
        raise KeyError(f"unknown scenario in report: {scenario_name}")
    return pareto_front(
        (
            (
                row.candidate_id,
                (
                    row.final_liquidation_equity,
                    row.max_drawdown,
                    row.remaining_open_volume,
                ),
            )
            for row in selected
        ),
        maximize=(True, False, False),
    )
