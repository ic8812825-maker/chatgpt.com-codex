from dataclasses import replace
from fractions import Fraction

import pytest

from agr_ima_math.capital_events import MarkUpdate, apply_event
from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import CostMode
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.lot_space import LotPair, all_pairs
from agr_ima_math.nominal_transition import nominal_transition
from agr_ima_math.phase_transition import Event, Phase, Reversal, next_reversal
from agr_ima_math.position import Position, Role
from agr_ima_math.price_geometry import Model, Outcome
from reference.r3b_independent_money import account
from reference.r3b_phase_geometry import pnl


def test_all_nominal_pairs_against_leg_cash_flows():
    count = 0
    pairs = [(m, h) for m in range(100, 151) for h in range(50, 150) if m > h]
    assert len(pairs) == 3825
    assert set(pairs) == {(pair.main, pair.compensation) for pair in all_pairs()}
    for main, hedge in pairs:
        cost = 400 + 4 * main + 4 * hedge
        for direction in (-1, 1):
            for outcome, move in ((Outcome.A, -300 * direction), (Outcome.F, 300 * direction)):
                closed = ((direction * main, 0, move), (-direction * hedge, 0, move))
                _, equity, wealth, deficit, _, _, _ = account(
                    100000, 100000, closed, (), move, (cost,), (), 100000,
                )
                production = nominal_transition(0, LotPair(main, hedge), outcome,
                                                model=Model.ABSTRACT_AF)
                assert equity == wealth == 100000 - production.deficit
                assert deficit == production.deficit and production.cost == cost
                count += 1
    assert count == 15300


def trace(side, shift, x, y):
    direction = Direction(side)
    opposite = Direction(-side)
    old = (Position("m", Role.MAIN, direction, 150, shift, shift, "old"),
           Position("h", Role.COMPENSATION, opposite, 50, shift, shift, "old"))
    ledger = Ledger(100000, 100000, 0, (), (), 0, old, shift, 100000, 0,
                    root=Root("R3B grid", "first", synthetic=True))
    state = Reversal(ledger, Phase.OLD_PAIR_ACTIVE, direction, "old", "new",
                     CostMode.EVENT_ACCOUNTING, {"m", "h"}, {"old"})
    middle, final = shift + x, shift + x + y
    new_main = Position("nm", Role.MAIN, opposite, 100, middle, middle, "new")
    new_hedge = Position("nh", Role.COMPENSATION, direction, 50, final, final, "new")
    return state, (
        Event(Phase.OLD_COMPENSATION_CLOSED, shift, "h"),
        Event(Phase.OLD_MAIN_CLOSED, middle, "m"),
        Event(Phase.FLAT_CONFIRMED, middle),
        Event(Phase.NEW_MAIN_OPENED, middle, new_main),
        Event(Phase.NEW_COMPENSATION_OPENED, final, new_hedge),
        Event(Phase.NEW_PAIR_ACTIVE, final),
    )


def test_all_49_phase_pairs_and_replay_across_rollover():
    state, events = trace(1, 0, 0, 0)
    accepted = 0
    rejected = 0
    for i, _ in enumerate(Phase):
        for j, target in enumerate(Phase):
            if j == i + 1:
                continue
            with pytest.raises(ContractError):
                apply_event(state, Event(target, 0, event_id=f"trial-{i}-{j}"))
            rejected += 1
        if i < len(events):
            receipt = apply_event(state, events[i])
            state = receipt.after
            assert receipt.actual_equity == 0
            accepted += 1
    assert (accepted, rejected) == (6, 43)
    rolled = next_reversal(state, "third")
    assert rolled.ledger.event_ids == state.ledger.event_ids
    with pytest.raises(ContractError):
        apply_event(rolled, MarkUpdate(receipt.event_id, 0))
    with pytest.raises(ContractError):
        replace(rolled.ledger, realized=100)
    with pytest.raises(ContractError):
        replace(rolled, phase=Phase.NEW_PAIR_ACTIVE)


def test_unpaired_cartesian_grid_mirror_translation_and_reversal():
    grid = (-300, -100, -10, -1, 0, 1, 10, 100, 300)
    count = 0
    for x in grid:
        for y in grid:
            for side, shift in ((1, 0), (-1, 0), (1, 1000)):
                a, b = side*x, side*y
                state, events = trace(side, shift, a, b)
                intervals = ((150*side, shift, shift+a), (-100*side, shift+a, shift+a+b))
                expected, _ = pnl(intervals)
                for event in events:
                    state = apply_event(state, event).after
                assert state.ledger.wealth == 100000 + expected
                first = 150*x
                peak = max(0, first, expected)
                assert state.ledger.drawdown == peak - expected
                assert state.ledger.maximum_drawdown == max(0, -first, max(0, first)-expected)
                mid = Fraction(2*shift+a, 2)
                assert pnl(((150*side, shift, mid), (150*side, mid, shift+a), intervals[1]))[0] == expected
                count += 1
    assert count == 243
