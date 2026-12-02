# T1–T2–T3 Three-Leg Core

T1: BUY 1.00 + SELL 1.00. При P2>P1 закрыть SELL 1.00, сохранить BUY 1.00, открыть BUY 0.20 + SELL 0.90. При P2<P1 закрыть BUY 1.00, сохранить SELL 1.00, открыть SELL 0.20 + BUY 0.90. После T2 три позиции неизменны до контрольного ориентира включительно.

## Q и рыночная экспозиция
Q_directional=+0.30 в обеих ветках:
- вверх: BUY 1.00 + BUY 0.20 − SELL 0.90;
- вниз: SELL 1.00 + SELL 0.20 − BUY 0.90.

Обычная рыночная экспозиция: первая ветка — **BUY 0.30**; вторая — **SELL 0.30**. Во второй ветке писать именно SELL 0.30, не «−0.30 BUY».

## Четыре сценария
1. Вверх → вниз к T3=P2−B.
2. Вверх → дальше вверх к верхнему BE=P2+H.
3. Вниз → вверх к T3=P2+B.
4. Вниз → дальше вниз к нижнему BE=P2−H.

При s=sign(P2−P1), x=P−P2 полный gross G=0.30Ksx. С u=sx: обратное движение к T3 (u=−B) даёт −0.30KB в обеих ветках; продолжение к заданному BE (u=+H) даёт +0.30KH. H требует целевого дефицита и модели расходов; T2 — gross BE до расходов.

[PLAN-009B — четыре сценария и направления экспозиции](reports/PLAN-009B_FOUR_SCENARIO_DIRECTION_CONVENTION.md)

[PLAN-010 — независимый непрерывный sweep четырёх сценариев](reports/PLAN-010_FOUR_SCENARIO_CONTINUOUS_SWEEP.md) · [Regression script](verification/plan010_four_scenario_continuous_sweep.py)

[PLAN-011 — параметрический net-ledger](reports/PLAN-011_PARAMETERIZED_NET_LEDGER.md) · [Model](verification/plan011_net_ledger.py) · [Synthetic tests](tests/test_plan011_net_ledger.py) (ещё не запускались)

[PLAN-012 — контрпримеры и временные ряды net-ledger](reports/PLAN-012_NET_LEDGER_COUNTEREXAMPLES.md) (PARTIAL; 14 тестовых методов, запуск не выполнен)

[PLAN-013 — поиск внутренних net-экстремумов](reports/PLAN-013_NET_PATH_EXTREMA.md) · [Analyzer](verification/plan013_net_path_extrema.py) · [Tests](tests/test_plan013_net_path_extrema.py) (8 тестов, NOT EXECUTED)

RESEARCH ONLY · REAL_TRADING_ALLOWED=NO.


## PLAN-014 — bounded net guarantees

Добавлены консервативные интервальные границы чистого результата: `N_min = G_min - C_inc_max - C_exit_max + S_min + O_min`; гарантированный BE на контрольной точке доказан только при `N_min >= 0`. Гарантированное пересечение требует строго отрицательной верхней границы в начале, неотрицательной нижней границы в конце и непрерывности пути. Ограничение расхода на шаг не ограничивает совокупные расходы на неограниченном горизонте. См. `reports/PLAN-014_BOUNDED_NET_GUARANTEES.md`. Восемь тестов добавлены, но NOT EXECUTED; broker validation NOT_ESTABLISHED; `REAL_TRADING_ALLOWED=NO`.
