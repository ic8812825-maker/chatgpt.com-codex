"""Execution layer for applying a proposed candidate to an isolated basket.

Execution prices use the correct side of the quote and adverse slippage.
Commissions are modeled separately as paid costs. Each candidate is applied to
a deep copy, so a failed proposal cannot partially mutate the source basket.
"""
from __future__ import annotations

from copy import deepcopy
from dataclasses import dataclass
from typing import Optional

from .core import BUY, SELL, Basket, _validate_quote
from .candidates import Candidate


@dataclass(frozen=True)
class ExecutionConfig:
    slippage_price: float = 0.0
    open_cost_per_lot: float = 0.0
    close_cost_per_lot: float = 0.0
    estimated_exit_cost_per_lot: float = 0.0

    def __post_init__(self) -> None:
        if self.slippage_price < 0:
            raise ValueError("slippage_price must not be negative")
        if min(
            self.open_cost_per_lot,
            self.close_cost_per_lot,
            self.estimated_exit_cost_per_lot,
        ) < 0:
            raise ValueError("cost assumptions must not be negative")


@dataclass
class ExecutionResult:
    basket: Basket
    candidate_id: str
    bid: float
    ask: float
    exposure: float
    liquidation_equity: float
    closed_volume: float
    opened_volume: float
    operation_count: int


def apply_candidate(
    basket: Basket,
    candidate: Candidate,
    *,
    bid: float,
    ask: float,
    config: Optional[ExecutionConfig] = None,
) -> ExecutionResult:
    """Apply closes then opens at one quote and return the resulting state.

    BUY closes execute at Bid minus slippage; SELL closes at Ask plus
    slippage. BUY opens execute at Ask plus slippage; SELL opens at Bid minus
    slippage. Costs are charged per executed lot and recorded once.

    The input basket is never modified. If any action is invalid, an exception
    is raised and no resulting basket is returned.
    """
    _validate_quote(bid, ask)
    cfg = config or ExecutionConfig()
    working = deepcopy(basket)
    start_log_size = len(working.operation_log)
    closed_volume = 0.0
    opened_volume = 0.0

    # Execute all closes first, matching the candidate's declared sequence.
    for action in candidate.closes:
        position = working._get_position(action.position_id)
        if position.direction == BUY:
            execution_price = bid - cfg.slippage_price
        else:
            execution_price = ask + cfg.slippage_price
        if execution_price <= 0:
            raise ValueError("slippage produces a non-positive close price")
        cost = action.volume * cfg.close_cost_per_lot
        working.close(
            action.position_id,
            action.volume,
            execution_price,
            cost,
        )
        closed_volume += action.volume

    # Open actions are applied only after every close has succeeded.
    for index, action in enumerate(candidate.opens):
        if action.direction == BUY:
            execution_price = ask + cfg.slippage_price
        elif action.direction == SELL:
            execution_price = bid - cfg.slippage_price
        else:
            raise ValueError("open action direction must be BUY or SELL")
        if execution_price <= 0:
            raise ValueError("slippage produces a non-positive open price")
        position_id = f"{candidate.candidate_id}:OPEN:{index}"
        cost = action.volume * cfg.open_cost_per_lot
        working.open(
            position_id=position_id,
            generation=action.generation,
            direction=action.direction,
            volume=action.volume,
            execution_price=execution_price,
            cost=cost,
        )
        opened_volume += action.volume

    return ExecutionResult(
        basket=working,
        candidate_id=candidate.candidate_id,
        bid=bid,
        ask=ask,
        exposure=working.exposure,
        liquidation_equity=working.liquidation_equity(
            bid,
            ask,
            cfg.estimated_exit_cost_per_lot,
        ),
        closed_volume=closed_volume,
        opened_volume=opened_volume,
        operation_count=len(working.operation_log) - start_log_size,
    )
