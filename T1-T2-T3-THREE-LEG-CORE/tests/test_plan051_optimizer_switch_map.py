import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import (
    critical_boundaries,
    optimizer_at,
    parameter_cells,
    verify,
)


class TestPLAN051OptimizerSwitchMap(unittest.TestCase):
    def setUp(self):
        self.cells = parameter_cells(
            "0.025", "0.031", "0.90", "0.96",
            "1.38", "2.82", "47",
        )

    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_exact_upper_corner_optimizer(self):
        result = optimizer_at("0.03", "0.95", self.cells)
        self.assertEqual(result["active"], [(40, 38)])
        self.assertEqual(result["gross_min"], [(40, 38)])
        self.assertEqual(result["net_max"], [(40, 38)])
        self.assertEqual(result["ratio_min"], [(40, 38)])

    def test_p_boundary_is_right_closed(self):
        self.assertEqual(optimizer_at("0.03", "0.95", self.cells)["active"], [(40, 38)])
        self.assertEqual(optimizer_at("0.03", "0.950001", self.cells)["active"], [])

    def test_q_cap_boundary_is_closed(self):
        self.assertEqual(optimizer_at("0.03", "0.95", self.cells)["active"], [(40, 38)])
        self.assertEqual(optimizer_at("0.030001", "0.95", self.cells)["active"], [])

    def test_open_left_p_boundary(self):
        cells = parameter_cells(
            "0.025", "0.031", "0.925", "0.95",
            "1.38", "2.82", "47",
        )
        result = optimizer_at("0.03", "0.925", cells)
        self.assertIn((40, 37), result["active"])
        self.assertNotIn((40, 38), result["active"])

    def test_critical_boundaries_are_exact_and_unique(self):
        boundaries = critical_boundaries(self.cells)
        self.assertEqual(boundaries["q"], sorted(set(boundaries["q"])))
        self.assertEqual(boundaries["p"], sorted(set(boundaries["p"])))
        self.assertTrue(all(isinstance(x, F) for x in boundaries["q"]))
        self.assertTrue(all(isinstance(x, F) for x in boundaries["p"]))

    def test_all_tied_optimizers_are_returned(self):
        tie_cells = [
            {"n": 10, "d": 1, "q_low": F("0.1"), "q_high": F("0.1"),
             "p_low": F("0.5"), "p_high": F("0.5"), "p_low_inclusive": True,
             "gross_coefficient": 12, "net_coefficient": 9, "gross_net": F(4, 3)},
            {"n": 11, "d": 1, "q_low": F("0.1"), "q_high": F("0.1"),
             "p_low": F("0.5"), "p_high": F("0.5"), "p_low_inclusive": True,
             "gross_coefficient": 12, "net_coefficient": 9, "gross_net": F(4, 3)},
        ]
        result = optimizer_at("0.1", "0.5", tie_cells)
        self.assertEqual(result["gross_min"], [(10, 1), (11, 1)])
        self.assertEqual(result["net_max"], [(10, 1), (11, 1)])
        self.assertEqual(result["ratio_min"], [(10, 1), (11, 1)])


if __name__ == "__main__":
    unittest.main()
