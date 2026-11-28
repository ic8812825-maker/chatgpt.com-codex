from dataclasses import dataclass

from .errors import ContractError
from .exact_units import exact, nonnegative


@dataclass(frozen=True)
class DrawdownResult:
    peak: object
    current: object
    maximum: object


def observations(ledger, wealth_marks):
    peak = ledger.peak
    current = ledger.drawdown
    maximum = ledger.maximum_drawdown
    for mark in wealth_marks:
        mark = exact(mark, "wealth observation")
        peak = max(peak, mark)
        current = peak - mark
        maximum = max(maximum, current)
    return DrawdownResult(peak, current, maximum)


def affine_segments(ledger, endpoints):
    """Exact continuous result for caller-certified affine adjacent segments."""
    return observations(ledger, endpoints)


def current_from_deficits(current_drawdown, previous_deficit, next_deficit):
    current_drawdown = nonnegative(current_drawdown, "drawdown")
    return max(0, current_drawdown + exact(next_deficit) - exact(previous_deficit))


def stress_passes(result, ceiling):
    return result.maximum <= nonnegative(ceiling, "drawdown ceiling")


def validate_initial(ledger, deficit, drawdown):
    if exact(deficit) != ledger.deficit or nonnegative(drawdown, "drawdown") != ledger.drawdown:
        raise ContractError("initial coordinates disagree with the ledger")
