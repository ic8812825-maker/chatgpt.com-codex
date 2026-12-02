import unittest
from decimal import Decimal as D

from verification.plan015_open_three_leg_scenarios import (
    up_reversal, up_continuation, down_reversal, down_continuation,
)


class Plan015OpenThreeLegTests(unittest.TestCase):
    def test_scenario_1_returns_to_t1_with_positive_open_book(self):
        self.assertEqual(up_reversal(D("500"), D("500"), D("1"))[3], D("350.00"))

    def test_scenario_3_returns_to_t1_with_positive_open_book(self):
        self.assertEqual(down_reversal(D("500"), D("500"), D("1"))[3], D("350.00"))

    def test_scenario_2_is_upward_continuation_not_be_solution(self):
        self.assertEqual(up_continuation(D("500"), D("100"), D("1"))[3], D("530.00"))

    def test_scenario_4_is_downward_continuation_not_be_solution(self):
        self.assertEqual(down_continuation(D("500"), D("100"), D("1"))[3], D("530.00"))

    def test_original_surviving_leg_has_ka_at_t2(self):
        self.assertEqual(up_reversal(D("500"), D("0"), D("1"))[0], D("500"))
        self.assertEqual(down_reversal(D("500"), D("0"), D("1"))[0], D("500"))

    def test_closed_losing_leg_is_excluded_from_current_ledger(self):
        # T3: retained leg = 0; new BUY/SELL pair = -100 + 450 = +350.
        self.assertEqual(sum(up_reversal(D("500"), D("500"), D("1"))[:3]), D("350.00"))


if __name__ == "__main__":
    unittest.main()
