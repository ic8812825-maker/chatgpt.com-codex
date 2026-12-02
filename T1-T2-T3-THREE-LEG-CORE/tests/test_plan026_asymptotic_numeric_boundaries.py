import unittest
from decimal import Decimal as D, localcontext
from verification.plan026_asymptotic_numeric_boundaries import (
    verify_extreme_decimal_scales, verify_a_to_zero_fixed_h,
    verify_a_to_infinity_fixed_distances, verify_k_limits,
    verify_fixed_b_domain, verify_all,
)
from verification.plan025_parameter_sensitivity import (
    return_legs, continuation_legs, normalized_return, normalized_continuation,
)


class Plan026AsymptoticNumericBoundaryTests(unittest.TestCase):
    def test_extreme_decimal_orders(self):
        self.assertEqual(verify_extreme_decimal_scales(), 8)

    def test_a_to_zero_with_fixed_h(self):
        self.assertEqual(verify_a_to_zero_fixed_h(), 8)

    def test_a_to_infinity_with_fixed_absolute_distances(self):
        self.assertEqual(verify_a_to_infinity_fixed_distances(), 12)

    def test_k_limits(self):
        self.assertEqual(verify_k_limits(), 6)

    def test_fixed_b_return_domain(self):
        self.assertEqual(verify_fixed_b_domain(), 3)

    def test_non_finite_inputs_are_rejected(self):
        for bad in ("NaN", "Infinity", "-Infinity"):
            for fn, args in (
                (return_legs, (bad, 1, 0)),
                (return_legs, (1, bad, 0)),
                (return_legs, (1, 1, bad)),
                (continuation_legs, (bad, 1, 0)),
                (continuation_legs, (1, bad, 0)),
                (continuation_legs, (1, 1, bad)),
                (normalized_return, (bad,)),
                (normalized_continuation, (bad,)),
            ):
                with self.assertRaises(ValueError):
                    fn(*args)

    def test_joint_limit_depends_on_products(self):
        with localcontext() as ctx:
            ctx.prec = 60
            t = D("0.25")
            for A, K in ((D("1e-100"), D("1e-100")),
                         (D("1e-50"), D("1e-150"))):
                legs = return_legs(A, K, A*t)
                p, loss, net = (sum((x for x in legs if x > 0), D(0)),
                               -sum((x for x in legs if x < 0), D(0)), None)
                net = p-loss
                self.assertEqual((p/(K*A), loss/(K*A), net/(K*A)),
                                 (D("0.975"), D("0.05"), D("0.925")))


if __name__ == "__main__":
    unittest.main()
