# NEW PROFIT ASYMMETRIC TURNOVER EA

Основной проект MQL5 Expert Advisor для счёта MT5 с режимом Hedging.

## Структура проекта

```text
NEW_PROFIT_ASYMMETRIC_TURNOVER_EA/
├── Experts/
│   └── NewProfitAsymmetricTurnoverEA.mq5
├── Include/
│   └── NPA/                  # Библиотеки MQL5, подключаемые советником
├── Documentation/            # Математическая и техническая документация
├── Simulator/                # Вспомогательные исследовательские Python-модули
└── README.md                 # Этот файл — точка входа в проект
```

## Основные файлы

- Советник: `Experts/NewProfitAsymmetricTurnoverEA.mq5`
- Библиотеки: `Include/NPA/*.mqh`
- Математическое ядро: `Documentation/MATHEMATICAL_CORE.md`
- Полная документация: `Documentation/PROJECT_DOCUMENTATION.md`
- Исследовательский симулятор: `Simulator/`

## Подключение MQL5

Главный файл советника подключает библиотеки по относительному пути из папки `Experts`:

```mql5
#include "..\Include\NPA\NPAFinancialLedger.mqh"
```

Все внутренние зависимости библиотек находятся в одной папке `Include/NPA/` и подключаются по имени файла.

### Размещение в терминале MetaTrader 5

При установке содержимое папок проекта раскладывается в соответствующие каталоги данных терминала:

- `Experts/NewProfitAsymmetricTurnoverEA.mq5` → `MQL5/Experts/NewProfitAsymmetricTurnoverEA.mq5`
- все файлы из `Include/NPA/` → `MQL5/Include/NPA/`

Именно поэтому главный файл расположен непосредственно в `Experts/`, а библиотеки — в отдельной `Include/NPA/`. Относительный путь `..\\Include\\NPA\\...` из файла советника ведёт к общей папке `MQL5/Include/NPA/`. Не переносите только MQ5-файл без библиотеки.

## Статус

Это развиваемый наблюдательный каркас EA. Счёт Hedging обязателен. Торговые операции отключены и не реализованы; `InpEnableTrading=false` по умолчанию. Наличие файлов и корректных путей не означает, что текущая версия уже прошла компиляцию в MetaEditor.

## Рабочая область GitHub

Репозиторий: `ic8812825-maker/chatgpt.com-codex`  
Ветка: `work`  
Единственная папка проекта: `NEW_PROFIT_ASYMMETRIC_TURNOVER_EA/`
