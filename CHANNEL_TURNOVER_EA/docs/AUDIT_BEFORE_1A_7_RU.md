# Исходный аудит перед ТЗ №1A-7

**Дата:** 2026-12-08  
**Репозиторий:** ic8812825-maker/chatgpt.com-codex  
**Ветка:** work  
**Фактический HEAD до изменений:** a5b6872e06f0f1dabc0df6111b0d4855ee83f0f3  
**Tree:** 740d75dd6677779f517d3addf75e7fc9dec7eaca  
**Ориентир из ТЗ:** совпал с фактическим HEAD.

## 1. Проверка истории и границ

GitHub compare от исходного HEAD №1A-6 `1c005b6c066a59642e158dd7466a97f241894181` до текущего HEAD:
- 17 commits ahead, 0 behind;
- 12 изменённых/добавленных путей;
- все 12 находятся в `CHANNEL_TURNOVER_EA/`;
- merge base совпадает с исходным SHA №1A-6.
Получены все 17 commit SHA и сообщения; история не переписывалась. Полный список приведён в отчёте №1A-7 после завершения.

## 2. Проверенные исходники

Прочитаны:
- `MQL5/Experts/ChannelTurnoverEA/ChannelTurnoverEA.mq5`;
- `Include/CT_SystemCheckpoint.mqh`;
- `Include/CT_EventJournal.mqh`;
- `Include/CT_PositionRegistry.mqh`;
- `Include/CT_RegistryStore.mqh`;
- `Include/CT_ExecutionTracker.mqh`;
- `Include/CT_RebuildProtocol.mqh`;
- `Include/CT_StateStore.mqh`;
- `Include/CT_StrategyController.mqh`;
- `Include/CT_Types.mqh`;
- два self-test исходника и семь документов №1A-6.

## 3. Критические обнаруженные дефекты

### AUD-1 — некорректные буквальные `\\n` в MQL5 исходниках

В `ChannelTurnoverEA.mq5`, строка 29, директива include физически содержит последовательность backslash+n между двумя директивами:
`#include "Include/CT_StrategyController.mqh"\\n#include "Include/CT_SystemCheckpoint.mqh"`

В `CT_SystemCheckpoint.mqh`, строка 84, оператор присваивания также содержит буквальную последовательность backslash+n внутри строки кода:
`CT_LogicalPosition r;\\n      r=registry[i];`

Это не перенос строки, а два символа в исходнике. Оба участка синтаксически некорректны и блокируют корректную компиляцию. Исправить на реальные переводы строк до дальнейшей реализации. Это дефект изменений №1A-6, а не новый дефект предлагаемой архитектуры.

### AUD-2 — CT_SystemCheckpoint не является полной моделью данных

Текущая структура содержит заголовок, Controller-поля, Tracker/Rebuild scalar structs и только счётчики массивов. Registry, ticket history, deals и pending events не являются членами checkpoint: они передаются валидатору отдельными массивами. Следовательно, объект checkpoint сам по себе не владеет данными и не может быть сериализован как единое полное состояние.

### AUD-3 — отсутствуют runtime owners для Tracker и Rebuild

В EA глобально объявлены Controller, account snapshot, broker positions/pending, Registry, ticket history и conflicts. Отдельных runtime объектов `CT_TrackedPair`, коллекции `CT_TrackedDeal` и `CT_RebuildRecord` в EA нет. Модули Tracker/Rebuild содержат функции над переданными структурами, но в текущем жизненном цикле не найдены полноценные runtime-инстансы, которые можно было бы snapshot/restore. Нельзя создавать checkpoint с искусственными значениями и объявлять это восстановлением активной подсистемы. Для текущего non-trading scaffold допустим только явно определённый idle state, доказанный отсутствием незавершённых объектов; любой неизвестный/непредставимый runtime state должен блокировать commit.

### AUD-4 — независимые writer paths остаются в рабочем lifecycle

- `CT_ControllerInit` вызывает `CT_LoadCycleState` (Global Variables StateStore).
- `OnInit` вызывает RegistryStore load отдельно от Controller state load.
- `OnInit` при изменениях reconciliation вызывает `CT_RegistryStoreSave`.
- `OnTick` при изменениях reconciliation вызывает `CT_RegistryStoreSave`.
- `OnDeinit` вызывает `CT_RegistryStoreSave` и отдельно `CT_SaveCycleState`.
Таким образом, данные могут принадлежать разным commit moments и поколениям.

