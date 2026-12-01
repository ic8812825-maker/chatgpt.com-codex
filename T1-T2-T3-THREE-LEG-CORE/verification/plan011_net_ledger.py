#!/usr/bin/env python3
"""PLAN-011 parameterized net ledger. Research-only; no broker/live integration."""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal
from enum import Enum
from typing import Sequence

D = Decimal
ZERO = D("0")


class Side(str, Enum):
    BUY = "BUY"
    SELL = "SELL"

    @property
    def sign(self) -> Decimal:
        return D("1") if self is Side.BUY else D("-1")

    @property
    def liquidation_quote(self) -> str:
        return "bid" if self is Side.BUY else "ask"


@dataclass(frozen=True)
class Fee:
    """Positive fee amount in fee_currency; FX converts it to account currency."""
    amount: Decimal = ZERO
    fx_to_account: Decimal = D("1")

    def account_cost(self) -> Decimal:
        if self.amount < ZERO or self.fx_to_account <= ZERO:
            raise ValueError("Fee amount must be >= 0 and FX rate > 0")
        return self.amount * self.fx_to_account


@dataclass(frozen=True)
class Fill:
    side: Side
    lots: Decimal
    price: Decimal
    cash_per_price_unit_per_lot: Decimal
    fx_to_account: Decimal
    commission: Fee = Fee()
    reference_executable_price: Decimal | None = None

    def validate(self) -> None:
        if self.lots <= ZERO or self.cash_per_price_unit_per_lot <= ZERO:
            raise ValueError("lots and cash multiplier must be positive")
        if self.price <= ZERO or self.fx_to_account <= ZERO:
            raise ValueError("fill price and FX rate must be positive")

    def slippage_pnl_audit(self, is_entry: bool) -> Decimal:
        """PnL impact vs executable reference; audit only, never deducted twice.

        Entry: adverse buy is a higher fill, adverse sell a lower fill.
        Exit: adverse buy-to-close is higher, adverse sell-to-close is lower.
        The role changes the sign. The actual fill already embeds this impact.
        """
        if self.reference_executable_price is None:
            return ZERO
        self.validate()
        role_sign = -self.side.sign if is_entry else self.side.sign
        return (
            role_sign
            * self.lots
            * (self.price - self.reference_executable_price)
            * self.cash_per_price_unit_per_lot
            * self.fx_to_account
        )


@dataclass(frozen=True)
class ClosedLeg:
    entry: Fill
    exit: Fill
    swap_cashflow_account: Decimal = ZERO

    def validate(self) -> None:
        self.entry.validate()
        self.exit.validate()
        if self.entry.side is not self.exit.side or self.entry.lots != self.exit.lots:
            raise ValueError("Closed leg entry/exit side and lots must match")
        if self.entry.cash_per_price_unit_per_lot != self.exit.cash_per_price_unit_per_lot:
            raise ValueError("Contract cash multiplier changed within a leg")

    def gross_realized_account(self) -> Decimal:
        self.validate()
        return (
            self.entry.side.sign
            * self.entry.lots
            * (self.exit.price - self.entry.price)
            * self.entry.cash_per_price_unit_per_lot
            * self.exit.fx_to_account
        )


@dataclass(frozen=True)
class OpenLeg:
    entry: Fill
    bid: Decimal
    ask: Decimal
    mark_fx_to_account: Decimal
    expected_exit_commission: Fee = Fee()
    swap_cashflow_account: Decimal = ZERO

    def validate(self) -> None:
        self.entry.validate()
        if self.bid <= ZERO or self.ask < self.bid or self.mark_fx_to_account <= ZERO:
            raise ValueError("Invalid Bid/Ask or mark FX")

    @property
    def liquidation_price(self) -> Decimal:
        self.validate()
        return self.bid if self.entry.side is Side.BUY else self.ask

    def floating_gross_account(self) -> Decimal:
        return (
            self.entry.side.sign
            * self.entry.lots
            * (self.liquidation_price - self.entry.price)
            * self.entry.cash_per_price_unit_per_lot
            * self.mark_fx_to_account
        )


@dataclass(frozen=True)
class NetSnapshot:
    realized_gross_account: Decimal
    floating_liquidation_gross_account: Decimal
    incurred_costs_account: Decimal
    estimated_exit_costs_account: Decimal
    swap_cashflow_account: Decimal
    other_cashflow_account: Decimal
    net_liquidation_estimate_account: Decimal
    slippage_audit_account: Decimal


