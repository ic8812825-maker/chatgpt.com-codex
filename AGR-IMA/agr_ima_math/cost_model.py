from dataclasses import dataclass, replace
from enum import Enum

from .errors import ContractError
from .exact_units import nonnegative
from .lot_space import LotPair


class CostMode(Enum):
    NOMINAL_ROUND_TRIP = "NOMINAL_ROUND_TRIP"
    EVENT_ACCOUNTING = "EVENT_ACCOUNTING"


class CostBoundary(Enum):
    U_BEFORE_CURRENT_CYCLE_COST = "U_BEFORE_CURRENT_CYCLE_COST"
    U_AFTER_CURRENT_CYCLE_COST = "U_AFTER_CURRENT_CYCLE_COST"
    U_AT_FLAT = "U_AT_FLAT"
    U_AT_NEW_PAIR_ACTIVE = "U_AT_NEW_PAIR_ACTIVE"

    @property
    def includes_current_cost(self):
        return self in (self.U_AFTER_CURRENT_CYCLE_COST, self.U_AT_NEW_PAIR_ACTIVE)


class Category(Enum):
    OPENING_SPREAD = "opening spread"
    CLOSING_SPREAD = "closing spread"
    OPENING_COMMISSION = "opening commission"
    CLOSING_COMMISSION = "closing commission"
    SLIPPAGE = "slippage"
    SWAP = "swap"
    OTHER = "other"
    NOMINAL = "nominal round trip"


PRICE_CATEGORIES = frozenset((Category.OPENING_SPREAD, Category.CLOSING_SPREAD, Category.SLIPPAGE))


@dataclass(frozen=True)
class Expense:
    identifier: str
    category: Category
    amount: object
    source: str
    basket: str
    event: str
    position: str | None = None
    embedded_in_price: bool = False
    reason: str | None = None

    def __post_init__(self):
        if not all(isinstance(item, str) and item for item in (
            self.identifier, self.source, self.basket, self.event,
        )):
            raise ContractError("expense requires identifier, source, basket and event")
        if self.position is not None and not (
            isinstance(self.position, str) and self.position
        ):
            raise ContractError("invalid expense position")
        if not isinstance(self.category, Category) or type(self.embedded_in_price) is not bool:
            raise ContractError("invalid expense category or attribution")
        object.__setattr__(self, "amount", nonnegative(self.amount))

    @property
    def key(self):
        return f"{len(self.basket)}:{self.basket}:{self.identifier}"


class ExpenseStatus(Enum):
    ABSENT = "ABSENT"
    ESTIMATED = "ESTIMATED"
    REALIZED = "REALIZED"
    RELEASED = "RELEASED"


class CheckpointKind(Enum):
    ATTESTED = "ATTESTED"
    UNVERIFIED = "UNVERIFIED"
    SYNTHETIC = "SYNTHETIC"


def expense_journal(entries):
    entries = tuple((key, nonnegative(amount)) for key, amount in entries)
    if any(not isinstance(key, str) or not key for key, _ in entries):
        raise ContractError("expense identifiers are required")
    if len(dict(entries)) != len(entries):
        raise ContractError("duplicate expense identifier")
    return entries


@dataclass(frozen=True)
class ExpenseCheckpoint:
    kind: CheckpointKind
    source: str
    boundary: str
    recognized: tuple = ()
    pending: tuple = ()

    def __post_init__(self):
        if not isinstance(self.kind, CheckpointKind) or not all(
            isinstance(x, str) and x.strip() for x in (self.source, self.boundary)
        ):
            raise ContractError("expense checkpoint requires kind, source and boundary")
        for field in ("recognized", "pending"):
            object.__setattr__(self, field, expense_journal(getattr(self, field)))
        if dict(self.recognized).keys() & dict(self.pending).keys():
            raise ContractError("checkpoint journals overlap")


@dataclass(frozen=True)
class Release:
    key: str
    reason: str

    def __post_init__(self):
        if not all(isinstance(x, str) and x.strip() for x in (self.key, self.reason)):
            raise ContractError("release requires an obligation and a reason")


@dataclass(frozen=True)
class ExpenseRecord:
    expense: Expense
    before: ExpenseStatus
    after: ExpenseStatus
    previous_estimate: object = None

    @property
    def record_id(self):
        return self.expense.event, self.expense.key

    @property
    def new_estimate(self):
        return self.expense.amount if self.after is ExpenseStatus.ESTIMATED else None

    @property
    def actual(self):
        return self.expense.amount if self.after is ExpenseStatus.REALIZED else None


@dataclass
class ExpenseReplay:
    recognized: dict
    pending: dict
    terminal: dict
    obligations: dict
    event_ids: set


ABSENT, ESTIMATED, REALIZED, RELEASED = ExpenseStatus
ALLOWED = {(ABSENT, ESTIMATED), (ABSENT, REALIZED), (ESTIMATED, ESTIMATED),
           (ESTIMATED, REALIZED), (ESTIMATED, RELEASED)}


