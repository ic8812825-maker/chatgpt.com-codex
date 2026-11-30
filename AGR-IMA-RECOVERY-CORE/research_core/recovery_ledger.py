"""Append-only analytical Recovery ledger with explicit cash conservation.

This is an in-memory research model, not proof of physical fund segregation.
All event amounts are denominated in the ledger's account currency. FX conversion
must be performed and evidenced before an event is admitted.
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal
from typing import Literal

EventKind = Literal[
    "SEED", "REALIZED_PNL", "COST",
    "EXTERNAL_DEPOSIT", "EXTERNAL_WITHDRAWAL",
    "COMMITMENT_ADD", "COMMITMENT_RELEASE",
]

_REQUIRED_SOURCE = {
    "SEED": "RECOVERY_EXTERNAL_SEED",
    "REALIZED_PNL": "RECOVERY_OPERATION",
    "COST": "RECOVERY_OPERATION",
    "EXTERNAL_DEPOSIT": "EXTERNAL_NON_RECOVERY",
    "EXTERNAL_WITHDRAWAL": "EXTERNAL_NON_RECOVERY",
    "COMMITMENT_ADD": "RECOVERY_COMMITMENT",
    "COMMITMENT_RELEASE": "RECOVERY_COMMITMENT",
}


@dataclass(frozen=True)
class LedgerEvent:
    event_id: str
    kind: EventKind
    amount: Decimal
    currency: str
    timestamp: str
    source: str


@dataclass(frozen=True)
class LedgerSnapshot:
    recovery_seed: Decimal
    realized_pnl: Decimal
    costs: Decimal
    external_net_flows: Decimal
    cash_balance: Decimal
    commitments: Decimal
    recovery_capital: Decimal
    available_recovery_value: Decimal


class RecoveryLedger:
    """Deterministic event ledger; duplicate delivery is idempotent."""

    def __init__(self, account_currency: str) -> None:
        if not account_currency or len(account_currency) != 3:
            raise ValueError("account_currency must be a 3-letter currency code")
        self.account_currency = account_currency.upper()
        self._events: dict[str, LedgerEvent] = {}
        self._seed = Decimal("0")
        self._realized_pnl = Decimal("0")
        self._costs = Decimal("0")
        self._external_net = Decimal("0")
        self._cash = Decimal("0")
        self._commitments = Decimal("0")
        self._operations_started = False

    def apply(self, event: LedgerEvent) -> bool:
        """Apply once. Return False for an identical duplicate event_id."""
        if not isinstance(event.amount, Decimal):
            raise TypeError("event amount must be Decimal; binary floats are forbidden")
        if not event.amount.is_finite():
            raise ValueError("event amount must be finite")
        if not event.event_id.strip() or not event.timestamp.strip():
            raise ValueError("event_id and timestamp must be non-empty")
        if event.currency.upper() != self.account_currency:
            raise ValueError("event currency must equal ledger account currency")
        if event.source == "INITIAL_WIN_PROCEEDS":
            raise ValueError("forbidden source: INITIAL_WIN_PROCEEDS")
        if event.kind not in _REQUIRED_SOURCE:
            raise ValueError("unsupported event kind")
        if event.source != _REQUIRED_SOURCE[event.kind]:
            raise ValueError("event source does not match event kind")

        previous = self._events.get(event.event_id)
        if previous is not None:
            if previous == event:
                return False
            raise ValueError("event_id collision: payload differs from prior event")

        if event.kind == "REALIZED_PNL":
            if event.amount == 0:
                raise ValueError("REALIZED_PNL amount must be non-zero")
        elif event.amount <= 0:
            raise ValueError("event amount must be > 0")

        if event.kind == "SEED" and self._operations_started:
            raise ValueError("Recovery seed must be fixed before Recovery operations")

        if event.kind == "COMMITMENT_RELEASE" and event.amount > self._commitments:
            raise ValueError("commitment release exceeds outstanding commitments")

        # Stage the complete next state first. Decimal context rounding can make
        # an algebraically valid conservation identity fail at runtime; such a
        # failure must not leave partially applied balances or a consumed ID.
        new_seed = self._seed
        new_realized_pnl = self._realized_pnl
        new_costs = self._costs
        new_external_net = self._external_net
        new_cash = self._cash
        new_commitments = self._commitments
        new_operations_started = self._operations_started

        if event.kind == "SEED":
            new_seed += event.amount
            new_cash += event.amount
        elif event.kind == "REALIZED_PNL":
            new_realized_pnl += event.amount
            new_cash += event.amount
            new_operations_started = True
        elif event.kind == "COST":
            new_costs += event.amount
            new_cash -= event.amount
            new_operations_started = True
        elif event.kind == "EXTERNAL_DEPOSIT":
            new_external_net += event.amount
            new_cash += event.amount
        elif event.kind == "EXTERNAL_WITHDRAWAL":
            new_external_net -= event.amount
            new_cash -= event.amount
        elif event.kind == "COMMITMENT_ADD":
            new_commitments += event.amount
        elif event.kind == "COMMITMENT_RELEASE":
            new_commitments -= event.amount

        new_recovery_capital = new_seed + new_realized_pnl - new_costs
        expected_cash = new_recovery_capital + new_external_net
        if new_cash != expected_cash:
            raise AssertionError(
                f"cash conservation failed: {new_cash} != {expected_cash}"
            )

        # Commit only after every staged value passes the conservation check.
        self._seed = new_seed
        self._realized_pnl = new_realized_pnl
        self._costs = new_costs
        self._external_net = new_external_net
        self._cash = new_cash
        self._commitments = new_commitments
        self._operations_started = new_operations_started
        self._events[event.event_id] = event
        return True

    @property
    def recovery_capital(self) -> Decimal:
        return self._seed + self._realized_pnl - self._costs

    def assert_conservation(self) -> None:
        """Check cash = eligible Recovery capital + separately tracked external flows."""
        expected = self.recovery_capital + self._external_net
        if self._cash != expected:
            raise AssertionError(f"cash conservation failed: {self._cash} != {expected}")

    def snapshot(self, unrealized_pnl: Decimal = Decimal("0")) -> LedgerSnapshot:
        if not isinstance(unrealized_pnl, Decimal):
            raise TypeError("unrealized_pnl must be Decimal")
        if not unrealized_pnl.is_finite():
            raise ValueError("unrealized_pnl must be finite")
        self.assert_conservation()
        return LedgerSnapshot(
            recovery_seed=self._seed,
            realized_pnl=self._realized_pnl,
            costs=self._costs,
            external_net_flows=self._external_net,
            cash_balance=self._cash,
            commitments=self._commitments,
            recovery_capital=self.recovery_capital,
            available_recovery_value=self.recovery_capital + unrealized_pnl - self._commitments,
        )

    @property
    def event_count(self) -> int:
        return len(self._events)
