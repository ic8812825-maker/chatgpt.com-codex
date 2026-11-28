# tests

На `241ee6337b751ba2027f199e2da665acad5760a3`.

| Файл | Байты | Объект Git | Назначение |
|---|---:|---|---|
| `tests/independent_agf/test_agf_contracts.py` | 3831 | `c16e06696294f7ab88897a22903c26ac6fed2966` | def test_cbe_from_independent_geometric_sum, def test_strict_gate_and_fraction_validation, def test_decay |
| `tests/independent_ir/test_recovery_contracts.py` | 3279 | `792425698f70036f2c0dce49abd8e459fa61e79f` | def test_reduced_geometry_grid_and_directional_thresholds, def test_dynamic_envelope_and_cash_certificate |
| `tests/independent_irb/test_discrete_models.py` | 6117 | `6628e72a9817f8a7c4bee6b90cdeb2c91d0ca2de` | def test_discrete_minimum_against_full_pair_enumeration, def test_strict_grid_bounds, def test_find_least |
| `tests/independent_r3b/test_event_boundaries.py` | 1744 | `e791218daf1552eb42f1e0208ac437a04d0a2468` | def test_nominal_event_window_once_only_cost |
| `tests/independent_r3b/test_execution_attribution.py` | 2826 | `3814014b323b8214dc573b662133dc9c16158d0e` | def snapshot, def close, def test_embedded_amount_bound_and_zero_cash |
| `tests/independent_r3b/test_expenses_and_boundaries.py` | 2217 | `97de2f199f14e7a0e66fc387c414310add54989e` | def test_expense_terminal_keys_and_valuation_relief, def test_exact_threshold_grid_and_negative_deficit |
| `tests/independent_r3b/test_money_and_geometry.py` | 4982 | `630ef05a00577ce4df018173c5be4e643bb32a1a` | def test_all_nominal_pairs_against_leg_cash_flows, def trace, def test_all_49_phase_pairs_and_replay_acro |
| `tests/independent_r7/test_r7_certificates.py` | 5024 | `805945929acf26992aa8d98b42ca5a8511e8571d` | Independent small integer oracle by expanding finite contingent histories. |
| `tests/test_be_model.py` | 1719 | `edf9dc9de4c5da4ba6ae94372d193fa140275ae6` | def test_rational_modes_and_exact_thresholds, def test_four_monetary_bases, def test_nominal_be_rejects_i |
| `tests/test_capital_ledger.py` | 1010 | `df4fe42e673cdebbb63942d11985e8b4d0ac1fde` | def test_initial_coordinates_and_reserve_round_trip |
| `tests/test_capital_provenance.py` | 1411 | `e37c1270df5b756ffe24629828631dc63a1004c4` | def test_snapshot_and_event_provenance_are_distinct |
| `tests/test_conservation.py` | 1220 | `ad92c27aa747ccb9b15c806e572451af5e3956dc` | def test_realization_and_commuting_accounting_entries |
| `tests/test_cost_accounting.py` | 1623 | `2e16c9b5e148b51d6882334221cfb2b571247ac2` | def test_pending_becomes_actual_once, def test_embedded_spread_posts_zero_and_foreign_basket_is_rejected |
| `tests/test_counterexamples.py` | 677 | `792e37a674443bcdec10936f24a29d5b3d3e6641` | def test_same_net_does_not_fix_unpaired_exposure, def test_exact_600_and_zero_exposure_counterexamples |
| `tests/test_drawdown.py` | 780 | `b2ac9deb13f3cb3cf699f5341d5372fd86784356` | def test_peak_recovery_and_two_coordinate_identity |
| `tests/test_eligibility.py` | 1684 | `2e32caad37f1f6a29aad25b5288dba7a9468b448` | def make_state, def test_explicit_statuses_and_empty_set |
| `tests/test_event_conservation.py` | 2070 | `c4d0a6704bd95dfc11c02433b7db05a65abb6748` | def test_close_separates_reference_move_and_fill, def test_open_uses_fill_and_preserves_history_at_separa |
| `tests/test_exact_units.py` | 645 | `502b3f6dfeca4273eed20b2c9b7fd4275229aaf0` | def test_numeric_types_and_strict_boundary |
| `tests/test_expense_lifecycle.py` | 6149 | `4c16a4067652a57236c2d13058155788fe9721f6` | def book, def fee, def record |
| `tests/test_lot_space.py` | 740 | `ef4a89468b601e7877f5a39f209ecba0c3079b9b` | def test_complete_grid_and_representatives |
| `tests/test_nominal_cost_boundaries.py` | 945 | `13b1f6f410b71cff86c8d9437797c29855ec3807` | def test_nominal_cost_boundary_invariants |
| `tests/test_nominal_event_equivalence.py` | 3141 | `a9390f97e2bd794e3e62a9a1385a9e3b2560d3cf` | def fixture, def test_two_baskets_do_not_mix_costs_or_reset_capital, def test_wrong_category_cannot_attes |
| `tests/test_nominal_transition.py` | 881 | `d56de991973081e429bee232379ba3acad7de497` | def test_nominal_extrema_and_fixed_guard |
| `tests/test_phase_transitions.py` | 3742 | `febe4e24d66c809f9f8e8b6bee0435ef00cc9fe1` | def test_full_reversal_is_atomic_and_preserves_book_history, def test_closed_leg_cannot_leave_a_scoped_li |
| `tests/test_positions.py` | 750 | `495928d557210ef310f98f7c5c32f0e3be6ce535` | def test_individual_marks_and_mirror |
| `tests/test_price_geometry.py` | 913 | `0ad6ccfe5db7ecee4fab2d87bfb4788116b66e57` | def test_split_join_translate_and_flat_price_change, def test_fixed_words_and_leg_reference |
| `tests/test_r3a_boundaries.py` | 1155 | `598e4bb8a645289f3d98332218fde780fffdcdd5` | def test_strict_be_boundaries_on_exact_grid, def test_initial_drawdown_keeps_explicit_coordinate |
| `tests/test_r3a_phase_grid.py` | 5293 | `f5126b8824e58ea6cb07cee608b2b9ce91e3a927` | def path, def test_every_phase_pair_and_position_mutations, def test_single_unpaired_moves_mirror_transla |
| `tests/test_r9_grid_oracle.py` | 2459 | `aa2e3c6410a5d75e317e5bf375f703045809f1b5` | Independent exhaustive simple-path oracle on tiny deterministic grids. |
| `tests/test_r9_ledger_phase.py` | 1554 | `004ab173eeeb160c1a5f86f9f7bf1e3acc542037` | def test_compression, def test_reserved_liquidation, def test_open_and_remark |
| `tests/test_reference_equivalence.py` | 3159 | `ab48688c0f46c34320a60d76695c109b2db7ca74` | def test_all_15300_nominal_combinations_against_independent_leg_cash_flows |
| `tests/test_scenario_separation.py` | 2046 | `f940d03f91ee1a070cc028dde9e2de48f7ef9dd8` | def test_fixed_f_separates_unreachable_a_from_explicit_stress |
