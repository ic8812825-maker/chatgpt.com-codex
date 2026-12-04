import unittest
from fractions import Fraction as F

from verification.plan061_unified_five_scenarios import (
    first_four,
    fifth_stage,
    verify,
)


class UnifiedFiveScenarioTests(unittest.TestCase):
    def test_exact_fraction_regression_suite(self):
        self.assertGreater(verify(), 0)

    def test_all_four_initial_scenarios_are_positive(self):
        A, K = F(7, 3), F(11, 5)
        for scenario in (1, 3):
            for ratio in (F(0), F(1, 2), F(1)):
                self.assertGreaterEqual(
                    first_four(A, K, scenario, A * ratio),
                    F(7, 10) * K * A,
                )
        for scenario in (2, 4):
            for ratio in (F(0), F(1), F(100)):
                self.assertGreaterEqual(
                    first_four(A, K, scenario, A * ratio),
                    K * A,
                )

    def test_t3_transition_is_continuous_not_additive(self):
        A, K = F(13, 7), F(5, 3)
        for scenario, variant in ((1, 1), (1, 2), (3, 3), (3, 4)):
            before = first_four(A, K, scenario, A)
            opened, realized, after = fifth_stage(A, K, variant, F(0))
            self.assertEqual(before, F(7, 10) * K * A)
            self.assertEqual(opened + realized, before)
            self.assertNotEqual(before + after, after)

    def test_t4_is_excluded_on_return_branches(self):
        with self.assertRaises(ValueError):
            fifth_stage(F(1), F(1), 1, F(1))
        with self.assertRaises(ValueError):
            fifth_stage(F(1), F(1), 3, F(1))

    def test_strict_positive_global_infimum_bound(self):
        A, K = F(5), F(2)
        for variant in (1, 3):
            _, _, stage = fifth_stage(A, K, variant, F(99, 10))
            self.assertGreater(stage, F(2, 5) * K * A)
        for variant in (2, 4):
            _, _, stage = fifth_stage(A, K, variant, F(10000))
            self.assertGreaterEqual(stage, F(7, 10) * K * A)


if __name__ == "__main__":
    unittest.main()
