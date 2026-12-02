import unittest
from decimal import Decimal as D
from verification.plan028_symbolic_cost_envelope import (
    return_net, continuation_net, verify_return_cost_thresholds,
    verify_continuation_cost_thresholds, verify_return_global_floor,
    verify_invalid_costs_and_domains,
)


class Plan028SymbolicCostEnvelopeTests(unittest.TestCase):
    def test_return_thresholds(self):
        self.assertEqual(verify_return_cost_thresholds(), 15)

    def test_continuation_thresholds(self):
        self.assertEqual(verify_continuation_cost_thresholds(), 15)

    def test_return_minimum_headroom(self):
        self.assertEqual(verify_return_global_floor(), 15)

    def test_invalid_inputs(self):
        self.assertEqual(verify_invalid_costs_and_domains(), 7)

    def test_t3_headroom_is_070_ka(self):
        gross, net = return_net(100, 2, 100, 140)
        self.assertEqual(gross, D(140))
        self.assertEqual(net, D(0))

    def test_same_cost_is_not_assumed_by_model(self):
        _, net_a = continuation_net(100, 1, 100, 50)
        _, net_b = continuation_net(100, 1, 100, 75)
        self.assertNotEqual(net_a, net_b)


if __name__ == "__main__":
    unittest.main()
