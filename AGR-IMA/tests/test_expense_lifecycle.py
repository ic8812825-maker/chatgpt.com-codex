from dataclasses import replace

import pytest

from agr_ima_math.capital_events import EventType, ExpenseEvent, apply_event
from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import (
    ABSENT, ESTIMATED, Category, CheckpointKind, CostMode, Expense,
    ExpenseCheckpoint, ExpenseRecord, Release, replay_expense_history,
)
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Event, Phase, Reversal
from agr_ima_math.position import Position, Role
from reference.expense_reference import balances


def book(*, checkpoint=None):
    legs = (Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "old"),
            Position("h", Role.COMPENSATION, Direction.SELL, 50, 0, 0, "old"))
    pending = checkpoint.pending if checkpoint else ()
    ledger = Ledger(1000, 1000, 0, (), pending, 0, legs, 0, 1000, sum(dict(pending).values()),
                    expense_checkpoint=checkpoint, root=Root("fixture", "entry", synthetic=True))
    return Reversal(ledger, Phase.OLD_PAIR_ACTIVE, Direction.BUY, "old", "new",
                    CostMode.EVENT_ACCOUNTING, {"m", "h"}, {"old"})


def fee(identifier, event, amount, **kwargs):
    position = kwargs.pop("position", "h")
    return Expense(identifier, Category.CLOSING_COMMISSION, amount, "fixture", "old", event,
                   position, **kwargs)


def record(state, expense, kind):
    return apply_event(state, ExpenseEvent(expense.event, kind, expense.basket, expense.position, expense))


@pytest.mark.parametrize("actual", (60, 40, 20, 0))
def test_create_revise_and_recognize_against_independent_balances(actual):
    state = book()
    identifier = "fee"
    observations = []
    for event, amount, kind, action, delta_w in (
        ("q", 30, EventType.EXPENSE_ESTIMATE, "quote", -30),
        ("r1", 75, EventType.EXPENSE_REVISION, "revise", -45),
        ("r2", 0, EventType.EXPENSE_REVISION, "revise", 75),
        ("r3", 40, EventType.EXPENSE_REVISION, "revise", -40),
    ):
        item = fee(identifier, event, amount)
        certificate = record(state, item, kind)
        state = certificate.after
        observations.append((item.key, action, amount))
        assert (certificate.actual_equity, certificate.actual_wealth) == (0, delta_w)
        assert (dict(state.ledger.recognized), dict(state.ledger.pending)) == balances(observations)[:2]
    item = fee(identifier, "p", actual, reason="waived" if actual == 0 else None)
    certificate = record(state, item, EventType.EXPENSE_REALIZATION)
    state = certificate.after
    observations.append((item.key, "pay", actual))
    replay = replay_expense_history(state.ledger.expense_history)
    assert (replay.recognized, replay.pending, set(replay.terminal)) == balances(observations)
    assert (certificate.actual_equity, certificate.actual_wealth) == (-actual, 40 - actual)
    assert state.ledger.wealth == 1000 - actual and certificate.wealth_residual == 0
    with pytest.raises(ContractError):
        record(state, item, EventType.EXPENSE_REALIZATION)
    with pytest.raises(ContractError):
        record(state, replace(item, event="p2"), EventType.EXPENSE_REALIZATION)


def test_release_is_terminal_and_owner_and_category_are_stable():
    initial = book()
    quote = fee("fee", "q", 40)
    state = record(initial, quote, EventType.EXPENSE_ESTIMATE).after
    for candidate in (
        replace(quote, event="r", position="m"),
        replace(quote, event="r", category=Category.SWAP),
        replace(quote, event="r", basket="new"),
    ):
        with pytest.raises(ContractError):
            record(state, candidate, EventType.EXPENSE_REVISION)
    release = ExpenseEvent("release", EventType.EXPENSE_RELEASE, "old", "h",
                           Release(quote.key, "obligation cancelled"))
    certificate = apply_event(state, release)
    assert (certificate.actual_equity, certificate.actual_wealth) == (0, 40)
    assert certificate.after.ledger.wealth == initial.ledger.wealth
    for event in (release, replace(release, event_id="release-again")):
        with pytest.raises(ContractError):
            apply_event(certificate.after, event)
    with pytest.raises(ContractError):
        record(certificate.after, replace(quote, event="new"), EventType.EXPENSE_ESTIMATE)


def test_orphan_journals_and_unowned_pending_are_refused():
    ledger = book().ledger
    quote = fee("fee", "q", 40)
    with pytest.raises(ContractError):
        replace(ledger, pending=((quote.key, 40),))
    with pytest.raises(ContractError):
        replace(ledger, expense_history=(ExpenseRecord(quote, ABSENT, ESTIMATED),))
    checkpoint = ExpenseCheckpoint(CheckpointKind.UNVERIFIED, "opaque", "entry",
                                   pending=((quote.key, 40),))
    with pytest.raises(ContractError):
        book(checkpoint=checkpoint)
    with pytest.raises(ContractError):
        record(book(), fee("fee", "zero", 0), EventType.EXPENSE_REALIZATION)


def test_adjusted_fill_posts_embedded_expense_with_zero_cash():
    state = book()
    charge = replace(fee("embedded", "close", 100, embedded_in_price=True),
                     category=Category.SLIPPAGE)
    event = Event(Phase.OLD_COMPENSATION_CLOSED, 0, "h", (charge,), event_id="close", fill_price=2)
    certificate = apply_event(state, event)
    assert certificate.execution_adjustment == -100
    assert certificate.cash_expenses == 0 and certificate.actual_equity == -100
    assert dict(certificate.after.ledger.recognized)[charge.key] == 0
    with pytest.raises(ContractError):
        apply_event(state, replace(event, expenses=(replace(charge, embedded_in_price=False),)))
    direct = record(state, fee("direct", "direct-event", 13), EventType.EXPENSE_REALIZATION)
    assert direct.actual_equity == direct.actual_wealth == -13


def test_price_cost_cannot_be_posted_as_a_delayed_standalone_debit():
    state = book()
    item = replace(fee("delayed", "separate", 100), category=Category.SLIPPAGE)
    with pytest.raises(ContractError, match="requires a fill"):
        record(state, item, EventType.EXPENSE_REALIZATION)
