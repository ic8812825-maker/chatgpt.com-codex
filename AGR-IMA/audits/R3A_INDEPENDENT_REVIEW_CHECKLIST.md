# Пакет независимой проверки

Проверяемая версия — коммит, впервые добавивший этот документ, R3A-07. Его точный SHA указан во внешнем отчёте после сверки. Последний предок R3A-06 — `61e914993b8eac60918abf77bb898ed876d135ad`. Перед проверкой закрепить SHA R3A-07 и соблюдать GitHub-only.

1. Сверить [исходные замечания](R3A_INDEPENDENT_BASELINE.md), [нормативное происхождение](../contracts/R3A_CAPITAL_PROVENANCE.md), [автомат](../contracts/R3A_EXPENSE_LIFECYCLE.md), [фазы](../contracts/R3_PHASE_TRANSITIONS.md), [границы](../contracts/R3A_NOMINAL_COST_BOUNDARIES.md) и [политики](../contracts/R3A_SCENARIO_SEPARATION.md).
2. Пройти изменённые модули cost_model, capital_ledger, phase_transition, capital_events, conservation, capital_state, eligibility, price_geometry, nominal_transition, be_model. Сверить отличия и тесты по [коммитам](../releases/RELEASE_REGISTER.md).
3. Воспроизвести восемь контрпримеров из [матрицы](R3A_DEFECT_CLOSURE_MATRIX.md), включая 40→60, 40→20 и снятие 40, закрытие прибыльной H, фиктивный g на FLAT, перенос резерва и строгий BE в 600.
4. Проверить семь фаз, все отказные пары, расходы старой и новой корзин, mark и fill, начальный checkpoint, обе денежные невязки, пик и отсутствие будущих цен.
5. Сверить [доказательства](R3A_REQUIREMENTS_TRACEABILITY.md), независимость эталонов и [неисполненные тесты](../evidence/R3A_TEST_EXECUTION_STATUS.md).
6. Отдельно оценить [открытые вопросы](R3A_OPEN_QUESTIONS.md), допустимость ограничений номинала и будущего R4, а также достоверность исходных данных. Текущая проверка является статической самопроверкой.
