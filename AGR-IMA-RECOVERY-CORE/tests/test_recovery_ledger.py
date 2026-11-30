from decimal import Decimal as Dec
import unittest

from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "research_core"))
from recovery_ledger import LedgerEvent, RecoveryLedger  # noqa: E402


def event(event_id, kind, amount, source, currency="USD"):
    return LedgerEvent(event_id, kind, Dec(amount), currency, "2026-11-30T00:00:00Z", source)


class RecoveryLedgerTests(unittest.TestCase):
    def setUp(self):
        self.ledger = RecoveryLedger("USD")

    def test_seed_pnl_cost_conservation(self):
        self.ledger.apply(event("seed-1", "SEED", "1000", "RECOVERY_EXTERNAL_SEED"))
        self.ledger.apply(event("pnl-1", "REALIZED_PNL", "125", "RECOVERY_OPERATION"))
        self.ledger.apply(event("cost-1", "COST", "25", "RECOVERY_OPERATION"))
        s = self.ledger.snapshot()
        self.assertEqual(s.recovery_seed, Dec("1000"))
        self.assertEqual(s.recovery_capital, Dec("1100"))
        self.assertEqual(s.cash_balance, Dec("1100"))

    def test_loss_reduces_recovery_capital(self):
        self.ledger.apply(event("seed", "SEED", "500", "RECOVERY_EXTERNAL_SEED"))
        self.ledger.apply(event("loss", "REALIZED_PNL", "-80", "RECOVERY_OPERATION"))
        self.assertEqual(self.ledger.snapshot().recovery_capital, Dec("420"))

    def test_external_flows_do_not_increase_recovery_capital(self):
        self.ledger.apply(event("seed", "SEED", "500", "RECOVERY_EXTERNAL_SEED"))
        self.ledger.apply(event("deposit", "EXTERNAL_DEPOSIT", "300", "EXTERNAL_NON_RECOVERY"))
        self.ledger.apply(event("withdrawal", "EXTERNAL_WITHDRAWAL", "50", "EXTERNAL_NON_RECOVERY"))
        s = self.ledger.snapshot()
        self.assertEqual(s.cash_balance, Dec("750"))
        self.assertEqual(s.external_net_flows, Dec("250"))
        self.assertEqual(s.recovery_capital, Dec("500"))

    def test_forbidden_initial_winning_proceeds_rejected(self):
        with self.assertRaises(ValueError):
            self.ledger.apply(event("bad", "SEED", "100", "INITIAL_WIN_PROCEEDS"))
        self.assertEqual(self.ledger.event_count, 0)

    def test_duplicate_delivery_is_idempotent(self):
        e = event("seed", "SEED", "100", "RECOVERY_EXTERNAL_SEED")
        self.assertTrue(self.ledger.apply(e))
        self.assertFalse(self.ledger.apply(e))
        self.assertEqual(self.ledger.event_count, 1)
        self.assertEqual(self.ledger.snapshot().recovery_capital, Dec("100"))

    def test_event_id_collision_rejected(self):
        self.ledger.apply(event("same", "SEED", "100", "RECOVERY_EXTERNAL_SEED"))
        with self.assertRaises(ValueError):
            self.ledger.apply(event("same", "SEED", "200", "RECOVERY_EXTERNAL_SEED"))

    def test_commitments_reduce_available_value_not_cash(self):
        self.ledger.apply(event("seed", "SEED", "1000", "RECOVERY_EXTERNAL_SEED"))
        self.ledger.apply(event("lock", "COMMITMENT_ADD", "150", "RECOVERY_COMMITMENT"))
        s = self.ledger.snapshot(Dec("-20"))
        self.assertEqual(s.cash_balance, Dec("1000"))
        self.assertEqual(s.available_recovery_value, Dec("830"))

    def test_commitment_release_cannot_exceed_lock(self):
        self.ledger.apply(event("lock", "COMMITMENT_ADD", "100", "RECOVERY_COMMITMENT"))
        with self.assertRaises(ValueError):
            self.ledger.apply(event("release", "COMMITMENT_RELEASE", "101", "RECOVERY_COMMITMENT"))

    def test_seed_must_precede_recovery_operation(self):
        self.ledger.apply(event("pnl", "REALIZED_PNL", "1", "RECOVERY_OPERATION"))
        with self.assertRaises(ValueError):
            self.ledger.apply(event("late-seed", "SEED", "100", "RECOVERY_EXTERNAL_SEED"))

    def test_currency_and_numeric_types_are_validated(self):
        with self.assertRaises(ValueError):
            self.ledger.apply(event("eur", "SEED", "10", "RECOVERY_EXTERNAL_SEED", "EUR"))
        bad = LedgerEvent("float", "SEED", 10.0, "USD", "2026-11-30T00:00:00Z", "RECOVERY_EXTERNAL_SEED")
        with self.assertRaises(TypeError):
            self.ledger.apply(bad)

    def test_seed_and_cost_must_be_positive(self):
        with self.assertRaises(ValueError):
            self.ledger.apply(event("zero", "SEED", "0", "RECOVERY_EXTERNAL_SEED"))
        with self.assertRaises(ValueError):
            self.ledger.apply(event("negative-cost", "COST", "-1", "RECOVERY_OPERATION"))

    def test_non_finite_amounts_are_rejected(self):
        bad = LedgerEvent("nan", "SEED", Dec("NaN"), "USD", "2026-11-30T00:00:00Z", "RECOVERY_EXTERNAL_SEED")
        with self.assertRaises(ValueError):
            self.ledger.apply(bad)
        with self.assertRaises(ValueError):
            self.ledger.snapshot(Dec("Infinity"))

    def test_conservation_failure_does_not_partially_apply_event(self):
        # With the default Decimal precision, adding 1 to 1e28 rounds away.
        # The later loss exposes a cash-vs-ledger mismatch; rejection must be atomic.
        self.ledger.apply(event("large-seed", "SEED", "1e28", "RECOVERY_EXTERNAL_SEED"))
        self.ledger.apply(event("small-external", "EXTERNAL_DEPOSIT", "1", "EXTERNAL_NON_RECOVERY"))
        before = self.ledger.snapshot()
        before_count = self.ledger.event_count

        with self.assertRaises(AssertionError):
            self.ledger.apply(event("precision-loss", "REALIZED_PNL", "-1e28", "RECOVERY_OPERATION"))

        self.assertEqual(self.ledger.snapshot(), before)
        self.assertEqual(self.ledger.event_count, before_count)

    def test_independent_conservation_oracle_on_mixed_event_stream(self):
        events = [
            event("s", "SEED", "700", "RECOVERY_EXTERNAL_SEED"),
            event("p1", "REALIZED_PNL", "120", "RECOVERY_OPERATION"),
            event("p2", "REALIZED_PNL", "-35", "RECOVERY_OPERATION"),
            event("c", "COST", "20", "RECOVERY_OPERATION"),
            event("d", "EXTERNAL_DEPOSIT", "50", "EXTERNAL_NON_RECOVERY"),
            event("w", "EXTERNAL_WITHDRAWAL", "15", "EXTERNAL_NON_RECOVERY"),
            event("q1", "COMMITMENT_ADD", "100", "RECOVERY_COMMITMENT"),
            event("q2", "COMMITMENT_RELEASE", "30", "RECOVERY_COMMITMENT"),
        ]
        for item in events:
            self.ledger.apply(item)

        # Independent fold: deliberately does not call ledger.recovery_capital
        # or ledger.assert_conservation.
        seed = sum((e.amount for e in events if e.kind == "SEED"), Dec("0"))
        pnl = sum((e.amount for e in events if e.kind == "REALIZED_PNL"), Dec("0"))
        costs = sum((e.amount for e in events if e.kind == "COST"), Dec("0"))
        external = sum((e.amount if e.kind == "EXTERNAL_DEPOSIT" else -e.amount
                        for e in events if e.kind in ("EXTERNAL_DEPOSIT", "EXTERNAL_WITHDRAWAL")), Dec("0"))
        commitments = sum((e.amount if e.kind == "COMMITMENT_ADD" else -e.amount
                           for e in events if e.kind in ("COMMITMENT_ADD", "COMMITMENT_RELEASE")), Dec("0"))
        expected_recovery = seed + pnl - costs
        expected_cash = expected_recovery + external
        snapshot = self.ledger.snapshot(Dec("-5"))
        self.assertEqual(snapshot.recovery_capital, expected_recovery)
        self.assertEqual(snapshot.external_net_flows, external)
        self.assertEqual(snapshot.cash_balance, expected_cash)
        self.assertEqual(snapshot.commitments, commitments)
        self.assertEqual(snapshot.available_recovery_value, expected_recovery - Dec("5") - commitments)


if __name__ == "__main__":
    unittest.main()
