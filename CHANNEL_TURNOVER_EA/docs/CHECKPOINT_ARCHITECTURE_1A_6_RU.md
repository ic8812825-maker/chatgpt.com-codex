# Архитектура единого системного checkpoint — ТЗ №1A-6

**Статус исходной архитектуры:** BLOCKING GAP IDENTIFIED  
**Целевая модель:** один снимок одного поколения, один commit marker, единый recovery decision.

## 1. Главный принцип

Система не должна восстанавливать Registry из одного поколения, Controller из другого, а Tracker/EventJournal из RAM. Единицей восстановления является только полностью проверенный CT_SystemCheckpoint. Компонент считается восстановленным лишь после успешной валидации всего снимка и согласованной установки всех компонент в память.

Наличие CT_RegistryStore и CT_StateStore не является единым checkpoint. Они имеют независимые sequence, commit points и fallback logic. В рамках интеграции единый checkpoint должен стать единственным авторитетным источником runtime state. Старые хранилища сохраняются для совместимости/диагностики, но не должны независимо определять разные части runtime после перехода на единый протокол.

## 2. Состав CT_SystemCheckpoint

Заголовок:
- magic/version/schema_version;
- checkpoint_sequence и generation;
- symbol, magic, account login/server/company fingerprint;
- created_at, payload byte/record counts, checksum;
- состояние PREPARED либо COMMITTED (commit marker — отдельная завершающая запись/указатель, а не только поле в начале файла).

Полезная нагрузка:
1. Controller: state, cycle_id, generation, T1/T2/T3, все поля T2Evidence, role decision approval, recovery flags.
2. PositionRegistry: все logical records (active и closed) и ticket history.
3. ExecutionTracker: обе ноги, order tickets, направления, типы, requested/filled/remaining, статусы, deals_count.
4. Tracked deals: полный набор уникальных DEAL_TICKET с order ticket, POSITION_IDENTIFIER и volume.
5. RebuildProtocol: operation_id, cycle/from/to generation, stage, survivor/close logical IDs, все подтверждения.
6. EventJournal: next sequence, committed-through sequence, все ещё не подтверждённые события с полным набором полей.
7. Reconciliation metadata: snapshot time, history coverage/last processed deal marker, ownership fingerprint и флаги доказанности.

Ни один компонент не может быть опущен из-за отсутствия активной операции: отсутствие операции представляется валидным явным idle record, а не неинициализированной памятью.

## 3. Владение и последовательность

- Один coordinator владеет checkpoint sequence.
- Любая мутация durable state помечает систему dirty.
- Никакой компонент не устанавливает свой независимый active pointer.
- Событие не подтверждено durable, пока checkpoint с его effects и event sequence не прошёл полный commit/read-back.
- Восстановление сначала парсит и проверяет снимок во временные структуры. Только после проверки header, checksum, record counts, ссылок, диапазонов и межкомпонентных инвариантов допустима установка runtime state.
- После установки выполняется reconciliation с account book и broker history. Если факты расходятся, runtime остаётся в recovery; восстановление не означает разрешение на стратегический переход.

## 4. Межкомпонентные инварианты

1. Один checkpoint — один symbol/magic/account fingerprint.
2. Sequence строго возрастает; поколение не уменьшается.
3. Controller cycle/generation согласованы с Registry records и RebuildRecord.
4. Каждый active Registry record имеет уникальные logical_id и POSITION_IDENTIFIER; закрытые записи не имеют текущего ticket/volume.
5. Каждый tracked deal ticket уникален; ссылка order ticket соответствует leg, позиционный идентификатор не нулевой.
6. Сумма уникальных deal volumes не может превышать requested volume сверх tolerance; остаток согласован с filled/remaining.
7. FILLED требует remaining=0; terminal statuses не перезаписываются обычным fill update.
8. Rebuild logical IDs существуют в Registry и различны; подтверждённые этапы не противоречат stage.
9. Event sequence уникальна и монотонна; acknowledged-through не превышает checkpoint sequence/processed sequence.
10. Восстановленный active Registry согласуется с историей и текущей книгой. Невозможность доказать факт — recovery, не эвристика.

## 5. Слои

- Snapshot builder: копирует текущее runtime состояние в staging model; не меняет runtime.
- Validator: проверяет локальные и cross-component invariants.
- Serializer: детерминированно формирует единый payload.
- Slot writer: пишет только неактивное поколение, flush, закрывает handle.
- Read-back validator: заново читает файл и сравнивает header/counts/checksum/структуру.
- Commit selector: только после read-back публикует active sequence/slot.
- Recovery loader: выбирает одно однозначное committed поколение и загружает его целиком.
- Broker reconciler: сравнивает restored model с фактическими позициями, ордерами и историей.

## 6. Ограничения MQL5 и гарантии

Нельзя называть связку файловых операций и Terminal Global Variables ACID-транзакцией. FileFlush, FileClose, read-back и GlobalVariablesFlush повышают устойчивость, но не доказывают атомарность всех нижележащих операций при аппаратном сбое. Поэтому контракт — crash-tolerant two-slot protocol с явным commit selection и fail-closed recovery.

Terminal Global Variables хранят double; их нельзя использовать для точного хранения произвольных 64-bit ticket/sequence как чисел из-за ограниченной точности double. Tickets и полный payload должны оставаться строковыми/бинарными полями файла. В pointer допустим небольшой номер слота; sequence и checksum проверяются в самом файле.

## 7. Текущие разрывы исходной точки

В исходном HEAD:
- RegistryStore и StateStore независимы;
- Tracker и RebuildProtocol не сериализованы;
- EventJournal payload находится в RAM, а dedup marker пишется отдельно в Global Variables;
- callback не выполняет end-to-end processing/commit;
- OnDeinit делает отдельные сохранения;
- controller не восстанавливает T2Evidence и operation progress.

До фактического объединения и runtime fault injection P0 остаётся PARTIAL/FAIL, не PASS.
