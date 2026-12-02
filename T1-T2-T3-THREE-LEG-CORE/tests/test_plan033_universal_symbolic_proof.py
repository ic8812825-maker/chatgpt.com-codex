import unittest
from fractions import Fraction as F

from verification.plan033_universal_symbolic_proof import (
    evaluate, run_exact_grid, verify_boundaries
)


class Plan033UniversalSymbolicProofTests(unittest.TestCase):
    def test_all_four_scenarios_are_positive_on_their_domains(self):
        A, K, p1 = F(500), F(2), F(987654, 13)
        for scenario in (1, 3):
            for fraction in (F(0), F(1, 4), F(1, 2), F(3, 4), F(1)):
                result = evaluate(scenario, p1, A, K, A * fraction)
                self.assertGreater(result[1], 0)
                self.assertGreaterEqual(result[1], F(7, 10) * K * A)
        for scenario in (2, 4):
            for multiple in (F(0), F(1, 100), F(1), F(5), F(1000)):
                result = evaluate(scenario, p1, A, K, A * multiple)
                self.assertGreater(result[1], 0)
                self.assertGreaterEqual(result[1], K * A)

    def test_absolute_price_translation_invariance(self):
        A, K, B = F(137, 3), F(11, 7), F(19, 2)
        base = evaluate(1, F(0), A, K, B)
        shifted = evaluate(1, F(10**12), A, K, B)
        self.assertEqual(base, shifted)

    def test_up_down_mirror_identity(self):
        for distance in (F(0), F(1), F(250), F(500)):
            self.assertEqual(
                evaluate(1, F(17), F(500), F(2), distance),
                evaluate(3, F(17), F(500), F(2), distance),
            )
        for distance in (F(0), F(1), F(250), F(50000)):
            self.assertEqual(
                evaluate(2, F(-91), F(500), F(2), distance),
                evaluate(4, F(-91), F(500), F(2), distance),
            )

    def test_exact_grid(self):
        self.assertEqual(run_exact_grid(), 1320)

    def test_boundary_controls(self):
        self.assertEqual(verify_boundaries(), 3)

    def test_invalid_inputs(self):
        bad = (
            (0, 0, 1, 1, 0),
            (5, 0, 1, 1, 0),
            (1, 0, 0, 1, 0),
            (1, 0, 1, 0, 0),
            (1, 0, 1, 1, -1),
            (1, 0, 1, 1, 2),
        )
        for args in bad:
            with self.assertRaises(ValueError):
                evaluate(*args)


if __name__ == "__main__":
    unittest.main()
