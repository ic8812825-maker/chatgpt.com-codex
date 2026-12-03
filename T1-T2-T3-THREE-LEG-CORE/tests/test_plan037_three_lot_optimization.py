import unittest
from fractions import Fraction as F

from verification.plan037_three_lot_optimization import (
    SETS, balanced_lots, dominates, metrics, verify,
)


class Plan037ThreeLotOptimizationTests(unittest.TestCase):
    def test_exact_metrics_and_constraints(self):
        for name, lots in SETS.items():
            m = metrics(*lots)
            self.assertEqual(m["alpha"] + m["beta"], m["gamma"], name)
            self.assertGreater(m["alpha"], 0, name)
            self.assertGreater(m["beta"], 0, name)
            self.assertGreater(m["gross"], 0, name)

    def test_fixed_budget_balanced_solution(self):
        for S, V in ((F(2), F(13)), (F(3), F(19)), (F(4), F(24))):
            L, M, small = balanced_lots(S, V)
            m = metrics(L, M, small)
            self.assertEqual(L + M + small, V)
            self.assertEqual(m["alpha"], m["beta"])

    def test_balanced_solution_maximizes_minimum(self):
        S, V = F(2), F(13)
        L, M, small = balanced_lots(S, V)
        best = min(metrics(L, M, small)["alpha"],
                   metrics(L, M, small)["beta"])
        # On 2*alpha + beta = C, no other feasible beta can exceed C/3
        # as the minimum of alpha and beta.
        C = V - 4*S
        self.assertEqual(best, C/3)

    def test_pareto_frontier_and_leaders(self):
        _, frontier, balance, beta = verify()
        self.assertEqual(set(frontier), {"C", "E", "F"})
        self.assertEqual(balance, "E")
        self.assertEqual(beta, "C")

    def test_dominance(self):
        c = metrics(*SETS["C"])
        a = metrics(*SETS["A"])
        self.assertTrue(dominates(c, a))
        self.assertFalse(dominates(a, c))

    def test_invalid_fixed_budget(self):
        with self.assertRaises(ValueError):
            balanced_lots(F(2), F(8))


if __name__ == "__main__":
    unittest.main()
