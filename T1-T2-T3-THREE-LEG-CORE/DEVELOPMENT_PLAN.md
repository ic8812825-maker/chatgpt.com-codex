# План разработки — T1–T2–T3 Three-Leg Core

## Нормативная конструкция
T1: BUY 1.00 + SELL 1.00. При T2 выше T1 закрыть SELL, сохранить BUY, открыть BUY 0.20 + SELL 0.90. При T2 ниже T1 закрыть BUY, сохранить SELL, открыть SELL 0.20 + BUY 0.90. После полного исполнения T2-книги три позиции неизменны до контрольного ориентира включительно.

## Обязательное разграничение
Q_directional=+0.30 в обеих ветках. Рыночная экспозиция: вверх — **BUY 0.30**; вниз — **SELL 0.30**. Во второй ветке в качестве позиции писать именно SELL 0.30.

## Четыре сценария
1. T1→T2 вверх, разворот вниз к T3=P2−B.
2. T1→T2 вверх, продолжение вверх к верхнему BE=P2+H.
3. T1→T2 вниз, разворот вверх к T3=P2+B.
4. T1→T2 вниз, продолжение вниз к нижнему BE=P2−H.

Пусть s=sign(P2−P1), x=P−P2, u=sx. Полный gross ledger G=0.30Ksx=0.30Ku. На обратном движении к T3: u=−B, G=−0.30KB. На продолжении к ориентиру: u=+H, G=+0.30KH. H требует размера дефицита и модели расходов; одних лотов недостаточно. T2 — локальный gross BE до расходов.

## Этапы
- PLAN-008: полный realized+floating ledger — DONE в рамках идеализированной модели.
- PLAN-009: частная геометрия P3=P2−B — DONE только для этого частного участка; не трактовать как полный sweep разворота в обеих ветках.
- PLAN-009B: нормативная фиксация четырёх сценариев и направлений экспозиции — DONE.
- PLAN-010: независимый непрерывный gross sweep всех четырёх траекторий — PASS; 1 201 200 сравнений промежуточных точек, max absolute error 2.2737367544323206e-12. См. reports/PLAN-010_FOUR_SCENARIO_CONTINUOUS_SWEEP.md и verification/plan010_four_scenario_continuous_sweep.py.
- PLAN-011: параметрическая net-ledger модель и 9 исходных синтетических тестов; модель DRAFT, тесты NOT EXECUTED, broker validation NOT_ESTABLISHED. См. reports/PLAN-011_PARAMETERIZED_NET_LEDGER.md.
- PLAN-012: PARTIAL — при независимом просмотре усилен валидатор T2: закрытая исходная нога должна иметь отрицательный realized gross PnL. Добавлены 5 синтетических тестов (всего 14) для profitable-close rejection, parity estimate/actual close, четырёх траекторий с меняющимися quotes/FX, некорректных exit fills и Bid/Ask одной из открытых ног. Тесты всё ещё NOT EXECUTED; см. reports/PLAN-012_NET_LEDGER_COUNTEREXAMPLES.md.
- PLAN-013: PARTIAL — добавлен Decimal-based evaluator временного net-профиля по Bid/Ask, FX, incurred/exit costs, swap и прочим cashflows; добавлены 8 синтетических тестов для четырёх траекторий, внутренних min/max, нескольких zero-crossings и фиксации realized FX на момент закрытия в T2. Тесты NOT EXECUTED; см. reports/PLAN-013_NET_PATH_EXTREMA.md и verification/plan013_net_path_extrema.py.
- PLAN-014: PARTIAL — добавлена интервальная оценка net bounds при ограниченных gross/cumulative costs/swap/other cashflows; 8 синтетических тестов добавлены, NOT EXECUTED. Гарантированный BE на точке требует N_min≥0; гарантированное пересечение требует start N_max<0, end N_min≥0 и непрерывного пути. Per-step cost cap не ограничивает cumulative costs на неограниченном горизонте. См. reports/PLAN-014_BOUNDED_NET_GUARANTEES.md и verification/plan014_bounded_net_guarantees.py.
- Следующий шаг: получить фактический запуск Python/unittest PLAN-011—014; затем определить instrument/account/broker contract specs и проверить чувствительность при доказанных совместных ограничениях. Margin/risk checks — только после определения инструмента/счёта/брокера.

RESEARCH ONLY · REAL_TRADING_ALLOWED=NO.
