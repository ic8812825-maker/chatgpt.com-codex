import unittest
from decimal import Decimal as D

from verification.plan018_per_leg_ledger import (
    build_ledger, formula_open, formula_full
)


class Plan018PerLegLedgerTests(unittest.TestCase):
    def test_t2_both_branches(self):
        for branch in ("UP", "DOWN"):
            x = build_ledger(branch, D("1000"), D("500"), D(0), D("2"))
            self.assertEqual([p.pnl(x.mark, D("2")) for p in x.legs],
                             [D("1000"), D(0), D(0)])
            self.assertEqual(x.open_total, D("1000"))
            self.assertEqual(x.closed_realized, D("-1000"))
            self.assertEqual(x.full_total, D(0))

    def test_return_to_p1_scenarios_1_and_3(self):
        for branch in ("UP", "DOWN"):
            x = build_ledger(branch, D("1000"), D("500"), D("-500"), D("2"))
            self.assertEqual([p.pnl(x.mark, D("2")) for p in x.legs],
                             [D(0), D("-200"), D("900")])
            self.assertEqual(x.open_total, D("700"))
            self.assertEqual(x.full_total, D("-300"))

    def test_continuation_scenarios_2_and_4(self):
        for branch in ("UP", "DOWN"):
            x = build_ledger(branch, D("1000"), D("500"), D("100"), D("2"))
            self.assertEqual([p.pnl(x.mark, D("2")) for p in x.legs],\n                             [D("1200"), D("40"), D("-180")])\n            self.assertEqual(x.open_total, D("1060"))
            self.assertEqual(x.full_total, D("60"))

    def test_leg_sum_matches_closed_form_over_grid(self):
        for branch in ("UP", "DOWN"):
            for A in (D("0.25"), D("125.5"), D("500"), D("10000.125")):
                for K in (D("0.01"), D("1"), D("2.4")):
                    for u in (D("-1") * A, D("-0.75") * A, D(0),
                              D("0.2") * A, D("3") * A):
                        x = build_ledger(branch, D("10000"), A, u, K)
                        self.assertEqual(x.open_total, formula_open(A, u, K))
                        self.assertEqual(x.full_total, formula_full(u, K))

    def test_invalid_branch_and_parameters_rejected(self):
        with self.assertRaises(ValueError):
            build_ledger("SIDEWAYS", D(1), D(1), D(0), D(1))
        with self.assertRaises(ValueError):
            build_ledger("UP", D(1), D(0), D(0), D(1))


if __name__ == "__main__":
    unittest.main()
