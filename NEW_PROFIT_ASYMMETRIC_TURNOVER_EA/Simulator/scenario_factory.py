"""Deterministic synthetic price paths for controlled strategy research.

All paths are generated before a run and are supplied only to the evaluator.
Policies still receive one current quote at a time through run_scenario.
Prices are abstract units; this module does not assume a particular symbol,
point size, contract size or account currency.
"""
from __future__ import annotations

from typing import Dict, Iterable, Sequence, Tuple

from .scenario import Quote


def quotes_from_midpoints(
    midpoints: Iterable[float],
    *,
    spread: float,
) -> Tuple[Quote, ...]:
    if spread < 0:
        raise ValueError("spread must not be negative")
    result = []
    half = spread / 2.0
    for midpoint in midpoints:
        if midpoint <= half:
            raise ValueError("midpoint must exceed half the spread")
        result.append(Quote(bid=midpoint - half, ask=midpoint + half))
    if not result:
        raise ValueError("price path must not be empty")
    return tuple(result)


def build_reference_scenarios(
    *,
    start: float = 100.0,
    step_size: float = 1.0,
    steps: int = 12,
    spread: float = 0.2,
) -> Dict[str, Tuple[Quote, ...]]:
    """Build four reproducible paths with equal length and starting price.

    1. continued_up: monotonic rise;
    2. return_to_start: rise followed by a return;
    3. sideways: bounded alternating movement;
    4. sharp_reversal: rise followed by a faster decline.

    The paths are stress/research fixtures, not probability forecasts.
    """
    if start <= 0 or step_size <= 0:
        raise ValueError("start and step_size must be positive")
    if steps < 4:
        raise ValueError("steps must be at least 4")

    n = steps
    up = [start + step_size * i for i in range(n)]

    peak_index = max(2, n // 2)
    peak_price = start + step_size * peak_index
    return_path = []
    for i in range(n):
        if i <= peak_index:
            value = start + step_size * i
        else:
            return_fraction = (i - peak_index) / (n - 1 - peak_index)
            value = peak_price - (peak_price - start) * return_fraction
        return_path.append(value)
    return_path[-1] = start

    sideways = [
        start + (step_size if i % 2 else 0.0)
        for i in range(n)
    ]

    reversal_peak_index = max(2, n // 3)
    reversal_peak = start + step_size * reversal_peak_index
    reversal = []
    for i in range(n):
        if i <= reversal_peak_index:
            value = start + step_size * i
        else:
            # Decline at twice the rise pace after the local peak.
            value = reversal_peak - 2.0 * step_size * (i - reversal_peak_index)
        reversal.append(max(step_size, value))

    return {
        "continued_up": quotes_from_midpoints(up, spread=spread),
        "rise_then_return": quotes_from_midpoints(return_path, spread=spread),
        "sideways": quotes_from_midpoints(sideways, spread=spread),
        "sharp_reversal": quotes_from_midpoints(reversal, spread=spread),
    }
