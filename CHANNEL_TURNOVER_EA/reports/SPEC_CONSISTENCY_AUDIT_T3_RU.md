# Аудит согласованности — ТЗ №3
База work: 347c568d129483eaf2d91adaabec7bed6c8c6a66. Сверены MASTER_MANUAL_RU, SPEC_CONSISTENCY_AND_FIXES_RU, FOUR_SCENARIOS_T3_T6_NUMERIC_LEDGER_RU, OPEN_ITEMS_RU и 11 отчётов ТЗ №2.

| ID | Правило | Источник | Повторение | Результат |
|---|---|---|---|---|
| N01 | T1 BUY 1 + SELL 1 | MASTER §4 | SPEC consistency, numeric ledger | Совпадает; net=0 при общем entry. |
| N02 | T2 закрыть проигравшую сторону | MASTER §5 | SPEC consistency, OPEN items | Совпадает; фактический realized=-KA. |
| N03 | STOP малый по движению; LIMIT большой против движения | MASTER §§2.1,6 | CLOSED-02, T2 reports | Совпадает; 0.70/1.00 defaults, не жёсткие значения. |
| N04 | Верх: BUY STOP+SELL LIMIT; низ: SELL STOP+BUY LIMIT | MASTER §6 | OPEN05, MT5 compatibility | Совпадают типы, но не синхронность triggers. |
| N05 | На T3 обе позиции пары открыты, старая BIG сохранена | MASTER §7 | OPEN05, state matrix | Противоречие формулировок: мастер описывает оба fills как ожидаемое событие, OPEN05 допускает один fill/partial/reject. |
| N06 | После T3 одна пара на следующую точку | MASTER §8 | SPEC consistency | Совпадает как проектное правило. |
| N07 | T4+ закрыть дальнюю BIG и ближнюю SMALL, третью сохранить | MASTER §§9–10 | OPEN-03 | Невозможно однозначно выбрать BIG: одинаковая дистанция; остаётся открытым. |
| N08 | Завершённое состояние 3 позиции+2 pending | MASTER §§2,9–10 | state matrix, OPEN04/05/08 | Только целевой инвариант после сверки, не промежуточная гарантия. |
| N09 | T3 reversal=T1, continuation=T2±A; далее Tn=Tn-2 | MASTER §3 | SPEC consistency, CLOSED-01 | Согласовано; integer ticks проходят T20. |
| N10 | Actual включает T2 loss; analytical может исключать adjustment | FOUR_SCENARIOS, OPEN-06 | LEDGER contract | Согласовано при раздельных базах. |
| N11 | TOTAL=REALIZED_GROSS+FLOATING_GROSS-COSTS | LEDGER contract | Technical contract | Проектная конвенция; broker semantics не подтверждена. |
| N12 | DEAL_TICKET dedup | LEDGER contract | OPEN05, test scenarios | Согласовано, но ТЗ2 содержал план, не код. |
| N13 | Fail closed, no auto-liquidation | OPEN08 | state matrix | Согласовано как безопасное ограничение. |
| N14 | Нужен Hedging account | MT5 compatibility | technical contract | Логически необходимо; account не проверялся. |

## Выявленные противоречия
1. Достижение геометрической точки не означает исполнение обоих ордеров: trigger side зависит от Bid/Ask.
2. В документах смешиваются trigger, order activation, deal, full target volume и подтверждение перехода.
3. Слово «дальняя» не даёт уникальной BIG роли; предложения generation/lineage — не решение владельца.
4. A/B/C в OPEN04 — сравниваемые варианты, не утверждённый порядок.
5. Integer tick representation из OPEN07 — рекомендация, а не выбранный владельцем источник A.
6. Ledger contract — проектная формула, не доказанная семантика конкретного брокера.
7. SPEC_TEST_SCENARIOS_T2 — тест-план; тестового кода/прогона тогда не было.

## Вывод
Согласованы T1/T2, STOP/LIMIT роли, геометрия, раздельные actual/analytical базы. Не доказаны парная достижимость, выбор BIG, протокол перестройки, полная серверная событийная модель, broker ledger и ограниченность риска. Предложения программиста не повышены до нормативных правил.