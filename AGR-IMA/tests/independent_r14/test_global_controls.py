"""Independent transaction cash-flow controls, each exact on the lot grid."""
import copy
from fractions import Fraction as F

import pytest

from reference.r14_allocation import allocations, maximum_reserve
from reference.r14_grid_search import trigger_zone
from reference.r14_journal import Event, Journal, Terms
from reference.r14_minimax import solve
from reference.r14_routes import reversal_routes, route_families


class CashFlowOracle:
    def __init__(self, balance, mark, terms):
        self.bank = balance
        self.mark = mark
        self.positions = {}
        self.terms = terms

    def execute(self, kind, quantity, leg):
        if kind == "mark":
            self.mark = quantity
        else:
            present = self.positions.get(leg, 0)
            if kind == "close":
                quantity = -quantity if present > 0 else quantity
            self.positions[leg] = present + quantity
            self.bank -= quantity * self.mark * self.terms.point_value
            self.bank -= abs(quantity) * self.terms.execution_per_lot + self.terms.ticket_fee
        valuation = sum(self.mark * q * self.terms.point_value for q in self.positions.values())
        costs = sum(abs(q) * self.terms.liquidation_per_lot for q in self.positions.values())
        return self.bank + valuation - costs


def submit(journal, kind, quantity, leg=""):
    revision = len(journal.history)
    return journal.append(revision, Event(str(revision), kind, quantity, leg))


@pytest.mark.parametrize("tariff", (0, 1, 3))
def test_transaction_cash_flow_oracle(tariff):
    terms = Terms(1000, 1, 1, "F3", 100, tariff, tariff, tariff)
    journal = Journal(terms, 100)
    oracle = CashFlowOracle(1000, 100, terms)
    events = [
        ("open", F(1), "buy"),
        ("open", -F(1, 2), "hedge"),
        ("mark", F(90), ""),
        ("close", F(1, 2), "hedge"),
        ("close", F(1, 2), "buy"),
        ("open", -F(1), "reverse"),
        ("mark", F(80), ""),
    ]
    for kind, quantity, leg in events:
        record = submit(journal, kind, quantity, leg)
        value = oracle.execute(kind, quantity, leg)
        assert record.after.ledger.wealth == value
        assert record.after.aggregate_deficit == terms.initial - value


@pytest.mark.parametrize("mode", ("F1", "F2", "F3"))
def test_verified_prior_and_copy(mode):
    journal = Journal(Terms(1000, 1, 1, mode), 0)
    submit(journal, "open", 1, "buy")
    submit(journal, "mark", 10)
    earn = submit(journal, "close", 1, "buy")
    submit(journal, "open", -1, "sell")
    submit(journal, "mark", 20)
    with pytest.raises(TypeError):
        copy.copy(journal)
    with pytest.raises(TypeError):
        copy.deepcopy(journal)
    if mode == "F1":
        with pytest.raises(ValueError, match="insufficient"):
            submit(journal, "close", 1, "sell")
    else:
        consume = submit(journal, "close", 1, "sell")
        assert [(u.event_id, u.origin, u.amount) for u in consume.uses] == [
            (earn.event.id, "PRIOR", 10),
        ]
        assert not consume.remainder


def test_search_with_partial_fill_and_boundary_gap():
    terms = Terms(1000, 1, 1, "F1")
    journal = Journal(terms, 0)
    submit(journal, "open", F(1, 100), "buy")
    marked = submit(journal, "mark", -1)
    generated = list(reversal_routes(
        terms, marked.after, marked.remainder, gross_cap=F(3, 100),
        net_cap=F(1, 100), drawdown_cap=1, peak=1000, max_events=1,
    ))
    assert len(generated) == 1
    assert generated[0][0].event.value == -F(2, 100)
    assert route_families(generated[0]) == frozenset(("M2", "M8"))
    with pytest.raises(ValueError, match="unsafe active"):
        submit(journal, "open", -F(1, 100), "partial")
    assert trigger_zone("G1", 0, 299) == "INTERIOR"
    assert trigger_zone("G1", 0, 300) == "BOUNDARY"
    assert trigger_zone("G1", 0, 301) == "GAP_OUTSIDE"


def test_allocation_closed_form_matches_grid():
    candidates = list(allocations(F(100), 1, 40, 30))
    winner = maximum_reserve(F(100), 1, 40, 30)
    assert winner == max(candidates, key=lambda a: a.reserve)
    assert (winner.close, winner.reserve, winner.reversal) == (40, 30, 30)


def test_minimax_chooses_before_market_and_rejects_empty_outcomes():
    graph = {
        "start": {"buy": ("good", "bad"), "hold": ("flat",)},
        "good": {"stay": ("good",)},
        "bad": {"stay": ("bad",)},
        "flat": {"stay": ("flat",)},
    }
    values = {"start": (0,), "good": (1,), "bad": (-1,), "flat": (0,)}
    result = solve(graph, graph, values, 1000)
    assert result["start"].value == (0,)
    assert result["start"].policy[-1]["start"] == "hold"
    graph["start"]["hold"] = ()
    with pytest.raises(ValueError, match="declared outcomes"):
        solve(graph, graph, values, 1)
