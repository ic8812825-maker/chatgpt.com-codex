# reference

На `241ee6337b751ba2027f199e2da665acad5760a3`.

| Файл | Байты | Объект Git | Назначение |
|---|---:|---|---|
| `reference/_ir_exact.py` | 207 | `c12fb411349513023676a68a75563cbf42eec4d5` | def rational |
| `reference/agf_cost_models.py` | 358 | `a003c55da1ffeaeea5379668eb64b066066f6e16` | def route_cost |
| `reference/agf_decay_laws.py` | 851 | `967aafc845b4ea707d4784d389dbdf90a7c49066` | def allocations, def loss_at |
| `reference/agf_dynamic_exposure.py` | 709 | `5908571f7e6b1a8841dcb0b606d4c31a59c53477` | Policy gets only the observed prefix; exposure applies to next interval. |
| `reference/agf_exposure_frontier.py` | 825 | `d824e64d334c5e0c46c89d14e30b444ccf9743ae` | def candidates |
| `reference/agf_funding_ledger.py` | 762 | `3d9b525ea21ddf5a56e10ba945d1591be531b1b0` | Steps contain gross loss and disjoint economic events (id, market, fill, fee). |
| `reference/agf_hybrid_optimizer.py` | 1674 | `611eeb8b0f68d5fe5f0969732abafc3acfd555e1` | Finite candidate benchmark with cost and reachability supplied by the model. |
| `reference/agf_independent_reference.py` | 627 | `17c6956e1368b0c2bbcd878f5984c5c498c2aab7` | def exact, def cbe |
| `reference/agf_multistep_recovery.py` | 723 | `51039aa3ca1b4136ccfdd3dcd9ff2d2cdf78210e` | def routes |
| `reference/agf_nonlinear_geometry.py` | 332 | `4c3da18dde65d6bc8547f1b34b3627b83d961d40` | def zone_integral |
| `reference/agf_optional_reversal.py` | 431 | `8c2c2510c7f8be8de2ab33258d25296a6d398f11` | Turnover lower bound for signed exposure, in matching lot units. |
| `reference/agf_partial_reversal.py` | 759 | `2b340562f15b7e05b535c0f7c0247edcebacda66` | def minimal_route, def add_entry |
| `reference/agf_price_geometry.py` | 535 | `80afa2ebbd8e2bb384dca0b57622b9d3bfa55895` | def boundaries, def adverse_anchors |
| `reference/agf_robust_bounds.py` | 625 | `0954a20a8adf857be8f8cbcaffd2d5524e627fe5` | def bounds, def admissible |
| `reference/agf_viability_kernel.py` | 678 | `64e2f9f85a2db989e319970235822867bacfe836` | Finite graph, active actions only; successful states are absorbing. |
| `reference/be_reference.py` | 512 | `5e6d230f7b74a54bf0430162e58537ee129b3136` | Solve a target using changes in marked wealth at two observations. |
| `reference/event_reference.py` | 849 | `21d8c82977360b19ba8ea03f75ef94dfc4f89a3a` | Independent plain-tuple event valuation from leg cash flows. |
| `reference/expense_reference.py` | 1011 | `8ce58804532e7aab07c205287b22da7fa325c527` | Independent fold of observed expense batches represented by plain records. |
| `reference/geometry_reference.py` | 644 | `007ecfaeb8c12f432c8e537cd8d3bbda70e63cae` | Independent valuation by the opening and closing price of each leg. |
| `reference/ir_asymmetric_geometry.py` | 1310 | `e29217b464a61dfe7146ede9466ff4289ff255a8` | First observed threshold; caller supplies path observations. |
| `reference/ir_exposure_optimizer.py` | 520 | `979aded8330f67241904d2c2bbf04e0c3c5ca47a` | def outcome |
| `reference/ir_funding_reference.py` | 657 | `fe52d6ed258b1fc6532450c20a6709152d7ac195` | Events are (identifier, market_pnl, fill_adjustment, cash_cost). |
| `reference/ir_global_optimizer.py` | 3217 | `5ff4c372a90facfea4ddaee6bebc3794cb086a3c` | Nominal frontier for the simultaneous route and one completed step. |
| `reference/ir_interphase_reference.py` | 514 | `dd28bb15204ecf5fab22aeaad9619cc70922d190` | Intervals are (signed exposure, price move, fill adjustment, cash, change in k). |
| `reference/ir_viability_kernel.py` | 2318 | `f664e0ae3b19939c63661f8d908efbd210582c03` | Finite-state active viability, no stop action and no empty outcome set. |
| `reference/irb_adaptive_exposure.py` | 1589 | `79a66a4e753110d482e66bd6df3967c6c85e035f` | Compare the full grid; continuation supplies a separately certified horizon. |
| `reference/irb_adaptive_geometry.py` | 1313 | `54696eaf771b6f7b27cd35668eb009545408c471` | Continuous paths confined to a fixed closed corridor. |
| `reference/irb_causal_viability.py` | 1143 | `60620263c19986ddc88c3512d2b489f06d0f266b` | Safe finite levels indexed by steps; selectors read current state only. |
| `reference/irb_discrete_geometry.py` | 943 | `c0f1cf8aa7b25410d25fd9c4b01e29ddce4a02c6` | def exact, def strict_be, def favorable_distance |
| `reference/irb_funding_ledger.py` | 761 | `06fa817bad15658ae6ca302b8234ff6777b465b3` | Each step is (gross adverse loss, additional disjoint realized economic events). |
| `reference/irb_independent_irl.py` | 529 | `05567a5701606819e5657c8bf66fc51600a0ed30` | def certificate |
| `reference/irb_interphase_optimizer.py` | 882 | `4a47579ef2da0cfb78c31b325a6ab29468eccd10` | Events: (net, delta mark, realized transfer, fill, cash cost, delta k). |
| `reference/irb_minimum_loss.py` | 2562 | `c5c5e3713c9cba9be73b9e05e38a7e0c8aa628d4` | Active cheapest-choice changes; limit is inclusive for grid BE. |
| `reference/irb_multistep_recovery.py` | 885 | `538875a0f1fc2fd2fd182aca71974e27eb4a0e5e` | Yield (number of F, total favorable variation, event path) for finite paths. |
| `reference/irb_partial_reversal.py` | 775 | `4c5ec117f41b13f54574bb9f887db42501d05394` | Signed legs keyed by immutable position identifiers; marks are unchanged. |
| `reference/irb_robust_bounds.py` | 992 | `9a1808ccb178c92855b60c7bc6171b9565f26bfb` | def loss_interval, def robust |
| `reference/irb_survival_horizon.py` | 3124 | `f2fccc10b7389bcbf04ca2f313f38ebdf407c7c8` | Exact finite nominal A route; goal keeps a feasible F entry after final A. |
| `reference/money_reference.py` | 770 | `980adc5224d69aa1f298f02329d40fd0ece787db` | Independent cash-flow representation using plain tuples. |
| `reference/r3b_independent_money.py` | 701 | `bb016443d58a821dd2add545e4d51d22006646f5` | Legs use signed hundredths of a lot. Money is in cents. |
| `reference/r3b_phase_geometry.py` | 395 | `a6255349bff24f45bdfa3dc167cd1c6a51629e48` | def pnl |
| `reference/r6_irb_discrete.py` | 2429 | `277c19eadc7b2e7105dc18eabc293925f113db20` | Exact finite-grid reset research; no execution or broker integration. |
| `reference/r7_graph_optimizer.py` | 2477 | `940cf9078877cffc03be7ff4bd35403f5c225f7b` | Optimal finite causal Pareto vectors: peak loss, total loss, turnover, cost, peak BE. |
| `reference/r7_outcome_kernel.py` | 2694 | `d485a35242fc3933a802791c920b28ce7931e45e` | Finite action graph: graph[state][action] is a tuple of reachable successors. |
| `reference/r7_robust_threshold.py` | 590 | `d692aad3504fc5c5d1554043d9af5ade3d11ca1e` | def minimum_exposure |
| `reference/r7_token_bounds.py` | 814 | `28fc5cd1d80c02e20418580ddff2695e842ba880` | def strict_horizon |
| `reference/r9_grid_route.py` | 2204 | `d15867e9fcc00e11ab3128c4e018351482b388d8` | Restricted deterministic fixed-mark route oracle; research only. |
| `reference/r9_ledger.py` | 3104 | `d36d96b02c9289390d501ebdb48feb13408dd39f` | Exact immutable liquidation ledger; research only, no execution adapter. |
| `reference/r9_pareto_route.py` | 2267 | `cfa4315788f5854a6b64771941292692e24907a0` | Exact Pareto search for the restricted R9 fixed-mark full-fill graph. |
| `reference/r9_phase_certificate.py` | 2382 | `05ff73644488c85c1f65b16f1eebe540a122f406` | Finite declared-outcome phase certificate, not an outcome generator. |
