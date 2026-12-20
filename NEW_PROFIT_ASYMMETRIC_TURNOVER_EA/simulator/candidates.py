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
    lot_step: float = 0.01,
    next_generation: int | None = None,
    include_noop: bool = True,
) -> List[Candidate]:
    """Enumerate close subsets and optional single-opening responses.

    For each selected close subset, opening alternatives are:
      * no new position;
      * partial/full compensation fractions of the post-close exposure;
      * explicit target exposure values.

    A target exposure is achieved by opening one position in the required
    direction. A target equal to current exposure creates no opening.
    Volumes are rounded DOWN to the supplied lot step; therefore a rounded
    proposal may not exactly achieve the requested target. The caller should
    re-check the resulting exposure and broker constraints.
    """
    if max_positions_to_close < 0:
        raise ValueError("max_positions_to_close must be non-negative")
    if lot_step <= 0:
        raise ValueError("lot_step must be positive")
    if any(f < 0 or f > 1 for f in close_fractions):
        raise ValueError("close fractions must be between 0 and 1")
    if any(f < 0 or f > 1 for f in compensation_fractions):
        raise ValueError("compensation fractions must be between 0 and 1")

    positions = [p for p in basket.positions.values() if p.volume > 0]
    generation = (
        next_generation
        if next_generation is not None
        else max((p.generation for p in positions), default=0) + 1
    )
    candidates: List[Candidate] = []
    seen = set()

    def add(closes: Tuple[CloseAction, ...], opens: Tuple[OpenAction, ...], label: str) -> None:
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

    max_count = min(max_positions_to_close, len(positions))
    for count in range(1, max_count + 1):
        for selected in combinations(positions, count):
            fraction_sets = [
                _unique([p.volume * fraction for fraction in close_fractions])
                for p in selected
            ]
            # Enumerate a close volume for each selected position.
            def walk(index: int, actions: Tuple[CloseAction, ...]) -> None:
                if index == len(selected):
                    closes = actions
                    post_close_d = exposure_after_closes(
                        basket, [(a.position_id, a.volume) for a in closes]
                    )
                    add(closes, (), "close_only")

                    # Compensation volume is based on the exposure remaining
                    # after the proposed closes, not the original basket.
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
                        raw = abs(delta)
                        units = int((raw + 1e-12) / lot_step)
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

                p = selected[index]
                for volume in fraction_sets[index]:
                    if volume <= p.volume + 1e-12:
                        walk(index + 1, actions + (CloseAction(p.position_id, volume),))

            walk(0, ())

    return candidates
