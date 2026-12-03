import unittest
from fractions import Fraction as F
from verification.plan043_adverse_trajectories import coeff,ledger,positive,uniform,witness,verify

class TestPLAN043(unittest.TestCase):
    def test_exact_suite(self):
        self.assertGreater(verify(),0)
    def test_alpha_zero_not_uniform(self):
        L,R,M,S,A,K=map(F,("9/10","1/5","3/10","1/10","7/3","11/5"))
        a,b,g=coeff(L,R,M,S)
        self.assertEqual(a,0)
        self.assertTrue(positive(L,R,M,S))
        self.assertFalse(uniform(L,R,M,S))
        d=F(1,1000000)
        val=ledger(L,R,M,S,A,K,1,A-d)[2]
        self.assertGreater(val,0)
        self.assertLess(val,F(1,1000))
    def test_constructive_negative_witnesses(self):
        for args in ((F(1,5),F(1,5),F(2,5),F(1,5)),
                     (F(9,10),F(1,5),F(6,5),F(1,5)),
                     (F(9,10),F(1,5),F(1,5),F(1,10))):
            v,q=witness(*args)
            self.assertLessEqual(ledger(*args,1,1,v,q)[2],0)
    def test_baseline_bound(self):
        L,R,M,S,A,K=map(F,("9/10","1/5","4/5","1/5","7/3","11/5"))
        a,b,g=coeff(L,R,M,S)
        self.assertEqual((a,b,g),(F(2,5),F(3,10),F(7,10)))
        self.assertEqual(a*K*A,F(2,5)*K*A)
        self.assertTrue(uniform(L,R,M,S))

if __name__=="__main__": unittest.main()
