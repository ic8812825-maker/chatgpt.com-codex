import unittest
from verification.plan027_net_subtraction_stability import (
    verify_condition_bounds, verify_fraction_oracle_and_decimal,
    verify_subtraction_condition_on_legs, exact_return, exact_continuation,
)


class Plan027NetSubtractionStabilityTests(unittest.TestCase):
    def test_analytic_condition_number_bounds(self):
        self.assertEqual(verify_condition_bounds(), 18)

    def test_fraction_oracle_across_decimal_precisions(self):
        self.assertEqual(verify_fraction_oracle_and_decimal(), 96)

    def test_aggregates_and_mirrored_scenarios(self):
        self.assertEqual(verify_subtraction_condition_on_legs(), 54)

    def test_return_endpoint_bound_is_exact(self):
        p, loss, net = exact_return(100, 2, 100)
        self.assertEqual((p+loss)/net, __import__("fractions").Fraction(11, 7))

    def test_continuation_condition_approaches_seven(self):
        from fractions import Fraction
        p, loss, net = exact_continuation(1, 1, 10**12)
        self.assertLess((p+loss)/net, 7)
        self.assertGreater((p+loss)/net, Fraction(699, 100))


if __name__ == "__main__":
    unittest.main()
