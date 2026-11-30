"""Research-only discrete fill accounting oracle.

FIFO lot matching for one linear instrument. Each fill is an immutable economic
event. Gross realized PnL and costs are reported separately so a caller can post
REALIZED_PNL and COST ledger events exactly once. Actual fill prices already
contain spread and slippage; neither is charged again.
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal
from typing import Literal

Side = Literal["BUY", "SELL"]
Action = Literal["OPEN", "CLOSE", "SWAP_COST"]


@dataclass(frozen=True)
class FillEvent:
    event_id: str
    action: Action
    side: Side
    volume: Decimal
    price: Decimal
    quote_to_account_rate: Decimal
    commission_account: Decimal = Decimal("0")
    fees_account: Decimal = Decimal("0")
    swap_account: Decimal = Decimal("0")
    timestamp: str = ""

    def __post_init__(self) -> None:
        if not self.event_id or not self.event_id.strip():
            raise ValueError("event_id must be non-empty")
        if not self.timestamp or not self.timestamp.strip():
            raise ValueError("timestamp must be non-empty")
        if self.action not in ("OPEN", "CLOSE", "SWAP_COST"):
            raise ValueError("unsupported action")
        if self.side not in ("BUY", "SELL"):
            raise ValueError("side must be BUY or SELL")
        for name in ("volume", "price", "quote_to_account_rate",
                     "commission_account", "fees_account", "swap_account"):
            value = getattr(self, name)
            if not isinstance(value, Decimal):
                raise TypeError(f"{name} must be Decimal")
            if not value.is_finite():
                raise ValueError(f"{name} must be finite")
        if self.volume <= 0 or self.price <= 0 or self.quote_to_account_rate <= 0:
            raise ValueError("volume, price and FX rate must be > 0")
        if min(self.commission_account, self.fees_account, self.swap_account) < 0:
            raise ValueError("cost fields must be non-negative")
        if self.action != "SWAP_COST" and self.swap_account != 0:
            raise ValueError("swap must be posted as a separate SWAP_COST event")
        if self.action == "SWAP_COST" and (self.commission_account or self.fees_account):
            raise ValueError("SWAP_COST event cannot also contain commission or fees")


@dataclass(frozen=True)
class OpenLot:
    event_id: str
    side: Side
    remaining_volume: Decimal
    open_price: Decimal


@dataclass(frozen=True)
class AccountingResult:
    realized_gross_account: Decimal
    costs_account: Decimal
    open_volume_buy: Decimal
    open_volume_sell: Decimal
    matched_volume: Decimal


class DiscreteFillAccountant:
    """FIFO matching; no broker adapter, margin model, or order submission."""

    def __init__(self, contract_size: Decimal) -> None:
        if not isinstance(contract_size, Decimal):
            raise TypeError("contract_size must be Decimal")
        if not contract_size.is_finite() or contract_size <= 0:
            raise ValueError("contract_size must be finite and > 0")
        self.contract_size = contract_size
        self._lots: list[OpenLot] = []
        self._events: dict[str, FillEvent] = {}
        self._realized = Decimal("0")
        self._costs = Decimal("0")
        self._matched = Decimal("0")

    def apply(self, event: FillEvent) -> bool:
        previous = self._events.get(event.event_id)
        if previous is not None:
            if previous == event:
                return False
            raise ValueError("event_id collision: payload differs")

        # Stage every arithmetic result and book mutation before committing any
        # state. Decimal context traps (Inexact/Rounded/Overflow, etc.) may raise
        # during an otherwise valid-looking update; a failed fill must not consume
        # its ID, remove lots, or partially update realized PnL/costs/volume.
        new_lots = list(self._lots)
        new_realized = self._realized
        new_costs = self._costs
        new_matched = self._matched

        costs = event.commission_account + event.fees_account + event.swap_account
        if event.action == "SWAP_COST":
            new_costs += costs
        elif event.action == "OPEN":
            if event.swap_account:
                raise ValueError("swap is not an opening fill cost")
            new_lots.append(OpenLot(event.event_id, event.side, event.volume, event.price))
            new_costs += event.commission_account + event.fees_account
        else:
            # CLOSE side identifies the position being closed, not transaction side.
            remaining = event.volume
            candidates = [i for i, lot in enumerate(new_lots) if lot.side == event.side]
            if sum((new_lots[i].remaining_volume for i in candidates), Decimal("0")) < remaining:
                raise ValueError("close volume exceeds open volume on requested side")

            realized = Decimal("0")
            for i in candidates:
                if remaining == 0:
                    break
                lot = new_lots[i]
                matched = min(lot.remaining_volume, remaining)
                sign = Decimal("1") if lot.side == "BUY" else Decimal("-1")
                realized += (
                    sign * matched * self.contract_size
                    * (event.price - lot.open_price)
                    * event.quote_to_account_rate
                )
                new_lots[i] = OpenLot(
                    lot.event_id, lot.side, lot.remaining_volume - matched, lot.open_price
                )
                remaining -= matched

            new_lots = [lot for lot in new_lots if lot.remaining_volume > 0]
            new_realized += realized
            new_matched += event.volume
            new_costs += event.commission_account + event.fees_account

        # Commit only after all calculations above have completed successfully.
        self._lots = new_lots
        self._realized = new_realized
        self._costs = new_costs
        self._matched = new_matched
        self._events[event.event_id] = event
        return True

    def snapshot(self) -> AccountingResult:
        buy = sum((x.remaining_volume for x in self._lots if x.side == "BUY"), Decimal("0"))
        sell = sum((x.remaining_volume for x in self._lots if x.side == "SELL"), Decimal("0"))
        return AccountingResult(self._realized, self._costs, buy, sell, self._matched)

    @property
    def open_lots(self) -> tuple[OpenLot, ...]:
        return tuple(self._lots)

    @property
    def event_count(self) -> int:
        return len(self._events)
