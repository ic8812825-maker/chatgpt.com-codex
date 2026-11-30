from decimal import Decimal as Dec
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "research_core"))
from transition_protocol import ExecutionEvent, Leg, TransitionProtocol  # noqa: E402


def leg(leg_id, side, volume):
    return Leg(leg_id, "SYNTHETIC", side, Dec(volume))


def event(event_id, leg_id, action, status, volume):
    return ExecutionEvent(event_id, leg_id, action, status, Dec(volume))


class TransitionProtocolTests(unittest.TestCase):
    def setUp(self):
        self.old = (leg("old-buy", "BUY", "1.0"), leg("old-sell", "SELL", "1.0"))
        self.new = (leg("new-buy", "BUY", "0.9"), leg("new-sell", "SELL", "0.2"))
        self.protocol = TransitionProtocol(self.old, self.new)

    def test_baseline_requires_close_reconciliation_before_open(self):
        self.protocol.begin()
        accepted = self.protocol.apply(event("open-early", "new-buy", "OPEN", "FILLED", "0.9"))
        self.assertFalse(accepted)
        self.assertEqual(self.protocol.phase, "SAFE_HALT")

    def test_complete_close_then_open_sequence(self):
        self.protocol.begin()
        self.assertTrue(self.protocol.apply(event("c1", "old-buy", "CLOSE", "FILLED", "1.0")))
        self.assertEqual(self.protocol.phase, "CLOSING_OLD")
        self.assertTrue(self.protocol.apply(event("c2", "old-sell", "CLOSE", "FILLED", "1.0")))
        self.assertEqual(self.protocol.phase, "OLD_BOOK_RECONCILED")
        self.assertTrue(self.protocol.apply(event("o1", "new-buy", "OPEN", "FILLED", "0.9")))
        self.assertEqual(self.protocol.phase, "OPENING_NEW")
        self.assertTrue(self.protocol.apply(event("o2", "new-sell", "OPEN", "FILLED", "0.2")))
        self.assertEqual(self.protocol.phase, "COMPLETE")
        self.protocol.assert_invariants()

    def test_partial_close_keeps_transition_in_closing_phase(self):
        self.protocol.begin()
        self.protocol.apply(event("c1", "old-buy", "CLOSE", "PARTIAL", "0.4"))
        self.assertEqual(self.protocol.phase, "CLOSING_OLD")
        self.assertEqual(self.protocol.open_position_count, 2)

    def test_open_rejected_after_old_book_closed_fails_safe(self):
        self.protocol.begin()
        self.protocol.apply(event("c1", "old-buy", "CLOSE", "FILLED", "1.0"))
        self.protocol.apply(event("c2", "old-sell", "CLOSE", "FILLED", "1.0"))
        self.assertFalse(self.protocol.apply(event("o1", "new-buy", "OPEN", "REJECTED", "0.9")))
        self.assertEqual(self.protocol.phase, "SAFE_HALT")

    def test_unknown_execution_status_fails_safe(self):
        self.protocol.begin()
        self.assertFalse(self.protocol.apply(event("u1", "old-buy", "CLOSE", "UNKNOWN", "1.0")))
        self.assertEqual(self.protocol.phase, "SAFE_HALT")

    def test_duplicate_execution_event_is_idempotent(self):
        self.protocol.begin()
        e = event("c1", "old-buy", "CLOSE", "FILLED", "1.0")
        self.assertTrue(self.protocol.apply(e))
        self.assertFalse(self.protocol.apply(e))
        self.assertEqual(self.protocol.remaining_old["old-buy"], Dec("0"))

    def test_final_close_event_replay_after_reconciliation_is_idempotent(self):
        self.protocol.begin()
        self.protocol.apply(event("c1", "old-buy", "CLOSE", "FILLED", "1.0"))
        final_close = event("c2", "old-sell", "CLOSE", "FILLED", "1.0")
        self.assertTrue(self.protocol.apply(final_close))
        self.assertEqual(self.protocol.phase, "OLD_BOOK_RECONCILED")
        self.assertFalse(self.protocol.apply(final_close))
        self.assertEqual(self.protocol.phase, "OLD_BOOK_RECONCILED")
        self.assertEqual(self.protocol.remaining_old["old-sell"], Dec("0"))

    def test_final_open_event_replay_after_complete_is_idempotent(self):
        self.protocol.begin()
        self.protocol.apply(event("c1", "old-buy", "CLOSE", "FILLED", "1.0"))
        self.protocol.apply(event("c2", "old-sell", "CLOSE", "FILLED", "1.0"))
        self.protocol.apply(event("o1", "new-buy", "OPEN", "FILLED", "0.9"))
        final_open = event("o2", "new-sell", "OPEN", "FILLED", "0.2")
        self.assertTrue(self.protocol.apply(final_open))
        self.assertEqual(self.protocol.phase, "COMPLETE")
        self.assertFalse(self.protocol.apply(final_open))
        self.assertEqual(self.protocol.phase, "COMPLETE")
        self.assertEqual(self.protocol.filled_new["new-sell"], Dec("0.2"))

    def test_event_id_collision_fails_safe(self):
        self.protocol.begin()
        self.protocol.apply(event("same", "old-buy", "CLOSE", "PARTIAL", "0.2"))
        self.assertFalse(self.protocol.apply(event("same", "old-buy", "CLOSE", "PARTIAL", "0.3")))
        self.assertEqual(self.protocol.phase, "SAFE_HALT")

    def test_event_id_collision_after_complete_fails_safe(self):
        self.protocol.begin()
        self.protocol.apply(event("c1", "old-buy", "CLOSE", "FILLED", "1.0"))
        self.protocol.apply(event("c2", "old-sell", "CLOSE", "FILLED", "1.0"))
        self.protocol.apply(event("o1", "new-buy", "OPEN", "FILLED", "0.9"))
        final_open = event("o2", "new-sell", "OPEN", "FILLED", "0.2")
        self.protocol.apply(final_open)
        collision = event("o2", "new-sell", "OPEN", "FILLED", "0.1")
        self.assertFalse(self.protocol.apply(collision))
        self.assertEqual(self.protocol.phase, "SAFE_HALT")

    def test_overfill_fails_safe(self):
        self.protocol.begin()
        self.assertFalse(self.protocol.apply(event("c1", "old-buy", "CLOSE", "PARTIAL", "1.1")))
        self.assertEqual(self.protocol.phase, "SAFE_HALT")

    def test_funding_source_must_be_recovery_capital(self):
        with self.assertRaises(ValueError):
            TransitionProtocol(self.old, self.new, funding_source="INITIAL_WIN_PROCEEDS")

    def test_position_limit_is_checked_for_old_and_target_books(self):
        six = tuple(leg(f"x{i}", "BUY", "0.1") for i in range(6))
        with self.assertRaises(ValueError):
            TransitionProtocol(six, self.new, max_positions=5)
        with self.assertRaises(ValueError):
            TransitionProtocol(self.old, six, max_positions=5)

    def test_invalid_decimal_volume_rejected(self):
        with self.assertRaises(ValueError):
            leg("nan", "BUY", "NaN")

    def test_fixed_system_limit_cannot_be_raised(self):
        with self.assertRaises(ValueError):
            TransitionProtocol(self.old, self.new, max_positions=6)

    def test_unknown_status_spelling_fails_safe(self):
        self.protocol.begin()
        bad = ExecutionEvent("bad-status", "old-buy", "CLOSE", "DONE", Dec("1.0"))
        self.assertFalse(self.protocol.apply(bad))
        self.assertEqual(self.protocol.phase, "SAFE_HALT")

    def test_unknown_action_fails_safe(self):
        self.protocol.begin()
        bad = ExecutionEvent("bad-action", "old-buy", "MODIFY", "FILLED", Dec("1.0"))
        self.assertFalse(self.protocol.apply(bad))
        self.assertEqual(self.protocol.phase, "SAFE_HALT")


if __name__ == "__main__":
    unittest.main()
