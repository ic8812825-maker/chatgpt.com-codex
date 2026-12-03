import unittest
from fractions import Fraction as F

from verification.plan035_scenario5_four_paths import (
    evaluate, run_exact_grid, verify_oscillating_paths, verify_boundaries
)


class Plan035Scenario5FourPathsTests(unittest.TestCase):
    def test_all_four_variants_are_positive(self):
        A, K = F(500), F(2)
        for variant in (1, 3):
            for ratio in (F(0), F(1, 4), F(1, 2), F(3, 4), F(99, 100)):
                result = evaluate(variant, A, K, A * ratio)
                self.assertGreater(result[2], F(3, 5) * K * A)
                self.assertGreater(result[3], F(2, 5) * K * A)
        for variant in (2, 4):
            for multiple in (F(0), F(1, 100), F(1), F(5), F(1000)):
                result = evaluate(variant, A, K, A * multiple)
                self.assertGreaterEqual(result[2], F(9, 10) * K * A)
                self.assertGreaterEqual(result[3], F(7, 10) * K * A)

    def test_exact_mirror_pairs(self):
        A, K = F(137, 3), F(11, 7)
        for d in (F(0), F(1, 4) * A, F(99, 100) * A):
            self.assertEqual(evaluate(1, A, K, d), evaluate(3, A, K, d))
        for d in (F(0), F(1), F(10) * A):
            self.assertEqual(evaluate(2, A, K, d), evaluate(4, A, K, d))

    def test_t4_is_strictly_excluded(self):
        for variant in (1, 3):
            with self.assertRaises(ValueError):
                evaluate(variant, F(500), F(2), F(500))
            self.assertLess(F(99, 100), F(1))

    def test_t3_close_realized_is_separate_and_counted_once(self):
        legs, realized, opened, stage = evaluate(1, F(500), F(2), F(0))
        self.assertEqual(legs, (F(900), F(0), F(0)))
        self.assertEqual(realized, F(-200))
        self.assertEqual(opened, F(900))
        self.assertEqual(stage, F(700))

    def test_retracing_paths_are_history_independent(self):
        self.assertEqual(verify_oscillating_paths(), 24)

    def test_exact_parameter_grid(self):
        self.assertEqual(run_exact_grid(), 1120)

    def test_boundary_controls(self):
        self.assertEqual(verify_boundaries(), 6)

    def test_invalid_inputs(self):
        bad = (
            (0, 1, 1, 0),
            (5, 1, 1, 0),
            (1, 0, 1, 0),
            (1, 1, 0, 0),
            (1, 1, 1, -1),
            (1, 1, 1, 1),
            (3, 1, 1, 1),
        )
        for args in bad:
            with self.assertRaises(ValueError):
                evaluate(*args)


if __name__ == "__main__":
    unittest.main()
