"""Pure mathematical state transitions for NEW PROFIT ASYMMETRIC TURNOVER EA.

This module deliberately does not choose a trading policy. It models positions,
exposure, explicit execution prices and costs so policies can be compared later.
Python standard library only.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from typing import Dict, Iterable, List, Optional


BUY = 1
SELL = -1


@dataclass
class Position:
    position_id: str
    generation: int
    direction: int
    entry_price: float
    volume: float
    initial_volume: Optional[float] = None

    def __post_init__(self) -> None:
        if not self.position_id:
            raise ValueError("position_id must not be empty")
        if self.direction not in (BUY, SELL):
            raise ValueError("direction must be BUY (+1) or SELL (-1)")
        if self.entry_price <= 0:
            raise ValueError("entry_price must be positive")
        if self.volume < 0:
            raise ValueError("volume must not be negative")
        if self.initial_volume is None:
            self.initial_volume = self.volume
        if self.initial_volume < self.volume:
            raise ValueError("initial_volume cannot be below current volume")


@dataclass
class Basket:
    positions: Dict[str, Position] = field(default_factory=dict)
    realized_gross: float = 0.0
    paid_costs: float = 0.0
    operation_log: List[dict] = field(default_factory=list)

    def add_initial(self, position: Position) -> None:
        if position.position_id in self.positions:
            raise ValueError(f"duplicate position id: {position.position_id}")
        self.positions[position.position_id] = position
        self.operation_log.append({
            "type": "INITIAL_POSITION",
            "position_id": position.position_id,
            "generation": position.generation,
            "direction": position.direction,
            "entry_price": position.entry_price,
            "volume": position.volume,
        })

    @property
    def buy_volume(self) -> float:
        return sum(p.volume for p in self.positions.values() if p.direction == BUY)

    @property
    def sell_volume(self) -> float:
        return sum(p.volume for p in self.positions.values() if p.direction == SELL)

    @property
    def exposure(self) -> float:
        return self.buy_volume - self.sell_volume

    def floating_gross(self, bid: float, ask: float) -> float:
        _validate_quote(bid, ask)
        total = 0.0
        for p in self.positions.values():
            liquidation_price = bid if p.direction == BUY else ask
            total += p.direction * p.volume * (liquidation_price - p.entry_price)
        return total

    def estimated_exit_cost(self, cost_per_lot: float = 0.0) -> float:
        if cost_per_lot < 0:
            raise ValueError("cost_per_lot must not be negative")
        return sum(p.volume for p in self.positions.values()) * cost_per_lot

    def liquidation_equity(
        self, bid: float, ask: float, estimated_exit_cost_per_lot: float = 0.0
    ) -> float:
        return (
            self.realized_gross
            + self.floating_gross(bid, ask)
            - self.paid_costs
            - self.estimated_exit_cost(estimated_exit_cost_per_lot)
        )

    def close(
        self,
        position_id: str,
        volume: float,
        execution_price: float,
        cost: float = 0.0,
    ) -> float:
        """Close a specified volume at an explicit actual execution price.

        Returns gross realized P/L. The supplied cost is recorded exactly once
        as a paid cost. The caller must pass Bid for BUY / Ask for SELL after
        applying any modeled slippage to the actual execution price.
        """
        p = self._get_position(position_id)
        if volume <= 0 or volume > p.volume:
            raise ValueError("close volume must be > 0 and <= current volume")
        if execution_price <= 0 or cost < 0:
            raise ValueError("execution price must be positive and cost non-negative")

        gross = p.direction * volume * (execution_price - p.entry_price)
        p.volume -= volume
        self.realized_gross += gross
        self.paid_costs += cost
        if p.volume == 0:
            del self.positions[position_id]

        self.operation_log.append({
            "type": "CLOSE",
            "position_id": position_id,
            "volume": volume,
            "execution_price": execution_price,
            "gross_realized": gross,
            "paid_cost": cost,
            "remaining_volume": p.volume,
        })
        return gross

    def open(
        self,
        position_id: str,
        generation: int,
        direction: int,
        volume: float,
        execution_price: float,
        cost: float = 0.0,
    ) -> None:
        """Open at an explicit actual execution price; no policy is implied."""
        if position_id in self.positions:
            raise ValueError(f"duplicate position id: {position_id}")
        if direction not in (BUY, SELL):
            raise ValueError("direction must be BUY (+1) or SELL (-1)")
        if volume <= 0 or execution_price <= 0 or cost < 0:
            raise ValueError("volume/price must be positive and cost non-negative")

        self.positions[position_id] = Position(
            position_id=position_id,
            generation=generation,
            direction=direction,
            entry_price=execution_price,
            volume=volume,
            initial_volume=volume,
        )
        self.paid_costs += cost
        self.operation_log.append({
            "type": "OPEN",
            "position_id": position_id,
            "generation": generation,
            "direction": direction,
            "volume": volume,
            "execution_price": execution_price,
            "paid_cost": cost,
        })

    def generation_exposure(self) -> Dict[int, float]:
        result: Dict[int, float] = {}
        for p in self.positions.values():
            result[p.generation] = (
                result.get(p.generation, 0.0) + p.direction * p.volume
            )
        return result

    def _get_position(self, position_id: str) -> Position:
        try:
            return self.positions[position_id]
        except KeyError as exc:
            raise KeyError(f"unknown open position: {position_id}") from exc


def _validate_quote(bid: float, ask: float) -> None:
    if bid <= 0 or ask <= 0 or ask < bid:
        raise ValueError("quote must satisfy 0 < bid <= ask")


def exposure_after_closes(
    basket: Basket, closes: Iterable[tuple[str, float]]
) -> float:
    """Return exposure after proposed partial closes without mutating basket."""
    exposure = basket.exposure
    for position_id, volume in closes:
        p = basket._get_position(position_id)
        if volume <= 0 or volume > p.volume:
            raise ValueError(f"invalid close volume for {position_id}")
        exposure -= p.direction * volume
    return exposure


def exposure_after_open(
    exposure: float, direction: int, volume: float
) -> float:
    if direction not in (BUY, SELL) or volume <= 0:
        raise ValueError("invalid direction or volume")
    return exposure + direction * volume


def neutralizing_volume(exposure: float) -> tuple[int, float]:
    """Return the opposite direction and exact volume needed for D == 0.

    This is an algebraic result only, not a recommendation to trade.
    """
    if exposure == 0:
        return BUY, 0.0
    return (-1 if exposure > 0 else BUY), abs(exposure)
