"""PLAN-013 deterministic synthetic net-path tests."""
import unittest
from decimal import Decimal as D

from verification.plan013_net_path_extrema import (
    NetPoint, PathPoint, evaluate_four_leg_ledger_path,
    inspect_extrema, net_step_deltas,
)


class Plan013NetPathTests(unittest.TestCase):
    def rows(self, mids, costs, direction=1, spread="0.02", fx="1"):
        return tuple(
            PathPoint(
                f"P{i}", D(mid), D(spread), D(fx),
                D(cost), D("0.3"), D("0"), D("0"),
            )
            for i, (mid, cost) in enumerate(zip(mids, costs))
        )

    def test_gross_monotonicity_can_coexist_with_interior_net_minimum(self):
        rows = self.rows(
            ("110", "111", "112", "113"),
            ("1", "1.2", "4", "1.3"),
        )
        path = evaluate_four_leg_ledger_path(
            1, D("100"), D("110"), D("1"),
            D("100"), D("110"), D("110"), D("1"), rows,
        )
        self.assertTrue(all(a.gross < b.gross for a, b in zip(path, path[1:])))
        extrema = inspect_extrema(path)
        self.assertEqual(extrema.minimum.label, "P2")
        self.assertEqual(tuple(p.label for p in extrema.local_minima), ("P2",))

    def test_mirrored_down_branch_preserves_sell_buy_sell_ordering(self):
        rows = self.rows(
            ("90", "89", "88", "87"),
            ("1", "1.2", "4", "1.3"),
            direction=-1,
        )
        path = evaluate_four_leg_ledger_path(
            -1, D("100"), D("90"), D("1"),
            D("100"), D("90"), D("90"), D("1"), rows,
        )
        self.assertTrue(all(a.gross < b.gross for a, b in zip(path, path[1:])))
        self.assertEqual(path[0].gross, D("-0.021"))

    def test_constant_costs_and_fx_do_not_create_internal_extrema_on_linear_path(self):
        rows = self.rows(
            ("110", "111", "112", "113", "114"),
            ("1", "1", "1", "1", "1"),
        )
        path = evaluate_four_leg_ledger_path(
            1, D("100"), D("110"), D("1"),
            D("100"), D("110"), D("110"), D("1"), rows,
        )
        extrema = inspect_extrema(path)
        self.assertEqual(extrema.local_minima, ())
        self.assertEqual(extrema.local_maxima, ())
        self.assertTrue(all(delta > 0 for delta in net_step_deltas(path)))

    def test_multiple_zero_crossings_are_detected(self):
        path = (
            NetPoint("T2", D("0"), D("-1")),
            NetPoint("A", D("1"), D("1")),
            NetPoint("B", D("2"), D("-1")),
            NetPoint("C", D("3"), D("1")),
        )
        self.assertEqual(
            inspect_extrema(path).zero_crossings,
            (("T2", "A"), ("A", "B"), ("B", "C")),
        )

    def test_wrong_branch_direction_and_invalid_costs_are_rejected(self):
        with self.assertRaises(ValueError):
            evaluate_four_leg_ledger_path(
                1, D("100"), D("90"), D("1"),
                D("100"), D("90"), D("90"), D("1"),
                (PathPoint("T2", D("90"), D("0"), D("1"), D("1"), D("1")),),
            )
        with self.assertRaises(ValueError):
            PathPoint("bad", D("110"), D("0.1"), D("1"), D("-1"), D("1")).validate()

    def test_gross_to_net_step_identity_includes_every_cashflow_component(self):
        rows = (
            PathPoint("T2", D("110"), D("0.02"), D("1"), D("1"), D("0.3"), D("0"), D("0")),
            PathPoint("T3", D("109"), D("0.06"), D("1.1"), D("2"), D("0.4"), D("-0.2"), D("0.1")),
        )
        path = evaluate_four_leg_ledger_path(
            1, D("100"), D("110"), D("1"),
            D("100"), D("110"), D("110"), D("1"), rows,
        )
        expected_delta = (
            path[1].gross - path[0].gross
            - D("1") - D("0.1") - D("0.2") + D("0.1")
        )
        self.assertEqual(path[1].net - path[0].net, expected_delta)


    def test_both_reversal_branches_have_decreasing_gross_path(self):
        for direction, p1, p2, mids in (
            (1, "100", "110", ("110", "109", "108", "107")),
            (-1, "100", "90", ("90", "91", "92", "93")),
        ):
            rows = self.rows(mids, ("1", "1", "1", "1"))
            path = evaluate_four_leg_ledger_path(
                direction, D(p1), D(p2), D("1"),
                D(p1), D(p2), D(p2), D("1"), rows,
            )
            self.assertTrue(all(a.gross > b.gross for a, b in zip(path, path[1:])))
            self.assertEqual(len(path), 4)



    def test_closed_leg_fx_is_fixed_at_t2_not_revalued_with_later_mark_fx(self):
        rows = (
            PathPoint("T2", D("110"), D("0"), D("1"), D("0"), D("0")),
            PathPoint("T3", D("110"), D("0"), D("2"), D("0"), D("0")),
        )
        path = evaluate_four_leg_ledger_path(
            1, D("100"), D("110"), D("1"),
            D("100"), D("110"), D("110"), D("1"), rows,
        )
        # At a flat price, only the floating book is re-marked at FX=2;
        # the already-realized T2 loss remains converted at its T2 FX=1.
        self.assertEqual(path[0].gross, D("0"))
        self.assertEqual(path[1].gross, D("10"))



if __name__ == "__main__":
    unittest.main()
