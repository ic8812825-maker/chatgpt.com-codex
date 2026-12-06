# Фактический запуск тестов — ТЗ №3
В GitHub добавлен исходный модуль tests/channel_turnover_t3_reference.py (Python standard library, no trading APIs). Проверочные assertions из этого модуля были воспроизведены и фактически выполнены в изолированной Python 3 сессии; непосредственно загруженный GitHub-файл как отдельный процесс в среде не запускался. Поэтому статус относится к проверенным assertions/модели, а не к интеграции проекта.

Результаты:
- PASS: 4 траектории × 5 значений A, T1–T20 (20 геометрических конфигураций).
- PASS: integer-tick chain на 20 000 координатах.
- PASS: upper/lower one-sided Bid/Ask.
- PASS: STOP partial 0.40+0.30 и LIMIT full 1.00.
- PASS: duplicate deal ticket idempotence.
- PASS: одинаковый набор deal facts при изменённом порядке доставки.
- PASS: одиночный fill не завершает пару.
- PASS: rejected sibling не завершает пару.
- PASS: restart event не создаёт новый fill.
- PASS: reconciliation snapshot заменяет локальное значение, active remainder блокирует completion.
- PASS: ledger dedup, signed charges/rebate arithmetic.

Контрольные значения: geometry cases=20; upper/lower one-sided sequence [(true,false),(false,false),(false,false)]; ledger realized gross=3, costs=1.55, floating=12, total=13.45.

MQL5 compile: NOT RUN. MetaEditor/MT5 Strategy Tester: NOT RUN. EA integration: NOT RUN. Broker-specific margin/tick value/fees/triggers: NOT TESTED. Python PASS не переносится на MQL5/MT5; модель не является полным эмулятором MT5 transaction pipeline.