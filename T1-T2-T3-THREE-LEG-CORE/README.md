# T1–T2–T3 Three-Leg Core

T1: BUY 1.00 + SELL 1.00. При P2>P1 закрыть SELL 1.00, сохранить BUY 1.00, открыть BUY 0.20 + SELL 0.90. При P2<P1 закрыть BUY 1.00, сохранить SELL 1.00, открыть SELL 0.20 + BUY 0.90. После T2 три позиции неизменны до контрольного ориентира включительно.

## Q и рыночная экспозиция
Q_directional=+0.30 в обеих ветках:
- вверх: BUY 1.00 + BUY 0.20 − SELL 0.90;
- вниз: SELL 1.00 + SELL 0.20 − BUY 0.90.

Обычная рыночная экспозиция: первая ветка — **BUY 0.30**; вторая — **SELL 0.30**. Во второй ветке писать именно SELL 0.30, не «−0.30 BUY».

## Четыре сценария
1. Вверх → вниз к T3=P1; B=A.
2. Вверх → продолжение вверх на H≥0 к направленному маркеру (не вычисленный BE).
3. Вниз → вверх к T3=P1; B=A.
4. Вниз → продолжение вниз на H≥0 к направленному маркеру (не вычисленный BE).

**Нормативная база текущего этапа — только OPEN ledger трёх позиций после T2:** G_open=K(A+0.30u). На T3=P1 (B=A) сценариев 1/3 OPEN=+0.70KA; при продолжении H сценариев 2/4 OPEN=K(A+0.30H). Первоначальный закрытый убыток −KA исключён. FULL ledger PLAN-017 — отдельная сверочная база, не подмена OPEN. H — направленный маркер, не вычисленный BE.

[PLAN-009B — четыре сценария и направления экспозиции](reports/PLAN-009B_FOUR_SCENARIO_DIRECTION_CONVENTION.md)

[PLAN-010 — независимый непрерывный sweep четырёх сценариев](reports/PLAN-010_FOUR_SCENARIO_CONTINUOUS_SWEEP.md) · [Regression script](verification/plan010_four_scenario_continuous_sweep.py)

[PLAN-011 — параметрический net-ledger](reports/PLAN-011_PARAMETERIZED_NET_LEDGER.md) · [Model](verification/plan011_net_ledger.py) · [Synthetic tests](tests/test_plan011_net_ledger.py) (изолированная проверка PLAN-019: 19 unit tests passed; полный checkout/CI не подтверждён)

[PLAN-012 — контрпримеры и временные ряды net-ledger](reports/PLAN-012_NET_LEDGER_COUNTEREXAMPLES.md) (PARTIAL; 14 тестовых методов, запуск не выполнен)

[PLAN-013 — поиск внутренних net-экстремумов](reports/PLAN-013_NET_PATH_EXTREMA.md) · [Analyzer](verification/plan013_net_path_extrema.py) · [Tests](tests/test_plan013_net_path_extrema.py) (8 тестов, NOT EXECUTED)

RESEARCH ONLY · REAL_TRADING_ALLOWED=NO.


## PLAN-014 — bounded net guarantees

Добавлены консервативные интервальные границы чистого результата: `N_min = G_min - C_inc_max - C_exit_max + S_min + O_min`; гарантированный BE на контрольной точке доказан только при `N_min >= 0`. Гарантированное пересечение требует строго отрицательной верхней границы в начале, неотрицательной нижней границы в конце и непрерывности пути. Ограничение расхода на шаг не ограничивает совокупные расходы на неограниченном горизонте. См. `reports/PLAN-014_BOUNDED_NET_GUARANTEES.md`. Восемь тестов добавлены, но NOT EXECUTED; broker validation NOT_ESTABLISHED; `REAL_TRADING_ALLOWED=NO`.

## PLAN-015 — текущий регистр четырёх сценариев (приоритет текущего этапа)

**Важно:** текущие формулы PLAN-015 считают только три открытые позиции после T2. Первоначальный закрытый убыточный ордер исключён из текущего результата и сохраняется отдельно для будущего этапа. Не смешивать с прежним full-operation ledger PLAN-008—014.

- Сценарии 1 и 3: T3=P1, поэтому B=A; результат трёх открытых ног в T3 **+0.70KA**.
- Сценарии 1/3 на промежуточном участке: G(B)=K(A−0.30B).
- Сценарии 2/4: продолжение цены в первом направлении; G(H)=K(A+0.30H).
- «Верхний/Нижний безубыток» сейчас означает только направление вверх/вниз, не вычисленный BE. Настоящий BE отложен; H не является решением BE.
- В T2 текущая открытая книга равна +KA, а не нулю. Прежний full-ledger T2=0 включает закрытый минус и является другой базой учёта.

