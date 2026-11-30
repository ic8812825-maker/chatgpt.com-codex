"""Research-only controller for architecture A: close old book, then open new book.

No broker adapter, network calls, or order submission exists in this module.
It consumes externally supplied execution events and fails closed on ambiguity.
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal
from typing import Literal

Side = Literal["BUY", "SELL"]
Phase = Literal["READY", "CLOSING_OLD", "OLD_BOOK_RECONCILED",
                "OPENING_NEW", "COMPLETE", "SAFE_HALT"]


@dataclass(frozen=True)
class Leg:
    leg_id: str
    symbol: str
    side: Side
    volume: Decimal

    def __post_init__(self) -> None:
        if not self.leg_id.strip() or not self.symbol.strip():
            raise ValueError("leg_id and symbol must be non-empty")
        if self.side not in ("BUY", "SELL"):
            raise ValueError("side must be BUY or SELL")
        if not isinstance(self.volume, Decimal):
            raise TypeError("volume must be Decimal")
        if not self.volume.is_finite() or self.volume <= 0:
            raise ValueError("volume must be finite and > 0")


@dataclass(frozen=True)
class ExecutionEvent:
    event_id: str
    leg_id: str
    action: Literal["CLOSE", "OPEN"]
    status: Literal["PARTIAL", "FILLED", "REJECTED", "UNKNOWN"]
    volume: Decimal


class TransitionProtocol:
    """Deterministic transition state machine; all fills are externally supplied."""

    def __init__(self, old_book: tuple[Leg, ...], target_book: tuple[Leg, ...],
                 max_positions: int = 5, funding_source: str = "RECOVERY_CAPITAL") -> None:
        if not isinstance(max_positions, int) or not 1 <= max_positions <= 5:
            raise ValueError("max_positions must be an integer from 1 through the fixed system limit of 5")
        if not target_book:
            raise ValueError("target book must contain at least one leg")
        if len(old_book) > max_positions or len(target_book) > max_positions:
            raise ValueError("old and target books must each respect max_positions")
        if funding_source != "RECOVERY_CAPITAL":
            raise ValueError("transition funding must be RECOVERY_CAPITAL only")
        self.old_book = {leg.leg_id: leg for leg in old_book}
        self.target_book = {leg.leg_id: leg for leg in target_book}
        if len(self.old_book) != len(old_book) or len(self.target_book) != len(target_book):
            raise ValueError("leg_id values must be unique within each book")
        if set(self.old_book) & set(self.target_book):
            raise ValueError("target leg IDs must be new IDs, not reused old IDs")
        if len({leg.symbol for leg in old_book + target_book}) > 1:
            raise ValueError("v0.1 supports one symbol per transition")
        self.max_positions = max_positions
        self.phase: Phase = "READY"
        self.remaining_old = {key: leg.volume for key, leg in self.old_book.items()}
        self.filled_new = {key: Decimal("0") for key in self.target_book}
        self._events: dict[str, ExecutionEvent] = {}
        self.halt_reason: str | None = None

    def begin(self) -> None:
        if self.phase != "READY":
            raise RuntimeError("transition can begin only once")
        self.phase = "CLOSING_OLD" if self.old_book else "OLD_BOOK_RECONCILED"

    def apply(self, event: ExecutionEvent) -> bool:
        # Identity/deduplication precedes phase guards: replaying a final
        # accepted event after a state transition must be a harmless no-op.
        if not event.event_id.strip() or not event.leg_id.strip():
            self._halt("empty execution event_id or leg_id")
            return False
        previous = self._events.get(event.event_id)
        if previous is not None:
            if previous == event:
                return False
            self._halt("execution event_id collision")
            return False

        if self.phase in ("COMPLETE", "SAFE_HALT", "READY"):
            raise RuntimeError("execution event not accepted in current phase")
        if not isinstance(event.volume, Decimal) or not event.volume.is_finite():
            self._halt("invalid execution volume")
            return False
        if event.action not in ("CLOSE", "OPEN"):
            self._halt("unsupported execution action")
            return False
        if event.status not in ("PARTIAL", "FILLED", "REJECTED", "UNKNOWN"):
            self._halt("unsupported execution status")
            return False
        if event.status == "UNKNOWN":
            self._halt("unknown execution status")
            return False
        if event.status == "REJECTED":
            self._halt("execution rejected; no automatic retry")
            self._events[event.event_id] = event
            return False
        if event.volume <= 0:
            self._halt("execution volume must be > 0")
            return False

        if event.action == "CLOSE":
            if self.phase != "CLOSING_OLD" or event.leg_id not in self.remaining_old:
                self._halt("close event outside old-book closing phase")
                return False
            if event.volume > self.remaining_old[event.leg_id]:
                self._halt("close fill exceeds remaining old volume")
                return False
            if event.status == "FILLED" and event.volume != self.remaining_old[event.leg_id]:
                self._halt("FILLED close must close the entire remaining leg; use PARTIAL otherwise")
                return False
            self.remaining_old[event.leg_id] -= event.volume
            self._events[event.event_id] = event
            if all(value == 0 for value in self.remaining_old.values()):
                self.phase = "OLD_BOOK_RECONCILED"
            return True

        if event.action == "OPEN":
            if self.phase not in ("OLD_BOOK_RECONCILED", "OPENING_NEW"):
                self._halt("new positions cannot open before old book is reconciled")
                return False
            if any(value != 0 for value in self.remaining_old.values()):
                self._halt("old book is not flat")
                return False
            if event.leg_id not in self.target_book:
                self._halt("open event references unknown target leg")
                return False
            remaining = self.target_book[event.leg_id].volume - self.filled_new[event.leg_id]
            if event.volume > remaining:
                self._halt("open fill exceeds target volume")
                return False
            if event.status == "FILLED" and event.volume != remaining:
                self._halt("FILLED open must complete remaining target leg; use PARTIAL otherwise")
                return False
            self.filled_new[event.leg_id] += event.volume
            self._events[event.event_id] = event
            self.phase = "OPENING_NEW"
            if all(self.filled_new[key] == leg.volume
                   for key, leg in self.target_book.items()):
                self.phase = "COMPLETE"
            return True

        self._halt("unsupported action")
        return False

    def _halt(self, reason: str) -> None:
        self.phase = "SAFE_HALT"
        self.halt_reason = reason

    @property
    def open_position_count(self) -> int:
        old_count = sum(value > 0 for value in self.remaining_old.values())
        new_count = sum(value > 0 for value in self.filled_new.values())
        return old_count + new_count

    def assert_invariants(self) -> None:
        if self.open_position_count > self.max_positions:
            raise AssertionError("maximum open positions exceeded")
        if self.phase in ("OLD_BOOK_RECONCILED", "OPENING_NEW", "COMPLETE"):
            if any(value != 0 for value in self.remaining_old.values()):
                raise AssertionError("new-book phase reached while old positions remain")
        if self.phase == "COMPLETE":
            if any(self.filled_new[key] != leg.volume
                   for key, leg in self.target_book.items()):
                raise AssertionError("COMPLETE without all target fills")
