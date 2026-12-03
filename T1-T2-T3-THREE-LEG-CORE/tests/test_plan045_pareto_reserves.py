import unittest
from fractions import Fraction as F
from verification.plan045_pareto_reserves import (
    margins, from_D, no_worse_than_baseline, max_min_point,
    symmetric_error_limit_all_four, symmetric_error_limit_M_S, verify
)

class TestPLAN045(unittest.TestCase):
    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_baseline(self):
        self.assertEqual(margins("0.90","0.20","0.80","0.20"),
                         (F(2,5),F(3,10),F(7,10)))

    def test_only_baseline_is_componentwise_nonworse(self):
        a0,b0,_=margins("0.90","0.20","0.80","0.20")
        for D in (F(21,100),F(3,10),F(55,100),F(60,100),F(61,100),F(80,100),F(90,100)):
            a,b,_=from_D(F(9,10),F(1,5),D)
            if no_worse_than_baseline(a,b,a0,b0):
                self.assertEqual((a,b,D),(a0,b0,F(3,5)))

    def test_max_min_violates_no_tradeoff_rule(self):
        D,a,b=max_min_point("0.90","0.20")
        self.assertEqual((D,a,b),(F(11,20),F(7,20),F(7,20)))
        self.assertLess(a,F(2,5))
        self.assertGreater(b,F(3,10))

    def test_error_models_are_not_mixed(self):
        self.assertEqual(symmetric_error_limit_M_S(F(2,5),F(3,10)),F(3,20))
        self.assertEqual(symmetric_error_limit_all_four(F(2,5),F(3,10)),F(1,10))

if __name__ == "__main__":
    unittest.main()