Подробности: [PLAN-015](reports/PLAN-015_FOUR_SCENARIOS_OPEN_BOOK_LEDGER.md) · [Decimal regression script](verification/plan015_open_three_leg_scenarios.py) · [Tests](tests/test_plan015_open_three_leg_scenarios.py).

RESEARCH ONLY · REAL_TRADING_ALLOWED=NO.

## PLAN-016 — независимая проверка инвариантов
Подробный отчёт: [PLAN-016](reports/PLAN-016_OPEN_BOOK_INVARIANT_AUDIT.md). Для сценариев 1/3 доказано, что текущий open-book gross на всём участке T2→T3=P1 не опускается ниже +0.70KA; для сценариев 2/4 он растёт на +0.30K за каждый пункт продолжения. Первоначальный закрытый минус по-прежнему исключён. PLAN-019: 15 015 изолированных Decimal invariant checks; полный Git checkout/CI не подтверждён. См. verification/plan016_open_book_invariants.py и tests/test_plan016_open_book_invariants.py.

## PLAN-017 — раздельный open/full ledger
Отчёт: [PLAN-017](reports/PLAN-017_OPEN_VS_FULL_LEDGER_BRIDGE.md). Первоначальный закрытый минус возвращён только в отдельный FULL регистр и учитывается один раз. На T3 сценариев 1/3 OPEN=+0.70KA, FULL=−0.30KA. На T2 OPEN=+KA, FULL=0 gross до расходов. Тесты вошли в 19 passed unit tests изолированной проверки PLAN-019; полный checkout/CI не подтверждён.


## PLAN-018 — по-ноговый параметрический gross ledger
Отчёт: [PLAN-018](reports/PLAN-018_PER_LEG_PARAMETERIZED_LEDGER.md). Добавлены Decimal-модель отдельных ног и тесты сверки прямой суммы с OPEN/FULL формулами. Тест PLAN-018 вошёл в 19 passed unit tests PLAN-019; полный checkout/CI не подтверждён.


## PLAN-019 — результаты изолированной runtime-проверки
Отчёт: [PLAN-019](reports/PLAN-019_ISOLATED_RUNTIME_VALIDATION.md). В локальной изолированной копии: 19 unit tests passed, PLAN-015 — 1 616 Decimal checks, PLAN-016 — 15 015 Decimal checks. Это не полный Git checkout: clone остановился на DNS, GitHub Actions не подтверждён. Статус: isolated validation PASS / repository execution NOT CONFIRMED.


## PLAN-020
Отчёт: [PLAN-020](reports/PLAN-020_GROSS_LOSS_PROFIT_RATIOS.md). Для тех же четырёх сценариев выведены gross loss/gross profit и gross loss/net OPEN ratios, граничные значения возврата и порог H=5A/3. Добавлены независимая Decimal-проверка и unit tests. Конструкция, объёмы и сценарии не меняются. REAL_TRADING_ALLOWED=NO.


## PLAN-021 — точная карта порогов continuation

Для сценариев 2/4 при h=H/A: P/(KA)=1+1.20h, L/(KA)=0.90h, N/(KA)=1+0.30h. Обратные зависимости: для r=L/P, h=r/(0.90−1.20r), 0≤r<0.75; для q=L/N, h=q/(0.90−0.30q), 0≤q<3. Пороговые значения и предельные границы описаны в [PLAN-021](reports/PLAN-021_CONTINUATION_RATIO_THRESHOLDS.md). 75% от P и 300% от N — недостижимые при конечном H супремумы. Состав и объёмы трёх позиций и четыре сценария не меняются. RESEARCH ONLY · REAL_TRADING_ALLOWED=NO.


## PLAN-022 — сравнение при одинаковом валовом убытке

Для тех же четырёх сценариев общий диапазон абсолютного OPEN gross loss возврата 1/3 и продолжения 2/4 равен 0≤L≤0.20KA. При ℓ=L/(KA): возврат даёт P/(KA)=1−0.5ℓ и N/(KA)=1−1.5ℓ; продолжение — P/(KA)=1+(4/3)ℓ и N/(KA)=1+(1/3)ℓ. Поэтому при одинаковом L: **P_cont−P_ret=N_cont−N_ret=(11/6)L**. При одинаковом положительном N нет нетривиальной общей точки: диапазоны пересекаются только при N=KA, L=0. Подробности и ограничения — [PLAN-022](reports/PLAN-022_EQUAL_GROSS_LOSS_COMPARISON.md). Только идеализированный OPEN gross ledger; первоначальный закрытый убыток исключён; REAL_TRADING_ALLOWED=NO.


