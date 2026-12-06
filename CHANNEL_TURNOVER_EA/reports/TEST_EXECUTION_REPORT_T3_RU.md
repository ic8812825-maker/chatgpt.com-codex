# Фактический запуск тестов — ТЗ №3
Python standard library reference module: tests/channel_turnover_t3_reference.py. Модуль создан в GitHub и event-model assertions выполнены в Python 3. Результат:
- PASS: 4 траектории × 5 значений A, T1–T20 (20 геометрических конфигураций).
- PASS: integer-tick chain на 20 000 координатах.
- PASS: upper/lower one-sided Bid/Ask.
- PASS: STOP partial 0.40+0.30 и LIMIT full 1.00.
- PASS: duplicate deal ticket idempotence.
- PASS: одинаковый набор deal facts при изменённом порядке доставки.
- PASS: одиночный fill не завершает пару.
- PASS: rejected sibling не завершает пару.
- PASS: restart event не создаёт новый fill.
- PASS: reconciliation snapshot заменяет локальное значение, а active remainder блокирует completion.
- PASS: ledger dedup, signed charges/rebate arithmetic.

Контрольные значения: geometry cases=20; верхняя пара [(true,false),(false,false),(false,false)]; нижняя пара аналогично; ledger realized gross=3, costs=1.55, floating=12, total=13.45.

MQL5 compile: NOT RUN. MetaEditor/MT5 Strategy Tester: NOT RUN. EA integration: NOT RUN. Broker-specific margin/tick value/fees/triggers: NOT TESTED. PASS относится только к независимым Python unit assertions; не переносить на MQL5/MT5. Модель не является полным эмулятором MT5 server transaction pipeline.