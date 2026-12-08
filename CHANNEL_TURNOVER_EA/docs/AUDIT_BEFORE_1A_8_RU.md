# Независимый аудит перед ТЗ №1A-8

Дата проверки: 2026-12-08  
Репозиторий: `ic8812825-maker/chatgpt.com-codex`  
Ветка: `work`  
Проверенный HEAD: `b00c75fdebac2cf28ed4c130aa6b846ff7de678a`  
Контрольная точка №1A-7: `b00c75fdebac2cf28ed4c130aa6b846ff7de678a`

## 1. Результат проверки исходной точки

Удалённая ветка `work` на момент проверки указывает точно на SHA контрольной точки. Родитель HEAD: `c6ce7c3856dd87918e50e034b567a1e4f847498a`. Изменения в рамках этого аудита до завершения проверки не вносились.

Основные проверенные файлы:

- `MQL5/Experts/ChannelTurnoverEA/ChannelTurnoverEA.mq5`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_EventJournal.mqh`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_SystemCheckpoint.mqh`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_CheckpointWriter.mqh`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_CheckpointLoader.mqh`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_ExecutionTracker.mqh`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_PositionRegistry.mqh`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_RebuildProtocol.mqh`
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_StrategyController.mqh`

В дереве на проверенном HEAD не обнаружены отдельные реализации `CT_EventWAL` или `CT_EventProcessor`.

## 2. Дефекты и доказательства

### AUD-8-01 — EventJournal не является Write-Ahead Log

**Файл:** `Include/CT_EventJournal.mqh`  
**Функции:** `CT_RegisterServerEvent`, `CT_EventJournalExport`, `CT_EventJournalRestore`

