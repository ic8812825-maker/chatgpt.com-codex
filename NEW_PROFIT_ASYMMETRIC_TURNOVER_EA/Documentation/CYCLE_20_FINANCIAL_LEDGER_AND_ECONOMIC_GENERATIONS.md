# Цикл 20 — финансовый scope и экономические поколения

**Дата:** 28 декабря 2026 г.  
**Ветка:** `work`  
**Область изменений:** только `NEW_PROFIT_ASYMMETRIC_TURNOVER_EA/`  
**Статус:** реализация базовых модулей и интеграция наблюдения; MQL5 compile/runtime не подтверждены.

## 1. Результат цикла

Выполнены следующие изменения:

1. Добавлен отдельный `NPAAccountCashFlowLedger.mqh` для deal cash flows с `DEAL_POSITION_ID == 0`.
2. Account-level unlinked flows выведены отдельно в лог EA. Они **не прибавляются** к результату стратегии или к `total_equity_effect`, поскольку правила распределения account overhead по стратегиям ещё не определены.
3. Добавлен `NPAEconomicGenerationManager.mqh` — отдельный постоянный реестр экономических поколений.
4. Реестр поддерживает generation ID, parent ID, operation ID, timestamp, lifecycle status и связь position_id → strategy_generation_id.
5. Добавлена идемпотентность создания по operation_id и запрет привязки одного position_id к двум разным экономическим поколениям.
6. Добавлены проверки допустимых переходов статуса.
7. В `NPAPositionBook` добавлено отдельное поле `strategy_generation_id`. Существующий `generation_id` оставлен как legacy technical ID, чтобы не менять семантику текущей аналитики незаметно.
8. Добавлена Python reference-модель и два теста экономических поколений в общий runner.
9. Главный EA загружает экономический реестр, выводит unlinked account flows отдельно и показывает оба ID в диагностике позиции.

## 2. Разделение финансовых областей

Теперь явно существуют две разные области:

### 2.1. Position lifecycle ledger

`NPAFinancialLedger.mqh` остаётся источником deal cash flows, у которых есть ненулевой `DEAL_POSITION_ID`, если этот ID входит в отслеживаемую совокупность EA.

[
L_{position} = sum_{d: position_id(d) in P_{tracked}} 
(profit_d+commission_d+swap_d+fee_d)
]

Он не является полным ledger всего счёта: сделки других символов/стратегий и не связанные с отслеживаемыми position IDs не входят в этот scope.

### 2.2. Unlinked account cash-flow ledger

Новый модуль собирает записи, у которых `DEAL_POSITION_ID == 0`:

[
L_{unlinked} = sum_{d: position_id(d)=0}
(profit_d+commission_d+swap_d+fee_d)
]

Это отдельный account-level слой. Он не должен механически суммироваться с P/L конкретного EA без политики атрибуции. При необходимости полного account equity в будущем потребуется третий, полный account ledger по всем позиционным и непозиционным денежным событиям, с уникальным deal-ticket ключом и явной сверкой с изменением balance/equity.

### 2.3. Ограничения

Новый модуль — snapshot full scan, не инкрементальный кэш. Он читает доступную брокерскую историю и не доказывает, что сервер отдал абсолютно все исторические операции. Изменения/удаления сделок после snapshot требуют повторной сверки. Компоненты, которые брокер записал с ненулевым POSITION_ID, не попадают в unlinked слой; их корректное отнесение остаётся задачей position ledger и scope reconciliation.

Не следует считать `L_position + L_unlinked` полным изменением equity счёта: остаются позиционные денежные потоки вне tracked EA scope, deposits/withdrawals в окне, balance corrections, credit, fees и особенности broker statement.

## 3. Экономические поколения

### 3.1. Модель данных

`NPAEconomicGeneration` содержит:
- `generation_id` — ID экономической группы стратегии;
- `parent_generation_id` — родительская связь или 0;
- `operation_id` — idempotency key операции, породившей поколение;
- `created_at` — время создания;
- `status` — состояние жизненного цикла.

