# Протокол записи единого checkpoint — ТЗ №1A-6

**Целевой статус:** протокол реализации; не является доказательством уже реализованного runtime поведения.

## 1. Снимок и согласованность

1. На входе writer блокирует повторный/реентерабельный commit.
2. Копирует все компоненты в staging snapshot с единым новым sequence.
3. Сверяет owner fingerprint и все локальные/cross-component invariants.
4. Сериализует один canonical payload. Ни RegistryStore, ни StateStore не могут независимо подтвердить часть этого поколения.
5. Любая ошибка builder/validator/serializer отменяет commit без изменения предыдущего committed generation.

## 2. Two-slot write

Пусть S — последний подтверждённый слот, N — другой слот.

1. Проверить, что S действительно читается и валиден. Если активный указатель указывает на повреждённый слот, сначала однозначно определить валидный fallback; при неоднозначности — отказ.
2. Сформировать temp-файл N с header PREPARED, полным payload, record counts и checksum.
3. Записать temp, проверить результат записи, выполнить FileFlush и FileClose.
4. Повторно открыть temp и выполнить полную проверку парсинга, schema, counts, checksum и межкомпонентных инвариантов.
5. Переместить temp в неактивный N, не затрагивая S.
6. Повторно прочитать N с диска и выполнить полную проверку.
7. Только после read-back опубликовать active-slot selector на N и выполнить GlobalVariablesFlush.
8. Повторно прочитать selector и убедиться, что он указывает на N. При сбое selector S остаётся пригодным fallback; N не считается подтверждённым до однозначной проверки commit selection.
9. Вернуть успех вызывающему коду. Только после этого разрешено пометить включённые в снимок события durable/acknowledged.

## 3. Формат и checksum

- Header содержит magic, schema version, sequence, generation, owner fingerprint, payload length, counts, checksum.
- Checksum вычисляется по canonical payload и ключевым полям header, исключая само поле checksum и mutable commit selector.
- Строковые поля экранируются однозначно; запрещено полагаться на неэкранированный разделитель.
- Числа сериализуются с достаточной точностью и round-trip validation.
- Tickets и POSITION_IDENTIFIER сериализуются без преобразования через double.
- Парсер обязан отклонять лишние/недостающие записи, неизвестные обязательные типы, дублирующие ключи и trailing garbage.

## 4. Crash windows

| Окно | Требуемое восстановление |
|---|---|
| До temp | Старый S |
| Во время temp | Игнорировать неполный temp; S |
| После flush, до read-back | S; temp не committed |
| После read-back, до move | S |
| После move, до selector | S; N может быть валиден, но не подтверждён |
| Во время selector update | Выбирать только однозначно подтверждённое поколение; иначе RECOVERY |
| После selector flush | Перепроверить N целиком; при сомнении RECOVERY |
| После подтверждения N | N authoritative; S оставить как fallback |

Если невозможно доказать, какой слот был committed, запрещено выбирать «самый новый» только по большему sequence без доказанного commit marker/selector semantics.

## 5. Ошибки

Любая ошибка сборки, сериализации, записи, flush, read-back, checksum, selector update или повторного чтения переводит coordinator в persistence-failed/recovery-required. Необходимо сохранить последний подтверждённый слот и не подтверждать событие durable.

## 6. Негарантируемое

Протокол не обещает атомарность файловой системы, устойчивость к отказу накопителя, корректность брокерской истории или exactly-once delivery callback. Он обеспечивает проверяемый commit boundary на уровне приложения. Exactly-once эффект достигается только идемпотентной обработкой фактов (DEAL_TICKET) и durable checkpoint эффекта вместе с sequence.
