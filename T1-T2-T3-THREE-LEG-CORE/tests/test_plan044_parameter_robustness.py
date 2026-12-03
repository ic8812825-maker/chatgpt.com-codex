import unittest
from fractions import Fraction as F
from verification.plan044_parameter_robustness import (
    coefficients, interval_worst, absolute_box, relative_box,
    critical_values, equal_absolute_epsilon_limit, monetary_floor, verify
)

class TestPLAN044(unittest.TestCase):
    def test_exact_suite(self):
        self.assertGreater(verify(),0)

    def test_baseline_margins(self):
        a,b,g=coefficients("0.90","0.20","0.80","0.20")
        self.assertEqual((a,b,g),(F(2,5),F(3,10),F(7,10)))

    def test_critical_hyperplanes(self):
        c=critical_values("0.90","0.20","0.80","0.20")
        self.assertEqual(c["alpha_zero"]["M"],F(2,5))
        self.assertEqual(c["beta_zero"]["M"],F(11,10))
        self.assertEqual(c["gamma_zero"]["L"],F(1,5))

    def test_closed_interval_worst_corner(self):
        r=interval_worst(("0.89","0.91"),("0.19","0.21"),
                         ("0.79","0.81"),("0.19","0.21"))
        self.assertEqual(r["alpha_min"],F(37,100))
        self.assertEqual(r["beta_min"],F(27,100))
        self.assertEqual(r["gamma_min"],F(68,100))

    def test_equal_absolute_uncertainty_limit(self):
        e,_=equal_absolute_epsilon_limit("0.90","0.20","0.80","0.20")
        self.assertEqual(e,F(1,10))
        ok=absolute_box("0.90","0.20","0.80","0.20",e,e,e,e)
        self.assertTrue(ok["uniform_positive_floor"])
        self.assertEqual(ok["beta_min"],0)

    def test_relative_box(self):
        r=relative_box("0.90","0.20","0.80","0.20",F(1,20),F(1,20),F(1,20),F(1,20))
        self.assertEqual(r["alpha_min"],F(19,20)*F(4,5)-F(21,20)*F(1,5)-F(21,20)*F(1,5))

    def test_money_floor_requires_positive_A_K(self):
        self.assertEqual(monetary_floor(F(1,10),2,3),F(3,5))
        with self.assertRaises(ValueError):
            monetary_floor(F(1,10),0,3)

if __name__=="__main__":
    unittest.main()
