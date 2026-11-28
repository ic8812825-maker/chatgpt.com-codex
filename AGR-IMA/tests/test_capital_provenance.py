from dataclasses import replace

import pytest

from agr_ima_math.capital_events import MarkUpdate, apply_event
from agr_ima_math.capital_ledger import Ledger, Origin, Root
from agr_ima_math.cost_model import CostMode
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Phase, Reversal


def test_snapshot_and_event_provenance_are_distinct():
    root = Root("test fixture", "flat", synthetic=True)
    ledger = Ledger(100000, 100000, 0, (), (), 0, (), 0, 100100, 100, root=root)
    with pytest.raises(ContractError):
        ledger.observe(0, (), 100, (), ())
    state = Reversal(ledger, Phase.FLAT_CONFIRMED, Direction.BUY, "a", "b",
                     CostMode.EVENT_ACCOUNTING, frozenset(), {"a"})
    after = apply_event(state, MarkUpdate("mark", 0)).after
    assert after.ledger.origin is Origin.EVENT_DERIVED
    assert after.ledger.root is root
    assert after.ledger.wealth == 100000 and after.ledger.drawdown == 100
    for update in (dict(realized=100), dict(base=100001), dict(start=100001),
                   dict(peak=100000), dict(maximum_drawdown=0),
                   dict(root=Root("other fixture", "flat", synthetic=True))):
        with pytest.raises(ContractError):
            replace(after.ledger, **update)
    with pytest.raises(ContractError):
        apply_event(after, MarkUpdate("mark", 1))
