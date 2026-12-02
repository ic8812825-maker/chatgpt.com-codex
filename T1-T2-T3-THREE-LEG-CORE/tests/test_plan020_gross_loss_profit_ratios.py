import unittest
from decimal import Decimal as D
from verification.plan020_gross_loss_profit_ratios import direct_legs,forms,verify,run_grid
class Plan020Tests(unittest.TestCase):
    def test_return_endpoint(self):
        r=verify("UP",D(500),D(2),D(500),"return"); self.assertEqual((r.profit,r.loss,r.net),(D(900),D(200),D(700)))
        self.assertEqual(r.loss/r.profit,D(2)/D(9)); self.assertEqual(r.loss/r.net,D(2)/D(7))
    def test_return_origin(self):
        for b in ("UP","DOWN"):
            r=verify(b,D(100),D(3),D(0),"return"); self.assertEqual((r.profit,r.loss,r.net),(D(300),D(0),D(300)))
    def test_continue_origin(self):
        r=verify("DOWN",D(100),D(3),D(0),"continue"); self.assertEqual((r.profit,r.loss,r.net),(D(300),D(0),D(300)))
    def test_threshold(self):
        for b in ("UP","DOWN"):
            r=verify(b,D(300),D("2.4"),D(500),"continue"); self.assertEqual((r.profit,r.loss,r.net),(D(2160),D(1080),D(1080)))
    def test_strict_limits(self):
        for h in (D(1),D(100),D(10000)):
            r=verify("UP",D(50),D(2),h,"continue"); self.assertLess(r.loss/r.profit,D(3)/D(4)); self.assertLess(r.loss/r.net,D(3))
    def test_symmetry(self):
        for b in ("UP","DOWN"):
            for m,d in (("return",D(25)),("continue",D(75))):
                r=verify(b,D(100),D(2),d,m); self.assertEqual(r.net,r.profit-r.loss)
    def test_grid(self): self.assertEqual(run_grid(),440)
    def test_invalid(self):
        with self.assertRaises(ValueError): direct_legs("SIDE",D(1),D(1),D(0),"return")
        with self.assertRaises(ValueError): direct_legs("UP",D(1),D(1),D(2),"return")
        with self.assertRaises(ValueError): direct_legs("UP",D(1),D(1),D(0),"bad")
    def test_leg_sum_matches_forms(self):
        for b in ("UP","DOWN"):
            for m,d in (("return",D(30)),("continue",D(70))):
                x=direct_legs(b,D(100),D("1.7"),d,m); y=forms(D(100),D("1.7"),d,m)
                self.assertEqual((x.profit,x.loss,x.net),(y.profit,y.loss,y.net))
if __name__=="__main__": unittest.main()
