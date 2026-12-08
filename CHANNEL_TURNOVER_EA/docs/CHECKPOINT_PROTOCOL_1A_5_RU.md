# Единый checkpoint — протокол ТЗ №1A-5

**Статус:** DESIGN CONTRACT / IMPLEMENTATION NOT COMPLETE

## 1. Требование

Checkpoint должен быть единым согласованным снимком одного поколения состояния, а не несколькими независимыми записями Registry и StateMachine.

Обязательные компоненты:
- checkpoint version, sequence/generation, symbol, magic, account login/server fingerprint;
- Controller/StateMachine state, cycle_id, generation, T1/T2/T3 и T2 evidence;
- все logical records, включая закрытые, и ticket history;
- ExecutionTracker: обе ноги, order tickets, requested/filled/remaining volumes, statuses, уникальные deal tickets;
- RebuildProtocol: operation_id, поколения, survivor/close logical IDs, текущая стадия и подтверждения;
- EventJournal: sequence и полный payload каждого ещё не сверенного события;
- checksum, counts, schema version и признак завершённой записи.

## 2. Требуемый алгоритм записи

1. Определить неактивный слот, не повреждая последнюю подтверждённую копию.
2. Сериализовать все компоненты в один payload с единым checkpoint sequence.
3. Записать временный файл, выполнить FileFlush и закрыть handle.
4. Прочитать временный файл обратно; проверить версию, длину, checksum, все записи и межкомпонентные ссылки.
5. Переместить проверенный файл в неактивный слот.
6. Повторно прочитать и проверить конечный файл.
7. Только затем переключить active pointer на новый slot/sequence и выполнить GlobalVariablesFlush.
8. Повторно прочитать active pointer. При любой ошибке предыдущий подтверждённый слот должен оставаться доступным.
9. При старте проверить оба слота независимо. Если active pointer повреждён, допускается выбор только полностью валидного слота с однозначным sequence; если валидного снимка нет — ERROR_RECOVERY.

Нельзя заявлять ACID/атомарность, если файловая система/терминал не гарантирует транзакционность комбинации FileMove и Global Variables. Корректная формулировка — crash-tolerant two-slot protocol с read-back и fail-closed recovery.

## 3. Межкомпонентные инварианты

- Все компоненты принадлежат одному symbol/magic/account fingerprint.
- Registry generation/cycle согласованы с Controller.
- Каждая tracked leg с order_ticket имеет соответствующие deals и cumulative volume.
- Каждая незавершённая операция RebuildProtocol ссылается только на существующие logical_id.
- Event sequence строго возрастает и не имеет необъяснимых пропусков внутри сохранённой очереди.
- Сохранённые active logical positions и серверная книга проходят reconciliation.
- Checkpoint не может объявляться завершённым, если хотя бы один компонент не сериализован или не проверен.

## 4. Текущее состояние исходников

На текущем этапе добавлен отдельный Registry Store с двумя слотами и read-back. Существующий `CT_StateStore.mqh` по-прежнему хранит только metadata автомата. Registry Store и StateStore не объединены в общий снимок. ExecutionTracker и RebuildProtocol не сериализованы, EventJournal не входит в единый durable checkpoint.

Поэтому **P0-4 остаётся NOT IMPLEMENTED / BLOCKING**. Наличие двух независимых двухслотовых хранилищ не является единым checkpoint.