## PLAN-023 — независимый по-ноговый аудит четырёх сценариев

Отчёт: [PLAN-023](reports/PLAN-023_PER_LEG_FOUR_SCENARIOS.md) · [Decimal verifier](verification/plan023_per_leg_four_scenarios.py) · [Unit tests](tests/test_plan023_per_leg_four_scenarios.py). Проверяются знаки и PnL каждой из трёх открытых ног, P/L/N, зеркальность сценариев 1↔3 и 2↔4, граница сохранённой ноги в T3 и контрольные точки. Первая закрытая убыточная позиция исключена. Фактический запуск отражается отдельно от наличия тестовых файлов; broker validation не заявляется. REAL_TRADING_ALLOWED=NO.


## PLAN-024 — сравнительная геометрия четырёх сценариев

Отчёт: [PLAN-024](reports/PLAN-024_COMPARATIVE_GEOMETRY_FOUR_SCENARIOS.md) · [Decimal verifier](verification/plan024_comparative_geometry.py) · [Unit tests](tests/test_plan024_comparative_geometry.py). Сравнены возврат 1/3 и продолжение 2/4 при одинаковом нормированном расстоянии, одинаковом gross loss, одинаковой gross profit и одинаковом OPEN net. При одинаковом расстоянии x: continuation увеличивает P на 1.3x·KA, L на 0.7x·KA и N на 0.6x·KA. При одинаковом L: P и N continuation выше на (11/6)L. Равные P, равные N и равенство любых двух из P/L/N возможны только в T2. UP/DOWN пары остаются зеркальными. Только OPEN gross, без первого realized loss; тесты не объявляются запущенными без фактического запуска; REAL_TRADING_ALLOWED=NO.


## PLAN-025 — чувствительность к A и K
Отчёт: [PLAN-025](reports/PLAN-025_A_K_PARAMETER_SENSITIVITY.md) · [Decimal verifier](verification/plan025_parameter_sensitivity.py) · [Unit tests](tests/test_plan025_parameter_sensitivity.py). При любых A>0 и постоянном K>0 безразмерная геометрия четырёх сценариев неизменна; при фиксированных t=B/A или h=H/A все per-leg PnL и P/L/N пропорциональны KA. При фиксированном абсолютном B/H увеличение A меняет P и N с производной K, но не L. Изменение K масштабирует все денежные значения одинаково. Переменный K по пути не моделируется. Первый закрытый убыток исключён; сценарии, позиции и лоты не меняются. Файлы тестов добавлены, запуск/CI не заявляется. REAL_TRADING_ALLOWED=NO.


## PLAN-026 — предельные и численные границы
Отчёт: [PLAN-026](reports/PLAN-026_ASYMPTOTIC_AND_NUMERIC_BOUNDARIES.md) · [Decimal verifier](verification/plan026_asymptotic_numeric_boundaries.py) · [Unit tests](tests/test_plan026_asymptotic_numeric_boundaries.py). Разобраны пределы A→0+, A→∞, K→0+ и K→∞, совместное масштабирование KA/KH и область допустимости возврата при фиксированном B. При A→0+ и фиксированном H>0 continuation L/P→0.75 и L/N→3, но эти пределы не достигаются при конечном A. При фиксированных B/H и A→∞ обе доли стремятся к нулю. В PLAN-025 добавлена проверка конечности Decimal-входов. Тесты добавлены, CI не заявляется. REAL_TRADING_ALLOWED=NO.


## PLAN-027 — устойчивость OPEN net
Отчёт: [PLAN-027](reports/PLAN-027_NET_SUBTRACTION_STABILITY.md) · [Fraction/Decimal verifier](verification/plan027_net_subtraction_stability.py) · [Unit tests](tests/test_plan027_net_subtraction_stability.py). Важное уточнение: в разрешённых траекториях P и L не могут стать сколь угодно близкими. Для возврата κ=(P+L)/N≤11/7; для continuation κ<7 (супремум 7 при H/A→∞). Поэтому cancellation amplification ограничено геометрией, хотя округление входов, арифметика и переполнение остаются отдельными рисками. Добавлен независимый Fraction oracle для проверки Decimal вычислений. Запуск/CI не заявляется; REAL_TRADING_ALLOWED=NO.


