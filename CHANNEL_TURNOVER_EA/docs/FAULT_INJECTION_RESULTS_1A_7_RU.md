# Fault injection results — ТЗ №1A-7

Фактическое исполнение: NOT RUN. MetaEditor и MT5 Strategy Tester не запускались.

Добавлены исполняемые исходники:
- CT_Checkpoint_RoundTrip_SelfTest.mq5 — полный объект с Registry, ticket history, Tracker, deals, Rebuild и EventJournal; serialize/deserialize и сравнение содержимого.
- CT_Checkpoint_Storage_SelfTest.mq5 — production Writer/Loader, два поколения, повреждение payload последнего слота, fallback к предыдущему и отказ при повреждении обоих payload.

Это тестовые исходники, а не результаты их запуска.

| ID | Сценарий | Исполняемый тест | Факт |
|---|---|---|---|
| RT-01 | Полный serialize/deserialize round-trip | RoundTrip self-test | NOT RUN |
| RT-02 | Сравнение Registry/ticket/deals/events | RoundTrip self-test | NOT RUN |
| ST-01 | Две последовательные фиксации | Storage self-test | NOT RUN |
| ST-02 | Повреждение payload последнего поколения | Storage self-test | NOT RUN |
| ST-03 | Fallback к предыдущему поколению | Storage self-test | NOT RUN |
| ST-04 | Повреждение обоих payload | Storage self-test | NOT RUN |
| FI-01..FI-30 | Полная матрица аварийных точек №1A-6 | Не доведена до исполняемого набора | NOT RUN |
| FI-31..FI-40 | Дополнительные сценарии №1A-7 | Полного набора нет | NOT RUN |

Ни один сценарий не объявляется PASS. Нужен запуск скриптов в MT5 с сохранением журналов и файловых артефактов.