### AUD-5 — EventJournal остаётся volatile

EventJournal содержит статический RAM-массив на 4096 записей. Есть sequence, экспорт, restore и mark-committed API, но в EA не вызываются export/restore/mark-committed. В `OnTradeTransaction` событие только добавляется и контроллер переводится в ERROR_RECOVERY. Сам callback не обрабатывает effects и не делает unified checkpoint. Это fail-closed, но не durable event integration.

### AUD-6 — предыдущие хранилища имеют слабую commit semantics

RegistryStore записывает slot и затем меняет один Global Variable active pointer; read path fallback-читает другой slot. StateStore имеет сходную схему и independent pointer. Ни одно не подтверждает полную системную транзакцию. Эти механизмы могут быть сохранены как legacy/diagnostic, но не должны участвовать в новом authoritative lifecycle после успешной интеграции единого checkpoint.

## 4. Подсистемы и источники данных

| Подсистема | Реальный источник | Текущая фиксация | Требуемое поведение |
|---|---|---|---|
| Controller | `g_controller` | StateStore Global Variables | Snapshot/restore только через unified checkpoint |
| Registry | `g_registry[]`, `g_ticket_history[]` | RegistryStore file + pointer | Массивы включить внутрь checkpoint |
| Tracker | `CT_TrackedPair`, `CT_TrackedDeal[]` типы/функции | Отдельного runtime owner в EA не найдено | Явный empty/idle доказуемый state либо RECOVERY_REQUIRED |
| Rebuild | `CT_RebuildRecord` тип/функции | Отдельного runtime owner в EA не найдено | Явный idle state либо RECOVERY_REQUIRED |
| StateStore | Controller state/cycle/generation/points | Global Variables slots | Поля перенести в checkpoint |
| EventJournal | статический массив, sequence/watermark | Только RAM | Массив и watermark включить в checkpoint |
| Account book | `CT_AccountSnapshot` и broker API reads | Не сохраняется как источник истины | Только reconciliation, не подмена durable strategy state |

## 5. Исправления архитектуры, обязательные до Writer

1. Единая модель должна владеть динамическими коллекциями, а не только их count.
2. Serializer должен сериализовать каждое поле явно, без `FileWriteStruct` для строк/динамических массивов.
3. Для MQL5 TXT/CSV escaping нельзя полагаться на delimiter-only split: строки должны иметь length-prefix либо строгое экранирование; предпочтительно бинарный canonical stream с явными lengths и кодировкой.
4. Commit evidence не должен зависеть от единственного mutable active pointer. Предусмотреть два независимых подтверждающих файла/записи с checksum и ссылкой на exact payload. Выбор последнего generation — только при однозначном порядке и валидной паре.
5. Нужен изолированный staging object и staged arrays. Рабочие массивы не заменять до полной валидации payload и book/history reconciliation.
6. Runtime state Tracker/Rebuild должен быть явно idle и доказуемо пустым в текущем EA. Нельзя «восстанавливать» отсутствующие объекты путём выдумывания полей.

## 6. Предполагаемые файлы изменений

Обязательные:
- `MQL5/Experts/ChannelTurnoverEA/Include/CT_SystemCheckpoint.mqh`;
- новые `CT_CheckpointSerializer.mqh`, `CT_CheckpointWriter.mqh`, `CT_CheckpointLoader.mqh` (Deserializer допустимо объединить с Serializer);
- `MQL5/Experts/ChannelTurnoverEA/ChannelTurnoverEA.mq5`;
- `Include/CT_EventJournal.mqh`;
- `Include/CT_StrategyController.mqh` только если нужно исключить независимую загрузку StateStore;
- self-test scripts для производственных Serializer/Writer/Loader.
Документы:
- семь документов, перечисленных в разделе 14 ТЗ №1A-7.

Не менять стратегию, торговую математику, другие директории или GitHub Ruleset. MetaEditor/MT5 доступность должна быть отдельно проверена; пока фактический запуск не выполнен, compilation и runtime tests остаются NOT RUN.

## 7. Итог исходного аудита

**Блокирующие дефекты подтверждены.** Два буквальных `\\n` делают текущие исходники синтаксически некорректными. Кроме того, текущий checkpoint не владеет коллекциями, а Tracker/Rebuild не имеют runtime owner в EA. До реализации Writer эти несоответствия должны быть устранены явно; нельзя выдавать счётчики/искусственные пустые структуры за полное восстановление.
