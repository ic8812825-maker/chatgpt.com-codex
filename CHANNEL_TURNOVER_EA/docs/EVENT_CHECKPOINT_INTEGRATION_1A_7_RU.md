# EventJournal / SystemCheckpoint integration — ТЗ №1A-7

Реализовано:
- OnTradeTransaction принимает принадлежащее EA событие через существующий EventJournal.
- Событие получает sequence и остаётся pending.
- Контроллер немедленно переводится в ERROR_RECOVERY.
- Writer сохраняет pending event и аварийное состояние в одном SystemCheckpoint.
- Если запись не подтверждена, событие остаётся только volatile и логируется как недолговечное.
- Отдельного Global Variable dedup marker нет.
- Повторный pending DEAL_TICKET с идентичным содержимым распознаётся как duplicate; тот же ticket с отличающимися order/position/time полями переводит журнал в degraded, а контроллер — в ERROR_RECOVERY.

Не реализовано:
- Callback не применяет события к Registry/Tracker/Rebuild/Controller и не имеет законченного идемпотентного replay pipeline.
- CT_EventJournalMarkCommittedThrough не вызывается.
- При восстановлении checkpoint с pending events OnInit отказывается запускать систему.
- Не реализована долговечная история уже подтверждённых DEAL_TICKET после удаления событий из очереди.

Таким образом, связь «pending event находится в checkpoint» реализована частично; durable acknowledgement после применения всех эффектов — NOT IMPLEMENTED. До завершения replay pipeline автомат остаётся fail-closed.