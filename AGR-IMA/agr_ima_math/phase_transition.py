from dataclasses import dataclass, replace
from enum import Enum

from .capital_ledger import Ledger
from .cost_model import (
    PRICE_CATEGORIES, Category, CostMode, expense_batch, nominal_expense, replay_expense_history,
)
from .errors import ContractError
from .exact_units import Direction, exact
from .lot_space import LotPair
from .position import Position, Role


class Phase(Enum):
    OLD_PAIR_ACTIVE = "OLD_PAIR_ACTIVE"
    OLD_COMPENSATION_CLOSED = "OLD_COMPENSATION_CLOSED"
    OLD_MAIN_CLOSED = "OLD_MAIN_CLOSED"
    FLAT_CONFIRMED = "FLAT_CONFIRMED"
    NEW_MAIN_OPENED = "NEW_MAIN_OPENED"
    NEW_COMPENSATION_OPENED = "NEW_COMPENSATION_OPENED"
    NEW_PAIR_ACTIVE = "NEW_PAIR_ACTIVE"


ROLES = {
    Phase.OLD_PAIR_ACTIVE: (Role.MAIN, Role.COMPENSATION),
    Phase.OLD_COMPENSATION_CLOSED: (Role.MAIN,),
    Phase.OLD_MAIN_CLOSED: (),
    Phase.FLAT_CONFIRMED: (),
    Phase.NEW_MAIN_OPENED: (Role.MAIN,),
    Phase.NEW_COMPENSATION_OPENED: (Role.MAIN, Role.COMPENSATION),
    Phase.NEW_PAIR_ACTIVE: (Role.MAIN, Role.COMPENSATION),
}


@dataclass(frozen=True)
class Reversal:
    ledger: Ledger
    phase: Phase
    old_direction: Direction
    old_basket: str
    new_basket: str
    mode: CostMode
    used_positions: frozenset
    used_baskets: frozenset

    def __post_init__(self):
        if not isinstance(self.ledger, Ledger) or not isinstance(self.phase, Phase):
            raise ContractError("invalid phase state")
        if not isinstance(self.old_direction, Direction) or not isinstance(self.mode, CostMode):
            raise ContractError("invalid direction or accounting mode")
        for field in ("used_positions", "used_baskets"):
            values = frozenset(getattr(self, field))
            if any(not isinstance(v, str) or not v for v in values):
                raise ContractError("invalid identifier history")
            object.__setattr__(self, field, values)
        if not all(isinstance(x, str) and x for x in (self.old_basket, self.new_basket)):
            raise ContractError("basket identifiers are required")
        if self.old_basket not in self.used_baskets or self.old_basket == self.new_basket:
            raise ContractError("old and new basket histories are inconsistent")
        new_phase = self.phase in (
            Phase.NEW_MAIN_OPENED, Phase.NEW_COMPENSATION_OPENED, Phase.NEW_PAIR_ACTIVE,
        )
        if (self.new_basket in self.used_baskets) != new_phase:
            raise ContractError("new basket already used or absent from history")
        if self.ledger._lineage is not None and self.ledger._lineage.phase_context != self._context():
            raise ContractError("phase context does not match event provenance")
        positions = self.ledger.positions
        if tuple(p.role for p in positions) != ROLES[self.phase]:
            raise ContractError("wrong roles for phase")
        if self.ledger.pending and (not positions or self.mode is CostMode.NOMINAL_ROUND_TRIP):
            raise ContractError("liquidation expenses require positions and event accounting")
        if positions:
            basket = self.new_basket if new_phase else self.old_basket
            replay = replay_expense_history(self.ledger.expense_history, self.ledger.expense_checkpoint)
            active = {p.identifier for p in positions}
            for key in self.ledger.pending:
                detail = replay.obligations.get(key[0])
                if detail is None or detail.basket != basket or (
                    detail.position is not None and detail.position not in active
                ):
                    raise ContractError("pending liquidation expense has no active owner")
            direction = -self.old_direction if new_phase else self.old_direction
            main = positions[0]
            if not 100 <= main.units <= 150:
                raise ContractError("main units outside normative grid")
            for p in positions:
                expected = direction if p.role is Role.MAIN else -direction
                if p.direction != expected or p.basket != basket or p.identifier not in self.used_positions:
                    raise ContractError("position inconsistent with phase context")
            if len(positions) == 2:
                pair = LotPair(main.units, positions[1].units)
                if self.mode is CostMode.NOMINAL_ROUND_TRIP and self.phase in (
                    Phase.OLD_PAIR_ACTIVE, Phase.NEW_PAIR_ACTIVE,
                ):
                    expense = nominal_expense(pair, basket, "boundary")
                    detail = replay.obligations.get(expense.key)
                    if dict(self.ledger.recognized).get(expense.key) != expense.amount or (
                        detail is not None and (
                            detail.category is not Category.NOMINAL or detail.position is not None
                        )
                    ):
                        raise ContractError("active nominal basket requires explicit prior round-trip cost")
        if self.mode is CostMode.NOMINAL_ROUND_TRIP and self.phase is not Phase.NEW_PAIR_ACTIVE:
            new_key = f"{len(self.new_basket)}:{self.new_basket}:round_trip"
            if new_key in dict(self.ledger.recognized):
                raise ContractError("new nominal basket was charged before confirmation")

    def _context(self):
        return (self.phase, self.old_direction, self.old_basket, self.new_basket,
                self.mode, self.used_positions, self.used_baskets)


