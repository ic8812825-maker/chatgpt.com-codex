"""Candidate generation for basket-management research.

Candidates are proposals, not trading instructions. No future prices are used.
The caller supplies execution quotes/cost assumptions when applying a proposal.
"""
from __future__ import annotations

from dataclasses import dataclass
from itertools import combinations, combinations_with_replacement
from math import comb, floor
from math import isclose, isfinite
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
    max_total_positions: int = 7,
    reserved_positions: int = 0,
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

    Generated partial-close volumes are rounded DOWN to lot_step; invalid
    residuals below one step are discarded. Full closes preserve the existing
    position volume. Candidate creation enforces open + reserved position count
    <= max_total_positions (which cannot exceed seven). Explicit bundle volumes
    must already align to lot_step. Margin and broker-specific limits remain
    the caller's responsibility.
    """
    if max_positions_to_close < 0:
        raise ValueError("max_positions_to_close must be non-negative")
    if max_open_positions < 0:
        raise ValueError("max_open_positions must be non-negative")
    if not isfinite(lot_step) or lot_step <= 0:
        raise ValueError("lot_step must be finite and positive")
    if not isinstance(max_total_positions, int) or not 1 <= max_total_positions <= 7:
        raise ValueError("max_total_positions must be an integer from 1 through 7")
    if not isinstance(reserved_positions, int) or reserved_positions < 0:
        raise ValueError("reserved_positions must be a non-negative integer")
    if any(not isfinite(f) or f < 0 or f > 1 for f in close_fractions):
        raise ValueError("close fractions must be finite and between 0 and 1")
    if any(not isfinite(f) or f < 0 or f > 1 for f in compensation_fractions):
        raise ValueError("compensation fractions must be finite and between 0 and 1")
    if any(not isfinite(target) for target in target_exposures):
        raise ValueError("target exposures must be finite")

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
            if not isfinite(action.volume) or action.volume <= 0:
                raise ValueError("open bundle volume must be finite and positive")
            units = action.volume / lot_step
            if not isclose(units, round(units), rel_tol=1e-9, abs_tol=1e-9):
                raise ValueError("open bundle volume is not aligned to lot_step")
            if action.generation < 0:
                raise ValueError("open bundle generation must be non-negative")
        normalized_bundles.append(normalized)

    positions = [p for p in basket.positions.values() if p.volume > 0]
    generation = (
        next_generation
        if next_generation is not None
        else max((p.generation for p in positions), default=0) + 1
    )
    if len(positions) + reserved_positions > max_total_positions:
        raise ValueError(
            "current open positions plus reserved positions exceed max_total_positions"
        )

    candidates: List[Candidate] = []
    seen = set()

    def add(
        closes: Tuple[CloseAction, ...],
        opens: Tuple[OpenAction, ...],
        label: str,
    ) -> None:
        fully_closed_ids = {
            action.position_id
            for action in closes
            for position in positions
            if action.position_id == position.position_id
            and action.volume >= position.volume - 1e-10
        }
        projected_positions = (
            len(positions) - len(fully_closed_ids) + len(opens) + reserved_positions
        )
        if projected_positions > max_total_positions:
            return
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
            fraction_sets = []
            for p in selected:
                valid_volumes = []
                for fraction in close_fractions:
                    if fraction <= 0:
                        continue
                    if fraction >= 1.0 - 1e-12:
                        valid_volumes.append(float(p.volume))
                        continue
                    raw_volume = p.volume * fraction
                    units = floor((raw_volume + lot_step * 1e-10) / lot_step)
                    close_volume = units * lot_step
                    remainder = p.volume - close_volume
                    if close_volume < lot_step - 1e-10:
                        continue
                    if remainder < lot_step - 1e-10:
                        continue
                    if not isclose(
                        remainder / lot_step, round(remainder / lot_step),
                        rel_tol=1e-9, abs_tol=1e-9
                    ):
                        continue
                    valid_volumes.append(close_volume)
                fraction_sets.append(_unique(valid_volumes))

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



def generate_open_bundles(
    *,
    allowed_directions: Sequence[int] = (BUY, SELL),
    volume_values: Sequence[float],
    generations: Sequence[int] = (1,),
    max_legs: int = 2,
    lot_step: float = 0.01,
    max_total_volume: float | None = None,
    max_abs_net_exposure: float | None = None,
    max_bundle_count: int = 10000,
) -> Tuple[Tuple[OpenAction, ...], ...]:
    """Generate deterministic multi-leg opening templates from a discrete grid.

    Each leg is selected from the Cartesian product of direction, volume and
    generation. Combinations are generated with replacement, so two separate
    positions may share identical attributes while retaining distinct IDs at
    execution. The returned bundles are templates only: no profitability,
    margin sufficiency or broker acceptance is implied.

    Volume values must already lie on lot_step. Hard caps bound enumeration
    and filter total gross volume and the absolute net signed volume.
    """
    if max_legs < 1:
        raise ValueError("max_legs must be at least one")
    if lot_step <= 0 or not isfinite(lot_step):
        raise ValueError("lot_step must be finite and positive")
    if max_bundle_count < 1:
        raise ValueError("max_bundle_count must be at least one")
    if max_total_volume is not None and (
        max_total_volume <= 0 or not isfinite(max_total_volume)
    ):
        raise ValueError("max_total_volume must be finite and positive")
    if max_abs_net_exposure is not None and (
        max_abs_net_exposure < 0 or not isfinite(max_abs_net_exposure)
    ):
        raise ValueError("max_abs_net_exposure must be finite and non-negative")

    directions = tuple(sorted(set(allowed_directions)))
    if not directions or any(d not in (BUY, SELL) for d in directions):
        raise ValueError("allowed_directions must contain BUY and/or SELL")
    raw_volumes = tuple(volume_values)
    if not raw_volumes or any(
        not isfinite(volume) or volume <= 0 for volume in raw_volumes
    ):
        raise ValueError("volume_values must contain only finite positive values")
    volume_grid = _unique(raw_volumes)
    for volume in volume_grid:
        units = volume / lot_step
        if not isclose(units, round(units), rel_tol=1e-9, abs_tol=1e-9):
            raise ValueError(f"volume {volume} is not aligned to lot_step {lot_step}")

    generation_grid = tuple(sorted(set(generations)))
    if not generation_grid or any(
        not isinstance(g, int) or g < 0 for g in generation_grid
    ):
        raise ValueError("generations must contain non-negative integers")

    legs = tuple(
        OpenAction(direction, volume, generation)
        for direction in directions
        for volume in volume_grid
        for generation in generation_grid
    )
    possible_count = sum(
        comb(len(legs) + leg_count - 1, leg_count)
        for leg_count in range(1, max_legs + 1)
    )
    if possible_count > max_bundle_count:
        raise ValueError(
            f"potential bundle count {possible_count} exceeds max_bundle_count "
            f"{max_bundle_count}; reduce the grid or max_legs"
        )

    bundles: List[Tuple[OpenAction, ...]] = []
    for leg_count in range(1, max_legs + 1):
        for bundle in combinations_with_replacement(legs, leg_count):
            total_volume = sum(leg.volume for leg in bundle)
            net_exposure = sum(leg.direction * leg.volume for leg in bundle)
            if max_total_volume is not None and total_volume > max_total_volume + 1e-10:
                continue
            if (
                max_abs_net_exposure is not None
                and abs(net_exposure) > max_abs_net_exposure + 1e-10
            ):
                continue
            if len(bundles) >= max_bundle_count:
                raise ValueError(
                    "generated bundle count exceeds max_bundle_count; "
                    "tighten the grid or constraints"
                )
            bundles.append(tuple(bundle))
    return tuple(bundles)
