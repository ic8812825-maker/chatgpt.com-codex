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


@dataclass(frozen=True)
class EventCertificate:
    before: object
    after: object
    event_id: str
    kind: object
    price_change: object
    prior_exposure: int
    market_pnl: object
    execution_adjustment: object
    cash_expenses: object
    pending_change: object
    expected_equity: object
    actual_equity: object
    expected_wealth: object
    actual_wealth: object
    embedded_attribution: object = 0

    @property
    def unexplained_execution(self):
        return self.execution_adjustment + self.embedded_attribution

    @property
    def equity_residual(self):
        return self.actual_equity - self.expected_equity

    @property
    def wealth_residual(self):
        return self.actual_wealth - self.expected_wealth

    @property
    def deficit_change(self):
        return self.after.ledger.deficit - self.before.ledger.deficit


def event_certificate(before, after, event_id, kind, execution, records):
    from .cost_model import REALIZED

    start, end = before.ledger, after.ledger
    if start.base != end.base or start.start != end.start:
        raise ContractError("event changed a monetary base")
    net = sum(int(p.direction) * p.units for p in start.positions)
    movement = end.mark - start.mark
    market = net * movement
    realized_costs = tuple(row for row in records if row.after is REALIZED)
    embedded = sum(row.actual for row in realized_costs if row.expense.embedded_in_price)
    if embedded > max(0, -execution):
        raise ContractError("embedded attribution exceeds execution loss")
    cash = sum(row.actual for row in realized_costs if not row.expense.embedded_in_price)
    delta_k = sum((row.new_estimate or 0) - (row.previous_estimate or 0) for row in records)
    expected_e = market + execution - cash
    certificate = EventCertificate(
        before, after, event_id, kind, movement, net, market, execution, cash, delta_k,
        expected_e, end.equity - start.equity, expected_e - delta_k, end.wealth - start.wealth,
        embedded_attribution=embedded,
    )
    if certificate.equity_residual or certificate.wealth_residual or (
        certificate.deficit_change != -certificate.actual_wealth
    ):
        raise ContractError("capital conservation certificate failed")
    return certificate
