import unittest
from decimal import Decimal as D
from verification.plan025_parameter_sensitivity import (
    aggregates, return_legs, continuation_legs, oriented_legs, normalized_return,
    normalized_continuation, verify_normalized_scale_invariance,
    verify_k_scaling, verify_fixed_distance_a_derivatives,
    verify_mirror_pairs, verify_domains_and_boundaries, run_all,
)

class Plan025ParameterSensitivityTests(unittest.TestCase):
    def test_return_endpoints(self):
        self.assertEqual(aggregates(return_legs(100,2,0)),(D(200),D(0),D(200)))
        self.assertEqual(aggregates(return_legs(100,2,100)),(D(180),D(40),D(140)))

    def test_continuation_endpoint_and_leg_signs(self):
        self.assertEqual(aggregates(continuation_legs(100,2,0)),(D(200),D(0),D(200)))
        legs=continuation_legs(100,2,50)
        self.assertGreater(legs[0],0); self.assertGreater(legs[1],0); self.assertLess(legs[2],0)

    def test_explicit_up_down_mirror(self):
        for u in (D(-50), D(0), D(50)):
            self.assertEqual(oriented_legs(100, 2, u, 1), oriented_legs(100, 2, u, -1))
        with self.assertRaises(ValueError): oriented_legs(100, 2, 0, 0)

    def test_normalized_equations(self):
        self.assertEqual(normalized_return(D("0.5")),(D("0.95"),D("0.10"),D("0.85")))
        self.assertEqual(normalized_continuation(D("0.5")),(D("1.60"),D("0.45"),D("1.15")))

    def test_regression_grids(self):
        self.assertEqual(verify_normalized_scale_invariance(),16)
        self.assertEqual(verify_k_scaling(),36)
        self.assertEqual(verify_fixed_distance_a_derivatives(),6)
        self.assertEqual(verify_mirror_pairs(),18)
        self.assertEqual(verify_domains_and_boundaries(),10)
        self.assertEqual(run_all(),86)

    def test_non_finite_inputs_rejected(self):
        for bad in ("NaN", "Infinity", "-Infinity"):
            with self.assertRaises(ValueError): return_legs(100, 2, bad)
            with self.assertRaises(ValueError): continuation_legs(100, 2, bad)
            with self.assertRaises(ValueError): return_legs(bad, 2, 0)
            with self.assertRaises(ValueError): continuation_legs(100, bad, 0)
            with self.assertRaises(ValueError): normalized_return(bad)
            with self.assertRaises(ValueError): normalized_continuation(bad)

    def test_invalid_inputs(self):
        for args in ((0,1,0),(100,0,0),(100,1,-1),(100,1,101)):
            with self.assertRaises(ValueError): return_legs(*args)
        for args in ((0,1,0),(100,0,-1)):
            with self.assertRaises(ValueError): continuation_legs(*args)

if __name__=="__main__": unittest.main()