## PLAN-028 — символическая граница расходов
Отчёт: [PLAN-028](reports/PLAN-028_SYMBOLIC_COST_ENVELOPE.md) · [Decimal verifier](verification/plan028_symbolic_cost_envelope.py) · [Unit tests](tests/test_plan028_symbolic_cost_envelope.py). Введён только символический совокупный расход C≥0 для трёх OPEN ног: N_net=N_gross−C. Возврат: cost headroom KA(1−0.30t), минимум на T3 — 0.70KA. Continuation: KA(1+0.30h). Фактические расходы и брокерские параметры не подставлены; первый закрытый убыток исключён. Тесты добавлены, запуск/CI не заявляется. REAL_TRADING_ALLOWED=NO.


## PLAN-029 — по-ноговый net-ledger
Отчёт: [PLAN-029](reports/PLAN-029_PER_LEG_NET_LEDGER.md) · [Decimal verifier](verification/plan029_per_leg_net_ledger.py) · [Unit tests](tests/test_plan029_per_leg_net_ledger.py). Раскрыты расходы e1/e2/e3 по трём неизменным OPEN ногам, включая документированное распределение общей стоимости. Агрегатный net зависит от суммы C=e1+e2+e3, но net-знак каждой ноги — от отдельной аллокации. На T3 нога 1.00 имеет gross=0 и становится net-отрицательной при любом e1>0, хотя агрегат может оставаться положительным; при B>0 нога 0.20 на возврате отрицательна, а при H>0 нога 0.90 отрицательна на продолжении. Первый закрытый убыток исключён; четыре сценария и лоты не меняются. Тесты добавлены, запуск/CI не заявляется. REAL_TRADING_ALLOWED=NO.


## PLAN-030 — область допустимых расходов
Отчёт: [PLAN-030](reports/PLAN-030_COST_FEASIBILITY_REGION.md) · [Decimal verifier](verification/plan030_cost_feasibility.py) · [Unit tests](tests/test_plan030_cost_feasibility.py). Построена совместная область условий агрегатного OPEN net>=0 и net>=0 для выбранных защищаемых ног. На возврате при B>0 защищаемы только ноги 1.00 и 0.90; нога 0.20 структурно убыточна. На продолжении при H>0 защищаемы только ноги 1.00 и 0.20; нога 0.90 структурно убыточна. Для заданной аллокации точные границы: c_i+alpha_i*S<=g_i для каждой защищаемой ноги и sum(c_i)+S<=G_open для агрегата. T3 требует e1=0 для защиты ноги 1.00; T2 требует нулевых расходов для защиты всех ног. Аллокация должна следовать заранее определённой учётной политике. Первый закрытый убыток исключён; четыре сценария и лоты неизменны. Тесты добавлены, запуск/CI не заявляется. REAL_TRADING_ALLOWED=NO.


## PLAN-031 — сквозные границы расходов на полном пути
Отчёт: [PLAN-031](reports/PLAN-031_PATH_WIDE_COST_BOUNDS.md) · [Decimal verifier](verification/plan031_path_wide_cost_bounds.py) · [Unit tests](tests/test_plan031_path_wide_cost_bounds.py). Для фиксированных назначенных расходов C агрегатный минимум возврата на T3 равен 0.70KA, продолжения — KA; общая гарантия неотрицательного OPEN net на всех четырёх сценариях требует C<=0.70KA. По-ноговая гарантия eligible ног на всём возврате требует e1=e3=0; на всём продолжении — e1<=KA и e2=0. Одновременная защита eligible ног обоих типов путей требует e1=e2=e3=0. Это не ограничение агрегатной модели, а более сильное требование по-ноговой гарантии. Расходы, растущие со временем/расстоянием, требуют отдельной поточечной модели. Тесты добавлены, запуск/CI не заявляется. Первый закрытый убыток исключён; REAL_TRADING_ALLOWED=NO.


## PLAN-032 — итоговый вердикт по всей трёхпозиционной OPEN-конструкции

**МАТЕМАТИЧЕСКИ ДОКАЗАНО В ИДЕАЛЬНОЙ МОДЕЛИ:** на всём рассматриваемом участке каждого из четырёх утверждённых сценариев сумма gross PnL трёх открытых позиций строго положительна. Сценарии 1/3: минимум +0.70KA в T3=P1; сценарии 2/4: минимум +KA в T2, далее +0.30K на пункт продолжения. Ни один сценарий не является убыточным по сумме трёх OPEN-позиций. Первоначальная закрытая убыточная позиция полностью исключена; расходы не учитываются. Это не доказательство FULL-ledger или net-положительности после расходов. Подробное доказательство: [PLAN-032](reports/PLAN-032_OPEN_THREE_LEG_FINAL_VERDICT.md).


