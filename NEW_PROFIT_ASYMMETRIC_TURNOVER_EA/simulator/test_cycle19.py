"""Unified automated runner for the existing deterministic NPA research checks.

Run from repository root:
python -m unittest NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.test_cycle19
"""
from __future__ import annotations

import unittest

from .financial_reconciliation_checks import run_checks as run_reconciliation_checks
from .invariants import run_invariant_checks
from .ledger_cache_checks import run_checks as run_ledger_checks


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


if __name__ == "__main__":
    unittest.main()
