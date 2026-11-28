"""Validated mathematical events; these values describe observations, not orders."""

from dataclasses import dataclass, replace
from enum import Enum

from .conservation import event_certificate
from .cost_model import (
    PRICE_CATEGORIES, CostMode, Expense, Release, expense_batch,
)
from .errors import ContractError
from .exact_units import exact, nonnegative
from .phase_transition import Event, Phase, Reversal, _apply_phase


class EventType(Enum):
    MARK_UPDATE = "MARK_UPDATE"
    POSITION_OPEN = "POSITION_OPEN"
    POSITION_CLOSE = "POSITION_CLOSE"
    EXPENSE_ESTIMATE = "EXPENSE_ESTIMATE"
    EXPENSE_REVISION = "EXPENSE_REVISION"
    EXPENSE_REALIZATION = "EXPENSE_REALIZATION"
    EXPENSE_RELEASE = "EXPENSE_RELEASE"
    RESERVE_ALLOCATION = "RESERVE_ALLOCATION"
    RESERVE_RETURN = "RESERVE_RETURN"
    PHASE_CONFIRMATION = "PHASE_CONFIRMATION"


@dataclass(frozen=True)
class MarkUpdate:
    event_id: str
    price: object


@dataclass(frozen=True)
class ExpenseEvent:
    event_id: str
    kind: EventType
    basket: str
    position: str | None
    obligation: Expense | Release


@dataclass(frozen=True)
class ReserveEvent:
    event_id: str
    kind: EventType
    amount: object


def _expense_event(state, event):
    ledger = state.ledger
    if state.mode is not CostMode.EVENT_ACCOUNTING:
        raise ContractError("expense events require event accounting")
    if not ledger.positions or event.basket != ledger.positions[0].basket:
        raise ContractError("expense event requires an active basket")
    if event.position is not None and event.position not in {p.identifier for p in ledger.positions}:
        raise ContractError("expense event requires an active position")
    obligations = (event.obligation,)
    if isinstance(event.obligation, Expense) and (
        event.obligation.embedded_in_price or (
            event.kind is EventType.EXPENSE_REALIZATION and event.obligation.category in PRICE_CATEGORIES
        )
    ):
        raise ContractError("realized spread or slippage requires a fill event")
    arguments = {
        EventType.EXPENSE_ESTIMATE: ((), {"estimates": obligations}),
        EventType.EXPENSE_REVISION: ((), {"revisions": obligations}),
        EventType.EXPENSE_REALIZATION: (obligations, {}),
        EventType.EXPENSE_RELEASE: ((), {"release": obligations}),
    }
    if event.kind not in arguments:
        raise ContractError("invalid expense event type")
    expenses, kwargs = arguments[event.kind]
    replay, records = expense_batch(
        ledger, state.mode, expenses, event=event.event_id, basket=event.basket,
        position=event.position, **kwargs,
    )
    return replay.recognized.items(), replay.pending.items(), records


def apply_event(state, event):
    if not isinstance(state, Reversal) or state.ledger.root is None:
        raise ContractError("validated events require a reversal and an explicit root")
    ledger = state.ledger
    event_id = getattr(event, "event_id", None)
    if isinstance(event, Event) and event_id is None:
        basket = state.new_basket if event.target in (
            Phase.NEW_MAIN_OPENED, Phase.NEW_COMPENSATION_OPENED, Phase.NEW_PAIR_ACTIVE,
        ) else state.old_basket
        event_id = f"{len(basket)}:{basket}:{event.target.value}"
    if not isinstance(event_id, str) or not event_id.strip():
        raise ContractError("event identifier required")
    if event_id in ledger.event_ids or any(
        row.expense.event == event_id for row in ledger.expense_history
    ):
        raise ContractError("event already applied")

    records, execution = (), exact(0)
    if isinstance(event, Event):
        after, execution, records = _apply_phase(state, event, event_id)
        if event.target in (Phase.OLD_COMPENSATION_CLOSED, Phase.OLD_MAIN_CLOSED):
            kind = EventType.POSITION_CLOSE
        elif event.target in (Phase.NEW_MAIN_OPENED, Phase.NEW_COMPENSATION_OPENED):
            kind = EventType.POSITION_OPEN
        else:
            kind = EventType.PHASE_CONFIRMATION
    else:
        price, reserve = ledger.mark, ledger.reserve
        recognized, pending = ledger.recognized, ledger.pending
        if isinstance(event, MarkUpdate):
            price, kind = event.price, EventType.MARK_UPDATE
        elif isinstance(event, ReserveEvent):
            amount, kind = nonnegative(event.amount, "reserve amount"), event.kind
            if kind is EventType.RESERVE_ALLOCATION:
                reserve += amount
            elif kind is EventType.RESERVE_RETURN:
                reserve -= amount
            else:
                raise ContractError("invalid reserve event type")
        elif isinstance(event, ExpenseEvent):
            kind = event.kind
            recognized, pending, records = _expense_event(state, event)
        else:
            raise ContractError("unsupported capital event")
        updated = ledger._advance(
            price, ledger.positions, ledger.realized, recognized, pending,
            expense_records=records, reserve=reserve,
        )
        after = replace(state, ledger=updated)

    updated = after.ledger._bind_event(ledger, event_id, after._context())
    after = replace(after, ledger=updated)
    return event_certificate(state, after, event_id, kind, execution, records)
