from dataclasses import dataclass, replace

from .cost_model import expense_journal, replay_expense_history
from .errors import ContractError
from .exact_units import exact, nonnegative
from .position import open_positions, value


@dataclass(frozen=True)
class Ledger:
    base: object
    start: object
    realized: object
    recognized: tuple
    pending: tuple
    reserve: object
    positions: tuple
    mark: object
    peak: object
    maximum_drawdown: object
    expense_history: tuple = ()
    expense_checkpoint: object = None

    def __post_init__(self):
        for field in ("base", "start", "realized", "mark", "peak"):
            object.__setattr__(self, field, exact(getattr(self, field), field))
        for field in ("reserve", "maximum_drawdown"):
            object.__setattr__(self, field, nonnegative(getattr(self, field), field))
        object.__setattr__(self, "recognized", expense_journal(self.recognized))
        object.__setattr__(self, "pending", expense_journal(self.pending))
        object.__setattr__(self, "positions", open_positions(self.positions))
        history = tuple(self.expense_history)
        replay = replay_expense_history(history, self.expense_checkpoint)
        if replay.recognized != dict(self.recognized) or replay.pending != dict(self.pending):
            raise ContractError("expense replay disagrees with ledger journals")
        object.__setattr__(self, "expense_history", history)
        if any(p.mark != self.mark for p in self.positions):
            raise ContractError("position mark differs from ledger mark")
        if self.reserve > max(0, self.balance):
            raise ContractError("reserve exceeds positive balance")
        if self.drawdown < 0 or self.maximum_drawdown < self.drawdown:
            raise ContractError("inconsistent historical peak or maximum drawdown")

    @property
    def accrued(self):
        return sum(amount for _, amount in self.recognized)

    @property
    def liquidation_cost(self):
        return sum(amount for _, amount in self.pending)

    @property
    def balance(self):
        return self.start + self.realized - self.accrued

    @property
    def available_balance(self):
        return self.balance - self.reserve

    @property
    def unrealized(self):
        return value(self.positions, self.mark)

    @property
    def equity(self):
        return self.balance + self.unrealized

    @property
    def wealth(self):
        return self.equity - self.liquidation_cost

    @property
    def deficit(self):
        return self.base - self.wealth

    @property
    def equity_deficit(self):
        return self.base - self.equity

    @property
    def drawdown(self):
        return self.peak - self.wealth

    def with_reserve(self, amount):
        return replace(self, reserve=amount)

    def observe(self, price, positions, realized, recognized, pending, *, expense_records=()):
        price = exact(price, "price")
        positions = tuple(p.marked(price) for p in open_positions(positions))
        recognized, pending = expense_journal(recognized), expense_journal(pending)
        previous = dict(self.recognized)
        if any(dict(recognized).get(key) != amount for key, amount in previous.items()):
            raise ContractError("recognized expenses are immutable")
        realized = exact(realized, "realized")
        wealth = (
            self.start + realized + value(positions, price)
            - sum(amount for _, amount in recognized)
            - sum(amount for _, amount in pending)
        )
        peak = max(self.peak, wealth)
        return replace(
            self, realized=realized, recognized=recognized, pending=pending,
            positions=positions, mark=price, peak=peak,
            expense_history=(*self.expense_history, *expense_records),
            maximum_drawdown=max(self.maximum_drawdown, peak - wealth),
        )

    def revalue(self, price):
        return self.observe(price, self.positions, self.realized, self.recognized, self.pending)
