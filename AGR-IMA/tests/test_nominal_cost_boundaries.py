from agr_ima_math.be_model import Mode, nominal_be
from agr_ima_math.cost_model import CostBoundary
from agr_ima_math.lot_space import LotPair
from agr_ima_math.nominal_transition import nominal_transition
from agr_ima_math.price_geometry import Model, Outcome


def test_nominal_cost_boundary_invariants():
    pair = LotPair(100, 96)
    before = CostBoundary.U_BEFORE_CURRENT_CYCLE_COST
    after = CostBoundary.U_AFTER_CURRENT_CYCLE_COST
    for outcome, value in ((Outcome.A, 2384), (Outcome.F, -16)):
        x = nominal_transition(0, pair, outcome, model=Model.ABSTRACT_AF, boundary=before)
        y = nominal_transition(1184, pair, outcome, model=Model.ABSTRACT_AF, boundary=after)
        assert x.deficit == y.deficit == value
        assert (x.cost, y.cost, y.cycle_cost) == (1184, 0, 1184)
    mode = Mode.BE_FULL_ADVERSE_SEGMENT
    assert nominal_be(0, pair, mode, boundary=before) == nominal_be(1184, pair, mode, boundary=after)
