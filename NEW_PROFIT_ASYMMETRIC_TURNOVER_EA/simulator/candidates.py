"""Candidate generation for basket-management research.

Candidates are proposals, not trading instructions. No future prices are used.
The caller supplies execution quotes/cost assumptions when applying a proposal.
"""
from __future__ import annotations

from dataclasses import dataclass
from itertools import combinations
from typing import Iterable, List, Sequence, Tuple

from .core import BUY, SELL, Basket, exposure_after_closes


@dataclass(frozen=True)
class CloseAction:
    position_id: str
    volume: float


@dataclass(frozen=True)
class OpenAction:
    direction: int
    volume: float
    generation: int


@dataclass(frozen=True)
class Candidate:
    candidate_id: str
    closes: Tuple[CloseAction, ...] = ()
    opens: Tuple[OpenAction, ...] = ()
    label: str = "custom"

    @property
    def is_noop(self) -> bool:
        return not self.closes and not self.opens


def _unique(values: Iterable[float]) -> List[float]:
    result: List[float] = []
    for value in values:
        if value > 0 and not any(abs(value - old) < 1e-10 for old in result):
            result.append(float(value))
    return sorted(result)


def generate_candidates(
    basket: Basket,
    *,
    max_positions_to_close: int = 2,
    close_fractions: Sequence[float] = (1.0,),
    compensation_fractions: Sequence[float] = (0.0, 0.5, 1.0),
    target_exposures: Sequence[float] = (),
    open_bundles: Sequence[Sequence[OpenAction]] = (),
    max_open_positions: int = 2,
    lot_step: float = 0.01,
    next_generation: int | None = None,
    include_noop: bool = True,
) -> List[Candidate]:
    """Enumerate close subsets and one- or multi-position opening responses.

    Generated single-opening alternatives include no opening, fractional
    compensation and explicit target exposures. open_bundles additionally
    supplies explicit simultaneous opening combinations. A bundle may contain
    two or more legs, allowing close 1 + open 2, close 2 + open 1, or 2 + 2.

    Bundles are templates supplied by the research layer; this function does
    not invent their volumes or directions. Every bundle is paired with each
    enumerated close subset, and is also emitted as an open-only candidate.
    The number of legs is bounded by max_open_positions.

    Generated compensation/target volumes are rounded DOWN to lot_step.
    Explicit bundle volumes are preserved and must already obey the caller's
    intended lot constraints. The caller must re-check exposure, margin and
    broker constraints after candidate execution.
    """
    if max_positions_to_close < 0:
        raise ValueError("max_positions_to_close must be non-negative")
    if max_open_positions < 0:
        raise ValueError("max_open_positions must be non-negative")
    if lot_step <= 0:
        raise ValueError("lot_step must be positive")
    if any(f < 0 or f > 1 for f in close_fractions):
        raise ValueError("close fractions must be between 0 and 1")
    if any(f < 0 or f > 1 for f in compensation_fractions):
        raise ValueError("compensation fractions must be between 0 and 1")

    normalized_bundles: List[Tuple[OpenAction, ...]] = []
    for bundle_index, bundle in enumerate(open_bundles):
        normalized = tuple(bundle)
        if not normalized:
            raise ValueError(f"open bundle {bundle_index} must not be empty")
        if len(normalized) > max_open_positions:
            raise ValueError(f"open bundle {bundle_index} exceeds max_open_positions")
        for action in normalized:
            if action.direction not in (BUY, SELL):
                raise ValueError("open bundle direction must be BUY or SELL")
            if action.volume <= 0:
                raise ValueError("open bundle volume must be positive")
            if action.generation < 0:
                raise ValueError("open bundle generation must be non-negative")
        normalized_bundles.append(normalized)

    positions = [p for p in basket.positions.values() if p.volume > 0]
    generation = (
        next_generation
        if next_generation is not None
        else max((p.generation for p in positions), default=0) + 1
    )
    candidates: List[Candidate] = []
    seen = set()

    def add(
        closes: Tuple[CloseAction, ...],
        opens: Tuple[OpenAction, ...],
        label: str,
    ) -> None:
        key = (
            tuple((a.position_id, round(a.volume, 10)) for a in closes),
            tuple((a.direction, round(a.volume, 10), a.generation) for a in opens),
        )
        if key in seen:
            return
        seen.add(key)
        candidates.append(Candidate(f"C{len(candidates):05d}", closes, opens, label))

    if include_noop:
        add((), (), "no_operation")

    for bundle_index, bundle in enumerate(normalized_bundles):
        add((), bundle, f"open_bundle_{bundle_index}")

    max_count = min(max_positions_to_close, len(positions))
    for count in range(1, max_count + 1):
        for selected in combinations(positions, count):
            fraction_sets = [
                _unique([p.volume * fraction for fraction in close_fractions])
                for p in selected
            ]

            def walk(index: int, actions: Tuple[CloseAction, ...]) -> None:
                if index == len(selected):
                    closes = actions
                    post_close_d = exposure_after_closes(
                        basket, [(a.position_id, a.volume) for a in closes]
                    )
                    add(closes, (), "close_only")

                    for bundle_index, bundle in enumerate(normalized_bundles):
                        add(closes, bundle, f"close_plus_open_bundle_{bundle_index}")

                    for fraction in compensation_fractions:
                        raw = abs(post_close_d) * fraction
                        units = int((raw + 1e-12) / lot_step)
                        volume = units * lot_step
                        if volume <= 1e-12:
                            continue
                        direction = SELL if post_close_d > 0 else BUY
                        add(
                            closes,
                            (OpenAction(direction, volume, generation),),
                            f"compensation_{fraction:g}",
                        )

                    for target in target_exposures:
                        delta = target - post_close_d
                        if abs(delta) < 1e-10:
                            add(closes, (), "target_exposure")
                            continue
                        units = int((abs(delta) + 1e-12) / lot_step)
                        volume = units * lot_step
                        if volume <= 1e-12:
                            continue
                        direction = BUY if delta > 0 else SELL
                        add(
                            closes,
                            (OpenAction(direction, volume, generation),),
                            f"target_exposure_{target:g}",
                        )
                    return

                position = selected[index]
                for volume in fraction_sets[index]:
                    if volume <= position.volume + 1e-12:
                        walk(
                            index + 1,
                            actions + (CloseAction(position.position_id, volume),),
                        )

            walk(0, ())

    return candidates
