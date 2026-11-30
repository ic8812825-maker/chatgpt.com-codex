from decimal import Decimal as Dec
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "research_core"))
from pnl_oracle import (  # noqa: E402
    LinearInstrument, Position, basket_pnl, mark_price_for_side, position_pnl, validate_quote,
)


class PnLOracleTests(unittest.TestCase):
    def setUp(self):
        self.instrument = LinearInstrument("SYNTHETIC-LINEAR", Dec("100000"), Dec("1"))

    def test_buy_uses_actual_bid_mark_and_exact_contract_formula(self):
        p = Position("BUY", Dec("1"), Dec("1.1000"))
        r = position_pnl(self.instrument, p, Dec("1.1010"))
        self.assertEqual(r.gross_quote, Dec("100"))
        self.assertEqual(r.net_account, Dec("100"))

    def test_sell_sign_is_reversed(self):
        p = Position("SELL", Dec("1"), Dec("1.1000"))
        r = position_pnl(self.instrument, p, Dec("1.1010"))
        self.assertEqual(r.gross_quote, Dec("-100"))

    def test_costs_are_deducted_once(self):
        p = Position("BUY", Dec("1"), Dec("1.1000"),
                     commission_account=Dec("2"),
                     swap_account=Dec("3"), fees_account=Dec("1"))
        r = position_pnl(self.instrument, p, Dec("1.1010"))
        self.assertEqual(r.gross_account, Dec("100"))
        self.assertEqual(r.costs_account, Dec("6"))
        self.assertEqual(r.net_account, Dec("94"))

    def test_spread_is_embedded_in_execution_and_mark_prices(self):
        # BUY opened at Ask 1.1002 and marked at Bid 1.1000: -20 quote units.
        p = Position("BUY", Dec("1"), Dec("1.1002"))
        r = position_pnl(self.instrument, p, Dec("1.1000"))
        self.assertEqual(r.gross_quote, Dec("-20"))

    def test_volume_and_move_scaling(self):
        p1 = Position("BUY", Dec("1"), Dec("1.1000"))
        p2 = Position("BUY", Dec("2"), Dec("1.1000"))
        a = position_pnl(self.instrument, p1, Dec("1.1010")).gross_quote
        b = position_pnl(self.instrument, p2, Dec("1.1010")).gross_quote
        c = position_pnl(self.instrument, p1, Dec("1.1020")).gross_quote
        self.assertEqual(b, a * 2)
        self.assertEqual(c, a * 2)

    def test_fx_conversion_is_explicit(self):
        instrument = LinearInstrument("SYNTHETIC", Dec("10"), Dec("0.9"))
        p = Position("BUY", Dec("1"), Dec("100"))
        r = position_pnl(instrument, p, Dec("101"))
        self.assertEqual(r.gross_quote, Dec("10"))
        self.assertEqual(r.gross_account, Dec("9"))

    def test_basket_exposure_and_net_pnl(self):
        buy = Position("BUY", Dec("1.2"), Dec("100"))
        sell = Position("SELL", Dec("0.7"), Dec("100"))
        r = basket_pnl(self.instrument, [(buy, Dec("101")), (sell, Dec("101"))])
        self.assertEqual(r.gross_lots, Dec("1.9"))
        self.assertEqual(r.net_lots, Dec("0.5"))
        self.assertEqual(r.gross_account, Dec("50000"))

    def test_float_inputs_are_rejected(self):
        with self.assertRaises(TypeError):
            Position("BUY", Dec("1"), 1.1)

    def test_bid_ask_marking_is_side_correct(self):
        self.assertEqual(mark_price_for_side("BUY", Dec("1.1000"), Dec("1.1002")), Dec("1.1000"))
        self.assertEqual(mark_price_for_side("SELL", Dec("1.1000"), Dec("1.1002")), Dec("1.1002"))

    def test_invalid_quotes_are_rejected(self):
        with self.assertRaises(ValueError):
            validate_quote(Dec("1.2"), Dec("1.1"))
        with self.assertRaises(ValueError):
            validate_quote(Dec("0"), Dec("1"))
        with self.assertRaises(ValueError):
            mark_price_for_side("HOLD", Dec("1.0"), Dec("1.1"))


if __name__ == "__main__":
    unittest.main()
