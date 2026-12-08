# Выполнение ТЗ №1A-5 — текущий отчёт

**Дата:** 2026-12-08  
**Ветка:** `work`  
**Разрешённая область:** только `CHANNEL_TURNOVER_EA/`  
**Режим:** `REAL_TRADING_ALLOWED=NO`, `EnableTrading=false`

## Контрольные точки

### Этап 0 — исходный аудит

Выполнен. Зафиксирован в `AUDIT_BEFORE_1A_5_RU.md`. Исходный HEAD: `073545d321bae4dbacaf73d2e400cae67ca1535d`.

### P0-1 — Registry defects

**PARTIAL / STATIC FIXED.**
- Исправлены два вызова несуществующего enum identifier.
- Self-test проверяет правильный тип duplicate identifier conflict.
- Role resolver требует ровно три активные logical positions в цикле и явную survivor role.
- Добавлен тест на лишнюю активную запись.
- MetaEditor compile не выполнялся.

### P0-2 — Registry persistence

**PARTIAL / SOURCE IMPLEMENTED.**
- Добавлен `CT_RegistryStore.mqh`.
- Сохраняются active и closed logical records, origin order/deal tickets, ticket history.
- Два слота, версия, checksum, read-back и проверка fallback.
- Подключена загрузка при старте и запись после изменений reconciliation/при корректном завершении.
- Добавлен `CT_RegistryStore_SelfTest.mq5`, включая цепочку нескольких смен ticket.
- Нет единого checkpoint всех подсистем; runtime test не выполнялся.

Подробности: `REGISTRY_PERSISTENCE_1A_5_RU.md`.

### P0-3 — History Reconciliation

**PARTIAL / SOURCE IMPLEMENTED.**
- Добавлен `CT_HistoryReconciler.mqh`.
- Проверяются origin order/deal, symbol/magic, POSITION_IDENTIFIER, fills, partial closes, итоговый остаток и текущая позиция.
- Подтверждённое полное закрытие сохраняется как closed logical record.
- Неизвестные/противоречивые данные ведут в ERROR_RECOVERY.
- Восстановление logical_id/role при утрате Registry не реализовано и не подменяется эвристикой.
- Реальные брокерские history cases и MT5 test не выполнялись.

Подробности: `HISTORY_RECONCILIATION_1A_5_RU.md`.

### P0-4 — Unified Checkpoint

**NOT IMPLEMENTED / BLOCKING.**
Registry Store и прежний StateStore независимы. ExecutionTracker, RebuildProtocol и EventJournal не сериализованы в единый sequence/checksum snapshot.

Подробности протокола и разрыва: `CHECKPOINT_PROTOCOL_1A_5_RU.md`.

### P0-5 — Event/Execution/Rebuild integration

**PARTIAL / NOT END-TO-END.**
- EventJournal больше не записывает durable dedup key при уже заполненном массиве.
- ExecutionTracker получил расширенные статусы CREATED/REQUESTED/WORKING/PARTIALLY_FILLED/FILLED/CANCEL_REQUESTED/CANCELLED/REJECTED/EXPIRED/CONFLICT/RECONCILIATION_REQUIRED.
- Добавлен helper учёта уникальных DEAL_TICKET и self-test исходник.
- Callback всё ещё не передаёт событие сквозным образом через EventJournal → ExecutionTracker → Registry → RebuildProtocol → единый StateStore.
- Durable payload/replay и operation checkpoint не завершены.

### P0-6 — Fault injection

**SPECIFICATION ONLY / NOT RUN.**
Создана матрица 30 сценариев. Исполняемые fault-injection tests не реализованы/не запускались.

Подробности: `FAULT_INJECTION_1A_5_RU.md`.

## Проверки безопасности и границ

- Статический поиск по 26 MQL5 `.mq5/.mqh` файлам не обнаружил вызовов `OrderSend`, `OrderSendAsync`, `PositionClose`, `PositionCloseBy`, `OrderDelete`, `OrderModify`, `OrderOpen`, `.Buy()` или `.Sell()`.
- Все изменения GitHub compare от исходного HEAD находятся внутри `CHANNEL_TURNOVER_EA/`.
- Нет изменений Ruleset.
- Нет заявлений о MetaEditor compile или MT5 Strategy Tester.

## Верификация

- GitHub read-back исходников: выполнен.
- Статические проверки идентификаторов и торговых API: выполнены в пределах перечисленных файлов.
- MetaEditor compile: **NOT RUN**.
- MQL5 self-tests: **NOT RUN**.
- MT5 Strategy Tester: **NOT RUN**.
- Аварийный fault injection: **NOT RUN**.

## Общий вердикт

**PARTIAL — ТЗ №1A-5 НЕ ПРИНЯТО.**

P0-1 исправлен статически, P0-2 и P0-3 имеют частичную реализацию в исходниках, P0-4 остаётся блокирующим, P0-5 не интегрирован end-to-end, fault-injection не выполнен. Общий PASS невозможен.

Нельзя включать реальную торговлю. Следующий обязательный этап — единый checkpoint, durable event replay и сквозная интеграция Tracker/Registry/RebuildProtocol, после чего независимые fault-injection тесты и фактическая MT5 компиляция/проверка.
