"""Unified automated runner for the existing deterministic NPA research checks.

Run from repository root:
python -m unittest NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.test_cycle19
"""
from __future__ import annotations

import unittest

from .financial_reconciliation_checks import run_checks as run_reconciliation_checks
from .invariants import run_invariant_checks
from .ledger_cache_checks import run_checks as run_ledger_checks
from .financial_layers_reference import (\n    CashFlow, FinancialLayers, aggregate_unique_cash_flows,\n    assert_no_double_count, assert_partial_close_conservation,\n)\nfrom .economic_generation_reference import (
    EconomicGenerationRegistry, GenerationStatus, PositionProjection, aggregate_positions,
)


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

    def test_realized_floating_and_liquidation_layers_are_separate(self) -> None:
        layers = FinancialLayers(
            realized_profit=120.0, realized_commission=-7.0,
            realized_swap=-2.0, realized_fee=-1.0,
            floating_profit=35.0, floating_swap=-3.0,
            liquidation_execution_profit=31.0, future_swap=-0.5,
            estimated_close_commission=3.5,
        )
        assert_no_double_count(layers)
        self.assertAlmostEqual(layers.realized_net, 110.0)
        self.assertAlmostEqual(layers.open_mark_to_market_net, 142.0)
        self.assertAlmostEqual(layers.liquidation_net_estimate, 137.0)

    def test_deal_ticket_deduplication_prevents_duplicate_costs(self) -> None:
        deal = CashFlow(9001, 7001, profit=15.0, commission=-2.0, fee=-0.5)
        totals = aggregate_unique_cash_flows([deal, deal])
        self.assertEqual(totals, (15.0, -2.0, 0.0, -0.5, 12.5))
        with self.assertRaises(ValueError):
            aggregate_unique_cash_flows([deal, CashFlow(9001, 7001, profit=16.0)])

    def test_partial_close_conservation_across_volume_splits(self) -> None:
        total_volume = 1.37
        floating = 83.41
        accrued_swap = -6.73
        prior_realized = 41.20
        whole_close_commission = total_volume * 2.15
        for close_volume in (0.01, 0.13, 0.50, 0.91, 1.36, 1.37):
            ratio = close_volume / total_volume
            close_profit = floating * ratio
            residual_profit = floating - close_profit
            close_swap = accrued_swap * ratio
            residual_swap = accrued_swap - close_swap
            paid_commission = whole_close_commission * ratio
            residual_commission = whole_close_commission - paid_commission
            assert_partial_close_conservation(
                realized_before=prior_realized,
                floating_before=floating,
                accrued_swap_before=accrued_swap,
                close_profit=close_profit,
                close_swap_allocation=close_swap,
                close_commission_paid=paid_commission,
                residual_floating_profit=residual_profit,
                residual_swap=residual_swap,
                residual_close_commission_estimate=residual_commission,
                whole_close_commission_estimate=whole_close_commission,
            )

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
