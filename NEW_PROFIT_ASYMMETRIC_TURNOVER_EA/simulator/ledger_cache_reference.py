"""Reference model for financial-ledger cache invariants.

This is a Python specification/test model, not an execution of MQL5 code.
It mirrors the intended rules so event sequences can be checked deterministically.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from typing import Dict, Iterable, Set


@dataclass(frozen=True)
class Deal:
    ticket: int
    position_id: int
    symbol: str
    magic: int
    time: int
    entry: str
    profit: float = 0.0
    commission: float = 0.0
    swap: float = 0.0
    fee: float = 0.0

    @property
    def net(self) -> float:
        return self.profit + self.commission + self.swap + self.fee


@dataclass
class PositionLedger:
    position_id: int
    opening_time: int | None = None
    deal_count: int = 0
    profit: float = 0.0
    commission: float = 0.0
    swap: float = 0.0
    fee: float = 0.0

    @property
    def net(self) -> float:
        return self.profit + self.commission + self.swap + self.fee

    def add(self, deal: Deal) -> None:
        self.deal_count += 1
        self.profit += deal.profit
        self.commission += deal.commission
        self.swap += deal.swap
        self.fee += deal.fee


@dataclass
class Ledger:
    positions: Dict[int, PositionLedger] = field(default_factory=dict)
    deal_count: int = 0
    profit: float = 0.0
    commission: float = 0.0
    swap: float = 0.0
    fee: float = 0.0
    coverage_complete: bool = True

    @property
    def net(self) -> float:
        return self.profit + self.commission + self.swap + self.fee

    def add(self, position_id: int, deal: Deal) -> None:
        row = self.positions[position_id]
        row.add(deal)
        self.deal_count += 1
        self.profit += deal.profit
        self.commission += deal.commission
        self.swap += deal.swap
        self.fee += deal.fee


class LedgerCache:
    def __init__(self, symbol: str, magic: int, from_time: int):
        self.symbol = symbol
        self.magic = magic
        self.from_time = from_time
        self.ledger = Ledger()
        self.processed_tickets: Set[int] = set()

    def rebuild(self, history: Iterable[Deal], to_time: int) -> None:
        deals = [
            d for d in history
            if d.symbol == self.symbol and d.time <= to_time
        ]
        seeded_ids = {
            d.position_id for d in deals
            if d.magic == self.magic and d.position_id != 0
        }
        ledger = Ledger(
            positions={pid: PositionLedger(pid) for pid in seeded_ids}
        )
        for deal in deals:
            row = ledger.positions.get(deal.position_id)
            if row is not None and deal.entry in {"IN", "INOUT"}:
                if row.opening_time is None or deal.time < row.opening_time:
                    row.opening_time = deal.time
        for pid, row in ledger.positions.items():
            if row.opening_time is None or (
                self.from_time > 0 and row.opening_time < self.from_time
            ):
                ledger.coverage_complete = False
        for deal in deals:
            if (
                deal.position_id in seeded_ids
                and self.from_time <= deal.time <= to_time
            ):
                ledger.add(deal.position_id, deal)
        self.ledger = ledger
        self.processed_tickets = {
            d.ticket for d in deals if d.position_id in seeded_ids
        }

    def apply(self, deal: Deal, to_time: int) -> bool:
        if deal.ticket == 0 or deal.ticket in self.processed_tickets:
            return True
        if deal.symbol != self.symbol or deal.position_id == 0:
            return True
        row = self.ledger.positions.get(deal.position_id)
        if row is None:
            if deal.magic == self.magic:
                return False  # caller must run full reconciliation
            return True
        self.processed_tickets.add(deal.ticket)
        if self.from_time <= deal.time <= to_time:
            self.ledger.add(deal.position_id, deal)
        if deal.entry in {"IN", "INOUT"}:
            if row.opening_time is None or deal.time < row.opening_time:
                row.opening_time = deal.time
                self.ledger.coverage_complete = all(
                    position.opening_time is not None
                    and (
                        self.from_time <= 0
                        or position.opening_time >= self.from_time
                    )
                    for position in self.ledger.positions.values()
                )
        return True


def full_ledger(history: Iterable[Deal], symbol: str, magic: int,
                from_time: int, to_time: int) -> Ledger:
    cache = LedgerCache(symbol, magic, from_time)
    cache.rebuild(history, to_time)
    return cache.ledger


def assert_ledgers_equal(actual: Ledger, expected: Ledger) -> None:
    assert set(actual.positions) == set(expected.positions)
    assert actual.deal_count == expected.deal_count
    assert actual.coverage_complete == expected.coverage_complete
    for field_name in ("profit", "commission", "swap", "fee", "net"):
        assert abs(getattr(actual, field_name) - getattr(expected, field_name)) < 1e-9
    for pid in expected.positions:
        a, e = actual.positions[pid], expected.positions[pid]
        assert a.deal_count == e.deal_count
        assert a.opening_time == e.opening_time
        for field_name in ("profit", "commission", "swap", "fee", "net"):
            assert abs(getattr(a, field_name) - getattr(e, field_name)) < 1e-9