@dataclass(frozen=True)
class NetLedger:
    closed_legs: tuple[ClosedLeg, ...]
    open_legs: tuple[OpenLeg, ...]
    other_fees: tuple[Fee, ...] = ()
    other_cashflow_account: Decimal = ZERO

    def validate_t2_three_leg_book(self, first_move_direction: int) -> None:
        """Validate the exact T2 book without placing or modifying any orders."""
        if first_move_direction not in (-1, 1):
            raise ValueError("first_move_direction must be +1 or -1")
        expected_aligned = Side.BUY if first_move_direction == 1 else Side.SELL
        expected_counter = Side.SELL if first_move_direction == 1 else Side.BUY
        if len(self.closed_legs) != 1 or len(self.open_legs) != 3:
            raise ValueError("T2 book requires one closed original leg and exactly three open legs")
        closed = self.closed_legs[0]
        if closed.entry.side is not expected_counter or closed.entry.lots != D("1.00"):
            raise ValueError("T2 closed leg must be the losing original 1.00 opposite-side leg")
        expected = (
            (expected_aligned, D("1.00")),
            (expected_aligned, D("0.20")),
            (expected_counter, D("0.90")),
        )
        actual = tuple((leg.entry.side, leg.entry.lots) for leg in self.open_legs)
        if actual != expected:
            raise ValueError(f"Unexpected T2 open book: {actual!r}; expected {expected!r}")

    def snapshot(self) -> NetSnapshot:
        if not self.open_legs:
            raise ValueError("At least one open leg is required for a liquidation snapshot")

        for leg in self.closed_legs:
            leg.validate()
        for leg in self.open_legs:
            leg.validate()

        realized = sum((leg.gross_realized_account() for leg in self.closed_legs), ZERO)
        floating = sum((leg.floating_gross_account() for leg in self.open_legs), ZERO)

        incurred_fees = (
            [leg.entry.commission for leg in self.closed_legs]
            + [leg.exit.commission for leg in self.closed_legs]
            + [leg.entry.commission for leg in self.open_legs]
            + list(self.other_fees)
        )
        incurred_costs = sum((fee.account_cost() for fee in incurred_fees), ZERO)
        estimated_exit_costs = sum(
            (leg.expected_exit_commission.account_cost() for leg in self.open_legs),
            ZERO,
        )
        swaps = (
            sum((leg.swap_cashflow_account for leg in self.closed_legs), ZERO)
            + sum((leg.swap_cashflow_account for leg in self.open_legs), ZERO)
        )
        slippage_audit = (
            sum((leg.entry.slippage_pnl_audit(is_entry=True) for leg in self.closed_legs), ZERO)
            + sum((leg.exit.slippage_pnl_audit(is_entry=False) for leg in self.closed_legs), ZERO)
            + sum((leg.entry.slippage_pnl_audit(is_entry=True) for leg in self.open_legs), ZERO)
        )

        net = (
            realized + floating - incurred_costs - estimated_exit_costs
            + swaps + self.other_cashflow_account
        )
        return NetSnapshot(
            realized, floating, incurred_costs, estimated_exit_costs,
            swaps, self.other_cashflow_account, net, slippage_audit,
        )

    def actual_full_close(self, exit_fills: Sequence[Fill]) -> Decimal:
        """Return net account-currency result after actual fills for all open legs.

        Each exit fill carries its actual exit commission, FX and optional
        executable reference. No estimated exit fee is used in this result.
        """
        if len(exit_fills) != len(self.open_legs):
            raise ValueError("One actual exit fill is required per open leg")

        realized = sum((leg.gross_realized_account() for leg in self.closed_legs), ZERO)
        costs = (
            sum((leg.entry.commission.account_cost() + leg.exit.commission.account_cost()
                 for leg in self.closed_legs), ZERO)
            + sum((leg.entry.commission.account_cost() for leg in self.open_legs), ZERO)
            + sum((fee.account_cost() for fee in self.other_fees), ZERO)
        )
        new_realized = ZERO
        new_exit_costs = ZERO
        new_slippage = ZERO
        for leg, exit_fill in zip(self.open_legs, exit_fills):
            exit_fill.validate()
            if exit_fill.side is not leg.entry.side or exit_fill.lots != leg.entry.lots:
                raise ValueError("Actual exit fill must match its open position")
            if exit_fill.cash_per_price_unit_per_lot != leg.entry.cash_per_price_unit_per_lot:
                raise ValueError("Contract cash multiplier changed within a leg")
            new_realized += (
                leg.entry.side.sign * leg.entry.lots
                * (exit_fill.price - leg.entry.price)
                * leg.entry.cash_per_price_unit_per_lot
                * exit_fill.fx_to_account
            )
            new_exit_costs += exit_fill.commission.account_cost()
            new_slippage += exit_fill.slippage_pnl_audit(is_entry=False)

        entry_slippage = (
            sum((leg.entry.slippage_pnl_audit(is_entry=True) for leg in self.closed_legs), ZERO)
            + sum((leg.entry.slippage_pnl_audit(is_entry=True) for leg in self.open_legs), ZERO)
            + sum((leg.exit.slippage_pnl_audit(is_entry=False) for leg in self.closed_legs), ZERO)
        )
        swaps = (
            sum((leg.swap_cashflow_account for leg in self.closed_legs), ZERO)
            + sum((leg.swap_cashflow_account for leg in self.open_legs), ZERO)
        )
        # Slippage is informational only: actual fills already determine PnL.
        _slippage_audit = entry_slippage + new_slippage
        return realized + new_realized - costs - new_exit_costs + swaps + self.other_cashflow_account


