# Протокол восстановления единого checkpoint — ТЗ №1A-6

**Статус:** DESIGN CONTRACT; end-to-end loader ещё не реализован.

## 1. Выбор поколения

1. Считать selector и оба slot header независимо.
2. Проверить magic/schema, owner fingerprint, длину, checksum, record counts, commit state и внутреннюю структуру каждого слота.
3. Слот с PREPARED без подтверждённого commit selector не является кандидатом восстановления.
4. Если selector указывает на полностью валидный committed слот — выбрать его.
5. Если selector повреждён/неоднозначен, разрешён fallback только при наличии доказуемой единственной committed копии. Нельзя выбирать максимальный sequence без доказанного commit semantics.
6. Если нет единственного валидного committed поколения — RECOVERY_REQUIRED; не создавать пустой default state.

## 2. Загрузка без частичного применения

Все данные сначала парсятся во временные структуры. Выполняются:
- проверка владельца: account login/server/company, symbol, magic;
- проверка schema и допустимых enum/range;
- уникальность logical IDs, POSITION_IDENTIFIER, DEAL_TICKET и event sequence;
- ссылки Tracker → orders/deals, Rebuild → logical IDs;
- соответствие cycle/generation и Controller;
- корректность volume arithmetic;
- проверка event pending/committed watermarks.

Только после успешной проверки полного snapshot все runtime компоненты заменяются staged values. Запрещено обновлять Registry, а затем обнаружить ошибку Tracker и оставить половину нового состояния.

## 3. Сверка с реальностью

После установки snapshot выполняются read-only:
1. Получить account snapshot.
2. Сверить symbol/magic и тип hedging account.
3. Сверить все активные logical positions с POSITION_IDENTIFIER, ticket, direction и volume.
4. Сверить origin order/deal и весь доступный lifecycle через HistorySelectByPosition.
5. Найти пропущенные deal events и применить replay только идемпотентно по DEAL_TICKET.
6. Сверить pending orders и tracked legs.
7. Проверить незавершённый RebuildProtocol против доказанных фактов.

Любой неизвестный объект, пропуск, конфликт, недостаточная история, несовпадение или неразрешимая промежуточная операция переводит систему в RECOVERY_REQUIRED/RECOVERY_FAILED. Роли не назначаются по PnL, цене, объёму, ticket order или предположению.

## 4. Replay

- Deal ticket является ключом идемпотентности.
- Повторная доставка уже включённого в committed snapshot deal — no-op.
- Пропущенный callback компенсируется поиском broker history.
- События не сортируются по порядку callback как по доказательству причинности.
- Partial fill и partial close обрабатываются по фактическим deal volumes.
- Событие не ack до commit snapshot, включившего его эффекты.

## 5. Выходные статусы

- RESTORED_AND_RECONCILED: единый snapshot валиден, все факты согласованы.
- RECOVERY_REQUIRED: snapshot валиден, но фактическая книга/история расходится либо недостаточна.
- RECOVERY_FAILED: нет однозначного committed snapshot или snapshot структурно повреждён.
- NOT_RUN: фактический runtime recovery test не выполнялся.

Ни один из этих статусов сам по себе не разрешает реальные торговые действия.
