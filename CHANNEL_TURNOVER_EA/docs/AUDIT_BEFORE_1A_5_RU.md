# Исходный аудит перед ТЗ №1A-5

**Дата проверки:** 2026-12-08  
**Репозиторий:** `ic8812825-maker/chatgpt.com-codex`  
**Ветка:** `work`  
**Проверенный HEAD:** `073545d321bae4dbacaf73d2e400cae67ca1535d`  
**Режим:** `REAL_TRADING_ALLOWED=NO`, `EnableTrading=false`  
**Область проверки:** только `CHANNEL_TURNOVER_EA/`

## 1. Базовая точка

GitHub API подтвердил, что ветка `work` указывает на SHA `073545d321bae4dbacaf73d2e400cae67ca1535d`. Это тот же SHA, который был указан в предыдущем аудите. Корневой tree commit: `386698070fe5da512ffe5d676e7a4e0ee3be8ed1`.

В целевой директории найдено 78 объектов Git (файлы и каталоги). Дерево репозитория не было изменено до фиксации этого отчёта. Удалённое состояние GitHub доступно; локальный checkout и локальный `git status` в данной среде не использовались, поэтому утверждение о локальной чистоте рабочего дерева не делается.

## 2. Подтверждённые дефекты P0

### P0-1 — ошибка enum Registry

В `MQL5/Experts/ChannelTurnoverEA/Include/CT_PositionRegistry.mqh` объявлен элемент:
`CT_REGISTRY_DUPLICATE_SERVER_IDENTIFIER`.

Однако код вызывает `CT_REGISTRY_CONFLICT_DUPLICATE_SERVER_IDENTIFIER` в проверке повторяющихся server identifiers и в проверке повторного соответствия live position. Элемент с таким именем в enum не объявлен. Тот же неизвестный идентификатор используется в `MQL5/Scripts/CT_Registry_SelfTest.mq5`.

Это статически подтверждённая ошибка идентификатора. Фактический результат MetaEditor compile в этой проверке не получен; не утверждается, что компилятор запускался.

### P0-2 — Registry не персистентен

EA объявляет глобальные массивы:
- `g_registry[]`;
- `g_ticket_history[]`;
- `g_registry_conflicts[]`.

В просмотренном коде `OnInit` они не загружаются из долговременного хранилища. `CT_StateStore.mqh` не содержит сериализации этих массивов. После перезапуска логические позиции, их logical_id, роли, происхождение и история смены ticket не восстанавливаются из checkpoint.

### P0-3 — StateStore хранит только метаданные

`CT_StateStore.mqh` сохраняет два слота со следующими полями: версия, состояние автомата, cycle_id, generation, T1, T2, T3 и hash этих полей. Он не сохраняет:
- Registry и закрытые logical records;
- ticket history;
- ExecutionTracker и уникальные deal tickets;
- RebuildProtocol и operation_id;
- ссылки на исходные orders/deals;
- sequence событий и состояние replay/reconciliation.

Двухслотовая запись metadata не является согласованным checkpoint всего состояния EA.

### P0-4 — отсутствует History Reconciler

В просмотренных модулях нет компонента, который строит доказуемую цепочку:
`logical_id → исходный order → deal(s) → POSITION_IDENTIFIER → текущая позиция`.

`CT_AccountSnapshot.mqh` читает текущие позиции и pending orders, но не восстанавливает историю сделок и не вычисляет текущий объём логической позиции по уникальным deals. При изменении объёма Registry формирует конфликт и требует ручного разрешения, что безопасно, но не является восстановлением.

### P0-5 — отсутствует сквозная событийная интеграция

`OnTradeTransaction()` вызывает `CT_RegisterServerEvent()`, пишет диагностическое сообщение и проверяет здоровье журнала. Он не передаёт событие в ExecutionTracker, Registry, RebuildProtocol или StateStore и не запускает reconciliation истории/книги.

`CT_ExecutionTracker.mqh` хранит кумулятивный fill в памяти структуры, но не имеет устойчивого журнала уникальных deal tickets и не связан с EA callback. `CT_RebuildProtocol.mqh` — отдельная машина шагов без сериализации и восстановления.

### P0-6 — EventJournal может потерять событие при переполнении

