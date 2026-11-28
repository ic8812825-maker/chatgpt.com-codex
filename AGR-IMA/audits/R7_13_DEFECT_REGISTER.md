# Дефекты и ограничения

| ID | Severity | Source | Claim / дефект / минимальный пример | Исправленный тезис и проверка | Impact / Status |
|---|---|---|---|---|---|
| R7-D01 | HIGH | [R6 Python L20–41](../reference/r6_irb_discrete.py#L20) | Публичный actions с d=−2,q=a=f=1,U=b=1 принимает L=−1 | new reset валидирует d≥0 и весь risk guard; test_reset_guards_and_overshoot | Ложный вход через helper; FIXED в новом API |
| R7-D02 | HIGH | [R6 Python L43](../reference/r6_irb_discrete.py#L43) | forged Action с L=−1 произвольно уменьшает U_A и пополняет b | пересчитывать L и G внутри валидируемого события | FIXED в новом API; solver исторически создаёт своё действие |
| R7-D03 | HIGH | [R6 Python L61](../reference/r6_irb_discrete.py#L61) | True при n=0,U=1; интерпретация как RECOVERED ложна | независимые статусы, test_separate_terminal_and_empty_outcomes | scope misuse, FIXED в новом API |
| R7-D04 | HIGH | [R6 Python State/actions](../reference/r6_irb_discrete.py#L7) | q=a=f grid не удостоверяет F в коридоре [−1,1], f=3 | явный O внешней модели и полные состояние/маржа; [аудит](R7_06_PYTHON_KERNEL_AUDIT.md) | scope, физическая применимость OPEN до данных |
| R7-D05 | MEDIUM | [R6 Python L54–68](../reference/r6_irb_discrete.py#L54) | рекурсивный all-A на большом n может исчерпать стек, без resource-статуса | итеративный graph, BLOCKED_RESOURCE, test_pareto_frontier_safety_and_resource_bound | FIXED в новом эталоне |
| R7-D06 | HIGH | [R6-03](../research/R6_IRB_03_FINITE_TURNOVER_OBSTRUCTION.md) | Утверждение без persistent U не следует: e=1,∆P=.5, U=1→.5 | условный вывод и отдельная sample-and-hold теорема [05](R7_05_SHARP_REACTIVATION_HORIZON.md) | scope; произвольная история UNPROVEN |
| R7-D07 | HIGH | [R6-00](../research/R6_IRB_00_LIMIT_ANCHOR_AND_LIQUIDATION.md) | Расширение B за предел якоря при q=.95 и ещё 100 A добавляет 95 | pre-limit only, exact closing или новый причинный режим; test_money_liquidation_and_limit_counterexamples | условный вывод исходника подтверждён, перенос REFUTED |

Четыре подтверждённых программных или интерфейсных дефекта устранены в новых исследовательских модулях. D04/D06/D07 фиксируют границы применения, а не переписывают исходные доказательства. Все динамические статусы NOT_RUN.
