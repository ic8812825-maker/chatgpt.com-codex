# Исходный аудит перед ТЗ №1A-6

**Дата проверки:** 2026-12-08  
**Репозиторий:** `ic8812825-maker/chatgpt.com-codex`  
**Ветка:** `work`  
**HEAD:** `1c005b6c066a59642e158dd7466a97f241894181`  
**Tree:** `ebbdb7a7bbac939956698f684a0cfb2e6d110fa4`  
**Предыдущая исходная точка №1A-5:** `073545d321bae4dbacaf73d2e400cae67ca1535d`  
**Compare:** 44 commits ahead, 0 behind; 15 changed paths, все внутри `CHANNEL_TURNOVER_EA/`.

## 1. Границы и метод проверки

Проверены удалённая ветка `work`, recursive Git tree, README, итоговый отчёт №1A-5, протокол checkpoint №1A-5, матрица fault injection №1A-5, Registry persistence и исходники ключевых модулей EA. Проверка выполнялась чтением GitHub; локальный checkout, локальный git status и локальный push не выполнялись.

Сверка compare от исходного SHA №1A-5 подтверждает 44 коммита и 15 изменённых файлов. Список изменённых путей в compare:
- `MQL5/Experts/ChannelTurnoverEA/ChannelTurnoverEA.mq5`;
- `Include/CT_EventJournal.mqh`;
- `Include/CT_ExecutionTracker.mqh`;
- `Include/CT_HistoryReconciler.mqh`;
- `Include/CT_PositionRegistry.mqh`;
- `Include/CT_RegistryStore.mqh`;
- три MQL5 self-test;
- шесть документов №1A-5.
Других путей compare не показал.

## 2. Подтверждённое состояние модулей

### 2.1 Registry и его отдельное хранилище

В исходниках существуют `CT_PositionRegistry.mqh`, `CT_RegistryStore.mqh` и `CT_HistoryReconciler.mqh`. Registry содержит logical_id, cycle/generation, роль, направление, исходные order/deal tickets, POSITION_IDENTIFIER, текущий ticket, объёмы и флаги активности/подтверждения identity. Store сериализует записи и ticket history в отдельные слоты с версией/checksum/read-back. HistoryReconciler сверяет lifecycle сделки с POSITION_IDENTIFIER и текущей книгой.

Это самостоятельное хранилище Registry, а не общий checkpoint системы. История и snapshot reconciliation не доказывают, что остальные подсистемы восстановлены из того же поколения.

### 2.2 StateStore и Controller

`CT_StateStore.mqh` хранит state, cycle_id, generation, T1/T2/T3 в наборе Terminal Global Variables. Есть два слота, hash и active-slot pointer. Формат не включает Registry, Tracker, RebuildProtocol или EventJournal. Чтение active slot при его повреждении переключается на fallback без общего cross-component sequence и без полной проверки всех компонент системы.

`CT_StrategyController.mqh` вызывает `CT_LoadCycleState` при инициализации и восстанавливает только перечисленные metadata поля. T2 evidence, role approval и operation progress не сериализованы этим форматом. Промежуточные состояния блокируются, а не возобновляются.

### 2.3 ExecutionTracker

`CT_ExecutionTracker.mqh` содержит статусы legs, requested/filled/remaining volumes, order ticket и массив `CT_TrackedDeal` на стороне вызывающего кода. Есть дедупликация deal ticket в `CT_ExecutionApplyDeal`, но сам Tracker и полный массив уникальных deals не входят в StateStore или RegistryStore. В inspected EA globals нет долговечного владельца полной модели Tracker, который был бы включён в единый snapshot.

### 2.4 RebuildProtocol

`CT_RebuildProtocol.mqh` содержит operation_id, cycle/generation, stage, logical IDs survivor/close targets и подтверждения этапов. Этот объект не сериализуется ни RegistryStore, ни StateStore. Поэтому после рестарта operation-specific progress не может быть восстановлен из общего durable снимка.

### 2.5 EventJournal

`CT_EventJournal.mqh` содержит фиксированную in-memory очередь и использует Terminal Global Variables для event dedup markers. Полный payload очереди, единая монотонная sequence и состояние подтверждения эффекта не сохраняются как часть одного checkpoint. Событийная дедупликация сама по себе не доказывает durable обработку.

### 2.6 EA lifecycle

В текущем `ChannelTurnoverEA.mq5`:
- `OnInit` отдельно загружает Registry Store, затем Controller загружает StateStore; общего восстановления одного поколения нет;
- reconciliation может изменить Registry и сохранить его отдельно;
- `OnDeinit` сначала отдельно сохраняет Registry, затем вызывает `CT_SaveCycleState`; возвращаемое значение последнего вызова не проверяется;
- `OnTradeTransaction` регистрирует событие и пишет лог; сквозного перехода EventJournal → Tracker → Registry → RebuildProtocol → unified checkpoint нет;
- при деградации EventJournal контроллер переводится в ERROR_RECOVERY, но это состояние не подтверждается общим checkpoint.

Это подтверждённые разрывы интеграции, а не предположения о поведении терминала.

## 3. Блокирующие дефекты исходной точки №1A-6

| ID | Дефект | Исходный статус |
|---|---|---|
| A6-01 | Нет единого `CT_SystemCheckpoint` со всеми компонентами | BLOCKING |
| A6-02 | RegistryStore и StateStore независимы, нет общего поколения | BLOCKING |
| A6-03 | Tracker/deal dedup state не сериализованы вместе с Registry | BLOCKING |
| A6-04 | RebuildProtocol operation progress не сохраняется | BLOCKING |
| A6-05 | EventJournal payload/sequence не входит в единый checkpoint | BLOCKING |
| A6-06 | Durable event acknowledgement не привязан к подтверждённому checkpoint | BLOCKING |
| A6-07 | OnInit восстанавливает подсистемы независимо | BLOCKING |
| A6-08 | OnDeinit выполняет раздельные сохранения; ошибка StateStore save игнорируется | BLOCKING |
| A6-09 | OnTradeTransaction не реализует сквозную обработку с единым commit | BLOCKING |
| A6-10 | Fault-injection matrix №1A-5 — спецификация, не исполняемые тесты | BLOCKING |

## 4. Безопасность

В прочитанном EA `REAL_TRADING_ALLOWED` задан как 0, `EnableTrading=false` по умолчанию; gateway используется как планировщик, а не исполнитель. В рамках №1A-6 торговые API не требуются и не должны добавляться. Этот аудит не является полным поиском всех запрещённых символов по каждому файлу и не заявляет runtime safety proof.

## 5. Тесты и ограничения доказательств

- GitHub branch/ref и tree read: выполнено.
- Сверка compare от исходной точки №1A-5: выполнена.
- Статический просмотр перечисленных ключевых модулей: выполнен.
- MetaEditor compile: NOT RUN.
- MQL5 self-tests: NOT RUN.
- MT5 Strategy Tester: NOT RUN.
- Реальные crash/fault injection на терминале: NOT RUN.
- Локальный git status / локальный HEAD: NOT AVAILABLE.

## 6. Исходный вердикт

**PARTIAL / NOT ACCEPTED — единый checkpoint отсутствует.** Наличие двух отдельных двухслотовых механизмов не образует атомарно согласованное состояние системы. До создания единого поколения, интеграции всех подсистем и проверки восстановления из единого источника нельзя объявлять P0 №1A-6 закрытым.
