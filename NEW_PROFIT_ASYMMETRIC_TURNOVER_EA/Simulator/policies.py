"""Reference policies used to compare control objectives.

These are deliberately simple research baselines, not claimed profitable
strategies. The exposure-target policy is lexicographic: first minimize the
distance to a chosen net exposure, then minimize traded volume, then action
count. It uses only the current basket and quote-independent candidate
geometry; it does not inspect future prices.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Sequence

from .candidates import Candidate, generate_candidates
from .core import Basket


@dataclass(frozen=True)
class NoOpPolicy:
    """Reference policy that never changes the basket."""

    def __call__(
        self, basket: Basket, bid: float, ask: float, step: int
    ) -> Candidate:
        return Candidate(candidate_id=f"NOOP-{step}", label="no_operation")


@dataclass(frozen=True)
class ExposureTargetPolicy:
    """Choose a generated candidate nearest to a fixed target exposure.

    This baseline is useful for isolating the effect of exposure control.
    It is not a profit-maximizing policy and does not forecast price movement.
    """

    target_exposure: float = 0.0
    max_positions_to_close: int = 2
    close_fractions: Sequence[float] = (1.0,)
    compensation_fractions: Sequence[float] = (0.0, 0.5, 1.0)
    lot_step: float = 0.01

    def __call__(
        self, basket: Basket, bid: float, ask: float, step: int
    ) -> Candidate:
        candidates = generate_candidates(
            basket,
            max_positions_to_close=self.max_positions_to_close,
            close_fractions=self.close_fractions,
            compensation_fractions=self.compensation_fractions,
            target_exposures=(self.target_exposure,),
            lot_step=self.lot_step,
            include_noop=True,
        )

        def score(candidate: Candidate) -> tuple[float, float, int, str]:
            resulting_exposure = basket.exposure
            traded_volume = 0.0
            action_count = len(candidate.closes) + len(candidate.opens)

            for action in candidate.closes:
                position = basket.positions[action.position_id]
                resulting_exposure -= position.direction * action.volume
                traded_volume += action.volume

            for action in candidate.opens:
                resulting_exposure += action.direction * action.volume
                traded_volume += action.volume

            return (
                abs(resulting_exposure - self.target_exposure),
                traded_volume,
                action_count,
                candidate.candidate_id,
            )

        selected = min(candidates, key=score)
        # Candidate IDs are local to each generation call. Make them unique
        # across the scenario timeline for clearer operation journals.
        return Candidate(
            candidate_id=f"TARGET-{step}-{selected.candidate_id}",
            closes=selected.closes,
            opens=selected.opens,
            label=selected.label,
        )
