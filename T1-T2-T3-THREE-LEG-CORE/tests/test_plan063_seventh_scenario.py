import unittest
from fractions import Fraction as F

from verification.plan063_seventh_scenario import (
    seventh_scenario,
    t6_transition,
    verify,
)


class SeventhScenarioTests(unittest.TestCase):
    def test_exact_fraction_regression_suite(self):
        self.assertGreater(verify(), 0)

    def test_all_four_directions_are_strictly_profitable(self):
        A, K = F(7, 3), F(11, 5)
        for branch in (1, 3):
            for ratio in (F(0), F(1, 2), F(1)):
                *_, opened, stage = seventh_scenario(A, K, branch, A * ratio)
                self.assertGreaterEqual(opened, F(3, 5) * K * A)
                self.assertGreater(stage, 0)
        for branch in (2, 4):
            for ratio in (F(0), F(1), F(100)):
                *_, opened, stage = seventh_scenario(A, K, branch, A * ratio)
                self.assertGreaterEqual(opened, F(4, 5) * K * A)
                self.assertGreater(stage, 0)

    def test_return_minimum_is_reached_at_t6(self):
        A, K = F(13, 7), F(5, 3)
        for branch in (1, 3):
            *_, opened, stage = seventh_scenario(A, K, branch, A)
            self.assertEqual(opened, F(3, 5) * K * A)
            self.assertEqual(stage, F(3, 5) * K * A)

    def test_continuation_minimum_is_at_t5(self):
        A, K = F(5, 2), F(7, 3)
        for branch in (2, 4):
            *_, opened, stage = seventh_scenario(A, K, branch, 0)
            self.assertEqual(opened, F(4, 5) * K * A)
            self.assertEqual(stage, F(4, 5) * K * A)

    def test_mirror_symmetry(self):
        A, K = F(17, 5), F(9, 7)
        for x in (F(0), A / 3, A / 2, A):
            self.assertEqual(
                seventh_scenario(A, K, 1, x),
                seventh_scenario(A, K, 3, x),
            )
        for y in (F(0), A / 3, A, 100 * A):
            self.assertEqual(
                seventh_scenario(A, K, 2, y),
                seventh_scenario(A, K, 4, y),
            )

    def test_t6_close_is_continuous_and_not_double_counted(self):
        A, K = F(13, 7), F(5, 3)
        before, after, realized, stage_before, stage_after = t6_transition(A, K)
        self.assertEqual(before, F(3, 5) * K * A)
        self.assertEqual(after, F(4, 5) * K * A)
        self.assertEqual(realized, -F(1, 5) * K * A)
        self.assertEqual(stage_before, stage_after)
        self.assertEqual(stage_after, F(3, 5) * K * A)

    def test_return_distance_cannot_cross_t6(self):
        with self.assertRaises(ValueError):
            seventh_scenario(F(1), F(1), 1, F(1001, 1000))
        with self.assertRaises(ValueError):
            seventh_scenario(F(1), F(1), 3, F(2))

    def test_bad_inputs_are_rejected(self):
        for args in ((0, 1, 1, 0), (1, 0, 1, 0), (1, 1, 0, 0)):
            with self.assertRaises(ValueError):
                seventh_scenario(*args)


if __name__ == "__main__":
    unittest.main()
