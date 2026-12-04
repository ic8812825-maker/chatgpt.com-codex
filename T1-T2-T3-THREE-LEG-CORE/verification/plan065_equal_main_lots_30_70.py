#!/usr/bin/env python3
"""Exact verifier for PLAN-065. Research-only arithmetic; no broker execution."""
from fractions import Fraction


def pnl(lot: Fraction, t: Fraction, branch: str, mirrored: bool = False):
    """Return per-leg and total PnL in units of K*A; t is distance/A."""
    if lot <= 0:
        raise ValueError("lot must be positive")
    if t < 0:
        raise ValueError("normalized distance must be non-negative")
    if branch not in {"return", "continuation"}:
        raise ValueError("branch must be 'return' or 'continuation'")

    small = Fraction(2, 5) * lot
    if branch == "return":
        # Old position's remaining gain, new main's gain, small leg's loss.
        legs = (lot * (1 - t), lot * t, -small * t)
    else:
        # Old position gains further; new main loses; small leg gains.
        legs = (lot * (1 + t), -lot * t, small * t)

    # The mirrored SELL/BUY/SELL construction has identical signed PnL.
    return {"legs": legs, "total": sum(legs), "old_main": lot,
            "new_main": lot, "small": small,
            "gross_volume": 2 * lot + small, "mirrored": mirrored}


def verify():
    checks = 0
    for cents in range(100, 501, 5):
        lot = Fraction(cents, 100)
        small = Fraction(2, 5) * lot
        assert small == Fraction(cents * 2, 500)
        checks += 1

        for t in (Fraction(0), Fraction(1, 4), Fraction(1, 2), Fraction(3, 4), Fraction(1)):
            ret_up = pnl(lot, t, "return", False)
            ret_down = pnl(lot, t, "return", True)
            cont_up = pnl(lot, t, "continuation", False)
            cont_down = pnl(lot, t, "continuation", True)
            assert ret_up["legs"] == ret_down["legs"]
            assert cont_up["legs"] == cont_down["legs"]
            assert ret_up["total"] == lot * (1 - Fraction(2, 5) * t)
            assert cont_up["total"] == lot * (1 + Fraction(2, 5) * t)
            assert ret_up["total"] > 0
            assert cont_up["total"] > 0
            assert ret_up["gross_volume"] == Fraction(12, 5) * lot
            checks += 8

        ret_a = pnl(lot, Fraction(1), "return")
        cont_a = pnl(lot, Fraction(1), "continuation")
        assert ret_a["total"] == Fraction(3, 5) * lot
        assert cont_a["total"] == Fraction(7, 5) * lot
        assert ret_a["total"] / (ret_a["total"] + cont_a["total"]) == Fraction(3, 10)
        assert cont_a["total"] / (ret_a["total"] + cont_a["total"]) == Fraction(7, 10)
        assert ret_a["total"] + cont_a["total"] == 2 * lot
        checks += 5

    # Strict continuation advantage for positive equal distances.
    for lot in (Fraction(1), Fraction(3, 2), Fraction(5)):
        for t in (Fraction(1, 100), Fraction(1, 2), Fraction(1)):
            ret = pnl(lot, t, "return")["total"]
            cont = pnl(lot, t, "continuation")["total"]
            assert cont - ret == Fraction(4, 5) * lot * t > 0
            checks += 1

    return checks


if __name__ == "__main__":
    print(f"PLAN-065 exact checks: {verify()}")
