import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan059_pareto_stratification import (
    CRITERIA, DEFAULT_DOMAIN, _frontier, build_pareto_stratification,
    control_stratum, frontier_signature, verify,
)


class TestPLAN059ParetoStratification(unittest.TestCase):
    def test_control_open_stratum_exact_bounds_and_fronts(self):
        result = control_stratum()
        self.assertEqual(result["q_interval"], (F(1, 35), F(141, 4850)))
        self.assertEqual(result["p_interval"], (F(31, 33), F(16, 17)))
        self.assertEqual(
            tuple(result["frontier"][k]["branch_count"] for k in CRITERIA),
            (1, 1, 1, 1),
        )

    def test_normalized_front_is_constant_at_two_interior_points(self):
        cells = parameter_cells(*DEFAULT_DOMAIN)
        first = _frontier(F("0.0288"), F("0.9395"), cells)
        second = _frontier(F("0.02905"), F("0.941"), cells)
        self.assertEqual(
            frontier_signature(first, F("0.0288"), F("0.9395")),
            frontier_signature(second, F("0.02905"), F("0.941")),
        )

    def test_full_domain_exact_census(self):
        result = build_pareto_stratification()
        self.assertEqual(result["total_strata"], 3233)
        self.assertEqual(result["active_strata"], 3099)
        self.assertEqual(result["empty_strata"], 134)
        self.assertEqual(result["distinct_optimizer_signatures"], 226)
        self.assertEqual(result["distinct_frontier_signatures"], 314)
        self.assertEqual(
            result["distinct_fronts_by_criterion"],
            {"gross": 31, "net": 221, "ratio": 114, "joint": 283},
        )
        self.assertEqual(
            result["branch_count_histograms"],
            {
                "gross": {1: 3011, 2: 88},
                "net": {1: 2531, 2: 504, 3: 62, 4: 2},
                "ratio": {1: 2377, 2: 596, 3: 122, 4: 4},
                "joint": {1: 2571, 2: 482, 3: 44, 4: 2},
            },
        )

    def test_verifier(self):
        self.assertEqual(verify(), 17)


if __name__ == "__main__":
    unittest.main()
