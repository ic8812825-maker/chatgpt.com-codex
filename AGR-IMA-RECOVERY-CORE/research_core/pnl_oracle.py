"""Deterministic, broker-agnostic PnL oracle for AGR-IMA research.

This module deliberately has no broker, network, clock, or order-routing adapter.
All monetary inputs use Decimal. Prices are actual execution/mark prices:
BUY opens at Ask and is marked/closed at Bid; SELL opens at Bid and is
marked/closed at Ask. Spread is therefore already embedded in prices.
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal
from typing import Iterable, Literal

Side = Literal["BUY", "SELL"]


def D(value: str | int | Decimal) -> Decimal:
    """Convert exact string/integer/Decimal input; floats are intentionally rejected."""
    if isinstance(value, float):
        raise TypeError("float input is forbidden; use str, int, or Decimal")
    return value if isinstance(value, Decimal) else Decimal(value)


@dataclass(frozen=True)
class LinearInstrument:
    symbol: str
    contract_size: Decimal
    quote_to_account_rate: Decimal = Decimal("1")

    def __post_init__(self) -> None:
        for name in ("contract_size", "quote_to_account_rate"):
            if not isinstance(getattr(self, name), Decimal):
                raise TypeError(f"{name} must be Decimal; binary floats are forbidden")
        if not self.symbol.strip():
            raise ValueError("symbol must be non-empty")
        if self.contract_size <= 0:
            raise ValueError("contract_size must be > 0")
        if self.quote_to_account_rate <= 0:
            raise ValueError("quote_to_account_rate must be > 0")


@dataclass(frozen=True)
class Position:
    side: Side
    volume_lots: Decimal
    open_price: Decimal
    commission_account: Decimal = Decimal("0")
    swap_account: Decimal = Decimal("0")
    fees_account: Decimal = Decimal("0")

    def __post_init__(self) -> None:
        for name in ("volume_lots", "open_price", "commission_account", "swap_account", "fees_account"):
            if not isinstance(getattr(self, name), Decimal):
                raise TypeError(f"{name} must be Decimal; binary floats are forbidden")
        if self.side not in ("BUY", "SELL"):
            raise ValueError("side must be BUY or SELL")
        if self.volume_lots <= 0:
            raise ValueError("volume_lots must be > 0")
        if self.open_price <= 0:
            raise ValueError("open_price must be > 0")
        for name in ("commission_account", "swap_account", "fees_account"):
            if getattr(self, name) < 0:
                raise ValueError(f"{name} must be a non-negative cost")


@dataclass(frozen=True)
class PositionPnL:
    gross_quote: Decimal
    gross_account: Decimal
    costs_account: Decimal
    net_account: Decimal


@dataclass(frozen=True)
class BasketPnL:
    gross_lots: Decimal
    net_lots: Decimal
    gross_account: Decimal
    costs_account: Decimal
    net_account: Decimal


def position_pnl(
    instrument: LinearInstrument,
    position: Position,
    mark_price: Decimal,
) -> PositionPnL:
    """Mark one linear-contract position using the already-side-correct mark."""
    if not isinstance(mark_price, Decimal):
        raise TypeError("mark_price must be Decimal; binary floats are forbidden")
    if mark_price <= 0:
        raise ValueError("mark_price must be > 0")
    sign = Decimal("1") if position.side == "BUY" else Decimal("-1")
    gross_quote = (
        sign * position.volume_lots * instrument.contract_size
        * (mark_price - position.open_price)
    )
    gross_account = gross_quote * instrument.quote_to_account_rate
    costs = (
        position.commission_account
        + position.swap_account
        + position.fees_account
    )
    return PositionPnL(
        gross_quote=gross_quote,
        gross_account=gross_account,
        costs_account=costs,
        net_account=gross_account - costs,
    )


def basket_pnl(
    instrument: LinearInstrument,
    positions_and_marks: Iterable[tuple[Position, Decimal]],
) -> BasketPnL:
    """Aggregate same-symbol linear positions; marks must already be Bid/Ask-correct."""
    gross_lots = Decimal("0")
    net_lots = Decimal("0")
    gross_account = Decimal("0")
    costs_account = Decimal("0")
    for position, mark in positions_and_marks:
        result = position_pnl(instrument, position, mark)
        gross_lots += position.volume_lots
        net_lots += (
            position.volume_lots
            if position.side == "BUY"
            else -position.volume_lots
        )
        gross_account += result.gross_account
        costs_account += result.costs_account
    return BasketPnL(
        gross_lots=gross_lots,
        net_lots=net_lots,
        gross_account=gross_account,
        costs_account=costs_account,
        net_account=gross_account - costs_account,
    )


def validate_quote(bid: Decimal, ask: Decimal) -> None:
    if not isinstance(bid, Decimal) or not isinstance(ask, Decimal):
        raise TypeError("Bid and Ask must be Decimal; binary floats are forbidden")
    if bid <= 0 or ask <= 0:
        raise ValueError("Bid and Ask must be > 0")
    if bid > ask:
        raise ValueError("crossed quote: Bid must be <= Ask")


def mark_price_for_side(side: Side, bid: Decimal, ask: Decimal) -> Decimal:
    """Return executable close/mark side: BUY→Bid, SELL→Ask."""
    validate_quote(bid, ask)
    if side == "BUY":
        return bid
    if side == "SELL":
        return ask
    raise ValueError("side must be BUY or SELL")
