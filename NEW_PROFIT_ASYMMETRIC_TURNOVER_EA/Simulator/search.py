"""Bounded multi-step search benchmark for basket-management research.

This module performs a path-specific hindsight search. It evaluates operation
sequences against a complete supplied quote path and therefore is an oracle
benchmark, NOT a causal policy and NOT deployable trading logic. Candidate
providers receive only the current basket, current quote and step index; the
search evaluator itself knows the path for scoring and terminal comparison.

Beam pruning uses current-state metrics only. This is a deterministic heuristic,
not a guarantee that the global optimum remains in the beam.
"""
from __future__ import annotations

from copy import deepcopy
from dataclasses import dataclass
from dataclasses import replace
from typing import Callable, Sequence, Tuple

from .candidates import Candidate
from .core import Basket
from .engine import ExecutionConfig, apply_candidate
from .metrics import TrajectoryMetrics, calculate_drawdown
from .scenario import Quote


CandidateProvider = Callable[[Basket, float, float, int], Sequence[Candidate]]


@dataclass(frozen=True)
class SearchLimits:
    beam_width: int = 50
    max_nodes: int = 5000
    max_depth: int | None = None

    def __post_init__(self) -> None:
        if self.beam_width < 1:
            raise ValueError("beam_width must be at least one")
        if self.max_nodes < 1:
            raise ValueError("max_nodes must be at least one")
        if self.max_depth is not None and self.max_depth < 1:
            raise ValueError("max_depth must be at least one when supplied")


@dataclass(frozen=True)
class SearchPathResult:
    scenario_name: str
    candidate_ids: Tuple[str, ...]
    final_liquidation_equity: float
    max_drawdown: float
    minimum_equity: float
    final_realized_net: float
    final_floating_gross: float
    remaining_open_volume: float
    open_positions: int
    fully_closed: bool
    completed_cycle_net: float | None
    paid_costs: float
    metrics: TrajectoryMetrics
    basket: Basket


@dataclass(frozen=True)
class SearchReport:
    scenario_name: str
    results: Tuple[SearchPathResult, ...]
    expanded_nodes: int
    generated_branches: int
    truncated: bool
    beam_width: int
    depth: int
    classification: str = "PATH_SPECIFIC_HINDSIGHT_ORACLE_NOT_DEPLOYABLE"


@dataclass
class _Node:
    basket: Basket
    candidate_ids: Tuple[str, ...]
    equity_curve: Tuple[float, ...]


def _remaining_volume(basket: Basket) -> float:
    return sum(position.volume for position in basket.positions.values())


def _node_rank(node: _Node, bid: float, ask: float, config: ExecutionConfig):
    equity = node.basket.liquidation_equity(
        bid, ask, config.estimated_exit_cost_per_lot
    )
    metrics = calculate_drawdown(node.equity_curve)
    return (
        -equity,
        metrics.max_drawdown,
        _remaining_volume(node.basket),
        len(node.basket.positions),
        node.candidate_ids,
    )


def _result(node: _Node, scenario_name: str, final_quote: Quote,
            config: ExecutionConfig) -> SearchPathResult:
    basket = deepcopy(node.basket)
    metrics = calculate_drawdown(node.equity_curve)
    realized_net = basket.realized_gross - basket.paid_costs
    fully_closed = not basket.positions
    return SearchPathResult(
        scenario_name=scenario_name,
        candidate_ids=node.candidate_ids,
        final_liquidation_equity=basket.liquidation_equity(
            final_quote.bid, final_quote.ask, config.estimated_exit_cost_per_lot
        ),
        max_drawdown=metrics.max_drawdown,
        minimum_equity=metrics.minimum_equity,
        final_realized_net=realized_net,
        final_floating_gross=basket.floating_gross(
            final_quote.bid, final_quote.ask
        ),
        remaining_open_volume=_remaining_volume(basket),
        open_positions=len(basket.positions),
        fully_closed=fully_closed,
        completed_cycle_net=realized_net if fully_closed else None,
        paid_costs=basket.paid_costs,
        metrics=metrics,
        basket=basket,
    )


