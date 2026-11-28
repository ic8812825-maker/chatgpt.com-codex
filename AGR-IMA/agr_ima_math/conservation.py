from dataclasses import dataclass

from .errors import ContractError


@dataclass(frozen=True)
class MonetaryDelta:
    realized: object
    unrealized: object
    expenses: object
    liquidation_cost: object

    @property
    def equity(self):
        return self.realized + self.unrealized - self.expenses

    @property
    def wealth(self):
        return self.equity - self.liquidation_cost


def account_delta(before, after):
    if before.base != after.base or before.start != after.start:
        raise ContractError("accounting window requires fixed monetary bases")
    return MonetaryDelta(
        after.realized - before.realized,
        after.unrealized - before.unrealized,
        after.accrued - before.accrued,
        after.liquidation_cost - before.liquidation_cost,
    )


def agrees_with_integral(before, after, gross_integral):
    delta = account_delta(before, after)
    return (
        delta.realized + delta.unrealized == gross_integral
        and delta.equity == after.equity - before.equity
        and delta.wealth == after.wealth - before.wealth
    )
