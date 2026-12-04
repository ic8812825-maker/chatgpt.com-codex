import unittest
from fractions import Fraction as F

from verification.plan050_q_p_stability import (
    d_max_for_n,
    optimizer_coefficients,
    p_cell,
    p_critical,
    q_interval_for_n,
    sell_k_interval,
    verify,
)


class TestPLAN050QPStability(unittest.TestCase):
    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_exact_q_interval(self):
        self.assertEqual(
            q_interval_for_n(40, "0.95", "1.38", "2.82", "47"),
            (F("0.025"), F("0.03")),
        )

    def test_p_cell_has_open_left_closed_right(self):
        self.assertEqual(p_cell(40, 38), (F(37, 40), F(38, 40)))
        self.assertEqual(F(38, 40), p_cell(40, 38)[1])

    def test_p_critical_is_inclusive(self):
        self.assertEqual(p_critical("0.03", "1.38", "2.82", "47"), F("0.95"))
        self.assertEqual(
            sell_k_interval("0.03", "0.95", 40, "1.38", "2.82", "47"),
            (46, 46),
        )
        self.assertIsNone(
            sell_k_interval(F("0.03"), F("0.950001"), 40, "1.38", "2.82", "47")
        )

    def test_q_cap_boundary(self):
        self.assertIsNotNone(
            sell_k_interval("0.03", "0.95", 40, "1.38", "2.82", "47")
        )
        self.assertIsNone(
            sell_k_interval("0.030001", "0.95", 40, "1.38", "2.82", "47")
        )

    def test_p_max_from_integer_dmax(self):
        self.assertEqual(d_max_for_n("0.03", 40, "1.38", "2.82", "47"), 38)

    def test_optimizer_coefficients_are_q_independent(self):
        result = optimizer_coefficients(40, "0.95")
        self.assertEqual(result["gross_coefficient"], 94)
        self.assertEqual(result["net_coefficient"], 2)
        self.assertEqual(result["gross_net"], F(47))


if __name__ == "__main__":
    unittest.main()
