# Выполнение ТЗ №1A-6 — отчёт о фактическом состоянии

**Дата:** 2026-12-08  
**Репозиторий:** ic8812825-maker/chatgpt.com-codex  
**Ветка:** work  
**Область изменений:** только CHANNEL_TURNOVER_EA/  
**Режим:** REAL_TRADING_ALLOWED=NO; EnableTrading=false

## 1. Исходная точка

Исходный HEAD: 1c005b6c066a59642e158dd7466a97f241894181.  
Исходный tree: ebbdb7a7bbac939956698f684a0cfb2e6d110fa4.  
Предыдущая исходная точка №1A-5: 073545d321bae4dbacaf73d2e400cae67ca1535d.  
GitHub compare: 44 commits ahead, 0 behind, 15 changed paths; все пути находились в CHANNEL_TURNOVER_EA/.

## 2. Что фактически изменено в этом этапе

1. Добавлен docs/AUDIT_BEFORE_1A_6_RU.md — зафиксированы независимые RegistryStore/StateStore, отсутствие serialization Tracker/RebuildProtocol, in-memory EventJournal, отсутствие сквозной обработки callback и независимые OnDeinit saves.
2. Добавлен docs/CHECKPOINT_ARCHITECTURE_1A_6_RU.md — определена полная схема единого checkpoint и межкомпонентные инварианты.
3. Добавлен docs/CHECKPOINT_WRITE_PROTOCOL_1A_6_RU.md — определены two-slot write/read-back/commit selector и crash windows; без ложного обещания ACID.
4. Добавлен docs/CHECKPOINT_RECOVERY_PROTOCOL_1A_6_RU.md — описаны выбор единственного committed поколения, staged load, book/history reconciliation и fail-closed.
5. Добавлен docs/EVENT_DURABILITY_1A_6_RU.md — зафиксировано правило durable acknowledgement только после сохранения эффектов и sequence.
6. Добавлен docs/FAULT_INJECTION_RESULTS_1A_6_RU.md — 30 сценариев и честные NOT RUN.
7. Добавлен Include/CT_SystemCheckpoint.mqh с агрегатным заголовком CT_SystemCheckpoint и межкомпонентным валидатором для Registry/ticket history/Tracker deals/Rebuild/EventJournal. Это только schema/validation layer: коллекции передаются staging-массивами; единого serializer/writer/loader пока нет.\n8. Добавлен MQL5/Scripts/CT_SystemCheckpoint_SelfTest.mq5 для базовых проверок envelope/schema/counts/event sequence.\n9. Изменён Include/CT_EventJournal.mqh:
   - добавлен sequence и position_ticket;
   - DEAL_ADD дедуплицируется по deal_ticket;
   - удалена отдельная запись durable dedup marker в Terminal Global Variables;
   - добавлены export, restore и explicit committed-prefix acknowledgement;
   - restore требует непрерывную последовательность.
10. Добавлен MQL5/Scripts/CT_EventJournal_SelfTest.mq5 для sequence/export/ack/restore.
11. Изменён OnTradeTransaction: принятый owned event помещает Controller в ERROR_RECOVERY, пока единый durable checkpoint не интегрирован. Лог больше не выдаёт volatile queue за durable journal.

## 3. Что НЕ реализовано — блокирующие пункты

**P0-1 — единая модель CT_SystemCheckpoint: PARTIAL / SOURCE MODEL ADDED.** Добавлен aggregate header и validator для Controller, Registry/ticket history, Tracker/deals, RebuildProtocol и EventJournal. Но нет полного owned snapshot с коллекциями внутри одной сериализуемой модели, account fingerprint builder и доказанной полноты cross-component validation.

**P0-2 — единая запись: NOT IMPLEMENTED.** Нет единого writer/reader одного payload и общего commit selector для всех компонентов. RegistryStore и StateStore по-прежнему существуют независимо.

