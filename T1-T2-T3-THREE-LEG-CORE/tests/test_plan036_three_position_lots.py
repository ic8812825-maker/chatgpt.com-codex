import unittest
from fractions import Fraction as F

from verification.plan036_three_position_lots import (
    evaluate, parameter_sets, verify_parameter_sets,
    verify_exact_boundary_conditions,
)


class Plan036ThreePositionLotTests(unittest.TestCase):
    def test_every_parameter_set_uses_exactly_three_open_legs(self):
        for name, (L, M, S) in parameter_sets().items():
            for variant, distance in (
                (1, F(0)), (1, F(99, 100)), (2, F(0)), (2, F(1000)),
                (3, F(1, 2)), (4, F(10)),
            ):
                A, K = F(500), F(2)
                q = A * distance if variant in (1, 3) else distance
                result = evaluate(variant, L, M, S, A, K, q)
                self.assertEqual(len(result[0]), 3, name)
                self.assertGreater(result[3], 0, (name, variant, q))

    def test_three_leg_gross_and_net_lot_identities(self):
        for L, M, S in parameter_sets().values():
            gross = L + M + S
            net = L + S - M
            self.assertGreater(gross, 0)
            self.assertEqual(net, L + S - M)
            self.assertEqual((M - 2 * S) + net, L - S)

    def test_m_equals_two_s_is_pointwise_positive_but_not_uniformly_bounded(self):
        L, M, S, A, K = F(5), F(4), F(2), F(10), F(2)
        for d in (F(10), F(1), F(1, 1000)):
            x = A - d
            result = evaluate(1, L, M, S, A, K, x)
            self.assertEqual(result[3], K * (L - S) * d)
            self.assertGreater(result[3], 0)
        # As d approaches zero, the positive value approaches zero.

    def test_t4_is_excluded(self):
        with self.assertRaises(ValueError):
            evaluate(1, F(5), F(4), F(2), F(10), F(2), F(10))
        with self.assertRaises(ValueError):
            evaluate(3, F(5), F(4), F(2), F(10), F(2), F(10))

    def test_violating_lower_lot_condition_has_counterexample(self):
        result = evaluate(1, F(5), F(39, 10), F(2),
                          F(10), F(2), F(9999, 1000))
        self.assertLess(result[3], 0)

    def test_violating_upper_lot_condition_has_counterexample(self):
        result = evaluate(2, F(5), F(8), F(2), F(10), F(2), F(100))
        self.assertLess(result[3], 0)

    def test_upper_equality_has_flat_continuation(self):
        L, S, M, A, K = F(5), F(2), F(7), F(10), F(2)
        zero = evaluate(2, L, M, S, A, K, F(0))[3]
        far = evaluate(2, L, M, S, A, K, F(100000))[3]
        self.assertEqual(zero, far)
        self.assertEqual(zero, K * (L - S) * A)

    def test_exact_verification_suites(self):
        self.assertEqual(verify_parameter_sets(), 8 * (2 * 4 + 2 * 5 + 3))
        self.assertEqual(verify_exact_boundary_conditions(), 6)


if __name__ == "__main__":
    unittest.main()
