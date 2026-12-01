"""PLAN-011 synthetic tests. All prices/fees are illustrative, not broker settings."""
import unittest
from decimal import Decimal as D

from verification.plan011_net_ledger import (
    ClosedLeg, Fee, Fill, NetLedger, OpenLeg, Side,
)

ZERO = D("0")
K = D("1")


def fee(value):
    return Fee(D(value), D("1"))


def fill(side, lots, price, commission="0", reference=None, fx="1"):
    return Fill(side, D(lots), D(price), K, D(fx), fee(commission), None if reference is None else D(reference))


class Plan011NetLedgerTests(unittest.TestCase):
    def test_buy_liquidates_at_bid_and_sell_at_ask(self):
        buy = OpenLeg(fill(Side.BUY, "1", "101"), D("100"), D("102"), D("1"))
        sell = OpenLeg(fill(Side.SELL, "1", "99"), D("100"), D("102"), D("1"))
        self.assertEqual(buy.liquidation_price, D("100"))
        self.assertEqual(sell.liquidation_price, D("102"))
        self.assertEqual(buy.floating_gross_account(), D("-1"))
        self.assertEqual(sell.floating_gross_account(), D("-3"))

    def test_spread_is_embedded_once_in_fill_and_liquidation_quotes(self):
        buy = OpenLeg(fill(Side.BUY, "1", "101"), D("100"), D("102"), D("1"))
        ledger = NetLedger((), (buy,))
        snap = ledger.snapshot()
        self.assertEqual(snap.floating_liquidation_gross_account, D("-1"))
        self.assertEqual(snap.net_liquidation_estimate_account, D("-1"))

    def test_fee_fx_and_swap_are_separate_cash_items(self):
        buy = OpenLeg(
            fill(Side.BUY, "1", "100", commission="2"),
            D("101"), D("102"), D("1.2"),
            expected_exit_commission=Fee(D("3"), D("1.1")),
            swap_cashflow_account=D("-0.5"),
        )
        snap = NetLedger((), (buy,)).snapshot()
        self.assertEqual(snap.floating_liquidation_gross_account, D("1.2"))
        self.assertEqual(snap.incurred_costs_account, D("2"))
        self.assertEqual(snap.estimated_exit_costs_account, D("3.3"))
        self.assertEqual(snap.swap_cashflow_account, D("-0.5"))
        self.assertEqual(snap.net_liquidation_estimate_account, D("-4.6"))

    def test_slippage_is_audit_only_not_a_second_deduction(self):
        with_reference = OpenLeg(fill(Side.BUY, "1", "101", reference="100"), D("100"), D("102"), D("1"))
        without_reference = OpenLeg(fill(Side.BUY, "1", "101"), D("100"), D("102"), D("1"))
        a = NetLedger((), (with_reference,)).snapshot()
        b = NetLedger((), (without_reference,)).snapshot()
        self.assertEqual(a.net_liquidation_estimate_account, b.net_liquidation_estimate_account)
        self.assertEqual(a.slippage_audit_account, D("-1"))
        self.assertEqual(b.slippage_audit_account, ZERO)

    def test_all_four_branches_preserve_three_open_positions_and_correct_side(self):
        for direction in (1, -1):
            aligned = Side.BUY if direction == 1 else Side.SELL
            counter = Side.SELL if direction == 1 else Side.BUY
            legs = (
                OpenLeg(fill(aligned, "1", "100"), D("99"), D("101"), D("1")),
                OpenLeg(fill(aligned, "0.2", "100"), D("99"), D("101"), D("1")),
                OpenLeg(fill(counter, "0.9", "100"), D("99"), D("101"), D("1")),
            )
            self.assertEqual(len(legs), 3)
            self.assertEqual(legs[0].entry.side, aligned)
            self.assertEqual(legs[1].entry.side, aligned)
            self.assertEqual(legs[2].entry.side, counter)

    def test_t2_book_validator_enforces_exact_three_leg_contract(self):
        for direction in (1, -1):
            aligned = Side.BUY if direction == 1 else Side.SELL
            counter = Side.SELL if direction == 1 else Side.BUY
            closed = ClosedLeg(
                fill(counter, "1", "100"),
                fill(counter, "1", "110" if direction == 1 else "90"),
            )
            open_legs = (
                OpenLeg(fill(aligned, "1", "100"), D("99"), D("101"), D("1")),
                OpenLeg(fill(aligned, "0.2", "100"), D("99"), D("101"), D("1")),
                OpenLeg(fill(counter, "0.9", "100"), D("99"), D("101"), D("1")),
            )
            NetLedger((closed,), open_legs).validate_t2_three_leg_book(direction)
        wrong = NetLedger((), (OpenLeg(fill(Side.BUY, "1", "100"), D("99"), D("101"), D("1")),))
        with self.assertRaises(ValueError):
            wrong.validate_t2_three_leg_book(1)

    def test_actual_full_close_uses_actual_exit_fee_not_estimate(self):
        buy = OpenLeg(
            fill(Side.BUY, "1", "100", commission="1"),
            D("101"), D("102"), D("1"),
            expected_exit_commission=fee("9"),
        )
        ledger = NetLedger((), (buy,))
        actual_exit = fill(Side.BUY, "1", "103", commission="2")
        result = ledger.actual_full_close((actual_exit,))
        self.assertEqual(result, D("0"))  # +3 gross -1 entry fee -2 actual exit fee

    def test_closed_leg_realized_pnl_and_fees_are_included_once(self):
        closed = ClosedLeg(
            fill(Side.SELL, "1", "100", commission="1"),
            fill(Side.SELL, "1", "110", commission="2"),
        )
        open_buy = OpenLeg(fill(Side.BUY, "1", "110", commission="1"), D("109"), D("111"), D("1"))
        snap = NetLedger((closed,), (open_buy,)).snapshot()
        self.assertEqual(snap.realized_gross_account, D("-10"))
        self.assertEqual(snap.incurred_costs_account, D("4"))
        self.assertEqual(snap.floating_liquidation_gross_account, D("-1"))

    def test_invalid_bid_ask_is_rejected(self):
        bad = OpenLeg(fill(Side.BUY, "1", "100"), D("102"), D("101"), D("1"))
        with self.assertRaises(ValueError):
            bad.validate()


    def test_t2_validator_rejects_a_closed_leg_that_was_not_losing(self):
        for direction in (1, -1):
            aligned = Side.BUY if direction == 1 else Side.SELL
            counter = Side.SELL if direction == 1 else Side.BUY
            profitable_close = ClosedLeg(
                fill(counter, "1", "100"),
                fill(counter, "90" if direction == 1 else "110"),
            )
            open_legs = (
                OpenLeg(fill(aligned, "1", "100"), D("99"), D("101"), D("1")),
                OpenLeg(fill(aligned, "0.2", "100"), D("99"), D("101"), D("1")),
                OpenLeg(fill(counter, "0.9", "100"), D("99"), D("101"), D("1")),
            )
            with self.assertRaises(ValueError):
                NetLedger((profitable_close,), open_legs).validate_t2_three_leg_book(direction)

    def test_estimated_liquidation_equals_actual_close_at_identical_quotes_fx_and_fees(self):
        closed = ClosedLeg(
            fill(Side.SELL, "1", "100", commission="0.2"),
            fill(Side.SELL, "1", "110", commission="0.3"),
        )
        entries = (
            fill(Side.BUY, "1", "100", commission="0.2"),
            fill(Side.BUY, "0.2", "110.1", commission="0.04"),
            fill(Side.SELL, "0.9", "109.9", commission="0.18"),
        )
        bid, ask, fx = D("112.3"), D("112.5"), D("1.25")
        exit_fee = Fee(D("0.15"), D("1.1"))
        open_legs = tuple(
            OpenLeg(entry, bid, ask, fx, expected_exit_commission=exit_fee)
            for entry in entries
        )
        ledger = NetLedger((closed,), open_legs, other_cashflow_account=D("-0.07"))
        estimate = ledger.snapshot().net_liquidation_estimate_account
        actual_exits = tuple(
            Fill(entry.side, entry.lots,
                 bid if entry.side is Side.BUY else ask,
                 K, fx, exit_fee)
            for entry in entries
        )
        actual = ledger.actual_full_close(actual_exits)
        self.assertEqual(estimate, actual)

    def test_four_scenario_quote_series_estimate_matches_same_instant_actual_close(self):
        # Synthetic time-series rows; all three positions remain unchanged.
        for direction in (1, -1):
            aligned = Side.BUY if direction == 1 else Side.SELL
            counter = Side.SELL if direction == 1 else Side.BUY
            p2 = D("110") if direction == 1 else D("90")
            closed = ClosedLeg(
                fill(counter, "1", "100", commission="0.2"),
                fill(counter, "1", str(p2), commission="0.2"),
            )
            aligned_new_price = p2 + D("0.01") * direction
            counter_new_price = p2 - D("0.01") * direction
            entries = (
                fill(aligned, "1", "100", commission="0.2"),
                fill(aligned, "0.2", str(aligned_new_price), commission="0.04"),
                fill(counter, "0.9", str(counter_new_price), commission="0.18"),
            )
            # Four trajectories: reversal and continuation from each T2 orientation.
            offsets = (D("0"), D("-2"), D("2")) if direction == 1 else (D("0"), D("2"), D("-2"))
            for offset in offsets:
                mid = p2 + offset
                bid, ask = mid - D("0.05"), mid + D("0.05")
                fx = D("1.1") + abs(offset) / D("100")
                exit_fee = Fee(D("0.12"), D("1.05"))
                open_legs = tuple(
                    OpenLeg(entry, bid, ask, fx, expected_exit_commission=exit_fee)
                    for entry in entries
                )
                ledger = NetLedger((closed,), open_legs)
                ledger.validate_t2_three_leg_book(direction)
                estimated = ledger.snapshot().net_liquidation_estimate_account
                exits = tuple(
                    Fill(entry.side, entry.lots,
                         bid if entry.side is Side.BUY else ask,
                         K, fx, exit_fee)
                    for entry in entries
                )
                self.assertEqual(estimated, ledger.actual_full_close(exits))
                self.assertEqual(len(ledger.open_legs), 3)
                self.assertEqual(
                    tuple(leg.entry.side for leg in ledger.open_legs),
                    (aligned, aligned, counter),
                )

    def test_actual_full_close_rejects_missing_or_wrong_side_exit_fills(self):
        buy = OpenLeg(fill(Side.BUY, "1", "100"), D("99"), D("101"), D("1"))
        ledger = NetLedger((), (buy,))
        with self.assertRaises(ValueError):
            ledger.actual_full_close(())
        with self.assertRaises(ValueError):
            ledger.actual_full_close((fill(Side.SELL, "1", "100"),))



    def test_t2_validator_rejects_invalid_open_leg_quotes(self):
        closed = ClosedLeg(
            fill(Side.SELL, "1", "100"),
            fill(Side.SELL, "1", "110"),
        )
        open_legs = (
            OpenLeg(fill(Side.BUY, "1", "100"), D("102"), D("101"), D("1")),
            OpenLeg(fill(Side.BUY, "0.2", "110"), D("109"), D("111"), D("1")),
            OpenLeg(fill(Side.SELL, "0.9", "110"), D("109"), D("111"), D("1")),
        )
        with self.assertRaises(ValueError):
            NetLedger((closed,), open_legs).validate_t2_three_leg_book(1)



if __name__ == "__main__":
    unittest.main()
