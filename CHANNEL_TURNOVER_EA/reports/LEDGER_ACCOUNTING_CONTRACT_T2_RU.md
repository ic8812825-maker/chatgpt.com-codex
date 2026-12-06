# Финансовый ledger — контракт учёта ТЗ №2

## 1. Единая конвенция расходов

Хранить **gross результаты отдельно от расходов**:

`TOTAL = REALIZED_GROSS + FLOATING_GROSS - COSTS`

`COSTS >= 0` — положительная сумма комиссий, свопа и сборов. Не хранить net-значения и затем ещё раз вычитать costs.

## 2. Источники MT5

Для закрытых/исполненных deals:
- `DEAL_TICKET` — уникальный ключ дедупликации;
- `DEAL_ORDER` — связь с исходным ордером;
- `DEAL_POSITION_ID` — связь с жизненным циклом позиции;
- `DEAL_ENTRY` — IN/OUT/INOUT/OUT_BY;
- `DEAL_PROFIT` — денежный результат сделки;
- `DEAL_COMMISSION`, `DEAL_SWAP`, `DEAL_FEE` — отдельные расходы/начисления.

Для открытых позиций:
- `POSITION_IDENTIFIER`, `POSITION_TICKET`, `POSITION_VOLUME`, `POSITION_PRICE_OPEN`, `POSITION_PROFIT`, `POSITION_SWAP`.
- Убедиться по контракту используемых API, включён ли swap в конкретное значение Profit; не добавлять его повторно.

Справочник: https://www.mql5.com/en/docs/constants/tradingconstants/dealproperties ; https://www.mql5.com/en/docs/constants/tradingconstants/positionproperties.

## 3. Событийная модель

Каждая deal запись immutable по первому обнаружению и имеет:
`DealTicket`, `OrderTicket`, `PositionIdentifier`, `LogicalPositionId`, `EntryType`, `Volume`, `Price`, `ProfitGross`, `Commission`, `Swap`, `Fee`, `TimeMsc`, `Currency`, `SourceSnapshot`.

- Вставлять deal только если DealTicket ещё не встречался.
- Повторный DEAL_ADD — no-op.
- DEAL_UPDATE/DELETE — пометить историю для reconciliation и пересчитать ledger из авторитетной истории; не складывать повторно.
- Partial close: каждая сделка закрытия отражается отдельной записью; остаток позиции остаётся в Floating.
- Сумма закрытого объёма по deals не должна превышать исходно открытый объём с учётом входящих/исходящих сделок и reversal semantics.
- Балансовые/комиссионные deals без обычного position ID учитываются отдельным account-cost bucket, если они относятся к данному символу/стратегии по надёжному правилу атрибуции; иначе не приписывать их стратегии автоматически.

## 4. Формулы

`REALIZED_GROSS = Σ DEAL_PROFIT` для уникальных закрывающих/корректирующих сделок в пределах выбранной политики учета.

`COSTS = Σ max(0, -DEAL_COMMISSION) + Σ max(0, -DEAL_SWAP) + Σ max(0, -DEAL_FEE)` — только если серверные значения представлены как signed cash flows; положительные rebates/credits учитывать отдельным уменьшением costs или отдельным income bucket по утверждённой политике.

`FLOATING_GROSS` — текущий gross mark-to-market открытого остатка каждой позиции. Не включает закрытые части. Источник должен быть согласован с tick value / contract calculation и валютой счёта; предпочтительнее фактическая оценка платформы при однозначной трактовке gross/net, иначе использовать корректный расчётный API и явно учитывать swap/commission отдельно.

`TOTAL = REALIZED_GROSS + FLOATING_GROSS - COSTS`.

Нельзя одновременно включать расходы в DEAL_PROFIT/Position Profit и вычитать их вторично. До реализации нужно проверить конкретные значения в выбранной модели MT5/брокера и задокументировать знак.

## 5. Две базы

**Фактическая:** учитывает все сделки, включая первоначальный убыток T2; отражает финансовый результат стратегии и не изменяет данные счёта.

**Аналитическая:** отдельный view поверх фактического ledger с явной adjustment `ExcludeInitialT2Loss`. Adjustment не удаляет сделку и не изменяет фактический realized/costs/equity. Должны храниться причина, сумма, исходный DealTicket и версия расчёта.

## 6. Текущий CT_Math.mqh

Сейчас CT_Math принимает commission/swap внутри CT_MathPosition и складывает net realized/floating; CT_MathLedger не имеет COSTS, DEAL_TICKET, partial close allocation или дедупликации. Это противоречит требуемой явной формуле TOTAL=REALIZED+FLOATING-COSTS, если будущий код одновременно вычитает расходы. Нужен отдельный gross/cost ledger; существующие функции не считать полноценным фактическим ledger.

## 7. Не закрытые вопросы

Нужно утвердить политику для положительных комиссионных rebates, внешних account charges без position ID, валютной конвертации, swap/commission sign convention и определения gross floating. До проверки фактической семантики брокерских полей нельзя объявлять ledger верифицированным.
