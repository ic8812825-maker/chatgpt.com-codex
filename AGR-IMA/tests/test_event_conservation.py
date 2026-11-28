from agr_ima_math.capital_events import apply_event
from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import CostMode
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Event, Phase, Reversal
from agr_ima_math.position import Position, Role
from reference.event_reference import event_delta


def test_close_separates_reference_move_and_fill():
    root = Root("event fixture", "start", synthetic=True)
    positions = (Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "old"),
                 Position("h", Role.COMPENSATION, Direction.SELL, 50, 0, 0, "old"))
    ledger = Ledger(100000, 100000, 0, (), (), 0, positions, 0, 100000, 0, root=root)
    state = Reversal(ledger, Phase.OLD_PAIR_ACTIVE, Direction.BUY, "old", "new",
                     CostMode.EVENT_ACCOUNTING, {"m", "h"}, {"old"})
    result = apply_event(state, Event(Phase.OLD_COMPENSATION_CLOSED, 3, "h", fill_price=5))
    independently = event_delta(
        100000, ((), ((100, 0), (-50, 0)), 0, (), ()),
        (((-50, 0, 5),), ((100, 0),), 3, (), ()),
    )
    assert (result.market_pnl, result.execution_adjustment) == (150, -100)
    assert (result.actual_equity, result.actual_wealth) == independently == (50, 50)
    assert result.equity_residual == result.wealth_residual == 0


def test_open_uses_fill_and_preserves_history_at_separate_mark():
    root = Root("open fixture", "flat", synthetic=True)
    ledger = Ledger(100000, 100000, 0, (), (), 0, (), 0, 100010, 10, root=root)
    state = Reversal(ledger, Phase.FLAT_CONFIRMED, Direction.BUY, "old", "new",
                     CostMode.EVENT_ACCOUNTING, set(), {"old"})
    leg = Position("m", Role.MAIN, Direction.SELL, 100, 5, 7, "new")
    result = apply_event(state, Event(Phase.NEW_MAIN_OPENED, 7, leg, fill_price=5))
    assert result.market_pnl == 0 and result.execution_adjustment == -200
    assert result.actual_equity == result.actual_wealth == -200
    assert result.after.ledger.peak == 100010
    assert result.after.ledger.maximum_drawdown == 210
