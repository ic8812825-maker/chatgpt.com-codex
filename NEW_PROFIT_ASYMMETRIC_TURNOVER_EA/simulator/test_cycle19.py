"""Unified automated runner for the existing deterministic NPA research checks.

Run from repository root:
python -m unittest NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.test_cycle19
"""
from __future__ import annotations

import unittest

from .financial_reconciliation_checks import run_checks as run_reconciliation_checks
from .invariants import run_invariant_checks
from .ledger_cache_checks import run_checks as run_ledger_checks
from .economic_generation_reference import EconomicGenerationRegistry, GenerationStatus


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


if __name__ == "__main__":
    unittest.main()
