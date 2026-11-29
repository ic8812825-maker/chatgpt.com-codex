"""Canonical, in-memory research funding ledger. Monetary amounts are exact."""
from dataclasses import dataclass
from fractions import Fraction as F
from threading import Lock

from .r9_ledger import Ledger, exact
from .r14_money import Basket, adverse_envelope


@dataclass(frozen=True)
class Terms:
    initial: F
    point_value: F
    tick: F
    mode: str
    initial_reserve: F = F(0)
    execution_per_lot: F = F(0)
    liquidation_per_lot: F = F(0)
    ticket_fee: F = F(0)

    def __post_init__(self):
        exact(self.initial, self.point_value, self.tick, self.initial_reserve,
              self.execution_per_lot, self.liquidation_per_lot, self.ticket_fee)
        if min(self.initial, self.tick, self.point_value) <= 0:
            raise ValueError("positive genesis parameters required")
        if min(self.initial_reserve, self.execution_per_lot,
               self.liquidation_per_lot, self.ticket_fee) < 0:
            raise ValueError("negative cost or reserve")
        if self.mode not in ("F1", "F2", "F3"):
            raise ValueError("unknown funding mode")
        if self.initial_reserve > self.initial or (self.initial_reserve and self.mode != "F3"):
            raise ValueError("invalid genesis reserve")


@dataclass(frozen=True)
class Event:
    id: str
    kind: str
    value: F
    leg_id: str = ""

    def __post_init__(self):
        exact(self.value)
        if type(self.id) is not str or not self.id or type(self.leg_id) is not str:
            raise ValueError("invalid event identity")
        if self.kind == "mark" and not self.leg_id:
            return
        if self.kind not in ("open", "close") or not self.leg_id:
            raise ValueError("invalid event")
        if not self.value or (self.kind == "close" and self.value < 0):
            raise ValueError("invalid amount")


@dataclass(frozen=True)
class Source:
    event_id: str | None
    epoch: int
    remaining: F


@dataclass(frozen=True)
class Use:
    event_id: str | None
    origin: str
    amount: F


@dataclass(frozen=True)
class Record:
    event: Event
    before: Basket
    after: Basket
    realized_profit: F
    realized_loss: F
    execution_cost: F
    uses: tuple
    remainder: tuple


def grid_be_pass(be, tick):
    if be is None:
        return False
    steps = -(-be // tick)
    return steps * tick < 600


def _consume(sources, need, mode, epoch):
    uses = []
    remaining = []
    for source in sources:
        origin = ("INITIAL" if source.event_id is None else
                  "CURRENT" if source.epoch == epoch else "PRIOR")
        eligible = origin == "CURRENT" or (origin == "PRIOR" and mode != "F1") or mode == "F3"
        amount = min(need, source.remaining) if eligible else F(0)
        if amount:
            uses.append(Use(source.event_id, origin, amount))
            need -= amount
        if source.remaining > amount:
            remaining.append(Source(source.event_id, source.epoch, source.remaining - amount))
    if need:
        raise ValueError("insufficient verified funding")
    return tuple(uses), tuple(remaining)


class Journal:
    """One canonical history per trusted instance. No API accepts imported snapshots."""

    def __init__(self, terms, mark):
        if type(terms) is not Terms:
            raise TypeError("trusted terms required")
        exact(mark)
        if mark % terms.tick:
            raise ValueError("off-grid genesis mark")
        self._terms = terms
        self._genesis = Basket(
            Ledger(mark, terms.initial, 0, terms.initial, terms.point_value, ()),
            terms.initial,
        )
        self._initial_sources = (Source(None, 0, terms.initial_reserve),) if terms.initial_reserve else ()
        self._records = ()
        self._lock = Lock()

    def __copy__(self):
        raise TypeError("canonical journal cannot be copied")

    def __deepcopy__(self, memo):
        raise TypeError("canonical journal cannot be copied")

    @property
    def history(self):
        with self._lock:
            return self._records

    def append(self, expected_revision, event):
        if type(expected_revision) is not int or type(event) is not Event:
            raise TypeError("revision and event required")
        with self._lock:
            if expected_revision != len(self._records):
                raise ValueError("stale revision")
            if any(record.event.id == event.id for record in self._records):
                raise ValueError("duplicate event")
            previous = self._records[-1] if self._records else None
            before = previous.after if previous else self._genesis
            sources = previous.remainder if previous else self._initial_sources
            record = project(self._terms, before, sources, event)
            self._records += (record,)
            return record


def project(terms, before, sources, event):
    """Project one hypothetical event. Only Journal.append commits a record."""
    ledger = before.ledger
    profit = loss = fee = F(0)
    uses = ()
    if event.kind == "mark":
        if event.value % terms.tick:
            raise ValueError("off-grid mark")
        after = before.mark(event.value, ledger.reserve)
        delta = event.value - ledger.mark
        if ledger.legs:
            adverse = abs(delta) if delta * ledger.net < 0 else F(0)
            if not grid_be_pass(adverse_envelope(before, adverse)[0], terms.tick):
                raise ValueError("unsafe price segment")
        expected = ledger.net * terms.point_value * delta
    else:
        fee = terms.ticket_fee + abs(event.value) * terms.execution_per_lot
        if event.kind == "open":
            estimate = (ledger.gross + abs(event.value)) * terms.liquidation_per_lot
            if ledger.legs:
                after = before.open(event.leg_id, event.value, ledger.mark, fee, estimate)
            else:
                after = before.restart(event.leg_id, event.value, ledger.mark, fee, estimate)
                if terms.mode == "F1":
                    sources = ()
            # Genesis entry costs are paid directly from initial cash.
            need = F(0) if before.epoch == 0 else fee
        else:
            leg = next((leg for leg in ledger.legs if leg.id == event.leg_id), None)
            if leg is None:
                raise ValueError("unknown leg")
            signed_amount = event.value if leg.lots > 0 else -event.value
            realized = terms.point_value * signed_amount * (ledger.mark - leg.entry)
            profit, loss = max(realized, 0), max(-realized, 0)
            estimate = (ledger.gross - event.value) * terms.liquidation_per_lot
            after = before.close(event.leg_id, event.value, ledger.mark, fee, estimate)
            need = loss + fee
            if profit:
                sources += (Source(event.id, before.epoch, profit),)
        epoch = after.epoch
        sources = tuple(sorted(sources, key=lambda s: (s.event_id is None, s.epoch != epoch)))
        uses, sources = _consume(sources, need, terms.mode, epoch)
        expected = -fee + ledger.reserve - after.ledger.reserve
    if after.ledger.wealth - ledger.wealth != expected:
        raise AssertionError("liquidation wealth reconciliation failed")
    if sum(s.remaining for s in sources) > after.ledger.cash:
        raise ValueError("funding earmarks exceed cash")
    if after.ledger.legs and not grid_be_pass(after.be(), terms.tick):
        raise ValueError("unsafe active state")
    return Record(event, before, after, profit, loss, fee, uses, sources)
