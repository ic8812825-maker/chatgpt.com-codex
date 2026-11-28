from dataclasses import replace

import pytest

from agr_ima_math.capital_events import EventType, MarkUpdate, ReserveEvent, apply_event
from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import CostMode
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Event, Phase, Reversal
from agr_ima_math.position import Position, Role
from reference.event_reference import event_delta


GRID = (-300, -100, -10, -1, 0, 1, 10, 100, 300)


def path(direction, shift=0, old_move=0, new_move=0):
    other = Direction(-direction)
    legs = (Position("m", Role.MAIN, direction, 150, shift, shift, "old"),
            Position("h", Role.COMPENSATION, other, 50, shift, shift, "old"))
    ledger = Ledger(100000, 100000, 0, (), (), 0, legs, shift, 100000, 0,
                    root=Root("grid fixture", "first mark", synthetic=True))
    state = Reversal(ledger, Phase.OLD_PAIR_ACTIVE, direction, "old", "new",
                    CostMode.EVENT_ACCOUNTING, {"m", "h"}, {"old"})
    old = shift + old_move
    new = old + new_move
    events = (
        Event(Phase.OLD_COMPENSATION_CLOSED, shift, "h"),
        Event(Phase.OLD_MAIN_CLOSED, old, "m"),
        Event(Phase.FLAT_CONFIRMED, old),
        Event(Phase.NEW_MAIN_OPENED, old, Position("m2", Role.MAIN, other, 100, old, old, "new")),
        Event(Phase.NEW_COMPENSATION_OPENED, new,
              Position("h2", Role.COMPENSATION, direction, 50, new, new, "new")),
        Event(Phase.NEW_PAIR_ACTIVE, new),
    )
    return state, events


def test_every_phase_pair_and_position_mutations():
    state, events = path(Direction.BUY)
    for i, phase in enumerate(Phase):
        assert state.phase is phase
        for target in Phase:
            if i == len(events) or target is not events[i].target:
                with pytest.raises(ContractError, match="out of phase"):
                    apply_event(state, Event(target, state.ledger.mark, event_id=f"bad-{i}-{target.value}"))
        if i < len(events):
            event = events[i]
            if event.target in (Phase.NEW_MAIN_OPENED, Phase.NEW_COMPENSATION_OPENED):
                for new in (replace(event.position, identifier="m"),
                            replace(event.position, basket="old"),
                            replace(event.position, direction=Direction(-event.position.direction)),
                            replace(event.position, units=200),
                            replace(event.position, entry=event.position.entry + 1)):
                    with pytest.raises(ContractError):
                        apply_event(state, replace(event, position=new))
            state = apply_event(state, event).after
    ledger = state.ledger
    main = ledger.positions[0]
    for positions in (ledger.positions + (replace(main, identifier="extra"),),
                      (replace(main, units=101), ledger.positions[1]),
                      (replace(main, entry=main.entry + 1), ledger.positions[1]),
                      (replace(main, direction=Direction.BUY), ledger.positions[1]), ()):
        with pytest.raises(ContractError):
            replace(ledger, positions=positions)


@pytest.mark.parametrize("move", GRID)
def test_single_unpaired_moves_mirror_translate_and_reconcile(move):
    for direction, shift in ((Direction.BUY, 0), (Direction.SELL, 0), (Direction.BUY, 1000)):
        s = int(direction)
        for old_move, new_move in ((s * move, 0), (0, -s * move)):
            state, events = path(direction, shift, old_move, new_move)
            before = state
            receipts = []
            for event in events:
                receipt = apply_event(state, event)
                state = receipt.after
                assert receipt.equity_residual == receipt.wealth_residual == 0
                assert receipt.pending_change == receipt.cash_expenses == 0
                receipts.append(receipt)
            close = shift + old_move
            mark = close + new_move
            expected = event_delta(
                100000, ((), ((150*s, shift), (-50*s, shift)), shift, (), ()),
                (((-50*s, shift, shift), (150*s, shift, close)),
                 ((-100*s, close), (50*s, mark)), mark, (), ()),
            )
            assert state.ledger.wealth - before.ledger.wealth == expected[1] == (
                150*s*old_move - 100*s*new_move
            )
            assert [r.prior_exposure for r in receipts] == [100*s, 150*s, 0, 0, -100*s, -50*s]
            assert state.ledger.maximum_drawdown == max(0, -expected[1])


def test_reserve_and_interval_split_are_neutral_for_monotone_marks():
    state, _ = path(Direction.BUY)
    moved = apply_event(state, ReserveEvent("allocate", EventType.RESERVE_ALLOCATION, 500))
    returned = apply_event(moved.after, ReserveEvent("return", EventType.RESERVE_RETURN, 500))
    assert moved.actual_wealth == returned.actual_equity == 0 and returned.after.ledger.reserve == 0
    one = apply_event(state, MarkUpdate("one", -10)).after.ledger
    half = apply_event(state, MarkUpdate("half", -5))
    split = apply_event(half.after, MarkUpdate("rest", -10)).after.ledger
    assert (one.wealth, one.maximum_drawdown) == (split.wealth, split.maximum_drawdown)
