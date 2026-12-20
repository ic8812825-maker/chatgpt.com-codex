"""Sequential scenario runner for causal, price-path simulations.

The policy receives only the current basket, current quote and step index.
It is never passed future prices. A scenario is an evaluation path, not a
claim that a policy can predict that path.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Callable, Iterable, List, Optional

from .candidates import Candidate
from .core import Basket
from .engine import ExecutionConfig, apply_candidate
from .metrics import TrajectoryMetrics, calculate_drawdown


@dataclass(frozen=True)
class Quote:
    bid: float
    ask: float


@dataclass(frozen=True)
class ScenarioPoint:
    step: int
    bid: float
    ask: float
    candidate_id: str
    realized_gross: float
    paid_costs: float
    floating_gross: float
    liquidation_equity: float
    exposure: float
    open_positions: int


@dataclass
class ScenarioResult:
    points: List[ScenarioPoint]
    final_basket: Basket
    metrics: TrajectoryMetrics


Policy = Callable[[Basket, float, float, int], Candidate]


def run_scenario(
    initial_basket: Basket,
    quotes: Iterable[Quote],
    policy: Policy,
    *,
    execution: Optional[ExecutionConfig] = None,
) -> ScenarioResult:
    """Run a causal policy over a supplied quote path.

    At each step the policy sees only the current state and current Bid/Ask.
    The chosen candidate is then executed on a cloned basket. Equity is marked
    after the operation using liquidation-side quotes and estimated exit cost.

    No automatic final close is performed. The final equity therefore remains
    a liquidation estimate if positions are still open; realized profit and
    fully closed-cycle profit must not be conflated.
    """
    from copy import deepcopy

    basket = deepcopy(initial_basket)
    cfg = execution or ExecutionConfig()
    points: List[ScenarioPoint] = []
    equity_curve: List[float] = []

    for step, quote in enumerate(quotes):
        if quote.bid <= 0 or quote.ask < quote.bid:
            raise ValueError(f"invalid quote at step {step}")

        # Mark the pre-operation state too, so intrastep execution costs and\n        # adverse fills are reflected in the equity path and drawdown.\n        equity_curve.append(\n            basket.liquidation_equity(\n                quote.bid, quote.ask, cfg.estimated_exit_cost_per_lot\n            )\n        )\n\n        candidate = policy(deepcopy(basket), quote.bid, quote.ask, step)
        if not isinstance(candidate, Candidate):
            raise TypeError("policy must return a Candidate")

        result = apply_candidate(
            basket,
            candidate,
            bid=quote.bid,
            ask=quote.ask,
            config=cfg,
        )
        basket = result.basket

        floating = basket.floating_gross(quote.bid, quote.ask)
        equity = basket.liquidation_equity(
            quote.bid,
            quote.ask,
            cfg.estimated_exit_cost_per_lot,
        )
        points.append(
            ScenarioPoint(
                step=step,
                bid=quote.bid,
                ask=quote.ask,
                candidate_id=candidate.candidate_id,
                realized_gross=basket.realized_gross,
                paid_costs=basket.paid_costs,
                floating_gross=floating,
                liquidation_equity=equity,
                exposure=basket.exposure,
                open_positions=len(basket.positions),
            )
        )
        equity_curve.append(equity)

    if not equity_curve:
        raise ValueError("scenario quote path must not be empty")

    return ScenarioResult(
        points=points,
        final_basket=basket,
        metrics=calculate_drawdown(equity_curve),
    )