**P0-3 — единое восстановление: NOT IMPLEMENTED.** OnInit по-прежнему загружает RegistryStore и StateStore раздельно. Нет staged load полного snapshot с atomic-in-memory install.

**P0-4 — durable event end-to-end: PARTIAL.** Исправлен опасный independent dedup marker и добавлена последовательность pending events. Однако EventJournal пока остаётся in-memory; callback не применяет все эффекты через Tracker/Registry/Rebuild/Controller и не подтверждает их unified checkpoint. При новом событии EA fail-closed переводится в ERROR_RECOVERY.

**P0-5 — интеграция lifecycle: PARTIAL.** OnTradeTransaction консервативно блокирует дальнейшие переходы. OnInit/OnDeinit пока не переключены на единый checkpoint; старые независимые stores остаются.

**P0-6 — fault injection: NOT RUN.** Добавлен только self-test исходник EventJournal. 30 аварийных сценариев на реальном MT5 не выполнялись.

## 4. Инварианты и результаты

| Инвариант | Статус |
|---|---|
| Один snapshot включает все подсистемы | FAIL / NOT IMPLEMENTED |
| Один owner fingerprint и sequence | NOT IMPLEMENTED |
| Registry active/closed consistency | Existing local validation only |
| Tracker deals deduplicated and serialized | PARTIAL / no serialization |
| Rebuild IDs/stage serialized | NOT IMPLEMENTED |
| Event sequence monotonic in RAM | SOURCE IMPLEMENTED |
| Event acknowledgement only after unified commit | API added; no unified commit caller |
| No partial in-memory restore | NOT IMPLEMENTED |
| Broker history/book reconciliation | Existing partial implementation |
| Fail-closed on uncheckpointed callback | SOURCE IMPLEMENTED in OnTradeTransaction |

## 5. Безопасность

Изменения не добавляют торговых операций. Выполнен статический поиск запрещённых торговых вызовов в 27 исходных MQL5 .mq5/.mqh файлах исходного дерева: совпадений по проверенному списку OrderSend, OrderSendAsync, PositionClose, PositionCloseBy, OrderDelete, OrderModify, OrderOpen, .Buy и .Sell не найдено. Изменённые в ходе этапа EA и EventJournal перечитаны отдельно; торговых вызовов в них нет.

Это статический поиск конкретных токенов, не MetaEditor compilation и не runtime proof. REAL_TRADING_ALLOWED остаётся 0, EnableTrading=false. Не менялись стратегия, математика и торговая логика.

## 6. Верификация

- GitHub read-back исходников и документов: выполнен по созданным/изменённым файлам.
- Compare исходной точки №1A-5: выполнен.
- Статический поиск запрещённых торговых API: выполнен в исходных MQL5 файлах и повторно для изменённых EA/EventJournal.
- MQL5 EventJournal и SystemCheckpoint model self-test sources: добавлены, NOT RUN.
- MetaEditor compile: NOT RUN.
- MT5 Strategy Tester: NOT RUN.
- Реальные crash/fault injection: NOT RUN.
- Локальный git status и локальный HEAD: NOT AVAILABLE.
- Равенство HEAD и origin/work в локальном checkout: NOT VERIFIED.

## 7. Итоговый вердикт

**PARTIAL — ТЗ №1A-6 НЕ ВЫПОЛНЕНО И НЕ ПРИНЯТО.**

Выполнены аудит, архитектурные спецификации, важное исправление event durability semantics и тестовый исходник. Главная цель ТЗ — реализованный единый CT_SystemCheckpoint, общий crash-tolerant writer/loader и сквозная интеграция всех подсистем — остаётся не выполненной. Не объявлять общий PASS. Реальная торговля запрещена.

Следующий блокирующий этап разработки: реализовать агрегированную модель и сериализатор всех перечисленных компонент, подключить единый commit/recovery к OnInit/OnTradeTransaction/OnDeinit, после чего провести read-back, компиляцию MetaEditor и исполняемые fault injection на MT5. До этого event queue не должна называться durable.