@dataclass(frozen=True)
class Event:
    target: Phase
    price: object
    position: Position | str | None = None
    expenses: tuple = ()
    estimates: tuple = ()

    release: tuple = ()
    revisions: tuple = ()
    event_id: str | None = None
    fill_price: object = None

    def __post_init__(self):
        if not isinstance(self.target, Phase):
            raise ContractError("invalid event phase")
        for field in ("expenses", "estimates", "release", "revisions"):
            object.__setattr__(self, field, tuple(getattr(self, field)))


def _apply_phase(state, event, event_id):
    if not isinstance(state, Reversal) or not isinstance(event, Event):
        raise ContractError("expected a reversal state and a phase event")
    phases = tuple(Phase)
    index = phases.index(state.phase)
    if index == len(phases) - 1 or event.target is not phases[index + 1]:
        raise ContractError("event is out of phase")

    ledger = state.ledger
    mark = exact(event.price, "reference price")
    fill = mark if event.fill_price is None else exact(event.fill_price, "fill price")
    positions = ledger.positions
    realized = ledger.realized
    used_positions, used_baskets = state.used_positions, state.used_baskets
    basket = state.old_basket
    position_id = None
    execution = exact(0)

    if event.target in (Phase.OLD_COMPENSATION_CLOSED, Phase.OLD_MAIN_CLOSED):
        closed = positions[-1]
        if event.position != closed.identifier:
            raise ContractError("wrong position for full close")
        position_id = closed.identifier
        realized += closed.value_at(fill)
        execution = closed.exposure * (fill - mark)
        positions = positions[:-1]
    elif event.target in (Phase.NEW_MAIN_OPENED, Phase.NEW_COMPENSATION_OPENED):
        basket = state.new_basket
        new = event.position
        if not isinstance(new, Position) or new.identifier in used_positions:
            raise ContractError("expected a previously unused position identifier")
        if new.entry != fill or new.mark != mark:
            raise ContractError("opening position must match fill and reference prices")
        execution = new.exposure * (mark - fill)
        position_id = new.identifier
        positions = (*positions, new)
        used_positions = used_positions | {position_id}
        used_baskets = used_baskets | {basket}
    elif event.position is not None or event.fill_price is not None:
        raise ContractError("confirmation cannot contain a fill")

    expenses = tuple(event.expenses)
    if event.target is Phase.NEW_PAIR_ACTIVE:
        basket = state.new_basket
    if state.mode is CostMode.NOMINAL_ROUND_TRIP:
        if expenses or event.estimates or event.release or event.revisions:
            raise ContractError("nominal costs are generated by the completed pair")
        if event.target is Phase.NEW_PAIR_ACTIVE:
            pair = LotPair(positions[0].units, positions[1].units)
            expenses = (nominal_expense(pair, basket, event_id),)
    elif event.target in (Phase.FLAT_CONFIRMED, Phase.NEW_PAIR_ACTIVE):
        if expenses or event.estimates or event.release or event.revisions:
            raise ContractError("confirmations do not post event costs")

    replay, records = expense_batch(
        ledger, state.mode, expenses, event=event_id, basket=basket,
        position=position_id, estimates=event.estimates, revisions=event.revisions, release=event.release,
    )
    for item in expenses:
        price_category = item.category in PRICE_CATEGORIES
        if item.embedded_in_price and (event.fill_price is None or not price_category):
            raise ContractError("embedded expense requires a price category and explicit fill")
        if price_category and not item.embedded_in_price and fill != mark:
            raise ContractError("spread or slippage must not be charged again with an adjusted fill")
    updated = ledger._advance(
        mark, positions, realized, replay.recognized.items(), replay.pending.items(),
        expense_records=records, observe_mark_before=True,
    )
    return replace(
        state, ledger=updated, phase=event.target,
        used_positions=used_positions, used_baskets=used_baskets,
    ), execution, records


def transition(state, event):
    from .capital_events import apply_event

    if not isinstance(event, Event):
        raise ContractError("expected a phase event")
    return apply_event(state, event).after


def next_reversal(state, basket):
    if state.phase is not Phase.NEW_PAIR_ACTIVE:
        raise ContractError("reversal can roll forward only after pair confirmation")
    ledger = state.ledger
    next_state = Reversal(
        replace(ledger, _lineage=None), Phase.OLD_PAIR_ACTIVE, Direction(-state.old_direction),
        state.new_basket, basket, state.mode, state.used_positions, state.used_baskets,
    )
    if ledger._lineage is not None:
        rebound = replace(ledger._lineage, phase_context=next_state._context())
        return replace(next_state, ledger=replace(ledger, _lineage=rebound))
    return next_state
