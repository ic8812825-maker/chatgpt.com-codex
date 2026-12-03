import unittest
from fractions import Fraction as F

from verification.plan042_normative_ledger_consistency import (
    ledger, positivity_condition, verify,
)


class NormativeLedgerConsistencyTests(unittest.TestCase):
    def test_exact_independent_ledger_suite(self):
        self.assertGreater(verify(), 0)

    def test_open_realized_stage_are_separate(self):
        L, R, M, S, A, K = map(F, ("9/10", "1/5", "7/10", "1/10", "7/3", "11/5"))
        legs, opened, realized, stage = ledger(L, R, M, S, A, K, 1, F(0))
        self.assertEqual(opened, sum(legs, F(0)))
        self.assertEqual(realized, -R*K*A)
        self.assertEqual(stage, opened + realized)
        self.assertNotEqual(opened, stage)

    def test_independent_R_S_criterion_boundaries(self):
        self.assertTrue(positivity_condition(F(9,10), F(1,5), F(3,10), F(1,10)))  # alpha=0
        self.assertTrue(positivity_condition(F(9,10), F(1,5), F(1), F(1,5)))      # beta=0
        self.assertFalse(positivity_condition(F(9,10), F(1,5), F(1,5), F(1,10))) # alpha<0
        self.assertFalse(positivity_condition(F(9,10), F(1,5), F(11,10), F(1,5)))# beta<0
        self.assertFalse(positivity_condition(F(1,5), F(1,5), F(2,5), F(1,5)))   # gamma=0

    def test_return_domain_excludes_T4_but_continuation_includes_zero(self):
        A, K = F(7,3), F(11,5)
        with self.assertRaises(ValueError):
            ledger(F(9,10),F(1,5),F(7,10),F(1,10),A,K,1,A)
        for variant in (2,4):
            self.assertEqual(ledger(F(9,10),F(1,5),F(7,10),F(1,10),A,K,variant,0)[3],
                             (F(9,10)-F(1,5))*K*A)


if __name__ == "__main__":
    unittest.main()