**Последовательность:** callback вызывает регистрацию; функция назначает sequence и помещает структуру в глобальный массив `g_ct_events). Затем данные могут попасть в SystemCheckpoint, но до этого момента существуют только в памяти.

**Причина:** отсутствуют файловые записи WAL, record framing, flush/read-back каждой записи и независимая проверка непрерывности журнала.

**Последствия:** авария до checkpoint теряет полученное уведомление. Текущий журнал не обеспечивает durable receipt до последующей обработки.

**Исправление:** определить единый WAL-протокол и только после подтверждённого append/read-back переводить envelope в DURABLE.

### AUD-8-02 — EventRecord не содержит достаточного фактического payload

**Файл:** `Include/CT_EventJournal.mqh`  
**Функции:** `CT_RegisterServerEvent`, `CT_EventOwnedByExpert`  
**Структура:** `CT_EventRecord`

**Последовательность:** событие сделки сводится к sequence/key/kind, order/deal/position tickets и time_msc. Проверка принадлежности читает часть полей сделки из истории, но эти значения не переносятся в envelope.

**Причина:** отсутствуют сохранённые факты, необходимые для независимого повторного применения и сравнения содержимого: как минимум deal type/entry, symbol, magic, volume, price и необходимые финансовые поля/время исполнения; отсутствуют версия payload и checksum содержимого.

**Последствия:** после перезапуска нельзя доказать, что повторное уведомление с тем же ticket имеет то же фактическое содержимое, и нельзя воспроизвести применение только из WAL.

**Исправление:** зафиксировать версионированный envelope из фактических полей транзакции/истории, различая notification и history-confirmed fact. Не заполнять отсутствующие поля предположениями.

### AUD-8-03 — Отсутствует EventProcessor и применение событий

**Файл:** `ChannelTurnoverEA.mq5`  
**Функция:** `OnTradeTransaction`

**Последовательность:** после успешного `CT_RegisterServerEvent` контроллер переводится в `CT_STATE_ERROR_RECOVERY`, увеличивается revision и вызывается `CT_CommitSystemCheckpoint`. Код не вызывает обработчик, который применяет событие к staging Registry/Tracker/Rebuild/Controller.

**Причина:** нет производственного EventProcessor и event-to-domain transition map.

**Последствия:** событие может быть записано как pending, но не приводит к подтверждённому изменению подсистем.

**Исправление:** до обработки определить для каждого типа факта точное доменное действие и его предусловия; затем реализовать единый processor над изолированным runtime aggregate.

### AUD-8-04 — Pending replay явно запрещён при старте

**Файл:** `ChannelTurnoverEA.mq5`  
**Функция:** `CT_ReconcileStagedCheckpoint`

**Последовательность:** после загрузки checkpoint функция немедленно возвращает false, если `ArraySize(cp.events)>0`. Этот отказ происходит до установки checkpoint и не запускает replay.

**Причина:** replay и reconciliation событий отсутствуют.

**Последствия:** checkpoint с pending events не может быть восстановлен до рабочего состояния. Система остаётся fail-closed, но не восстанавливает обработку.

**Исправление:** только после WAL, Processor и однозначной модели источников реализовать последовательный replay; при неоднозначности — RECOVERY_REQUIRED.

### AUD-8-05 — Durable acknowledgement не связан с checkpoint lifecycle

**Файл:** `Include/CT_EventJournal.mqh`, `ChannelTurnoverEA.mq5`  
**Функция:** `CT_EventJournalMarkCommittedThrough`

**Последовательность:** функция подтверждения существует, но production lifecycle после `CT_CheckpointWrite` её не вызывает. В callback после commit также отсутствует удаление/подтверждение committed prefix.

**Причина:** отсутствует единый commit protocol, связывающий эффекты, поколение checkpoint и acknowledgement.

**Последствия:** `event_committed_sequence` не продвигается вслед за реально сохранёнными эффектами; нет полного dedup ledger подтверждённых сделок.

**Исправление:** ACK должен быть производным от конкретного проверенного checkpoint generation и включённого в него ledger. Повторный вызов ACK должен быть идемпотентен.

### AUD-8-06 — Установка checkpoint меняет рабочие структуры до восстановления EventJournal

**Файл:** `ChannelTurnoverEA.mq5`  
**Функция:** `CT_InstallSystemCheckpoint`

**Последовательность:** функция копирует Registry, ticket history, deals, затем присваивает Tracker, Rebuild и Controller; только после этого вызывает `CT_EventJournalRestore`. При ошибке restore возвращается false, но рабочие структуры уже заменены.

**Причина:** нет полностью подготовленного install aggregate и предварительной проверки EventJournal на отдельном объекте.

**Последствия:** возможна частичная установка при ошибке позднего шага. Наличие блокировки контроллера не делает установку атомарной и не отменяет частичную замену.

**Исправление:** подготовить и проверить все компоненты вне runtime, затем установить единый aggregate одним управляемым шагом. Если MQL5 не позволяет атомарную замену — сохранять fail-closed recovery state и не заявлять атомарность.

### AUD-8-07 — Tracker не получает production events

**Файл:** `Include/CT_ExecutionTracker.mqh`, `ChannelTurnoverEA.mq5`

**Последовательность:** EA вызывает `CT_InitIdleTracker` при старте. В production callback и других runtime-функциях нет вызовов `CT_ExecutionInitLeg`, `CT_ExecutionApplyDeal`, `CT_ExecutionApplyCumulativeFill` или функций изменения статусов. Найденные вызовы `CT_ExecutionApplyDeal` и `CT_ExecutionInitLeg` находятся в self-test.

**Причина:** отсутствует production owner pair/leg и доказуемая связь server order/deal с tracked leg.

**Последствия:** сериализуемые поля Tracker не доказывают реальное наблюдение исполнения; runtime Tracker остаётся idle.

**Исправление:** сначала установить источник создания execution record и идентификаторы leg/order. Не создавать фиктивные legs из одного уведомления.

### AUD-8-08 — RebuildProtocol не связан с runtime событиями

**Файл:** `Include/CT_RebuildProtocol.mqh`, `ChannelTurnoverEA.mq5`

**Последовательность:** EA инициализирует `g_rebuild` как IDLE. В production-коде отсутствуют вызовы `CT_RebuildInit`, `CT_RebuildConfirmPair`, подтверждений закрытия, survivor и target book. Функции протокола существуют как переходы структуры, но фактические события к ним не подключены.

**Причина:** отсутствует источник rebuild operation и mapping подтверждённых серверных фактов в этапы протокола.

**Последствия:** checkpoint может сохранять искусственно пустой Rebuild state, не отражающий активный процесс.

**Исправление:** определить provenance каждого rebuild state и источники подтверждения; при неустановимой роли/связи переводить в RECOVERY_REQUIRED.

### AUD-8-09 — Идентификатор и дедупликация события недостаточны

**Файл:** `Include/CT_EventJournal.mqh`  
**Функция:** `CT_RegisterServerEvent`

**Последовательность:** ключом служит один ticket, а повтор определяется ограниченным сравнением kind/key/time_msc и tickets. Содержимого факта для checksum comparison нет; после очистки committed prefix постоянный ledger не сохраняется отдельно в checkpoint.

**Причина:** нет event ID с однозначным fingerprint фактического payload и долговечного DEAL_TICKET ledger.

**Последствия:** невозможно доказать эквивалентность/конфликт содержимого события на всём сроке жизни системы.

**Исправление:** хранить в checkpoint ledger ticket → event ID/payload checksum/sequence/generation/status; конфликтующий fingerprint переводить в CONFLICT.

### AUD-8-10 — Callback не реализует требуемый lifecycle

**Файл:** `ChannelTurnoverEA.mq5`  
**Функция:** `OnTradeTransaction`

**Последовательность:** callback либо регистрирует ограниченную запись и переводит controller в ERROR_RECOVERY, либо ничего не делает при повторе/непринадлежащем событии. Он не выполняет durable append, Processor, replay, history reconciliation и ACK.

**Причина:** текущая интеграция — fail-closed фиксация pending уведомления, а не pipeline.

**Последствия:** критерии P0-2, P0-3, P0-4 и P0-6 не выполнены.

**Исправление:** заменить последовательность только после проектирования и тестирования всех нижележащих компонентов.

### AUD-8-11 — Runtime revision не является полным mutation protocol

**Файл:** `ChannelTurnoverEA.mq5`  
**Функции:** `CT_BuildSystemCheckpoint`, `OnTick`

**Последовательность:** snapshot проверяет `g_runtime_revision` до/после копирования. Однако `OnTick` перед checkpoint вызывает reconciliation непосредственно на рабочих `g_registry` и `g_ticket_history`. Revision увеличивается в отдельных ветках, а не инкапсулирован каждым mutation API всех подсистем.

**Причина:** отсутствует единый владелец изменений и обязательное revision increment при каждой мутации.

**Последствия:** сравнение двух чисел само по себе не доказывает консистентность снимка и не защищает от частично изменённого runtime состояния.

**Исправление:** mutation protocol или единый runtime aggregate; все изменения — через staging и commit.

### AUD-8-12 — Checkpoint writer не решает WAL durability

**Файл:** `Include/CT_CheckpointWriter.mqh`, `Include/CT_CheckpointLoader.mqh`

**Последовательность:** writer записывает data slot, flush/read-back, затем commit record и повторно читает слот. Это подтверждает программный протокол чтения/записи, но не append-only WAL и не физическую сохранность при отказе файловой системы/питания.

**Причина:** checkpoint snapshot — не журнал предварительной фиксации событий; `FileFlush` не доказывает аппаратную устойчивость.

**Последствия:** нельзя подменять требуемый WAL текущим checkpoint writer и нельзя обещать power-loss durability.

**Исправление:** отдельный проверяемый WAL protocol с документированными границами гарантий; физическую durability не заявлять без внешнего доказательства.

## 3. Архитектурный блокер перед реализацией

Текущая архитектура не предоставляет достаточного production event-to-domain contract для Tracker и Rebuild:

1. Tracker не имеет production-created pair/leg, с которым можно однозначно связать уведомление order/deal.
2. RebuildProtocol не имеет production-created operation и не получает факты, подтверждающие его переходы.
3. EventRecord не содержит фактический payload, необходимый для replay и content-based deduplication.
4. Registry mutations и Tracker/Rebuild transitions не объединены общим staging aggregate.

Поэтому нельзя корректно реализовать общий EventProcessor, который «применяет событие ко всем подсистемам», не придумав недостающие связи и семантику. Это было бы именно тем обходом предположениями, который запрещён ТЗ.

**Решение аудита:** остановиться после Этапа 0. Не создавать WAL/Processor/replay заглушки и не подключать искусственные Tracker/Rebuild events. Следующий безопасный шаг — отдельное проектирование и утверждение production event/domain mapping и runtime aggregate contract; только после этого можно реализовывать P0-1…P0-7.

## 4. Что не проверено / не запускалось

- MetaEditor compile: NOT RUN.
- MT5 runtime / Strategy Tester: NOT RUN.
- MQL5 file I/O fault injection: NOT RUN.
- 40 сценариев ТЗ №1A-8: NOT RUN.
- Аппаратная power-loss durability: NOT PROVEN.
- Чистота локального дерева и `HEAD == origin/work`: не проверялись локальным git checkout; проверен только удалённый ref `work`.

## 5. Статусы на момент аудита

| Область | Статус | Основание |
|---|---|---|
| P0-1 Event lifecycle | BLOCKED | Envelope и state transitions не определены в production |
| P0-2 WAL | NOT IMPLEMENTED | EventJournal только in-memory |
| P0-3 EventProcessor | NOT IMPLEMENTED | Нет production apply path |
| P0-4 Replay | NOT IMPLEMENTED | Pending events отвергаются при reconciliation |
| P0-5 Dedup ledger | NOT IMPLEMENTED | Нет долговечного content-based DEAL_TICKET ledger |
| P0-6 Staged install | FAIL | Рабочие структуры меняются до EventJournal restore |
| P0-7 Tracker/Rebuild | BLOCKED | Нет production event producers/mapping |
| P0-8 Fault injection | NOT RUN | Исполняемые 40 сценариев отсутствуют |
| MQL5 compile/runtime | NOT RUN | MetaEditor/MT5 не запускались |

**Общий статус Этапа 0: FAIL / BLOCKED.** Реализацию следующих этапов не начинать до снятия архитектурного блокера. Это не приёмка ТЗ №1A-7 и не выполнение ТЗ №1A-8.
