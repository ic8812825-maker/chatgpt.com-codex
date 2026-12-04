import unittest

from verification.plan060_pareto_components import (
    build_component_atlas, verify,
)


class TestPLAN060ParetoComponents(unittest.TestCase):
    def test_every_frontier_signature_is_one_connected_component(self):
        result = build_component_atlas()
        self.assertEqual(result["distinct_frontier_signatures"], 314)
        self.assertEqual(result["component_count"], 314)
        self.assertEqual(result["signatures_with_multiple_components"], 0)

    def test_component_size_census(self):
        result = build_component_atlas()
        self.assertEqual(result["largest_component_size"], 78)
        self.assertEqual(sum(
            size * count
            for size, count in result["component_size_histogram"].items()
        ), 3099)
        self.assertEqual(result["component_size_histogram"][6], 102)

    def test_verifier(self):
        self.assertEqual(verify(), 9)


if __name__ == "__main__":
    unittest.main()