`NPAEconomicPositionLink` связывает `position_id` с `generation_id`.

Технический ID поколения из старого `NPAGenerationManager` не переименовывался и не использовался как экономический ID. В PositionBook теперь явно присутствуют оба поля:
- `generation_id` — legacy technical;
- `strategy_generation_id` — economic, 0 означает «ещё не назначено».

### 3.2. Инварианты

1. Один `position_id` может быть связан не более чем с одним экономическим поколением.
2. Одно экономическое поколение может содержать много `position_id`.
3. Повторный create с тем же `operation_id` возвращает прежний ID, если parent совпадает.
4. Повторное использование operation_id с другим parent отклоняется.
5. Неизвестный parent и неизвестное поколение отклоняются.
6. Денежные проводки не хранятся в generation registry. Реестр поколений — метаданные/атрибуция, а не второй ledger.
7. Незарегистрированная позиция получает `strategy_generation_id=0`; она не должна автоматически присоединяться к «похожему» поколению по цене, направлению или времени.

### 3.3. Переходы статуса

Допустимые переходы:

- CREATED → ACTIVE или CANCELLED;
- ACTIVE → PARTIALLY_REDUCED или CLOSED;
- PARTIALLY_REDUCED → PARTIALLY_REDUCED или CLOSED;
- CLOSED и CANCELLED — терминальные состояния.

Это консервативная модель. Для реального execution потребуется расширить её состояниями pending/unknown/reconciliation-required, если generation создаётся до подтверждённого исполнения.

### 3.4. Что ещё не подключено

Экономический registry загружается EA и разрешает уже существующие связи. Но торгового исполнителя ещё нет, поэтому автоматически создавать generation и связывать с ним новые позиции при фактическом fill нечему. Привязка должна появиться в будущем execution reconciliation: operation_id → order/deal → position_id → strategy_generation_id. Нельзя связывать position_id с поколением только потому, что у них совпали symbol/magic.

Также текущая `NPABasketStateEngine` продолжает агрегировать legacy technical generation ID. Это сделано намеренно, чтобы не выдать старую аналитику за новую экономическую группировку. Следующий подэтап должен добавить отдельный агрегатор economic generations, который суммирует позиции по `strategy_generation_id`, игнорируя нулевые/неназначенные связи и сверяя сумму с PositionBook.

## 4. Агрегатор экономических поколений (подэтап 20.1)

Добавлен `NPAEconomicGenerationStateEngine.mqh`. Он строит отдельные проекции по `strategy_generation_id` и отдельную корзину `unassigned` для позиций с ID=0. В каждой группе рассчитываются количество BUY/SELL, объёмы, net volume, realized net, floating profit, floating swap и lifecycle net.

Функция `NPAEconomicStatesReconcile` проверяет, что сумма всех назначенных поколений и unassigned bucket совпадает с исходным PositionBook по числу позиций, количеству BUY/SELL, объёмам и денежным компонентам в пределах заданного tolerance. Это атрибуционная сверка: generation totals не добавляются к портфельным суммам.

Главный EA вызывает агрегатор при построении snapshot, выводит количество назначенных и неназначенных позиций, а при включённом `InpLogPositionLedger` печатает разрез по поколениям. Ошибка сверки логируется отдельно.

## 5. Python reference и тесты

Добавлен `simulator/economic_generation_reference.py` — эталонная модель:
- создание и parent relation;
- operation idempotency;
- многопозиционное членство;
- запрет повторного назначения позиции в другую generation;
- проверка lifecycle transitions.

В `simulator/test_cycle19.py` добавлены тесты:
- `test_economic_generation_grouping_and_idempotency`;
- `test_economic_generation_status_transitions`;
- `test_economic_generation_aggregation_reconciles`;\n- `test_realized_floating_and_liquidation_layers_are_separate`;\n- `test_deal_ticket_deduplication_prevents_duplicate_costs`;\n- `test_partial_close_conservation_across_volume_splits`.

Единая команда запуска остаётся:

