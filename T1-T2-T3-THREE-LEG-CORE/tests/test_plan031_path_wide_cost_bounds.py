import unittest
from decimal import Decimal as D
from verification.plan031_path_wide_cost_bounds import (
    evaluate_path_guarantees, verify_aggregate_boundaries,
    verify_leg_path_bounds, verify_joint_impossibility, verify_pointwise_gross,
)


class Plan031PathWideCostBoundsTests(unittest.TestCase):
    def test_aggregate_path_minima(self):
        self.assertEqual(verify_aggregate_boundaries(), 3)

    def test_protected_leg_bounds_on_each_path(self):
        self.assertEqual(verify_leg_path_bounds(), 6)

    def test_joint_four_scenario_leg_guarantee_requires_zero_costs(self):
        self.assertEqual(verify_joint_impossibility(), 5)

    def test_pointwise_gross_sums(self):
        self.assertEqual(verify_pointwise_gross(), 9)

    def test_exact_all_four_aggregate_headroom(self):
        result = evaluate_path_guarantees(100, 2, (140, 0, 0))
        self.assertEqual(result["return_aggregate_min"], D(0))
        self.assertTrue(result["all_four_aggregate_nonnegative"])
        self.assertFalse(result["all_four_aggregate_strictly_positive"])

    def test_negative_cost_rejected(self):
        with self.assertRaises(ValueError):
            evaluate_path_guarantees(100, 2, (0, -1, 0))


if __name__ == "__main__":
    unittest.main()
