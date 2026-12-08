# Результаты fault injection — ТЗ №1A-6

**Фактический статус на момент этого отчёта:** NOT RUN.  
Матрица ниже фиксирует критерии, а не выдуманные результаты.

| № | Сценарий | Ожидаемое поведение | Факт |
|---:|---|---|---|
| 01 | Crash до создания temp | Сохранить старый committed slot | NOT RUN |
| 02 | Crash во время temp write | Игнорировать неполный temp | NOT RUN |
| 03 | Crash после FileFlush, до read-back | Старый слот authoritative | NOT RUN |
| 04 | Crash после read-back, до move | Старый слот authoritative | NOT RUN |
| 05 | Crash после move, до selector | Новый слот не считать committed | NOT RUN |
| 06 | Crash во время selector update | Однозначный commit либо RECOVERY | NOT RUN |
| 07 | Crash после selector flush | Полностью проверить новый слот | NOT RUN |
| 08 | Повреждение active slot | Только доказанный fallback | NOT RUN |
| 09 | Повреждение обоих слотов | RECOVERY_FAILED, не пустой старт | NOT RUN |
| 10 | Неизвестная schema version | Отказ загрузки | NOT RUN |
| 11 | Неверный checksum | Отказ слота | NOT RUN |
| 12 | Неверный record count | Отказ слота | NOT RUN |
| 13 | Повторный DEAL_ADD с тем же ticket/time | Один эффект | NOT RUN |
| 14 | Повторный DEAL_ADD с тем же ticket, другим time | Один эффект | NOT RUN |
| 15 | Пропущенный callback DEAL_ADD | Найти deal в истории и replay | NOT RUN |
| 16 | Два fills одного order | Суммировать уникальные deals | NOT RUN |
| 17 | Partial fill 25% | Сохранить остаток, не FILLED | NOT RUN |
| 18 | Partial fill 50% | Сохранить остаток, не FILLED | NOT RUN |
| 19 | Partial fill 75% | Не объявлять PairComplete | NOT RUN |
| 20 | Fill после CANCEL_REQUESTED | Учитывать подтверждённый fill | NOT RUN |
| 21 | Fill после CANCELLED | CONFLICT/RECOVERY | NOT RUN |
| 22 | Partial close | Пересчитать lifecycle по history deals | NOT RUN |
| 23 | Полное закрытие | Сохранить closed logical record | NOT RUN |
| 24 | Изменение POSITION_TICKET | Сохранить old→new по identifier | NOT RUN |
| 25 | Неизвестная live position | RECOVERY, NO-GUESS | NOT RUN |
| 26 | Неизвестный pending order | RECOVERY | NOT RUN |
| 27 | Чужой symbol/magic | Ownership conflict | NOT RUN |
| 28 | Ручное закрытие | Не выполнять автоматическую компенсацию | NOT RUN |
| 29 | Повторный reconciliation | Идемпотентный результат | NOT RUN |
| 30 | Restart между fills/внутри rebuild | Восстановить только доказанный progress | NOT RUN |

## Ограничения

Добавлены MQL5 self-test исходники EventJournal и базового валидатора CT_SystemCheckpoint, но они не запущены. Они проверяют только in-memory sequence/export/ack/restore и базовые envelope/schema/count invariants; это не crash test и не покрывает физическую запись единого checkpoint. Все 30 сценариев остаются NOT RUN. MetaEditor compile и MT5 Strategy Tester также NOT RUN.