```bash
python -m unittest NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.test_cycle19
```

Команда в этой среде не запускалась: GitHub connector позволяет читать и фиксировать исходники, но не предоставляет здесь MetaEditor/MT5 и локальную копию Python-проекта для достоверного runtime-результата. Статус тестов — **добавлены, исполнение не подтверждено**.

## 5.1. Разделение финансового результата (подэтап 20.3)

Добавлен `NPAFinancialResultBreakdown.mqh`. Он задаёт три несовмещаемых слоя:

- **Realized**: сумма deal postings `profit + commission + swap + fee` за выбранное окно.
- **Open mark-to-market**: `realized_net + POSITION_PROFIT + POSITION_SWAP`.
- **Estimated liquidation**: `realized_net + execution_profit_at_liquidation_quote + accrued_POSITION_SWAP + future_swap - estimated_close_commission`.

В ликвидационном слое execution profit заменяет текущий floating profit: текущий floating P/L нельзя прибавлять к расчётной прибыли закрытия, поскольку это один и тот же рыночный результат в двух представлениях. Комиссии и прочие расходы, уже попавшие в realized ledger, повторно не вычитаются. Прогнозируемая комиссия относится только к будущим закрытиям, которых ещё нет в истории.

В `NPAPositionBook` теперь сохраняются отдельно realized profit, commission, swap и fee, помимо их net-суммы. Это даёт возможность сверять компоненты, а не только общий net.

Добавлен независимый Python oracle `simulator/financial_layers_reference.py` и проверки:
- раздельные realized/open/liquidation totals;
- дедупликация deal ticket и отказ при конфликтующем повторе;
- сохранение результата при нескольких долях частичного закрытия, если закрытая и остаточная части оцениваются по одной исполнимой цене;
- распределение начисленного swap и комиссии без потери или дублирования.

**Граница доказательства:** частичный close сохраняет математическую сумму результата при одинаковой цене оценки и согласованном распределении swap/commission. Реальный брокер может исполнить части по разным ценам, начислить комиссию по тарифу с минимумом или округлением, а swap распределить по своим правилам. Поэтому фактическое равенство подтверждается только deal-history reconciliation на демо-счёте. Текущий Python oracle проверяет accounting identity, но не имитирует MT5 execution engine.

## 6. Открытые риски перед следующим этапом

- MQL5 компиляция новых модулей не подтверждена.
- Generation registry сохраняется в FILE_COMMON, но пока не использует атомарную замену файла/журнал транзакций; аварийное прерывание записи может привести к отказу загрузки. Отказ загрузки fail-closed, но нужна проверка crash recovery.
- Формат V1 использует текстовое представление числовых ID; необходимо отдельно проверить крайние значения ulong/long и locale-independent serialization.
- Нет брокерской сверки того, как комиссии/fees без POSITION_ID отражаются в истории конкретного сервера.
- Нет полного account-wide position ledger для позиций других magic/symbol.
- Экономические generation links пока не создаются автоматически из реальных fills, потому что execution adapter отсутствует.
- Нет доказанной Python/MQL5 parity для финансового адаптера.

## 7. Следующий этап — Цикл 20.2

1. Добавить отрицательные тесты повреждённого generation registry и duplicate links.
2. Уточнить account-level cash-flow classifications на брокерских statement fixtures.
3. Сделать persistence crash-safe и версионируемым до включения автоматического создания generation.
4. Определить atomic mapping operation_id → order/deal → position_id на partial fills/restarts.
5. Запустить Python runner локально, затем скомпилировать MQL5 в MetaEditor; до этого не объявлять модуль готовым.

## 8. Вердикт

Цикл 20 создал безопасную основу разделения двух понятий, которые нельзя смешивать: денежные потоки и метаданные экономических поколений. Это необходимая предпосылка для многоногого оптимизатора.

Это **не завершённый финансовый аудит** и **не готовый execution layer**. Новые поля/реестры не создают торговых ордеров, не меняют существующую торговую стратегию и не включают торговлю.