В `CT_EventJournal.mqh` durable Global Variable записывается и сбрасывается до проверки `CT_EVENT_JOURNAL_CAPACITY`. Если массив уже заполнен, событие не добавляется в память, но durable key уже существует. Повторное событие будет отфильтровано как дубликат, хотя payload не сохранён. Код выставляет degraded flag, но уже потерянный факт не может быть восстановлен из этого журнала.

### P0-7 — неполная проверка cardinality и состояния Registry

`CT_RegistryResolveRoles()` проверяет одного survivor и по одной позиции двух целевых ролей в поколении, но не доказывает, что в цикле нет лишних активных logical positions либо позиций иных ролей/поколений. Результат нельзя использовать как доказательство точного состава всей книги без отдельной глобальной проверки.

### P0-8 — checkpoint сохраняется только при deinit

В `ChannelTurnoverEA.mq5` `CT_SaveCycleState()` вызывается из `OnDeinit()`. В просмотренном потоке нет согласованной записи после подтверждённых изменений состояния/позиции/исполнения. Аварийное завершение до deinit может оставить старое состояние.

### P0-9 — восстановление допускает только несколько грубых состояний

`CT_ControllerReconcileRestored()` сопоставляет часть состояний с количеством позиций/pending. Промежуточные состояния блокируются. Это fail-closed, но отсутствует восстановление operation-specific progress и история, позволяющая продолжить либо безопасно завершить незавершённую перестройку.

## 3. Безопасность исполнения

На проверенном исходнике:
- `REAL_TRADING_ALLOWED` определён как `0`;
- `EnableTrading` по умолчанию `false`;
- EA и gateway не содержат фактической отправки торговых запросов;
- `CT_TradeGateway.mqh` формирует планы, но не исполняет их;
- инициализация требует RETAIL_HEDGING и блокирует неизвестные same-symbol позиции/pending;
- неизвестные или несогласованные позиции приводят к `CT_STATE_ERROR_RECOVERY`.

Эти ограничения необходимо сохранить. Никакие торговые вызовы не добавлять в рамках ТЗ №1A-5.

## 4. Тесты и пределы подтверждения

В репозитории есть MQL5 self-test исходники, включая `CT_Registry_SelfTest.mq5`. Наличие файла не означает, что он скомпилирован или запущен. Дополнительно сам Registry self-test содержит тот же несуществующий enum identifier.

Статусы на момент исходного аудита:
- Статический просмотр исходников: выполнен частично по ключевым модулям.
- MetaEditor compile: `NOT RUN`.
- MT5 Strategy Tester: `NOT RUN`.
- Выполнение MQL5 self-tests: `NOT RUN`.
- Локальный git status: `NOT AVAILABLE` (локальный checkout не использовался).
- Сетевая ветка GitHub `work`: SHA подтверждён.

Python-тесты, если они существуют в репозитории, не заменяют компиляцию MQL5 и тестирование в MT5.

## 5. Архитектурный разрыв

Требуемая цепочка ТЗ №1A-5 пока не реализована:

`OnTradeTransaction → EventJournal → ExecutionTracker → PositionRegistry → RebuildProtocol → StateStore`

Для выполнения необходимы как минимум:
1. устранение enum/type defects и усиление Registry integrity;
2. сериализация полного набора logical records, включая закрытые записи и ticket history;
3. история orders/deals с дедупликацией по deal ticket и строгой проверкой symbol/magic/position identifier;
4. восстановление текущего объёма и статуса позиции из истории и текущей книги;
5. общий версионированный checkpoint с checksum, read-back и fail-closed поведением;
6. durable operation progress и reconciliation при потере/перестановке событий;
7. независимые fault-injection tests для crash, corruption, partial fills, duplicates, missing events и manual intervention.

## 6. Исходный вердикт

**PARTIAL — НЕ ПРИНЯТО.**

Существуют полезные read-only компоненты и безопасные fail-closed проверки, но P0-1…P0-9 не закрыты. Наличие текущего Registry snapshot reconciliation и двухслотового metadata StateStore нельзя трактовать как полноценную идентификацию/персистентность/аварийное восстановление.

Общий PASS по ТЗ №1A-5 невозможен, пока каждый P0 не будет реализован и проверен. MetaEditor и MT5 результаты должны оставаться явно `NOT RUN`, если фактический запуск недоступен.
