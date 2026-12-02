"""PLAN-014 bounded net-result interval tests."""
import unittest
from decimal import Decimal as D

from verification.plan014_bounded_net_guarantees import (
    NetBounds, bound_net_result, guaranteed_be_at, guaranteed_crossing,
)


class Plan014BoundedNetTests(unittest.TestCase):
    def test_conservative_lower_and_upper_bounds(self):
        result = bound_net_result(
            D("12"), D("14"), D("2"), D("1"),
            D("-0.5"), D("0.2"), D("-0.1"), D("0.3"),
        )
        self.assertEqual(result, NetBounds(D("8.4"), D("14.5")))

    def test_be_is_guaranteed_only_when_lower_bound_is_nonnegative(self):
        self.assertTrue(guaranteed_be_at(NetBounds(D("0"), D("5"))))
        self.assertFalse(guaranteed_be_at(NetBounds(D("-0.01"), D("5"))))

    def test_negative_cost_upper_bound_is_rejected(self):
        with self.assertRaises(ValueError):
            bound_net_result(
                D("1"), D("1"), D("-1"), D("0"),
                D("0"), D("0"), D("0"), D("0"),
            )

    def test_reversed_gross_or_cashflow_interval_is_rejected(self):
        with self.assertRaises(ValueError):
            bound_net_result(
                D("2"), D("1"), D("0"), D("0"),
                D("0"), D("0"), D("0"), D("0"),
            )

    def test_nonfinite_bound_is_rejected(self):
        with self.assertRaises(ValueError):
            bound_net_result(
                D("NaN"), D("1"), D("0"), D("0"),
                D("0"), D("0"), D("0"), D("0"),
            )

    def test_crossing_requires_start_strictly_negative_and_end_nonnegative(self):
        self.assertTrue(guaranteed_crossing(
            NetBounds(D("-5"), D("-1")), NetBounds(D("0"), D("2")),
            path_is_continuous=True,
        ))
        self.assertFalse(guaranteed_crossing(
            NetBounds(D("-5"), D("0")), NetBounds(D("0"), D("2")),
            path_is_continuous=True,
        ))

    def test_discontinuous_path_does_not_claim_intermediate_crossing(self):
        self.assertFalse(guaranteed_crossing(
            NetBounds(D("-5"), D("-1")), NetBounds(D("0"), D("2")),
            path_is_continuous=False,
        ))

    def test_cumulative_cost_caps_must_be_supplied_not_per_step_caps(self):
        # A 1-unit per-step cost cap is not a finite cumulative cap after
        # an unbounded number of steps. The API deliberately accepts only
        # the cumulative upper bound at the evaluated timestamp.
        result = bound_net_result(
            D("10"), D("10"), D("7"), D("1"),
            D("0"), D("0"), D("0"), D("0"),
        )
        self.assertEqual(result.lower, D("2"))


if __name__ == "__main__":
    unittest.main()
