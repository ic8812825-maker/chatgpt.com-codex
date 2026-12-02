import unittest
from decimal import Decimal as D

from verification.plan024_comparative_geometry import (
    ret, cont, verify_equal_distance, verify_equal_loss,
    verify_only_t2_intersections, verify_equal_loss_closed_form, run_all
)


class Plan024ComparativeGeometryTests(unittest.TestCase):
    def test_equal_distance_deltas(self):
        x = D("0.5")
        pr, lr, nr = ret(x)
        pc, lc, nc = cont(x)
        self.assertEqual(pc - pr, D("0.65"))
        self.assertEqual(lc - lr, D("0.35"))
        self.assertEqual(nc - nr, D("0.30"))

    def test_equal_loss_mapping_and_delta(self):
        ell = D("0.2")
        t, h = D(5) * ell, D(10) * ell / D(9)
        pr, lr, nr = ret(t)
        pc, lc, nc = cont(h)
        self.assertLess(abs(lr - lc), D("1e-35"))
        self.assertLess(abs(pc - pr - D(11) * ell / D(6)), D("1e-35"))
        self.assertLess(abs(nc - nr - D(11) * ell / D(6)), D("1e-35"))

    def test_only_common_p_and_n_at_t2(self):
        self.assertEqual(ret(0), cont(0))
        self.assertEqual(ret(1), (D("0.9"), D("0.2"), D("0.7")))
        self.assertEqual(cont(0), (D(1), D(0), D(1)))
        with self.assertRaises(AssertionError):
            self.assertEqual(ret(D("0.5"))[2], cont(D("0.5"))[2])

    def test_invalid_domains(self):
        for bad in (D("-0.01"), D("1.01")):
            with self.assertRaises(ValueError):
                ret(bad)
        with self.assertRaises(ValueError):
            cont(D("-0.01"))

    def test_regression_grids(self):
        self.assertEqual(verify_equal_distance(), 24)
        self.assertEqual(verify_equal_loss(), 24)
        self.assertEqual(verify_only_t2_intersections(), 145)
        self.assertEqual(verify_equal_loss_closed_form(), 7)
        self.assertEqual(run_all(), 200)


if __name__ == "__main__":
    unittest.main()
