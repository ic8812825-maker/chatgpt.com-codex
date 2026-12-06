# OPEN-08 — матрица остановки и восстановления

**Статус:** проект fail-closed поведения; не реализовано в EA. Автоматическая ликвидация всех позиций запрещена.

## 1. Общие правила

- Серверная книга (позиции, активные ордера, история deals/orders) — фактический источник исполнения.
- Durable journal хранит намерения/логические ID/переходы и сопоставляется с сервером.
- Ни локальная память, ни комментарий ордера, ни один ticket по отдельности не доказывают роль.
- При неизвестном состоянии запрещены любые новые торговые действия; не закрывать все позиции автоматически.
- Разрешены read-only диагностика, сохранение snapshot, ожидание связи и повторная сверка.
- ERROR_RECOVERY снимается только после однозначного reconciliation и/или решения владельца.

## 2. Матрица

| Событие | Что обнаружить | Запрещено | Автовосстановление | Владелец / данные |
|---|---|---|---|---|
| Пользователь остановил EA | Deinit reason; текущие позиции/orders | Любые новые операции | Только read-only restart reconciliation | Сохранить config, state, IDs, snapshot |
| Ручное закрытие позиции | Deal reason/client/mobile/web; отсутствующая позиция | Замещать позицию или закрывать другие | Нет, если это меняет конструкцию | Владелец решает; deal history |
| Ручное удаление pending | Order delete/history canceled | Автоматически перевыставлять без разрешённой политики | Нет | Сохранить order history, pair ID |
| Потеря связи | Terminal/server connection state, stale quote | Любые действия, зависящие от неполной книги | После reconnect — полный snapshot | Last known state/time, quote age |
| Перезапуск терминала | Startup/reconnect | Повторно отправлять операции из локального «pending intent» без сверки | Да, только read-only rebuild state | Durable journal + server state |
| Отказ открытия | Request result + отсутствие ожидаемого deal/order | Закрывать survivor/создавать замену | Нет | Retcode, request, order history |
| Отказ закрытия | Позиция остаётся в серверной книге | Повторять вслепую/закрывать другую роль | Нет до повторной сверки | Close request/deal/history |
| Недостаточно маржи | Margin/free margin/margin level и отказ | Продолжать открытие/увеличивать риск | Нет | Snapshot margin и планируемых объёмов |
| Неизвестная позиция | Нет LogicalPositionId/не совпали symbol/magic/lineage | Присваивать роль по PnL/цене/возрасту; закрывать | Нет | Полные position/deal/order props |
| Неизвестный pending | Ордер не сопоставлен PairId/OperationId | Удалять автоматически | Нет | Order ticket/history/comment/magic |
| Состав не совпадает | Число/объёмы/направления не соответствуют фазе | Переходить в REBUILT | Только reconciliation | Snapshot всех позиций/orders |
| Partial fill | Deal volume и активный остаток | Считать целевой объём достигнутым | Только учесть уникальные deals | Deal tickets, order current/initial volume |
| Journal ≠ server | Сравнить sequence/version и факты | Слепо доверять journal или локальной памяти | Пересчитать по истории, затем владелец при неоднозначности | Журнал событий, история, diff |
| Stop-out / внешняя ликвидация | DEAL_REASON_SO, отсутствующие позиции | Автоматически воссоздавать исходные позиции | Нет | Account/deal history и решение владельца |

## 3. Стартовая reconciliation процедура

1. Проверить доступность торгового сервера и свежесть котировки.
2. Проверить account login/server identity, symbol и `ACCOUNT_MARGIN_MODE`.
3. Снять полный snapshot позиций по symbol+magic, активных pending, исторических orders/deals за релевантный период.
4. Загрузить durable journal и стратегическую конфигурацию.
5. Дедуплицировать сделки по DEAL_TICKET.
6. Сопоставить `DEAL_POSITION_ID` / `POSITION_IDENTIFIER` / `ORDER_POSITION_ID` с LogicalPositionId.
7. Проверить целостность lineage и ожидаемую state machine phase.
8. Сравнить server snapshot с journal; любые лишние/недостающие объекты — ERROR_RECOVERY.
9. Только если состояние однозначно и полностью соответствует допустимой фазе, продолжить наблюдение. Это не означает разрешение торговых действий при текущем REAL_TRADING_ALLOWED=NO.

## 4. Сохраняемые данные

StrategyInstanceId, config hash/version, symbol/server/account identity (без секретов), account margin mode, A/tick snapshot, current point/branch, TransitionId, OperationId journal, LogicalPositionId lineage, order/deal/position identifiers, requested/filled/closed volume, фактические цены и время, event sequence, last server snapshot, retcodes, recovery reason, версия программы.

## 5. Состояния восстановления

- `RECOVERY_READ_ONLY`: только наблюдение и сбор данных.
- `RECOVERY_RECONCILING`: сравнение journal/history/current book.
- `RECOVERY_WAIT_OWNER`: неоднозначность или ручное вмешательство.
- `RECOVERY_VERIFIED`: состояние однозначно восстановлено; дальнейшее действие зависит от отдельного разрешения.
- `ERROR_RECOVERY`: общий fail-closed режим. Снятие только после формального подтверждения.

Ни одно состояние не запускает массовое закрытие/отмену.
