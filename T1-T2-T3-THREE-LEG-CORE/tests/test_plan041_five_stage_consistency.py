import unittest
from verification.plan041_five_stage_consistency import verify

class FiveStageConsistencyTests(unittest.TestCase):
    def test_independent_exact_consistency_suite(self):
        self.assertGreater(verify(), 0)

    def test_general_R_S_positivity_criterion(self):
        from fractions import Fraction as F
        from verification.plan041_five_stage_consistency import general_positive_condition
        self.assertTrue(general_positive_condition(F(9,10), F(1,5), F(4,5), F(1,5)))
        self.assertTrue(general_positive_condition(F(1), F(2,5), F(3,5), F(1,5)))
        self.assertFalse(general_positive_condition(F(1), F(1), F(1,2), F(1,5)))

if __name__ == "__main__":
    unittest.main()