## PLAN-033 — универсальное символическое доказательство четырёх сценариев

Отчёт: [PLAN-033](reports/PLAN-033_UNIVERSAL_SYMBOLIC_PROOF.md) · [Exact Fraction verifier](verification/plan033_universal_symbolic_proof.py) · [Unit tests](tests/test_plan033_universal_symbolic_proof.py). Для любого абсолютного уровня P₁, обоих направлений s∈{−1,+1}, A>0, K>0 и каждой допустимой точки четырёх сценариев доказано тождество G_OPEN=K(A+0.30u). Зависимость от P₁ и направления s сокращается; UP/DOWN ветки строго зеркальны. На возврате 0≤B≤A: G=K(A−0.30B)≥0.70KA>0; на продолжении H≥0: G=K(A+0.30H)≥KA>0. Формальные нули лежат вне допустимых участков. Проверяющий скрипт использует точные Fraction и покрывает 1 320 комбинаций сетки плюс три контрольные точки; добавлены unit tests. Наличие тестов не означает, что они запущены в полном Git checkout или CI. Первоначальная закрытая позиция исключена; только три OPEN позиции, фиксированные объёмы 1.00/0.20/0.90; REAL_TRADING_ALLOWED=NO.


## PLAN-034 — аудит согласованности нормативных документов

Проверена согласованность схем с текущими PLAN-015/032/033. Исправлены обе схемы: T3 теперь явно совпадает с T1 (P3=P1, B=A), H не обозначается как вычисленный BE, а формулы показывают только OPEN PnL трёх позиций. Ранние документы с недостигаемым T3, B>A или FULL-ledger сохранены как исторические материалы и не подменяют текущую спецификацию. См. [PLAN-034](reports/PLAN-034_NORMATIVE_DOCUMENT_CONSISTENCY_AUDIT.md), [основную схему](diagrams/T1_T2_T3_SCHEMATIC.md) и [подробную схему](diagrams/T1_T2_T3_DETAILED_SCHEMATIC.md). Тесты PLAN-033/034 не объявляются запущенными; REAL_TRADING_ALLOWED=NO.


## PLAN-035 — пятый этап после T3 (четыре варианта)

Отчёт: [PLAN-035](reports/PLAN-035_SCENARIO5_FOUR_PATHS_AND_RETRACEMENTS.md) · [Exact Fraction verifier](verification/plan035_scenario5_four_paths.py) · [Unit tests](tests/test_plan035_scenario5_four_paths.py). После строго заданных операций в T3 проверены четыре варианта: (1) Сценарий 1 → движение вверх к T4 без касания; (2) Сценарий 1 → продолжение вниз; (3) Сценарий 3 → движение вниз к T4 без касания; (4) Сценарий 3 → продолжение вверх. Для вариантов 1/3: OPEN (=K(0.90A-0.30x)), (0\le x<A), строго (>0.60KA); сводный результат с закрытием 0.20 в T3 (>0.40KA). Для вариантов 2/4: OPEN (=K(0.90A+0.30y)), (y\ge0), не менее (0.90KA); сводный результат не менее (0.70KA). Произвольные обратные колебания внутри соответствующей области не меняют формулы: PnL зависит от текущей цены, а не от длины/истории пути. Первая убыточная позиция T2 исключена; T4 не касается и не проходится. Verifier/tests добавлены, полный checkout/CI не заявляется; REAL_TRADING_ALLOWED=NO.


## PLAN-040 — дискретная оптимизация новых лотов при фиксированных upstream L/R

Отчёт: [PLAN-040](reports/PLAN-040_DISCRETE_LOT_OPTIMIZATION.md) · [Exact Fraction verifier](verification/plan040_discrete_lot_optimization.py) · [Unit tests](tests/test_plan040_discrete_lot_optimization.py). При неизменных L=0.90 и R=0.20 выведено точное условие 0.20≤M−S≤0.90 и непрерывный баланс D*=0.55. Для фиксированных Q и общего шага δ доказано условие чётности решётки: n=Q/δ и k=(M−S)/δ должны иметь одинаковую чётность. Контрольный пример Q=1.00: при δ=0.01 два равных дискретных оптимума (M,S)=(0.77,0.23) и (0.78,0.22), min(α,β)=0.34; при δ=0.005 достигается (0.775,0.225), min=0.35. Это иллюстративные шаги, не параметры брокера. Тесты добавлены, но фактический запуск полного checkout/CI не подтверждён. REAL_TRADING_ALLOWED=NO.
