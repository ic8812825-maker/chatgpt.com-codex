"""Access public monetary coordinates from the authoritative ledger."""

from dataclasses import dataclass
from fractions import Fraction

from .capital_ledger import Ledger


@dataclass(frozen=True)
class MoneyCoordinates:
    balance: Fraction
    equity: Fraction
    liquidation_wealth: Fraction
    deficit: Fraction
    drawdown: Fraction


def coordinates(ledger: Ledger):
    return MoneyCoordinates(
        ledger.balance, ledger.equity, ledger.wealth, ledger.deficit, ledger.drawdown,
    )
