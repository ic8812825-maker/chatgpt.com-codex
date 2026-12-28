# NEW PROFIT ASYMMETRIC TURNOVER EA

Основной проект MQL5 Expert Advisor для счёта MT5 с режимом Hedging.

## Структура проекта

```text
NEW_PROFIT_ASYMMETRIC_TURNOVER_EA/
├── Experts/
│   ├── NewProfitAsymmetricTurnoverEA.mq5
│   └── Include/
│       └── NPA/              # Все библиотеки MQL5 этого советника
├── Documentation/            # Математическая и техническая документация
├── Simulator/                # Основные исследовательские Python-модули
├── simulator/                # Проверки и сверка (переходный каталог)
└── README.md                 # Точка входа в проект
```

## Основные файлы

- Советник: `Experts/NewProfitAsymmetricTurnoverEA.mq5`
- Библиотеки: `Experts/Include/NPA/*.mqh`
  - `NPAAccountCashFlowLedger.mqh` — отдельный учёт денежных операций без POSITION_ID
  - `NPAEconomicGenerationManager.mqh` — метаданные экономических поколений, отдельно от технических ID
  - `NPAEconomicGenerationStateEngine.mqh` — агрегатор и сверка экономических поколений с PositionBook
- Математическое ядро: `Documentation/MATHEMATICAL_CORE.md`
- Ревизия Цикла 19: `Documentation/CYCLE_19_FULL_REVIEW_AND_OPTIMIZER_SPEC.md`
- Финансовый ledger и экономические поколения (Цикл 20): `Documentation/CYCLE_20_FINANCIAL_LEDGER_AND_ECONOMIC_GENERATIONS.md`
- Аудит сценарного финансового расчёта (Цикл 20.4): `Documentation/CYCLE_20_4_SCENARIO_FINANCIAL_AUDIT.md`
- Комиссионная модель закрытий (Цикл 20.5): `Documentation/CYCLE_20_5_CLOSE_COMMISSION_MODEL.md`
- Сверка начисленного и прогнозного Swap (Цикл 20.6): `Documentation/CYCLE_20_6_SWAP_RECONCILIATION.md`
- Классификация денежных сделок всего счёта (Цикл 20.7): `Documentation/CYCLE_20_7_ACCOUNT_DEAL_CLASSIFICATION.md`
- Аудит типов денежных сделок счёта (Цикл 20.8): `Documentation/CYCLE_20_8_DEAL_TYPE_AUDIT.md`
- Контрольная точка и сверка баланса счёта (Цикл 20.9): `Documentation/CYCLE_20_9_BALANCE_CHECKPOINT.md`
- Жёсткий лимит открытых позиций и резервов (Цикл 20.10): `Documentation/CYCLE_20_10_POSITION_CAPACITY.md`
- Проверка объёмов кандидатов и лимита позиций (Цикл 20.11): `Documentation/CYCLE_20_11_CANDIDATE_VALIDATION.md`
- Полная документация: `Documentation/PROJECT_DOCUMENTATION.md`
- Исследовательский симулятор: `Simulator/`
- Ревизия и спецификация оптимизатора: `Documentation/CYCLE_19_FULL_REVIEW_AND_OPTIMIZER_SPEC.md`
- Единый запуск Python-проверок (из корня репозитория): `python -m unittest NEW_PROFIT_ASYMMETRIC_TURNOVER_EA.simulator.test_cycle19`

Каталог `simulator/` пока сохранён отдельно из-за исторического различия регистра и содержит проверки. Его консолидация с `Simulator/` должна выполняться отдельным изменением после проверки всех импортов.

## Подключение MQL5

Главный файл советника расположен в `Experts/` и подключает библиотеки из вложенной папки:

```mql5
#include "Include\\NPA\\NPAFinancialLedger.mqh"
#include "Include\\NPA\\NPAFinancialResultBreakdown.mqh"
```

- `NPAFinancialResultBreakdown.mqh` задаёт отдельные формулы realized / floating / liquidation result; runtime-интеграция этого helper пока не завершена.
- `NPAExecutionCostModel.mqh` оценивает комиссию отдельной операции закрытия с настраиваемым минимумом и явным режимом округления.

Все внутренние зависимости библиотек используют относительные имена файлов и находятся в той же папке `Experts/Include/NPA/`.

## Размещение в терминале MetaTrader 5

Сохраняйте структуру каталогов проекта при копировании в каталог данных терминала:

- `Experts/NewProfitAsymmetricTurnoverEA.mq5` → `MQL5/Experts/NewProfitAsymmetricTurnoverEA.mq5`
- все файлы из `Experts/Include/NPA/` → `MQL5/Experts/Include/NPA/`

Таким образом, каталог библиотек физически находится внутри `MQL5/Experts/`, рядом с советником. Не переносите только MQ5-файл без папки `Include/NPA/`.

## Файловое хранилище

Реестр технических поколений использует `FILE_COMMON`. Его файл хранится в общей области данных терминалов MetaTrader, а не рядом с исходниками EA. Это отдельное runtime-хранилище, не путь подключения исходного кода.

## Статус

Это развиваемый наблюдательный каркас EA. Счёт Hedging обязателен. Торговые операции отключены и не реализованы; `InpEnableTrading=false` по умолчанию. Наличие файлов и корректных путей не означает, что текущая версия уже прошла компиляцию в MetaEditor.

## Рабочая область GitHub

Репозиторий: `ic8812825-maker/chatgpt.com-codex`  
Ветка: `work`  
Единственная папка проекта: `NEW_PROFIT_ASYMMETRIC_TURNOVER_EA/`
