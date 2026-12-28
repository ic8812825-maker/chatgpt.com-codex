"""Deterministic reference model for economic strategy generations.

A broker position lifecycle (position_id) is linked to exactly one strategy
generation. A generation may contain multiple position lifecycles. Money is
not copied into this registry: this is attribution metadata only.
"""
from __future__ import annotations

from dataclasses import dataclass
from enum import Enum


class GenerationStatus(str, Enum):
    CREATED = "CREATED"
    ACTIVE = "ACTIVE"
    PARTIALLY_REDUCED = "PARTIALLY_REDUCED"
    CLOSED = "CLOSED"
    CANCELLED = "CANCELLED"


_ALLOWED = {
    GenerationStatus.CREATED: {
        GenerationStatus.ACTIVE, GenerationStatus.CANCELLED,
    },
    GenerationStatus.ACTIVE: {
        GenerationStatus.PARTIALLY_REDUCED, GenerationStatus.CLOSED,
    },
    GenerationStatus.PARTIALLY_REDUCED: {
        GenerationStatus.PARTIALLY_REDUCED, GenerationStatus.CLOSED,
    },
    GenerationStatus.CLOSED: set(),
    GenerationStatus.CANCELLED: set(),
}


@dataclass(frozen=True)
class Generation:
    generation_id: int
    parent_generation_id: int | None
    operation_id: int
    status: GenerationStatus = GenerationStatus.CREATED


class EconomicGenerationRegistry:
    def __init__(self) -> None:
        self.generations: dict[int, Generation] = {}
        self.position_to_generation: dict[int, int] = {}
        self._operation_to_generation: dict[int, int] = {}
        self._next_id = 1

    def create(self, operation_id: int, parent_generation_id: int | None = None) -> int:
        if operation_id <= 0:
            raise ValueError("operation_id must be positive")
        if parent_generation_id is not None and parent_generation_id not in self.generations:
            raise ValueError("unknown parent generation")

        # Idempotency: retrying the same operation returns its original ID.
        existing_id = self._operation_to_generation.get(operation_id)
        if existing_id is not None:
            existing = self.generations[existing_id]
            if existing.parent_generation_id != parent_generation_id:
                raise ValueError("operation_id reused with a different parent")
            return existing_id

        generation_id = self._next_id
        self._next_id += 1
        self.generations[generation_id] = Generation(
            generation_id, parent_generation_id, operation_id
        )
        self._operation_to_generation[operation_id] = generation_id
        return generation_id

    def link_position(self, position_id: int, generation_id: int) -> None:
        if position_id <= 0 or generation_id not in self.generations:
            raise ValueError("invalid position or generation")
        existing = self.position_to_generation.get(position_id)
        if existing is not None and existing != generation_id:
            raise ValueError("position lifecycle cannot belong to two generations")
        self.position_to_generation[position_id] = generation_id

    def resolve(self, position_id: int) -> int | None:
        return self.position_to_generation.get(position_id)

    def set_status(self, generation_id: int, status: GenerationStatus) -> None:
        current = self.generations.get(generation_id)
        if current is None:
            raise ValueError("unknown generation")
        if status not in _ALLOWED[current.status]:
            raise ValueError(f"invalid status transition: {current.status} -> {status}")
        self.generations[generation_id] = Generation(
            current.generation_id,
            current.parent_generation_id,
            current.operation_id,
            status,
        )

    def members(self, generation_id: int) -> tuple[int, ...]:
        if generation_id not in self.generations:
            raise ValueError("unknown generation")
        return tuple(sorted(
            position_id
            for position_id, linked_generation in self.position_to_generation.items()
            if linked_generation == generation_id
        ))


@dataclass(frozen=True)
class PositionProjection:
    position_id: int
    side: str
    volume: float
    realized_net: float
    floating_profit: float
    floating_swap: float
    strategy_generation_id: int | None = None

    @property
    def lifecycle_net(self) -> float:
        return self.realized_net + self.floating_profit + self.floating_swap


@dataclass
class GenerationProjection:
    position_ids: list[int]
    buy_volume: float = 0.0
    sell_volume: float = 0.0
    realized_net: float = 0.0
    floating_profit: float = 0.0
    floating_swap: float = 0.0

    @property
    def net_volume(self) -> float:
        return self.buy_volume - self.sell_volume

    @property
    def lifecycle_net(self) -> float:
        return self.realized_net + self.floating_profit + self.floating_swap


def aggregate_positions(
    positions: list[PositionProjection],
) -> tuple[dict[int, GenerationProjection], GenerationProjection]:
    """Aggregate by economic generation and return a separate unassigned bucket."""
    grouped: dict[int, GenerationProjection] = {}
    unassigned = GenerationProjection(position_ids=[])

    for position in positions:
        if position.position_id <= 0 or position.volume <= 0:
            raise ValueError("invalid position identity or volume")
        if position.side not in {"BUY", "SELL"}:
            raise ValueError("unknown position side")
        generation_id = position.strategy_generation_id
        target = unassigned if generation_id is None or generation_id <= 0 else grouped.setdefault(
            generation_id, GenerationProjection(position_ids=[])
        )
        target.position_ids.append(position.position_id)
        if position.side == "BUY":
            target.buy_volume += position.volume
        else:
            target.sell_volume += position.volume
        target.realized_net += position.realized_net
        target.floating_profit += position.floating_profit
        target.floating_swap += position.floating_swap

    # Attribution is a partition: each source position must appear exactly once.
    members = [pid for state in grouped.values() for pid in state.position_ids]
    members.extend(unassigned.position_ids)
    if len(members) != len(set(members)) or len(members) != len(positions):
        raise AssertionError("economic generation aggregation duplicated or lost positions")
    return grouped, unassigned
