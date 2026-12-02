import unittest
from decimal import Decimal as D
from verification.plan030_cost_feasibility import (
    evaluate, verify_examples, verify_structural_impossibility,
    verify_boundaries, verify_allocation_caps,
)


class Plan030CostFeasibilityTests(unittest.TestCase):
    def test_reference_examples(self):
        self.assertEqual(verify_examples(), 2)

    def test_structurally_losing_leg_cannot_be_protected(self):
        self.assertEqual(verify_structural_impossibility(), 4)

    def test_t2_and_t3_boundaries(self):
        self.assertEqual(verify_boundaries(), 4)

    def test_allocation_changes_leg_net_not_aggregate(self):
        self.assertEqual(verify_allocation_caps(), 3)

    def test_aggregate_and_protected_conditions_are_separate(self):
        result = evaluate(100, 2, 3, 100, (1, 0, 0), 0, (0, 0, 0),
                          protected=(3,))
        self.assertTrue(result["aggregate_ok"])
        self.assertFalse(result["protected_ok"])
        self.assertEqual(result["net_open"], D(139))

    def test_invalid_share_sum_rejected(self):
        with self.assertRaises(ValueError):
            evaluate(100, 2, 1, 50, (0, 0, 0), 10,
                     (D("0.2"), D("0.2"), D("0.2")))


if __ (name__ == "__main__"):
    unittest.main()
