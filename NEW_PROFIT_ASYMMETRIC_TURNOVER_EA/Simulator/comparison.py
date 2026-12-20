"""Unweighted comparison of reference policies across quote scenarios.

The report keeps financial result, drawdown, turnover and completion status
separate. It intentionally does not collapse them into an arbitrary score.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Dict, Mapping, Sequence

from .core import Basket
from .engine import ExecutionConfig
from .metrics import pareto_front
from .scenario import Policy, Quote, ScenarioResult, run_scenario


@dataclass(frozen=True)
class ComparisonRow:
    scenario_name: str
    policy_name: str
    final_liquidation_equity: float
    final_realized_net: float
    max_drawdown: float
    minimum_equity: float
    total_open_volume: float
    open_positions: int
    cycle_fully_closed: bool
    completed_cycle_net: float | None


@dataclass
class ComparisonReport:
    rows: list[ComparisonRow]
    runs: Dict[tuple[str, str], ScenarioResult]


def compare_policies(
    initial_basket: Basket,
    scenarios: Mapping[str, Sequence[Quote]],
    policies: Mapping[str, Policy],
    *,
    execution: ExecutionConfig | None = None,
) -> ComparisonReport:
    """Run every policy on every path from an identical initial basket.

    No policy is selected as a winner. Callers can inspect the resulting
    multidimensional rows and apply explicit constraints/Pareto analysis.
    """
    if not scenarios:
        raise ValueError("at least one scenario is required")
    if not policies:
        raise ValueError("at least one policy is required")

    rows: list[ComparisonRow] = []
    runs: Dict[tuple[str, str], ScenarioResult] = {}

    for scenario_name, quotes in scenarios.items():
        if not quotes:
            raise ValueError(f"scenario {scenario_name!r} has no quotes")
        for policy_name, policy in policies.items():
            result = run_scenario(
                initial_basket,
                quotes,
                policy,
                execution=execution,
            )
            runs[(scenario_name, policy_name)] = result
            final = result.final_basket
            last_quote = quotes[-1]
            final_equity = final.liquidation_equity(
                last_quote.bid,
                last_quote.ask,
                (execution or ExecutionConfig()).estimated_exit_cost_per_lot,
            )
            realized_net = final.realized_gross - final.paid_costs
            is_closed = len(final.positions) == 0
            rows.append(
                ComparisonRow(
                    scenario_name=scenario_name,
                    policy_name=policy_name,
                    final_liquidation_equity=final_equity,
                    final_realized_net=realized_net,
                    max_drawdown=result.metrics.max_drawdown,
                    minimum_equity=result.metrics.minimum_equity,
                    total_open_volume=sum(p.volume for p in final.positions.values()),
                    open_positions=len(final.positions),
                    cycle_fully_closed=is_closed,
                    completed_cycle_net=realized_net if is_closed else None,
                )
            )

    return ComparisonReport(rows=rows, runs=runs)



def pareto_policy_names(
    report: ComparisonReport,
    scenario_name: str,
) -> list[str]:
    """Return non-dominated policies for one scenario.

    Objectives are kept explicit and unweighted:
      * maximize final liquidation equity;
      * minimize maximum drawdown;
      * minimize remaining open volume.

    This frontier is descriptive only. A caller may additionally require a
    fully closed cycle and positive completed_cycle_net before accepting any
    candidate as a successful completed cycle.
    """
    selected = [
        row for row in report.rows if row.scenario_name == scenario_name
    ]
    if not selected:
        raise KeyError(f"unknown scenario in report: {scenario_name}")

    return pareto_front(
        (
            (
                row.policy_name,
                (
                    row.final_liquidation_equity,
                    row.max_drawdown,
                    row.total_open_volume,
                ),
            )
            for row in selected
        ),
        maximize=(True, False, False),
    )
