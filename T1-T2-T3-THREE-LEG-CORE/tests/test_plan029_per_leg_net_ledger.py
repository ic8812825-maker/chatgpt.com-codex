import unittest
from decimal import Decimal as D
from verification.plan029_per_leg_net_ledger import (
    per_leg_ledger,
    verify_aggregate_independent_of_allocation,
    verify_t3_leg1_zero_and_aggregate_can_remain_positive,
    verify_leg_sign_constraints,
    verify_mirror_scenarios,
    verify_shared_allocation_and_validation,
)


class Plan029PerLegNetLedgerTests(unittest.TestCase):
    def test_aggregate_depends_on_total_not_allocation(self):
        self.assertEqual(verify_aggregate_independent_of_allocation(), 4)

    def test_t3_saved_leg_can_be_net_negative_while_book_positive(self):
        self.assertEqual(verify_t3_leg1_zero_and_aggregate_can_remain_positive(), 4)

    def test_leg_signs_for_return_and_continuation(self):
        self.assertEqual(verify_leg_sign_constraints(), 8)

    def test_scenarios_are_mirrored(self):
        self.assertEqual(verify_mirror_scenarios(), 8)

    def test_shared_cost_allocation_and_invalid_inputs(self):
        self.assertEqual(verify_shared_allocation_and_validation(), 9)

    def test_t3_exact_aggregate_headroom(self):
        result = per_leg_ledger(100, 2, 3, 100, (0, 0, 0))
        self.assertEqual(result["gross_open"], D(140))
        self.assertEqual(result["net_open"], D(140))
        self.assertEqual(result["gross_legs"], (D(0), D(-40), D(180)))

    def test_continuation_losing_leg_remains_leg3(self):
        result = per_leg_ledger(100, 2, 4, 50, (0, 0, 0))
        self.assertGreater(result["net_legs"][0], 0)
        self.assertGreater(result["net_legs"][1], 0)
        self.assertLess(result["net_legs"][2], 0)


if __name__ == "__main__":
    unittest.main()
