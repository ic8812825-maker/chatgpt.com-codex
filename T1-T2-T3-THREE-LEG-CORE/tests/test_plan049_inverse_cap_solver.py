import unittest
from fractions import Fraction as F

from verification.plan049_inverse_cap_solver import inverse_solve, verify


class TestPLAN049InverseCapSolver(unittest.TestCase):
    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_exact_boundary_solution(self):
        result = inverse_solve("0.03", "0.95", "1.38", "2.82", "47")
        self.assertEqual([r["n"] for r in result["feasible_by_n"]], [40])
        row = result["feasible_by_n"][0]
        self.assertEqual((row["k_min"], row["k_max"]), (46, 46))
        self.assertEqual(row["gross_min"], F("2.82"))

    def test_each_cap_is_independently_binding(self):
        self.assertFalse(inverse_solve("0.03", "0.95", "1.37", "2.82", "47")["feasible_by_n"])
        self.assertFalse(inverse_solve("0.03", "0.95", "1.38", "2.81", "47")["feasible_by_n"])

    def test_full_sell_interval_is_returned(self):
        result = inverse_solve("0.03", "0.95", "1.50", "3.00", "200")
        row = next(r for r in result["feasible_by_n"] if r["n"] == 40)
        self.assertEqual((row["k_min"], row["k_max"]), (46, 47))
        self.assertEqual((row["sell_min"], row["sell_max"]), (F("1.38"), F("1.41")))

    def test_global_optimizers_are_reported_separately(self):
        result = inverse_solve("0.03", "0.95", "1.50", "3.00", "200")
        self.assertTrue(result["global_min_gross"]["n"])
        self.assertTrue(result["global_max_net"]["n"])
        self.assertTrue(result["global_min_gross_net"]["n"])
        self.assertTrue(result["global_max_retention"]["n_k"])

    def test_critical_caps_are_sorted_unique(self):
        result = inverse_solve("0.03", "0.95", "1.50", "3.00", "200")
        for values in result["critical_caps"].values():
            self.assertEqual(values, sorted(set(values)))


if __name__ == "__main__":
    unittest.main()
