from dataclasses import dataclass, replace
from enum import Enum

from .cost_model import expense_journal, replay_expense_history
from .errors import ContractError
from .exact_units import exact, nonnegative
from .position import open_positions, value


class Origin(Enum):
    IMPORTED_UNVERIFIED = "IMPORTED_UNVERIFIED"
    IMPORTED_ATTESTED = "IMPORTED_ATTESTED"
    EVENT_DERIVED = "EVENT_DERIVED"


@dataclass(frozen=True)
class Root:
    source: str
    boundary: str
    origin: Origin = Origin.IMPORTED_UNVERIFIED
    synthetic: bool = False

    def __post_init__(self):
        if not all(isinstance(x, str) and x.strip() for x in (self.source, self.boundary)):
            raise ContractError("root requires source and boundary")
        if self.origin not in (Origin.IMPORTED_UNVERIFIED, Origin.IMPORTED_ATTESTED):
            raise ContractError("root must have imported provenance")
        if type(self.synthetic) is not bool or (self.synthetic and self.origin is Origin.IMPORTED_ATTESTED):
            raise ContractError("invalid synthetic root designation")


@dataclass(frozen=True)
class _Lineage:
    root: Root
    root_signature: tuple
    current_signature: tuple
    event_ids: frozenset
    phase_context: tuple


@dataclass(frozen=True)
class Ledger:
    base: object
    start: object
    realized: object
    recognized: tuple
    pending: tuple
    reserve: object
    positions: tuple
    mark: object
    peak: object
    maximum_drawdown: object
    expense_history: tuple = ()
    expense_checkpoint: object = None
    root: Root | None = None
    _lineage: _Lineage | None = None

    def __post_init__(self):
        for field in ("base", "start", "realized", "mark", "peak"):
            object.__setattr__(self, field, exact(getattr(self, field), field))
        for field in ("reserve", "maximum_drawdown"):
            object.__setattr__(self, field, nonnegative(getattr(self, field), field))
        object.__setattr__(self, "recognized", expense_journal(self.recognized))
        object.__setattr__(self, "pending", expense_journal(self.pending))
        object.__setattr__(self, "positions", open_positions(self.positions))
        history = tuple(self.expense_history)
        replay = replay_expense_history(history, self.expense_checkpoint)
        if replay.recognized != dict(self.recognized) or replay.pending != dict(self.pending):
            raise ContractError("expense replay disagrees with ledger journals")
        object.__setattr__(self, "expense_history", history)
        if any(p.mark != self.mark for p in self.positions):
            raise ContractError("position mark differs from ledger mark")
        if self.reserve > max(0, self.balance):
            raise ContractError("reserve exceeds positive balance")
        if self.drawdown < 0 or self.maximum_drawdown < self.drawdown:
            raise ContractError("inconsistent historical peak or maximum drawdown")
        if self.root is not None and not isinstance(self.root, Root):
            raise ContractError("invalid ledger root")
        if self._lineage is not None and (
            not isinstance(self._lineage, _Lineage)
            or self._lineage.root != self.root
            or self._lineage.current_signature != self._signature()
        ):
            raise ContractError("ledger does not match its event provenance")

    def _signature(self):
        return (
            self.base, self.start, self.realized, self.recognized, self.pending,
            self.reserve, self.positions, self.mark, self.peak, self.maximum_drawdown,
            self.expense_history, self.expense_checkpoint,
        )

    @property
    def origin(self):
        if self._lineage is not None:
            return Origin.EVENT_DERIVED
        return self.root.origin if self.root is not None else Origin.IMPORTED_UNVERIFIED

    @property
    def event_ids(self):
        return self._lineage.event_ids if self._lineage is not None else frozenset()


    @property
    def accrued(self):
        return sum(amount for _, amount in self.recognized)

    @property
    def liquidation_cost(self):
        return sum(amount for _, amount in self.pending)

    @property
    def balance(self):
        return self.start + self.realized - self.accrued

    @property
    def available_balance(self):
        return self.balance - self.reserve

    @property
    def unrealized(self):
        return value(self.positions, self.mark)

    @property
    def equity(self):
        return self.balance + self.unrealized

    @property
    def wealth(self):
        return self.equity - self.liquidation_cost

    @property
    def deficit(self):
        return self.base - self.wealth

    @property
    def equity_deficit(self):
        return self.base - self.equity

    @property
    def drawdown(self):
        return self.peak - self.wealth

    def with_reserve(self, amount):
        if self._lineage is not None:
            raise ContractError("use a typed reserve event for an event-derived ledger")
        return replace(self, reserve=amount)

    def observe(self, price, positions, realized, recognized, pending, *, expense_records=()):
        """Legacy revaluation entry point. Monetary replacements require typed events."""
        if (
            open_positions(positions) != self.positions or exact(realized) != self.realized
            or dict(expense_journal(recognized)) != dict(self.recognized)
            or dict(expense_journal(pending)) != dict(self.pending)
            or tuple(expense_records)
        ):
            raise ContractError("observe accepts revaluation only")
        return self.revalue(price)

    def _advance(self, price, positions, realized, recognized, pending, *,
                 expense_records=(), reserve=None, observe_mark_before=False):
        price = exact(price, "price")
        positions = tuple(p.marked(price) for p in open_positions(positions))
        recognized, pending = expense_journal(recognized), expense_journal(pending)
        previous = dict(self.recognized)
        if any(dict(recognized).get(key) != amount for key, amount in previous.items()):
            raise ContractError("recognized expenses are immutable")
        realized = exact(realized, "realized")
        wealth = (
            self.start + realized + value(positions, price)
            - sum(amount for _, amount in recognized)
            - sum(amount for _, amount in pending)
        )
        peak_before_fill = self.peak
        worst = self.maximum_drawdown
        if observe_mark_before:
            mark_wealth = self.balance + value(self.positions, price) - self.liquidation_cost
            peak_before_fill = max(peak_before_fill, mark_wealth)
            worst = max(worst, peak_before_fill - mark_wealth)
        peak = max(peak_before_fill, wealth)
        return replace(
            self, realized=realized, recognized=recognized, pending=pending,
            positions=positions, mark=price, peak=peak,
            expense_history=(*self.expense_history, *expense_records),
            maximum_drawdown=max(worst, peak - wealth),
            reserve=self.reserve if reserve is None else reserve, _lineage=None,
        )

    def revalue(self, price):
        if self._lineage is not None:
            raise ContractError("use a typed mark event for an event-derived ledger")
        return self._advance(price, self.positions, self.realized, self.recognized, self.pending)

    def _bind_event(self, previous, event_id, context):
        if previous.root is None or self.root != previous.root:
            raise ContractError("typed event requires an explicit unchanged root")
        root_signature = (
            previous._lineage.root_signature if previous._lineage is not None
            else previous._signature()
        )
        return replace(self, _lineage=_Lineage(
            self.root, root_signature, self._signature(),
            previous.event_ids | {event_id}, context,
        ))
