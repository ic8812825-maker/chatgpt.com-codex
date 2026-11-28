from dataclasses import dataclass

from .errors import ContractError
from .exact_units import exact
from .phase_transition import Reversal
from .price_geometry import Model


@dataclass(frozen=True)
class CapitalState:
    reversal: Reversal
    model: Model
    anchor: object

    def __post_init__(self):
        if not isinstance(self.reversal, Reversal) or not isinstance(self.model, Model):
            raise ContractError("invalid state or model")
        object.__setattr__(self, "anchor", exact(self.anchor, "anchor"))

    @property
    def ledger(self):
        return self.reversal.ledger

    @property
    def phase(self):
        return self.reversal.phase

    @property
    def ell(self):
        return self.ledger.deficit - self.ledger.drawdown

    @property
    def provenance(self):
        return self.ledger.origin

    @property
    def root(self):
        return self.ledger.root
