"""Exact budget decisions for two evidenced liabilities and an unused reserve."""
from dataclasses import dataclass
from fractions import Fraction as F

from .r9_ledger import exact


@dataclass(frozen=True)
class Allocation:
    close: F
    reserve: F
    reversal: F


def allocations(verified, step, close_due, reversal_due):
    """Enumerate earmarks meeting both liabilities, without moving cash.

    Off-grid residual stays unallocated. Eligibility and consumption of each
    source must still be checked by the canonical journal at execution.
    """
    exact(verified, step, close_due, reversal_due)
    if step <= 0 or min(verified, close_due, reversal_due) < 0:
        raise ValueError("positive step and nonnegative budget required")
    total = verified // step
    least_close = -(-close_due // step)
    least_reverse = -(-reversal_due // step)
    for close in range(least_close, total - least_reverse + 1):
        for reversal in range(least_reverse, total - close + 1):
            for reserve in range(total - close - reversal + 1):
                yield Allocation(step * close, step * reserve, step * reversal)


def maximum_reserve(verified, step, close_due, reversal_due):
    """Return the exact maximum for fixed obligations and one eligible pool."""
    exact(verified, step, close_due, reversal_due)
    if step <= 0 or min(verified, close_due, reversal_due) < 0:
        raise ValueError("positive step and nonnegative budget required")
    close = -(-close_due // step)
    reversal = -(-reversal_due // step)
    remaining = verified // step - close - reversal
    return None if remaining < 0 else Allocation(step * close, step * remaining, step * reversal)
