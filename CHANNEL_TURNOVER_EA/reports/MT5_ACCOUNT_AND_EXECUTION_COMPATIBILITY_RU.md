# Совместимость CHANNEL TURNOVER EA с моделью счёта и исполнением MT5

## 1. Режим счёта

MetaTrader 5 определяет модель через `AccountInfoInteger(ACCOUNT_MARGIN_MODE)`:
- `ACCOUNT_MARGIN_MODE_RETAIL_HEDGING` — независимые позиции, в том числе встречные по одному символу;
- `ACCOUNT_MARGIN_MODE_RETAIL_NETTING` — одна агрегированная позиция на символ;
- `ACCOUNT_MARGIN_MODE_EXCHANGE` — netting-модель с биржевыми правилами маржи.

Стратегия требует одновременно BUY и SELL как отдельные логические позиции, затем до трёх открытых позиций на одном символе. Поэтому допустим только RETAIL_HEDGING. Netting и Exchange должны приводить к отказу от торговой логики на инициализации; нельзя пытаться эмулировать хедж одной net position.

Источники: https://www.mql5.com/en/book/automation/account/account_netting_hedge ; https://www.mql5.com/en/docs/constants/environment_state/accountinformation.

## 2. Идентификация

- `POSITION_TICKET` — текущий ticket позиции; может измениться при серверных сервисных операциях.
- `POSITION_IDENTIFIER` — устойчивый ID жизненного цикла позиции; связан с `ORDER_POSITION_ID` и `DEAL_POSITION_ID`.
- `DEAL_TICKET` — уникальный ticket сделки.
- `DEAL_ORDER` — исходный order ticket.
- `ORDER_TICKET` — ticket заявки.
- `MqlTradeTransaction.position` — позиция, затронутая транзакцией, если поле применимо к данному типу события.

Логический идентификатор стратегии должен связывать эти значения, но не совпадать с ними. Источник: https://www.mql5.com/en/docs/constants/tradingconstants/positionproperties ; https://www.mql5.com/en/docs/constants/tradingconstants/dealproperties.

## 3. STOP/LIMIT и котировки

Для обычной OTC bid/ask модели:
- BUY STOP выше рынка — trigger по Ask;
- SELL LIMIT выше рынка — trigger по Bid;
- SELL STOP ниже рынка — trigger по Bid;
- BUY LIMIT ниже рынка — trigger по Ask.

Одинаковый числовой уровень не означает одновременный trigger. Спред означает, что стороны рынка достигают одного L в разные моменты. В верхней паре Ask BUY STOP обычно пересекает L раньше, чем Bid SELL LIMIT; в нижней паре Bid SELL STOP обычно пересекает L раньше, чем Ask BUY LIMIT. Это описание триггерной модели, не гарантия порядка сделок у любого брокера/режима исполнения. На биржевых инструментах и при особых условиях правила конкретного сервера должны быть отдельно проверены.

Источники: https://www.mql5.com/en/book/automation/experts/experts_order_type ; официальное описание выбора Ask/Bid для pending orders: https://www.mql5.com/en/book/automation/symbols/symbols_spreads_levels ; подробная таблица trigger price: https://www.mql5.com/en/articles/2555 ; статусы: https://www.mql5.com/en/docs/constants/tradingconstants/orderproperties. Для биржевых инструментов существуют отдельные правила, поэтому контракт допускает только OTC RETAIL_HEDGING.

## 4. Гэп и исполнение

Stop orders при активации порождают рыночное исполнение; цена сделки может отличаться от уровня. Limit orders предназначены для исполнения по указанной цене или лучше, но не гарантируют fill/объём. В гэпе возможен один fill без другого, изменение фактической цены и задержка второй стороны пары. Модель не должна искусственно создавать второй deal на уровне L.

## 5. Состояния заявки и события

`ORDER_STATE_STARTED` — проверена, ещё не принята; `ORDER_STATE_PLACED` — принята/размещена; `ORDER_STATE_PARTIAL` — частично исполнена; `ORDER_STATE_FILLED` — исполнена; `ORDER_STATE_CANCELED/REJECTED/EXPIRED` — соответствующие исходы. Deal — отдельная запись фактического исполнения.

`OnTradeTransaction` получает события order/deal/history/position/request. Один запрос может создать несколько транзакций; порядок прихода не гарантирован. Для `TRADE_TRANSACTION_REQUEST` анализировать request/result; для deal — deal ticket и историю; затем сверять актуальную книгу. Не считать callback единственным источником истины.

Источники: https://www.mql5.com/en/docs/constants/structures/mqltradetransaction ; https://www.mql5.com/en/docs/event_handlers/ontradetransaction ; https://www.mql5.com/en/docs/constants/tradingconstants/enum_trade_transaction_type.

## 6. Символьные ограничения

Перед будущей реализацией проверить:
- `SYMBOL_TRADE_TICK_SIZE`, `SYMBOL_POINT`, `SYMBOL_DIGITS`;
- `SYMBOL_TRADE_STOPS_LEVEL`, `SYMBOL_TRADE_FREEZE_LEVEL`;
- `SYMBOL_ORDER_MODE`, `SYMBOL_TRADE_MODE`;
- `SYMBOL_VOLUME_MIN/MAX/STEP/LIMIT`;
- разрешённые filling/time modes;
- доступность рынка и свежесть Bid/Ask.

Не сдвигать уровень A автоматически ради прохождения stops level: это изменяет геометрию. При несовместимости — отказ конфигурации/ERROR_RECOVERY.

## 7. Маржа

`OrderCalcMargin` оценивает маржу отдельной планируемой операции и не учитывает текущие позиции и pending. Поэтому нельзя суммировать его результат и объявлять это точной маржой всей стратегии. Требуется проверка реального account margin/free margin + сценарный gross exposure + брокерские правила hedged margin. Ни один из вариантов OPEN-04 не выбирается только по номинальному числу лотов.

Источник: https://www.mql5.com/en/docs/trading/ordercalcmargin.

## 8. Вывод

Совместимость подтверждена только для Hedging. Фактические условия конкретного брокера/символа, trigger processing, execution mode, margin offsets и допустимые типы ордеров нужно читать в runtime и проверять в отдельной тестовой среде до любой торговой реализации. Текущее ТЗ не добавляет торговых вызовов.
