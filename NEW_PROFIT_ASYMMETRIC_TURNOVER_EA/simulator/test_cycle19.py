"""Unified automated runner for the existing deterministic NPA research checks.

Run from repository root:
python -m unittest NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.test_cycle19
"""
from __future__ import annotations

import unittest

from .financial_reconciliation_checks import run_checks as run_reconciliation_checks
from .invariants import run_invariant_checks
from .ledger_cache_checks import run_checks as run_ledger_checks
from .economic_generation_reference import (\n    EconomicGenerationRegistry, GenerationStatus, PositionProjection, aggregate_positions,\n)


class Cycle19InvariantTests(unittest.TestCase):
    def test_mathematical_invariants(self) -> None:
        results = run_invariant_checks()
        failures = [f"{r.name}: {r.detail}" for r in results if not r.passed]
        self.assertFalse(failures, "\n".join(failures))
        self.assertGreater(len(results), 0)

    def test_partial_close_reconciliation(self) -> None:
        results = run_reconciliation_checks()
        self.assertGreater(len(results), 0)

    def test_ledger_cache_reconciliation(self) -> None:
        results = run_ledger_checks()
        self.assertGreater(len(results), 0)

    def test_economic_generation_grouping_and_idempotency(self) -> None:
        registry = EconomicGenerationRegistry()
        first = registry.create(operation_id=1001)
        self.assertEqual(registry.create(operation_id=1001), first)
        registry.link_position(50001, first)
        registry.link_position(50002, first)
        self.assertEqual(registry.members(first), (50001, 50002))
        self.assertEqual(registry.resolve(50001), first)

        child = registry.create(operation_id=1002, parent_generation_id=first)
        self.assertNotEqual(child, first)
        with self.assertRaises(ValueError):
            registry.link_position(50001, child)
        with self.assertRaises(ValueError):
            registry.create(operation_id=1001, parent_generation_id=child)

    def test_economic_generation_status_transitions(self) -> None:
        registry = EconomicGenerationRegistry()
        generation = registry.create(operation_id=2001)
        registry.set_status(generation, GenerationStatus.ACTIVE)
        registry.set_status(generation, GenerationStatus.PARTIALLY_REDUCED)
        registry.set_status(generation, GenerationStatus.CLOSED)
        with self.assertRaises(ValueError):
            registry.set_status(generation, GenerationStatus.ACTIVE)

    def test_economic_generation_aggregation_reconciles(self) -> None:
        positions = [
            PositionProjection(101, "BUY", 0.30, 12.0, -4.0, -0.5, 1),
            PositionProjection(102, "SELL", 0.20, -3.0, 2.0, 0.0, 1),
            PositionProjection(103, "BUY", 0.10, 0.0, -1.0, -0.1, None),
        ]
        grouped, unassigned = aggregate_positions(positions)
        self.assertEqual(len(grouped), 1)
        self.assertEqual(grouped[1].position_ids, [101, 102])
        self.assertAlmostEqual(grouped[1].net_volume, 0.10)
        self.assertAlmostEqual(grouped[1].lifecycle_net, 6.5)
        self.assertEqual(unassigned.position_ids, [103])
        self.assertAlmostEqual(
            grouped[1].lifecycle_net + unassigned.lifecycle_net,
            sum(p.lifecycle_net for p in positions),
        )


if __name__ == "__main__":
    unittest.main()
