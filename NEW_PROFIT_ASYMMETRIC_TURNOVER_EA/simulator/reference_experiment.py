"""Reproducible reference experiment for explicitly supplied starting baskets.

The module intentionally requires the caller to provide the initial basket.
It does not invent the user's portfolio, volume structure, instrument scale or
account currency. Results are descriptive and do not establish profitability.
"""
from __future__ import annotations

from dataclasses import asdict
from typing import Any, Dict

from .comparison import ComparisonReport, compare_policies, pareto_policy_names
from .core import Basket
from .engine import ExecutionConfig
from .policies import ExposureTargetPolicy, NoOpPolicy
from .scenario_factory import build_reference_scenarios


def run_reference_experiment(
    initial_basket: Basket,
    *,
    start: float = 100.0,
    step_size: float = 1.0,
    steps: int = 12,
    spread: float = 0.2,
    target_exposure: float = 0.0,
    max_positions_to_close: int = 2,
    lot_step: float = 0.01,
    execution: ExecutionConfig | None = None,
) -> ComparisonReport:
    """Compare no-op and exposure-target baselines on four common paths.

    The same starting basket, quote paths and execution assumptions are used
    for both policies. No future quote is exposed to either policy.
    """
    scenarios = build_reference_scenarios(
        start=start,
        step_size=step_size,
        steps=steps,
        spread=spread,
    )
    policies = {
        "no_op": NoOpPolicy(),
        "target_exposure": ExposureTargetPolicy(
            target_exposure=target_exposure,
            max_positions_to_close=max_positions_to_close,
            lot_step=lot_step,
        ),
    }
    return compare_policies(
        initial_basket,
        scenarios,
        policies,
        execution=execution or ExecutionConfig(),
    )


def report_as_dict(report: ComparisonReport) -> Dict[str, Any]:
    """Convert comparison rows and scenario Pareto fronts to plain data."""
    scenario_names = sorted({row.scenario_name for row in report.rows})
    return {
        "rows": [asdict(row) for row in report.rows],
        "pareto_fronts": {
            name: pareto_policy_names(report, name)
            for name in scenario_names
        },
        "warning": (
            "Synthetic paths are research fixtures, not forecasts. "
            "An open basket's liquidation equity is an estimate, not a "
            "completed-cycle profit."
        ),
    }
