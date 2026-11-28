from agr_ima_math.be_model import Mode, nominal_be, solve
from agr_ima_math.lot_space import LotPair
from agr_ima_math.price_geometry import PriceInterval


def test_same_net_does_not_fix_unpaired_exposure():
    small, large = LotPair(100, 90), LotPair(150, 140)
    assert small.net == large.net
    assert PriceInterval(0, -10, small.main).gross_pnl == -1000
    assert PriceInterval(0, -10, large.main).gross_pnl == -1500


def test_exact_600_and_zero_exposure_counterexamples():
    _, adverse = nominal_be(28800, LotPair(150, 50), Mode.BE_FULL_ADVERSE_SEGMENT)
    assert adverse[1].signed == 600
    assert not adverse[1].below()
    assert solve(1, 0).distance is None
