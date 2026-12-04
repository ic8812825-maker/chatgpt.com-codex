import unittest
from fractions import Fraction as F

from verification.plan058_optimizer_stratification import (
    DEFAULT_DOMAIN, axis_strata, build_optimizer_stratification,
    optimizer_signature, verify,
)
from verification.plan051_optimizer_switch_map import parameter_cells


class TestPLAN058OptimizerStratification(unittest.TestCase):
    def test_exact_axis_partition_includes_points_and_open_intervals(self):
        strata = axis_strata(
            [F("0.025"), F("0.027"), F("0.031")],
            F("0.025"), F("0.031"),
        )
        self.assertEqual(len(strata), 5)
        self.assertEqual(
            [x["kind"] for x in strata],
            ["point", "open", "point", "open", "point"],
        )
        self.assertEqual(strata[1]["sample"], F("0.026"))
        self.assertEqual(strata[-1]["sample"], F("0.031"))

    def test_full_domain_census(self):
        result = build_optimizer_stratification()
        self.assertEqual(result["cell_count"], 32)
        self.assertEqual(result["total_strata"], 3233)
        self.assertEqual(result["active_strata"], 3099)
        self.assertEqual(result["empty_strata"], 134)
        self.assertEqual(result["distinct_signatures"], 227)
        self.assertEqual(result["distinct_nonempty_signatures"], 226)

    def test_exact_optimizer_signature_at_control_point(self):
        cells = parameter_cells(*DEFAULT_DOMAIN)
        signature = optimizer_signature("0.029", "0.94", cells)
        self.assertEqual(signature[0], (
            (35, 33), (36, 34), (37, 35),
            (38, 36), (39, 37), (40, 38),
        ))
        self.assertEqual(signature[1], ((35, 33),))
        self.assertEqual(signature[2], (
            (35, 33), (36, 34), (37, 35),
            (38, 36), (39, 37), (40, 38),
        ))
        self.assertEqual(signature[3], ((35, 33),))

    def test_active_cell_histogram(self):
        result = build_optimizer_stratification()
        self.assertEqual(
            result["active_cell_histogram"],
            {0: 134, 1: 162, 2: 184, 3: 214, 4: 224,
             5: 196, 6: 330, 7: 668, 8: 771, 9: 350},
        )

    def test_verifier(self):
        self.assertEqual(verify(), 12)


if __name__ == "__main__":
    unittest.main()
