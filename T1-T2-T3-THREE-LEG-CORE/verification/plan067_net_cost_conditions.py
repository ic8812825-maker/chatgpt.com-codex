#!/usr/bin/env python3
"""Exact parameterized net-cost conditions for PLAN-067."""
from fractions import Fraction


def net_metrics(lot: Fraction, small: Fraction,
                cost_return: Fraction, cost_continuation: Fraction):
    if lot <= 0 or small < 0 or small >= lot:
        raise ValueError("require lot > small >= 0")
    if cost_return < 0 or cost_continuation < 0:
        raise ValueError("costs must be non-negative")
    gross_return = lot - small       # units of K*A
    gross_continuation = lot + small
    net_return = gross_return - cost_return
    net_continuation = gross_continuation - cost_continuation
    net_sum = net_return + net_continuation
    return {
        "gross_return": gross_return,
        "gross_continuation": gross_continuation,
        "net_return": net_return,
        "net_continuation": net_continuation,
        "net_sum": net_sum,
        "return_share": net_return / net_sum if net_sum else None,
        "continuation_share": net_continuation / net_sum if net_sum else None,
        "continuation_advantage": net_continuation - net_return,
    }


def equal_cost_small_for_net_30_70(lot: Fraction, common_cost: Fraction):
    if lot <= 0 or common_cost < 0 or common_cost >= lot:
        raise ValueError("require lot > common_cost >= 0")
    return Fraction(2, 5) * (lot - common_cost)


def verify():
    checks = 0
    for cents in range(100, 501, 5):
        lot = Fraction(cents, 100)
        small = Fraction(2, 5) * lot

        # No costs: gross and net coincide, exactly 30/70.
        zero = net_metrics(lot, small, Fraction(0), Fraction(0))
        assert zero["net_return"] == Fraction(3, 5) * lot
        assert zero["net_continuation"] == Fraction(7, 5) * lot
        assert zero["return_share"] == Fraction(3, 10)
        assert zero["continuation_share"] == Fraction(7, 10)
        checks += 4

        # Equal positive branch costs: both positive below 0.60L;
        # continuation advantage remains 0.80L; return share falls below 30%.
        cost = lot / 100
        equal = net_metrics(lot, small, cost, cost)
        assert equal["net_return"] > 0
        assert equal["net_continuation"] > equal["net_return"]
        assert equal["continuation_advantage"] == Fraction(4, 5) * lot
        assert equal["return_share"] < Fraction(3, 10)
        assert equal["return_share"] == Fraction(59, 198)
        checks += 5

        # Branch-cost relation 7*c_r = 3*c_c is necessary/sufficient
        # for net 30/70 with m=0.40L.
        cr = lot / 100
        cc = Fraction(7, 3) * cr
        ratio = net_metrics(lot, small, cr, cc)
        assert ratio["return_share"] == Fraction(3, 10)
        assert ratio["continuation_share"] == Fraction(7, 10)
        checks += 2

        # Equal-cost adjustment of m restores exact net 30/70.
        adjusted = equal_cost_small_for_net_30_70(lot, cost)
        adjusted_result = net_metrics(lot, adjusted, cost, cost)
        assert adjusted_result["return_share"] == Fraction(3, 10)
        assert adjusted_result["continuation_share"] == Fraction(7, 10)
        checks += 2

    # General asymmetric cost identity and continuation advantage threshold.
    lot = Fraction(2)
    small = Fraction(4, 5)
    cr = Fraction(1, 10)
    cc = Fraction(1, 5)
    result = net_metrics(lot, small, cr, cc)
    assert result["continuation_advantage"] == 2 * small - cc + cr
    assert result["return_share"] == (
        result["net_return"] / result["net_sum"]
    )
    checks += 2
    return checks


if __name__ == "__main__":
    print(f"PLAN-067 exact checks: {verify()}")
