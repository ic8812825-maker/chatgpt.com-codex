import unittest
from fractions import Fraction as F

from verification.plan048_cap_pareto_frontier import (
    candidates,
    dominates,
    feasible,
    pareto_front,
    verify,
)


class TestPLAN048CapParetoFrontier(unittest.TestCase):
    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_q003_p095_has_two_tradeoff_points(self):
        front = pareto_front("0.03", "0.95")
        self.assertEqual([row["n"] for row in front], [34, 40])
        self.assertEqual([row["R"] for row in front], [F(81), F(47)])

    def test_independent_minima_are_not_jointly_feasible(self):
        self.assertFalse(feasible("0.03", "0.95", "1.20", "2.43", "47"))
        self.assertEqual(
            feasible("0.03", "0.95", "1.38", "2.82", "47")[0]["n"], 40
        )

    def test_three_dimensional_dominance(self):
        a = {"s": F(1), "V": F(2), "R": F(10)}
        b = {"s": F(1), "V": F(3), "R": F(10)}
        self.assertTrue(dominates(a, b))
        self.assertFalse(dominates(b, a))

    def test_front_covers_all_candidates_for_feasibility(self):
        for q, p in (("0.03", "0.95"), ("0.03", "0.97"),
                     ("0.05", "0.97"), ("0.05", "0.99")):
            all_rows = candidates(q, p)
            front = pareto_front(q, p)
            for row in all_rows:
                if row not in front:
                    self.assertTrue(any(dominates(point, row) for point in front))

    def test_relaxing_caps_cannot_remove_solutions(self):
        strict = feasible("0.03", "0.95", "1.38", "2.82", "47")
        relaxed = feasible("0.03", "0.95", "1.40", "2.90", "50")
        self.assertGreaterEqual(len(relaxed), len(strict))


if __name__ == "__main__":
    unittest.main()
