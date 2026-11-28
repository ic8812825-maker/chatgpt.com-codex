from agr_ima_math.be_model import Mode, nominal_be
from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.conservation import agrees_with_integral
from agr_ima_math.exact_units import Direction
from agr_ima_math.cost_model import ABSENT, REALIZED, ExpenseRecord, nominal_expense
from agr_ima_math.lot_space import all_pairs
from agr_ima_math.nominal_transition import nominal_transition
from agr_ima_math.position import Position, Role
from agr_ima_math.price_geometry import Model, Outcome, integral, interval_at
from reference.be_reference import target_at
from reference.geometry_reference import completed_legs
from reference.money_reference import liquidation


def test_all_15300_nominal_combinations_against_independent_leg_cash_flows():
    count = 0
    for pair in all_pairs():
        for side in Direction:
            other = Direction(-side)
            positions = (
                Position("m", Role.MAIN, side, pair.main, 0, 0, "pair"),
                Position("h", Role.COMPENSATION, other, pair.compensation, 0, 0, "pair"),
            )
            start = Ledger(100000, 99200, 0, (), (), 0, positions, 0, 99200, 0)
            for outcome in Outcome:
                move = int(side) * (300 if outcome is Outcome.F else -300)
                result = nominal_transition(start.deficit, pair, outcome, model=Model.ABSTRACT_AF)
                expected_cost = sum(4 * units for units in (pair.main, pair.compensation)) + 400
                legs = ((int(side) * pair.main, 0, move), (int(other) * pair.compensation, 0, move))
                expected_wealth = liquidation(99200, legs, (), move, (expected_cost,), ())
                expected_gross = completed_legs(((side.name, pair.main, 0, move),
                                                 (other.name, pair.compensation, 0, move)))
                charge = nominal_expense(pair, "pair", "nominal")
                marked = Ledger(
                    100000, 99200, 0, ((charge.key, expected_cost),), (), 0,
                    tuple(p.marked(move) for p in positions), move,
                    max(99200, expected_wealth), max(0, 99200 - expected_wealth),
                    (ExpenseRecord(charge, ABSENT, REALIZED),),
                    root=Root("nominal fixture", "after", synthetic=True),
                )
                assert (result.gross_pnl, result.cost, result.deficit) == (
                    expected_gross, expected_cost, 100000 - expected_wealth,
                )
                assert marked.wealth == expected_wealth
                assert agrees_with_integral(start, marked, integral((interval_at(start, move),)))
                mirrored = completed_legs(((other.name, pair.main, 0, -move),
                                           (side.name, pair.compensation, 0, -move)))
                assert mirrored == expected_gross
                _, aggregate = nominal_be(start.deficit, pair, Mode.BE_OPEN_ONLY)[0]
                assert aggregate.signed == target_at(99200 - expected_cost,
                                                     99200 - expected_cost + pair.net, 100000)
                count += 1
    assert count == 15300