def _fee(amount: str, fx: str = "1") -> Fee:
    return Fee(D(amount), D(fx))


def demo_four_branches() -> None:
    """Synthetic sign/side fixture; values are illustrative, not broker parameters."""
    for s in (1, -1):
        side = Side.BUY if s == 1 else Side.SELL
        opposite = Side.SELL if s == 1 else Side.BUY
        p1, p2, k = D("100"), D("110") if s == 1 else D("90"), D("1")
        # Both T1 hedge legs: close the losing one at T2, retain the winner.
        closed_side = opposite
        closed_entry = Fill(closed_side, D("1"), p1, k, D("1"), _fee("0.2"))
        closed_exit_price = p2
        closed_exit = Fill(closed_side, D("1"), closed_exit_price, k, D("1"), _fee("0.2"))
        closed = ClosedLeg(closed_entry, closed_exit)

        retained = OpenLeg(
            Fill(side, D("1"), p1, k, D("1"), _fee("0.2")),
            bid=p2 - D("0.01"), ask=p2 + D("0.01"), mark_fx_to_account=D("1"),
            expected_exit_commission=_fee("0.2"),
        )
        aligned = OpenLeg(
            Fill(side, D("0.2"), p2 + (D("0.01") if side is Side.BUY else D("-0.01")), k, D("1"), _fee("0.04")),
            bid=p2 - D("0.01"), ask=p2 + D("0.01"), mark_fx_to_account=D("1"),
            expected_exit_commission=_fee("0.04"),
        )
        counter = OpenLeg(
            Fill(opposite, D("0.9"), p2 + (D("-0.01") if opposite is Side.SELL else D("0.01")), k, D("1"), _fee("0.18")),
            bid=p2 - D("0.01"), ask=p2 + D("0.01"), mark_fx_to_account=D("1"),
            expected_exit_commission=_fee("0.18"),
        )
        ledger = NetLedger((closed,), (retained, aligned, counter))
        ledger.validate_t2_three_leg_book(s)
        snap = ledger.snapshot()
        assert snap.net_liquidation_estimate_account < snap.realized_gross_account + snap.floating_liquidation_gross_account
        assert len(ledger.open_legs) == 3
        assert (side, aligned.entry.side, counter.entry.side) == (
            (Side.BUY, Side.BUY, Side.SELL) if s == 1
            else (Side.SELL, Side.SELL, Side.BUY)
        )
        # Mark liquidation is BUY at Bid and SELL at Ask.
        assert retained.liquidation_price == (retained.bid if side is Side.BUY else retained.ask)


if __name__ == "__main__":
    demo_four_branches()
    print("PLAN-011 NET LEDGER MODEL PASS — synthetic fixtures only; not broker validated")
