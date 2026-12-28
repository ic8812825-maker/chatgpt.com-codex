"""Independent accounting oracle for realized, floating and liquidation results.
All monetary values are in the account deposit currency. This model does not
reuse the MQL5 implementation."""
from __future__ import annotations
from dataclasses import dataclass
from math import isfinite

@dataclass(frozen=True)
class CashFlow:
    ticket: int
    position_id: int
    profit: float = 0.0
    commission: float = 0.0
    swap: float = 0.0
    fee: float = 0.0
    @property
    def net(self) -> float:
        return self.profit + self.commission + self.swap + self.fee

@dataclass(frozen=True)
class FinancialLayers:
    realized_profit: float
    realized_commission: float
    realized_swap: float
    realized_fee: float
    floating_profit: float
    floating_swap: float
    liquidation_execution_profit: float
    future_swap: float
    estimated_close_commission: float
    @property
    def realized_net(self) -> float:
        return self.realized_profit + self.realized_commission + self.realized_swap + self.realized_fee
    @property
    def open_mark_to_market_net(self) -> float:
        return self.realized_net + self.floating_profit + self.floating_swap
    @property
    def liquidation_net_estimate(self) -> float:
        # Execution P/L replaces floating P/L; never add both.
        return self.realized_net + self.liquidation_execution_profit + self.floating_swap + self.future_swap - self.estimated_close_commission

def aggregate_unique_cash_flows(flows: list[CashFlow]) -> tuple[float, float, float, float, float]:
    """Aggregate unique deal tickets; repeated delivery is idempotent."""
    by_ticket: dict[int, CashFlow] = {}
    for flow in flows:
        if flow.ticket <= 0 or flow.position_id < 0:
            raise ValueError("invalid deal identity")
        previous = by_ticket.get(flow.ticket)
        if previous is not None and previous != flow:
            raise ValueError("same deal ticket has conflicting payload")
        by_ticket[flow.ticket] = flow
    profit = sum(x.profit for x in by_ticket.values())
    commission = sum(x.commission for x in by_ticket.values())
    swap = sum(x.swap for x in by_ticket.values())
    fee = sum(x.fee for x in by_ticket.values())
    return profit, commission, swap, fee, profit + commission + swap + fee

def validate_layers(x: FinancialLayers) -> None:
    values = (x.realized_profit, x.realized_commission, x.realized_swap, x.realized_fee, x.floating_profit, x.floating_swap, x.liquidation_execution_profit, x.future_swap, x.estimated_close_commission)
    if not all(isfinite(v) for v in values):
        raise ValueError("non-finite financial component")
    if x.estimated_close_commission < 0:
        raise ValueError("close commission estimate cannot be negative")

def assert_partial_close_conservation(*, realized_before: float, floating_before: float, accrued_swap_before: float, close_profit: float, close_swap_allocation: float, close_commission_paid: float, residual_floating_profit: float, residual_swap: float, residual_close_commission_estimate: float, whole_close_commission_estimate: float, tolerance: float = 1e-8) -> None:
    """Check same-quote whole liquidation against closed part plus residual."""
    if tolerance < 0:
        raise ValueError("negative tolerance")
    if abs(close_swap_allocation + residual_swap - accrued_swap_before) > tolerance:
        raise AssertionError("accrued swap was duplicated or lost")
    if abs(close_commission_paid + residual_close_commission_estimate - whole_close_commission_estimate) > tolerance:
        raise AssertionError("close commission was duplicated or lost")
    before = realized_before + floating_before + accrued_swap_before - whole_close_commission_estimate
    after = realized_before + close_profit + close_swap_allocation - close_commission_paid + residual_floating_profit + residual_swap - residual_close_commission_estimate
    if abs(before - after) > tolerance * max(1.0, abs(before), abs(after)):
        raise AssertionError(f"partial close changed result: before={before}, after={after}")

def assert_no_double_count(x: FinancialLayers) -> None:
    validate_layers(x)
    expected_open = x.realized_net + x.floating_profit + x.floating_swap
    expected_liquidation = x.realized_net + x.liquidation_execution_profit + x.floating_swap + x.future_swap - x.estimated_close_commission
    if abs(x.open_mark_to_market_net - expected_open) > 1e-10:
        raise AssertionError("open mark-to-market accounting mismatch")
    if abs(x.liquidation_net_estimate - expected_liquidation) > 1e-10:
        raise AssertionError("liquidation accounting mismatch")
    if abs(x.liquidation_net_estimate - (expected_liquidation + x.floating_profit)) <= 1e-10 and abs(x.floating_profit) > 1e-10:
        raise AssertionError("floating P/L was added twice")
