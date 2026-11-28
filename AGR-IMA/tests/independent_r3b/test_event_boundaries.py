from agr_ima_math.capital_events import MarkUpdate, apply_event
from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import CostBoundary, CostMode
from agr_ima_math.exact_units import Direction
from agr_ima_math.lot_space import LotPair
from agr_ima_math.nominal_transition import nominal_transition
from agr_ima_math.phase_transition import Event, Phase, Reversal
from agr_ima_math.position import Position, Role
from agr_ima_math.price_geometry import Model, Outcome


def test_nominal_event_window_once_only_cost():
    for move, outcome, expected in ((-300, Outcome.A, 2384), (300, Outcome.F, -16)):
        ledger = Ledger(100000, 100000, 0, (), (), 0, (), 0, 100000, 0,
                        root=Root("R3B", "flat", synthetic=True))
        state = Reversal(ledger, Phase.FLAT_CONFIRMED, Direction.SELL, "old", "new",
                         CostMode.NOMINAL_ROUND_TRIP, set(), {"old"})
        main = Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "new")
        hedge = Position("h", Role.COMPENSATION, Direction.SELL, 96, 0, 0, "new")
        for event in (Event(Phase.NEW_MAIN_OPENED, 0, main),
                      Event(Phase.NEW_COMPENSATION_OPENED, 0, hedge),
                      Event(Phase.NEW_PAIR_ACTIVE, 0)):
            state = apply_event(state, event).after
        assert state.ledger.deficit == state.ledger.accrued == 1184
        after = apply_event(state, MarkUpdate("next-mark", move)).after
        result = nominal_transition(1184, LotPair(100, 96), outcome, model=Model.ABSTRACT_AF,
                                    boundary=CostBoundary.U_AT_NEW_PAIR_ACTIVE)
        assert after.ledger.deficit == result.deficit == expected
        assert after.ledger.accrued == 1184