def search_scenario(
    initial_basket: Basket,
    quotes: Sequence[Quote],
    candidate_provider: CandidateProvider,
    *,
    scenario_name: str = "scenario",
    execution: ExecutionConfig | None = None,
    limits: SearchLimits | None = None,
) -> SearchReport:
    """Search bounded operation sequences along one supplied quote path.

    The provider is called with exactly (current basket copy, current Bid,
    current Ask, step index). It is not passed the quote sequence or future
    prices. Nevertheless, choosing the best terminal sequence after scoring
    the complete path is hindsight selection; results are an oracle benchmark.

    At each step every beam node is expanded using candidates from the provider.
    max_nodes caps the total number of generated child states; expanded_nodes
    separately counts provider evaluations.
    Candidate IDs are step-prefixed before execution to ensure newly opened
    position IDs remain unique when the same template is reused. The beam is
    ranked using equity and drawdown at the current quote, then residual volume
    and a stable lexical tie-break. Exact duplicate states are not merged.
    """
    if not quotes:
        raise ValueError("quote path must not be empty")
    cfg = execution or ExecutionConfig()
    bound = limits or SearchLimits()
    depth = min(len(quotes), bound.max_depth or len(quotes))
    for step, quote in enumerate(quotes[:depth]):
        if quote.bid <= 0 or quote.ask < quote.bid:
            raise ValueError(f"invalid quote at step {step}")

    initial_quote = quotes[0]
    initial_equity = initial_basket.liquidation_equity(
        initial_quote.bid, initial_quote.ask, cfg.estimated_exit_cost_per_lot
    )
    beam = [_Node(deepcopy(initial_basket), (), (initial_equity,))]
    expanded = 0
    generated = 0
    truncated = False

    for step in range(depth):
        quote = quotes[step]
        children: list[_Node] = []
        for node in beam:
            if generated >= bound.max_nodes:
                truncated = True
                break
            proposals = candidate_provider(
                deepcopy(node.basket), quote.bid, quote.ask, step
            )
            expanded += 1
            for proposal in proposals:
                if generated >= bound.max_nodes:
                    truncated = True
                    break
                if not isinstance(proposal, Candidate):
                    raise TypeError("candidate_provider must return Candidate objects")
                generated += 1
                step_candidate = replace(
                    proposal, candidate_id=f"S{step:04d}:{proposal.candidate_id}"
                )
                executed = apply_candidate(
                    node.basket,
                    step_candidate,
                    bid=quote.bid,
                    ask=quote.ask,
                    config=cfg,
                )
                pre_equity = node.basket.liquidation_equity(
                    quote.bid, quote.ask, cfg.estimated_exit_cost_per_lot
                )
                equity = executed.basket.liquidation_equity(
                    quote.bid, quote.ask, cfg.estimated_exit_cost_per_lot
                )
                curve = node.equity_curve
                if step > 0:
                    curve = curve + (pre_equity,)
                children.append(
                    _Node(
                        executed.basket,
                        node.candidate_ids + (step_candidate.candidate_id,),
                        curve + (equity,),
                    )
                )
        if not children:
            if truncated:
                break
            raise ValueError(
                f"candidate_provider returned no candidates at step {step}"
            )
        children.sort(key=lambda item: _node_rank(item, quote.bid, quote.ask, cfg))
        if len(children) > bound.beam_width:
            truncated = True
        beam = children[:bound.beam_width]
        if truncated and generated >= bound.max_nodes:
            break

    terminal_quote = quotes[depth - 1]
    results = tuple(
        _result(node, scenario_name, terminal_quote, cfg)
        for node in sorted(
            beam,
            key=lambda item: _node_rank(item, terminal_quote.bid, terminal_quote.ask, cfg),
        )
    )
    return SearchReport(
        scenario_name=scenario_name,
        results=results,
        expanded_nodes=expanded,
        generated_branches=generated,
        truncated=truncated,
        beam_width=bound.beam_width,
        depth=depth,
    )