def _owner(expense):
    return expense.basket, expense.position, expense.category


def replay_expense_history(history, checkpoint=None):
    if checkpoint is not None and not isinstance(checkpoint, ExpenseCheckpoint):
        raise ContractError("invalid expense checkpoint")
    recognized = dict(checkpoint.recognized) if checkpoint is not None else {}
    pending = dict(checkpoint.pending) if checkpoint is not None else {}
    terminal = dict.fromkeys(recognized, REALIZED)
    obligations, event_ids, record_ids = {}, set(), set()
    last_event = None
    for record in history:
        if not isinstance(record, ExpenseRecord) or not isinstance(record.expense, Expense):
            raise ContractError("invalid expense lifecycle record")
        expense = record.expense
        event, key = record.record_id
        if (event != last_event and event in event_ids) or record.record_id in record_ids:
            raise ContractError("replayed expense event or record")
        last_event = event
        event_ids.add(event)
        record_ids.add(record.record_id)
        before = terminal.get(key, ESTIMATED if key in pending else ABSENT)
        if record.before is not before or (before, record.after) not in ALLOWED:
            raise ContractError("invalid expense lifecycle transition")
        if before is ESTIMATED and key not in obligations:
            raise ContractError("opaque imported estimate has no verified owner")
        if key in obligations and _owner(expense) != _owner(obligations[key]):
            raise ContractError("expense owner or category changed")
        prior = record.previous_estimate
        if prior is not None:
            prior = nonnegative(prior, "previous estimate")
        if prior != pending.get(key):
            raise ContractError("incorrect prior expense estimate")
        if record.after is ESTIMATED:
            if expense.embedded_in_price or expense.category is Category.NOMINAL:
                raise ContractError("invalid future cash estimate")
            pending[key] = expense.amount
        else:
            pending.pop(key, None)
            terminal[key] = record.after
            if record.after is REALIZED:
                if not expense.amount and not expense.embedded_in_price and not _reason(expense):
                    raise ContractError("zero actual expense requires a reason")
                recognized[key] = 0 if expense.embedded_in_price else expense.amount
            elif expense.amount or expense.embedded_in_price or not _reason(expense):
                raise ContractError("release requires a reason and no actual charge")
        obligations[key] = expense
    return ExpenseReplay(recognized, pending, terminal, obligations, event_ids)


def _reason(expense):
    return isinstance(expense.reason, str) and bool(expense.reason.strip())


def nominal_expense(pair, basket, event):
    if not isinstance(pair, LotPair):
        raise ContractError("nominal expenses require a valid lot pair")
    return Expense("round_trip", Category.NOMINAL, pair.nominal_cost, "nominal", basket, event)


def expense_batch(ledger, mode, expenses, *, event, basket, position=None,
                  estimates=(), revisions=(), release=()):
    if not isinstance(mode, CostMode) or not isinstance(event, str) or not event.strip():
        raise ContractError("invalid expense mode or event identifier")
    replay = replay_expense_history(ledger.expense_history, ledger.expense_checkpoint)
    if event in replay.event_ids:
        raise ContractError("expense event already applied")

    def row(expense, before, after):
        if not isinstance(expense, Expense) or expense.event != event or expense.basket != basket:
            raise ContractError("expense does not belong to the current event")
        if expense.position is not None and expense.position != position:
            raise ContractError("expense does not belong to the current position")
        if (expense.category is Category.NOMINAL) != (mode is CostMode.NOMINAL_ROUND_TRIP):
            raise ContractError("expense mixes nominal and event accounting")
        if mode is CostMode.NOMINAL_ROUND_TRIP and (
            expense.identifier != "round_trip" or expense.embedded_in_price or expense.position is not None
        ):
            raise ContractError("invalid nominal expense")
        return ExpenseRecord(expense, before, after, replay.pending.get(expense.key))

    records = []
    for expense in expenses:
        before = ESTIMATED if isinstance(expense, Expense) and expense.key in replay.pending else ABSENT
        records.append(row(expense, before, REALIZED))
    records.extend(row(expense, ABSENT, ESTIMATED) for expense in estimates)
    records.extend(row(expense, ESTIMATED, ESTIMATED) for expense in revisions)
    for item in release:
        if not isinstance(item, Release) or item.key not in replay.obligations:
            raise ContractError("release requires an attributed obligation and a reason")
        previous = replay.obligations[item.key]
        expense = replace(previous, event=event, amount=0, embedded_in_price=False, reason=item.reason)
        records.append(row(expense, ESTIMATED, RELEASED))
    records = tuple(records)
    result = replay_expense_history((*ledger.expense_history, *records), ledger.expense_checkpoint)
    return result, records


def attribute(ledger, mode, expenses, **kwargs):
    """Return projected monetary journals; this helper does not apply events."""
    result, _ = expense_batch(ledger, mode, expenses, **kwargs)
    return tuple(result.recognized.items()), tuple(result.pending.items())
