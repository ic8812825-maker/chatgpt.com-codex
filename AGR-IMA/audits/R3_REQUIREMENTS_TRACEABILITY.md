# Итоговая трассировка R3

Все программные регрессии имеют статус NOT_RUN. Формулы и область проверки раскрыты в [исходной матрице требований](R3_REQUIREMENTS_MATRIX.md).

| R3 | Область | Публикация и проверка |
|---|---|---|
| 00–01 | База, владение, architecture | [База](R3_BASELINE_VERIFICATION.md), [состояние](../contracts/R3_STATE_OWNERSHIP.md) |
| 02 | Точные единицы | [exact_units](../agr_ima_math/exact_units.py), [тест](../tests/test_exact_units.py) |
| 03 | Пространство и доминирование | [Сертификат](R3_LOT_SPACE_CERTIFICATE.md), [тест](../tests/test_lot_space.py) |
| 04–06 | Позиции, ledger, расходы | [Ledger](../contracts/R3_CAPITAL_LEDGER.md), [позиции](../tests/test_positions.py), [ledger](../tests/test_capital_ledger.py), [расходы](../tests/test_cost_accounting.py) |
| 07–09 | Фазы, сохранение, цены | [Фазы](R3_PHASE_INVARIANTS.md), [инвариант](R3_CONSERVATION_THEOREM.md), [геометрия](R3_EXECUTION_GEOMETRY.md) |
| 10–11 | BE и просадка | [BE](R3_BE_CERTIFICATE.md), [просадка](R3_DRAWDOWN_CERTIFICATE.md) |
| 12–13 | Допустимость и A/F | [Тест guard](../tests/test_eligibility.py), [номинальный сертификат](R3_NOMINAL_TRANSITION_CERTIFICATE.md) |
| 14–16 | Контрпримеры, набор и исполнение | [Контрпримеры](R3_COUNTEREXAMPLES.md), [полный перебор](../tests/test_reference_equivalence.py), [исполнение](../evidence/R3_TEST_EXECUTION_STATUS.md) |
| 17–18 | Финансирование и интерфейс R4 | [Финансирование](../research/R3_STRUCTURAL_FINANCING_FOUNDATION.md), [Марковская достаточность](R3_MARKOV_SUFFICIENCY.md) |
| 19 | Итоговый аудит | [Вердикт](R3_FINAL_VERDICT.md), [дефекты](R3_DEFECT_REGISTER.md) |
