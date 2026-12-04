import unittest
from fractions import Fraction

from verification.plan065_equal_main_lots_30_70 import pnl, verify


class Plan065EqualMainLots3070Tests(unittest.TestCase):
    def test_exact_grid_verifier(self):
        self.assertEqual(verify(), 3735)

    def test_lot_ratio_and_gross_volume(self):
        result = pnl(Fraction(2), Fraction(1), "return")
        self.assertEqual(result["small"], Fraction(4, 5))
        self.assertEqual(result["gross_volume"], Fraction(24, 5))

    def test_30_70_at_control_distance(self):
        lot = Fraction(3, 2)
        ret = pnl(lot, Fraction(1), "return")["total"]
        cont = pnl(lot, Fraction(1), "continuation")["total"]
        self.assertEqual(ret, Fraction(9, 10))
        self.assertEqual(cont, Fraction(21, 10))
        self.assertEqual(ret / (ret + cont), Fraction(3, 10))
        self.assertEqual(cont / (ret + cont), Fraction(7, 10))

    def test_intermediate_distance_is_not_30_70(self):
        lot = Fraction(1)
        ret = pnl(lot, Fraction(1, 2), "return")["total"]
        cont = pnl(lot, Fraction(1, 2), "continuation")["total"]
        self.assertEqual(ret, Fraction(4, 5))
        self.assertEqual(cont, Fraction(6, 5))
        self.assertEqual(ret / (ret + cont), Fraction(2, 5))

    def test_four_directions_are_mirrors(self):
        for branch in ("return", "continuation"):
            for t in (Fraction(0), Fraction(1, 2), Fraction(1)):
                direct = pnl(Fraction(5, 2), t, branch, False)
                mirror = pnl(Fraction(5, 2), t, branch, True)
                self.assertEqual(direct["legs"], mirror["legs"])
                self.assertEqual(direct["total"], mirror["total"])

    def test_return_is_positive_through_endpoint(self):
        lot = Fraction(5)
        for t in (Fraction(0), Fraction(1, 4), Fraction(1, 2),
                  Fraction(3, 4), Fraction(1)):
            self.assertGreaterEqual(pnl(lot, t, "return")["total"],
                                    Fraction(3, 5) * lot)

    def test_continuation_increases(self):
        lot = Fraction(2)
        values = [pnl(lot, t, "continuation")["total"]
                  for t in (Fraction(0), Fraction(1, 2), Fraction(1), Fraction(2))]
        self.assertEqual(values, sorted(values))
        self.assertEqual(values[-1], Fraction(18, 5))

    def test_equal_main_lots(self):
        for cents in range(100, 501, 5):
            lot = Fraction(cents, 100)
            result = pnl(lot, Fraction(1), "return")
            self.assertEqual(result["old_main"], result["new_main"])
            self.assertEqual(result["old_main"], lot)

    def test_discrete_small_lot_grid(self):
        for cents in range(100, 501, 5):
            lot = Fraction(cents, 100)
            small = Fraction(2, 5) * lot
            self.assertEqual((small * 100).denominator, 1)

    def test_rejects_invalid_inputs(self):
        with self.assertRaises(ValueError):
            pnl(Fraction(0), Fraction(1), "return")
        with self.assertRaises(ValueError):
            pnl(Fraction(1), Fraction(-1), "return")
        with self.assertRaises(ValueError):
            pnl(Fraction(1), Fraction(1), "unknown")


if __name__ == "__main__":
    unittest.main()
