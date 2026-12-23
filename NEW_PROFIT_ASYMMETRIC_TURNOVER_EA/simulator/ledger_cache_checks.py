"""Deterministic checks for the financial-ledger cache reference model.

Run from repository root:
python -m NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.ledger_cache_checks
"""
from __future__ import annotations

from .ledger_cache_reference import Deal, LedgerCache, assert_ledgers_equal, full_ledger


SYMBOL = "EURUSDrfd"
EA_MAGIC = 77123


def run_checks() -> list[str]:
    passed: list[str] = []

    # Opening, partial close, final close with mixed magic and fee components.
    history = [
        Deal(10, 500, SYMBOL, EA_MAGIC, 100, "IN",
             commission=-1.2),
        Deal(11, 500, SYMBOL, EA_MAGIC, 110, "OUT",
             profit=12.0, commission=-0.4, swap=-0.2),
        Deal(12, 500, SYMBOL, 0, 120, "OUT",
             profit=-3.0, commission=-0.3, fee=-0.1),
        Deal(13, 501, SYMBOL, 999, 130, "IN", profit=999.0),
    ]
    cache = LedgerCache(SYMBOL, EA_MAGIC, 100)
    cache.rebuild(history[:1], 100)
    for deal in history[1:]:
        assert cache.apply(deal, deal.time)
        assert cache.apply(deal, deal.time)  # duplicate event is idempotent
    expected = full_ledger(history, SYMBOL, EA_MAGIC, 100, 130)
    assert_ledgers_equal(cache.ledger, expected)
    passed.append("partial/final close, external magic and duplicate events")

    # New EA-owned position ID requires a rebuild, not an invented row.
    new_ea_position = Deal(20, 600, SYMBOL, EA_MAGIC, 140, "IN",
                           commission=-0.5)
    assert not cache.apply(new_ea_position, 140)
    cache.rebuild(history + [new_ea_position], 140)
    expected = full_ledger(
        history + [new_ea_position], SYMBOL, EA_MAGIC, 100, 140
    )
    assert_ledgers_equal(cache.ledger, expected)
    passed.append("unknown EA position triggers mandatory reconciliation")

    # A position first opened manually and later touched by the EA must be
    # marked as lifecycle-incomplete when its opening predates the window.
    mixed_lifecycle = [
        Deal(30, 700, SYMBOL, 0, 50, "IN"),
        Deal(31, 700, SYMBOL, EA_MAGIC, 105, "INOUT", commission=-0.2),
        Deal(32, 700, SYMBOL, 0, 115, "OUT", profit=4.0),
    ]
    cache2 = LedgerCache(SYMBOL, EA_MAGIC, 100)
    cache2.rebuild(mixed_lifecycle, 120)
    expected2 = full_ledger(mixed_lifecycle, SYMBOL, EA_MAGIC, 100, 120)
    assert_ledgers_equal(cache2.ledger, expected2)
    assert not cache2.ledger.coverage_complete
    assert cache2.ledger.positions[700].opening_time == 50
    passed.append("manual opening before EA deal marks lifecycle incomplete")

    # Window edges and unrelated symbol must not contaminate the ledger.
    bounded = [
        Deal(40, 800, SYMBOL, EA_MAGIC, 90, "IN", commission=-1.0),
        Deal(41, 800, SYMBOL, 0, 100, "OUT", profit=5.0),
        Deal(42, 800, SYMBOL, 0, 101, "OUT", profit=7.0),
        Deal(43, 800, "GBPUSD", 0, 100, "OUT", profit=1000.0),
    ]
    cache3 = LedgerCache(SYMBOL, EA_MAGIC, 100)
    cache3.rebuild(bounded, 101)
    expected3 = full_ledger(bounded, SYMBOL, EA_MAGIC, 100, 101)
    assert_ledgers_equal(cache3.ledger, expected3)
    assert cache3.ledger.deal_count == 2
    assert abs(cache3.ledger.profit - 12.0) < 1e-9
    passed.append("window boundaries and symbol isolation")

    # Out-of-order deal delivery is handled once the position is known.
    ordered = [
        Deal(50, 900, SYMBOL, EA_MAGIC, 100, "IN", commission=-1.0),
        Deal(51, 900, SYMBOL, 0, 110, "OUT", profit=2.0),
        Deal(52, 900, SYMBOL, 0, 120, "OUT", profit=3.0),
    ]
    cache4 = LedgerCache(SYMBOL, EA_MAGIC, 100)
    cache4.rebuild(ordered[:1], 100)
    assert cache4.apply(ordered[2], 120)
    assert cache4.apply(ordered[1], 120)
    assert_ledgers_equal(
        cache4.ledger, full_ledger(ordered, SYMBOL, EA_MAGIC, 100, 120)
    )
    passed.append("out-of-order event delivery")

    # A delayed earlier opening deal must invalidate previously complete
    # lifecycle coverage for an already-known POSITION_ID.
    delayed_open = Deal(60, 950, SYMBOL, EA_MAGIC, 110, "IN",
                        commission=-0.3)
    late_manual_open = Deal(61, 950, SYMBOL, 0, 90, "IN")
    cache5 = LedgerCache(SYMBOL, EA_MAGIC, 100)
    cache5.rebuild([delayed_open], 120)
    assert cache5.ledger.coverage_complete
    assert cache5.apply(late_manual_open, 120)
    assert not cache5.ledger.coverage_complete
    assert cache5.ledger.positions[950].opening_time == 90
    expected5 = full_ledger(
        [late_manual_open, delayed_open], SYMBOL, EA_MAGIC, 100, 120
    )
    assert_ledgers_equal(cache5.ledger, expected5)
    passed.append("late earlier opening deal invalidates lifecycle coverage")

    return passed


if __name__ == "__main__":
    results = run_checks()
    for item in results:
        print(f"PASS: {item}")
    print(f"ALL PASSED: {len(results)}")
