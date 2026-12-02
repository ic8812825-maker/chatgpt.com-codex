import unittest
from decimal import Decimal as D

from verification.plan023_per_leg_four_scenarios import (
    evaluate, run_grid, verify_control_points
)


class Plan023PerLegFourScenarioTests(unittest.TestCase):
    def test_t2_all_scenarios(self):
        for scenario in range(1, 5):
            r = evaluate(scenario, D(500), D(2), D(0))
            self.assertEqual(tuple(x.pnl for x in r.legs), (D(1000), D(0), D(0)))
            self.assertEqual((r.profit, r.loss, r.net), (D(1000), D(0), D(1000)))

    def test_return_endpoint_both_branches(self):
        for scenario in (1, 3):
            r = evaluate(scenario, D(500), D(2), D(500))
            self.assertEqual(tuple(x.pnl for x in r.legs), (D(0), D(-200), D(900)))
            self.assertEqual((r.profit, r.loss, r.net), (D(900), D(200), D(700)))

    def test_continuation_both_branches(self):
        for scenario in (2, 4):
            r = evaluate(scenario, D(500), D(2), D(100))
            self.assertEqual(tuple(x.pnl for x in r.legs), (D(1200), D(40), D(-180)))
            self.assertEqual((r.profit, r.loss, r.net), (D(1240), D(180), D(1060)))

    def test_mirror_symmetry_all_modes(self):
        for distance in (D(0), D(25), D(250), D(500)):
            a, b = evaluate(1, D(500), D(2), distance), evaluate(3, D(500), D(2), distance)
            self.assertEqual(tuple(x.pnl for x in a.legs), tuple(x.pnl for x in b.legs))
        for distance in (D(0), D(1), D(100), D(2500)):
            a, b = evaluate(2, D(500), D(2), distance), evaluate(4, D(500), D(2), distance)
            self.assertEqual(tuple(x.pnl for x in a.legs), tuple(x.pnl for x in b.legs))

    def test_return_sign_boundary(self):
        before = evaluate(1, D(100), D(3), D("99.99"))
        at = evaluate(1, D(100), D(3), D(100))
        self.assertGreater(before.legs[0].pnl, 0)
        self.assertEqual(at.legs[0].pnl, 0)
        self.assertLess(at.legs[1].pnl, 0)
        self.assertGreater(at.legs[2].pnl, 0)

    def test_continuation_signs(self):
        r = evaluate(4, D(100), D(3), D(10000))
        self.assertGreater(r.legs[0].pnl, 0)
        self.assertGreater(r.legs[1].pnl, 0)
        self.assertLess(r.legs[2].pnl, 0)

    def test_net_identity_and_grid(self):
        self.assertEqual(run_grid(), 440)
        self.assertEqual(verify_control_points(), 5)

    def test_invalid_inputs(self):
        for args in ((0, D(1), D(1), D(0)),
                     (5, D(1), D(1), D(0)),
                     (1, D(0), D(1), D(0)),
                     (1, D(1), D(0), D(0)),
                     (1, D(1), D(1), D(-1)),
                     (1, D(1), D(1), D(2))):
            with self.assertRaises(ValueError):
                evaluate(*args)


if __name__ == "__main__":
    unittest.main()
