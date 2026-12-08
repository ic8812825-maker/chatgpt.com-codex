# Durable Event Protocol — ТЗ №1A-6

## 1. Определение durable

Событие считается durable/обработанным только тогда, когда один полностью проверенный и подтверждённый системный checkpoint содержит:
- уникальную event sequence и идентичность исходного события;
- все эффекты события в Registry, Tracker, RebuildProtocol и Controller;
- deal dedup state;
- watermark последнего committed event.

Запись отдельного Global Variable dedup marker до сохранения эффектов недопустима: после crash такой marker способен подавить повторную обработку события, эффекты которого не попали в durable state.

## 2. Изменение EventJournal в текущем этапе

В CT_EventJournal внесено ограниченное исправление:
- у записи появился монотонный sequence;
- сохранены order/deal/position tickets и time_msc;
- DEAL_ADD дедуплицируется по deal_ticket, а не только по сочетанию ticket/time;
- ingestion больше не записывает отдельный Global Variable durable marker;
- добавлены export pending, restore и явное подтверждение префикса только после внешнего успешного checkpoint;
- переполнение/ошибка sequence переводит journal в degraded.

Это убирает преждевременное durable acknowledgement. Но само по себе не делает очередь переживающей перезапуск: до интеграции с unified checkpoint очередь остаётся in-memory. Callback пока не применяет все эффекты события сквозным образом. Поэтому P0 Event Durability остаётся PARTIAL/BLOCKING.

## 3. Требуемый поток

1. Проверить ownership и тип события.
2. Присвоить sequence и добавить событие в pending queue.
3. Идемпотентно применить подтверждённые факты к Tracker/Registry/Rebuild/Controller.
4. Построить единый snapshot, включающий pending event и эффекты.
5. Выполнить полный checkpoint commit и read-back.
6. Только после успеха продвинуть committed watermark и удалить acked prefix из RAM.
7. При сбое сохранить событие pending, блокировать опасные переходы и требовать reconciliation/replay.

## 4. Потеря callback

OnTradeTransaction не является надёжным журналом доставки. На старте HistoryReconciler должен искать broker facts, которые существуют в истории, но не были включены в checkpoint. DEAL_TICKET обеспечивает дедупликацию. Если невозможно связать факт с уникальным order/position lifecycle — RECOVERY_REQUIRED, а не эвристическое назначение роли.
