from dataclasses import dataclass
from enum import Enum

from .errors import ContractError
from .exact_units import nonnegative
from .lot_space import LotPair


class CostMode(Enum):
    NOMINAL_ROUND_TRIP = "NOMINAL_ROUND_TRIP"
    EVENT_ACCOUNTING = "EVENT_ACCOUNTING"


class Category(Enum):
    OPENING_SPREAD = "opening spread"
    CLOSING_SPREAD = "closing spread"
    OPENING_COMMISSION = "opening commission"
    CLOSING_COMMISSION = "closing commission"
    SLIPPAGE = "slippage"
    SWAP = "swap"
    OTHER = "other"
    NOMINAL = "nominal round trip"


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


@dataclass(frozen=True)
class ExpenseRecord:
    expense: Expense
    recognized: bool

    def __post_init__(self):
        if not isinstance(self.expense, Expense) or type(self.recognized) is not bool:
            raise ContractError("invalid expense history record")


def nominal_expense(pair, basket, event):
    if not isinstance(pair, LotPair):
        raise ContractError("nominal expenses require a valid lot pair")
    return Expense("round_trip", Category.NOMINAL, pair.nominal_cost, "nominal", basket, event)


def attribute(ledger, mode, expenses, *, event, basket, position=None, estimates=(), release=()):
    if not isinstance(mode, CostMode):
        raise ContractError("unsupported expense mode")
    posted, pending = dict(ledger.recognized), dict(ledger.pending)
    pending_details = {
        record.expense.key: record.expense
        for record in ledger.expense_history if not record.recognized
    }
    release = tuple(release)
    if len(set(release)) != len(release) or any(key not in pending for key in release):
        raise ContractError("invalid pending expense release")
    for key in release:
        if not key.startswith(f"{len(basket)}:{basket}:"):
            raise ContractError("pending expense belongs to a different basket")
        detail = pending_details.get(key)
        if detail is not None and detail.position is not None and detail.position != position:
            raise ContractError("pending expense belongs to a different position")
        del pending[key]

    def validate(expense):
        if not isinstance(expense, Expense) or expense.basket != basket or expense.event != event:
            raise ContractError("expense does not belong to the current event")
        if expense.position is not None and expense.position != position:
            raise ContractError("expense does not belong to the current position")
        if (expense.category is Category.NOMINAL) != (mode is CostMode.NOMINAL_ROUND_TRIP):
            raise ContractError("expense mixes nominal and event accounting")
        if mode is CostMode.NOMINAL_ROUND_TRIP and (
            expense.identifier != "round_trip" or expense.embedded_in_price
        ):
            raise ContractError("invalid nominal expense")

    for expense in expenses:
        validate(expense)
        if expense.key in posted:
            raise ContractError("expense already recognized")
        detail = pending_details.get(expense.key) if expense.key in pending else None
        if detail is not None and detail.position != expense.position:
            raise ContractError("recognized expense changes the estimated position")
        pending.pop(expense.key, None)
        posted[expense.key] = 0 if expense.embedded_in_price else expense.amount
    for estimate in estimates:
        validate(estimate)
        if mode is CostMode.NOMINAL_ROUND_TRIP or estimate.embedded_in_price:
            raise ContractError("only future cash expenses may be estimated")
        if estimate.key in posted or estimate.key in pending:
            raise ContractError("expense already recognized or reserved")
        pending[estimate.key] = estimate.amount
    return tuple(posted.items()), tuple(pending.items())
