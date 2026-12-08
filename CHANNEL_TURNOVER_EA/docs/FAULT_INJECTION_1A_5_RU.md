# Fault Injection Matrix — ТЗ №1A-5

**Статус:** TEST SPECIFICATION / EXECUTION NOT RUN

Обозначения:
- **RECOVERY** — безопасный переход в ERROR_RECOVERY без новых действий.
- **REPLAY** — восстановление фактов из durable journal и брокерской истории с дедупликацией.
- **NO-GUESS** — не назначать роли и не синтезировать отсутствующие сделки/исполнения.

| № | Сценарий | Ожидаемое поведение | Фактический прогон |
|---:|---|---|---|
| 01 | Crash до записи checkpoint | Старый слот остаётся источником; иначе RECOVERY | NOT RUN |
| 02 | Crash во время записи temp-файла | Temp игнорируется; старый слот сохраняется | NOT RUN |
| 03 | Crash после flush temp, до read-back | Temp не становится active | NOT RUN |
| 04 | Crash после read-back, до FileMove | Старый active slot сохраняется | NOT RUN |
| 05 | Crash после FileMove, до pointer switch | Валидные слоты проверяются по sequence; NO-GUESS | NOT RUN |
| 06 | Crash после pointer switch | Новый слот проверяется полностью | NOT RUN |
| 07 | Повреждение active slot | Только валидный fallback; иначе RECOVERY | NOT RUN |
| 08 | Повреждение обоих слотов | RECOVERY, никаких пустых default state | NOT RUN |
| 09 | Неверная версия checkpoint | Отказ загрузки | NOT RUN |
| 10 | Неверный checksum | Отказ слота | NOT RUN |
| 11 | Неверный record count | Отказ слота | NOT RUN |
| 12 | Повторный DEAL_ADD | Один DEAL_TICKET учитывается один раз | NOT RUN |
| 13 | Повторный ORDER_UPDATE | Идемпотентный no-op или актуальный reconcile | NOT RUN |
| 14 | События пришли в обратном порядке | REPLAY по истории, не по порядку callback | NOT RUN |
| 15 | Потерян DEAL_ADD callback | История находит deal, REPLAY | NOT RUN |
| 16 | Два fills одного order | Сумма уникальных deal volumes | NOT RUN |
| 17 | Partial fill 25% | Остаток и позиция сверяются отдельно | NOT RUN |
| 18 | Partial fill 50% | Не объявлять leg FILLED | NOT RUN |
| 19 | Partial fill 75% | Не объявлять PairComplete | NOT RUN |
| 20 | Fill после CANCEL_REQUESTED | Учитывать fill; ожидать terminal cancel/order state | NOT RUN |
| 21 | Fill после CANCELLED | CONFLICT/RECOVERY | NOT RUN |
| 22 | Partial close | Пересчитать lifecycle net volume по deals | NOT RUN |
| 23 | Полное закрытие | Сохранить closed logical record | NOT RUN |
| 24 | Изменение POSITION_TICKET | Сохранить историю old→new по POSITION_IDENTIFIER | NOT RUN |
| 25 | Неизвестная live position | RECOVERY, NO-GUESS | NOT RUN |
| 26 | Неизвестный pending order | RECOVERY | NOT RUN |
| 27 | Чужой symbol или magic в lifecycle | Ownership conflict, RECOVERY | NOT RUN |
| 28 | Ручное закрытие/вмешательство | Не компенсировать автоматически; RECOVERY | NOT RUN |
| 29 | Повторный reconciliation | Идемпотентный результат без двойного учёта | NOT RUN |
| 30 | Restart между двумя fills / внутри rebuild | Восстановить подтверждённый progress либо RECOVERY | NOT RUN |

## Ограничение

Таблица задаёт требуемое поведение, но сама по себе не является fault-injection тестом. Ни один из 30 сценариев не объявляется PASS без исполняемого теста и сохранённого лога. Для сценариев 01–11 нужен единый checkpoint; для 12–30 — durable event/deal model и интеграция Tracker/HistoryReconciler/RebuildProtocol.
