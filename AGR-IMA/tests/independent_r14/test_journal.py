from fractions import Fraction as F

import pytest

from reference.r14_journal import Event, Journal, Terms, grid_be_pass


def submit(journal, kind, value, leg=""):
    revision = len(journal.history)
    return journal.append(revision, Event(str(revision), kind, value, leg))


def test_sources_and_liquidation_oracle():
    journal = Journal(Terms(1000, 1, 1, "F1"), 0)
    submit(journal, "open", 1, "buy")
    submit(journal, "open", -F(1, 2), "sell")
    mark = submit(journal, "mark", -300)
    earn = submit(journal, "close", F(1, 2), "sell")
    spend = submit(journal, "close", F(1, 2), "buy")
    # Direct cash flows at the terminal mark after eliminating every lot.
    assert [r.after.ledger.wealth for r in (mark, earn, spend)] == [850, 850, 850]
    assert earn.remainder[0].remaining == 150
    assert spend.uses[0].event_id == earn.event.id
    assert spend.uses[0].amount == 150
    assert spend.remainder == ()
    with pytest.raises(ValueError, match="stale"):
        journal.append(4, Event("fork", "close", F(1, 2), "buy"))
    with pytest.raises(ValueError, match="duplicate"):
        journal.append(5, earn.event)
    with pytest.raises(ValueError, match="insufficient"):
        submit(journal, "close", F(1, 2), "buy")
    with pytest.raises(ValueError, match="unsafe price segment"):
        submit(journal, "mark", -600)
    assert len(journal.history) == 5
    assert submit(journal, "mark", 0).after.aggregate_deficit == 0


def test_estimate_release_and_real_flat():
    journal = Journal(Terms(1000, 1, 1, "F3", 20, 2, 3), 0)
    entry = submit(journal, "open", 1, "buy")
    assert entry.after.ledger.wealth == 995
    close = submit(journal, "close", 1, "buy")
    assert close.after.ledger.wealth == 996
    assert close.uses[0].origin == "INITIAL"
    reset = submit(journal, "open", -1, "sell")
    assert reset.after.own_deficit == 5
    assert reset.after.aggregate_deficit == 9


def test_neutral_intermediate_and_tick():
    journal = Journal(Terms(1000, 1, 1, "F1"), 0)
    submit(journal, "open", 1, "buy")
    submit(journal, "mark", -1)
    with pytest.raises(ValueError, match="unsafe active state"):
        submit(journal, "open", -1, "sell")
    assert grid_be_pass(F(59999, 100), F(1, 100))
    assert not grid_be_pass(F(59999, 100), 1)
    assert not grid_be_pass(600, 1)
