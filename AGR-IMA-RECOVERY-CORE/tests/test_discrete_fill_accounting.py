from decimal import Decimal as D, Inexact, localcontext
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "research_core"))
from discrete_fill_accounting import DiscreteFillAccountant, FillEvent  # noqa: E402


def ev(eid, action, side, volume, price, fx="1", commission="0", fees="0", swap="0"):
    return FillEvent(eid, action, side, D(volume), D(price), D(fx),
                     D(commission), D(fees), D(swap), "2026-11-30T00:00:00Z")


class DiscreteFillAccountingTests(unittest.TestCase):
    def setUp(self):
        self.book = DiscreteFillAccountant(D("100"))

    def test_buy_partial_closes_fifo_and_spread_is_in_fill_prices(self):
        self.book.apply(ev("o1", "OPEN", "BUY", "1", "101", commission="2"))
        self.book.apply(ev("o2", "OPEN", "BUY", "1", "103", commission="2"))
        self.book.apply(ev("c1", "CLOSE", "BUY", "0.5", "105", commission="1"))
        s = self.book.snapshot()
        self.assertEqual(s.realized_gross_account, D("200"))
        self.assertEqual(s.costs_account, D("5"))
        self.assertEqual(s.open_volume_buy, D("1.5"))
        self.assertEqual(s.matched_volume, D("0.5"))

    def test_sell_close_sign_and_fx_conversion(self):
        self.book.apply(ev("o", "OPEN", "SELL", "2", "100"))
        self.book.apply(ev("c", "CLOSE", "SELL", "1", "97", fx="0.9"))
        s = self.book.snapshot()
        self.assertEqual(s.realized_gross_account, D("270"))
        self.assertEqual(s.open_volume_sell, D("1"))

    def test_adverse_buy_close_is_negative(self):
        self.book.apply(ev("o", "OPEN", "BUY", "1", "100"))
        self.book.apply(ev("c", "CLOSE", "BUY", "1", "98"))
        self.assertEqual(self.book.snapshot().realized_gross_account, D("-200"))

    def test_swap_is_separate_cost(self):
        self.book.apply(ev("o", "OPEN", "BUY", "1", "100"))
        self.book.apply(ev("s", "SWAP_COST", "BUY", "1", "100", swap="3"))
        self.assertEqual(self.book.snapshot().realized_gross_account, D("0"))
        self.assertEqual(self.book.snapshot().costs_account, D("3"))

    def test_duplicate_is_idempotent_and_collision_fails(self):
        opening = ev("same", "OPEN", "BUY", "1", "100")
        self.assertTrue(self.book.apply(opening))
        self.assertFalse(self.book.apply(opening))
        with self.assertRaises(ValueError):
            self.book.apply(ev("same", "OPEN", "BUY", "1", "101"))
        self.assertEqual(self.book.event_count, 1)

    def test_overclose_rejected_without_mutation(self):
        self.book.apply(ev("o", "OPEN", "BUY", "1", "100"))
        with self.assertRaises(ValueError):
            self.book.apply(ev("bad", "CLOSE", "BUY", "1.1", "101"))
        self.assertEqual(self.book.snapshot().open_volume_buy, D("1"))
        self.assertEqual(self.book.event_count, 1)

    def test_open_fill_commission_and_close_fill_costs_once(self):
        self.book.apply(ev("o", "OPEN", "SELL", "1", "100", commission="2", fees="1"))
        self.book.apply(ev("c", "CLOSE", "SELL", "1", "99", commission="2", fees="1"))
        s = self.book.snapshot()
        self.assertEqual(s.realized_gross_account, D("100"))
        self.assertEqual(s.costs_account, D("6"))
        self.assertEqual(s.realized_gross_account - s.costs_account, D("94"))

    def test_partial_fills_preserve_volume_identity(self):
        self.book.apply(ev("o", "OPEN", "BUY", "1", "100"))
        self.book.apply(ev("c1", "CLOSE", "BUY", "0.3", "101"))
        self.book.apply(ev("c2", "CLOSE", "BUY", "0.2", "102"))
        s = self.book.snapshot()
        self.assertEqual(s.matched_volume + s.open_volume_buy, D("1"))
        self.assertEqual(s.realized_gross_account, D("70"))
        self.assertEqual(s.open_volume_buy, D("0.5"))

    def test_missing_timestamp_rejected(self):
        with self.assertRaises(ValueError):
            FillEvent("no-time", "OPEN", "BUY", D("1"), D("100"), D("1"), timestamp="")

    def test_decimal_failure_does_not_partially_apply_close_fill(self):
        with localcontext() as ctx:
            ctx.prec = 2
            ctx.traps[Inexact] = True
            self.book.apply(ev("open", "OPEN", "BUY", "1", "100", commission="9.9"))
            before = self.book.snapshot()
            before_lots = self.book.open_lots
            before_count = self.book.event_count

            # 9.9 + 0.2 requires rounding at precision=2. The old implementation
            # removed the lot and advanced matched volume before this cost update
            # raised Inexact, leaving a partially applied fill without its event ID.
            with self.assertRaises(Inexact):
                self.book.apply(ev("close", "CLOSE", "BUY", "1", "100", commission="0.2"))

            self.assertEqual(self.book.snapshot(), before)
            self.assertEqual(self.book.open_lots, before_lots)
            self.assertEqual(self.book.event_count, before_count)
        # The failed event ID was not consumed: the exact same payload can be retried
        # under a normal Decimal context and is then applied exactly once.
        self.assertTrue(self.book.apply(ev("close", "CLOSE", "BUY", "1", "100", commission="0.2")))
        self.assertEqual(self.book.event_count, before_count + 1)
        self.assertEqual(self.book.snapshot().open_volume_buy, D("0"))

if __name__ == "__main__":
    unittest.main()
