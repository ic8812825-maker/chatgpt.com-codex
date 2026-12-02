# PLAN-019 — Изолированная runtime-проверка PLAN-015—018

Дата: 2026-12-02  
Статус: PARTIAL — изолированная проверочная копия прошла; полный Git checkout/runtime CI не подтверждён.  
RESEARCH ONLY · REAL_TRADING_ALLOWED=NO.

## 1. Что было проверено

Перед проверкой прочитаны текущие версии расчётных и тестовых файлов PLAN-015—018 из ветки GitHub `work`. Попытка клонировать репозиторий в runtime завершилась ошибкой DNS (`Could not resolve host: github.com`). Поэтому для проверки была собрана временная локальная среда из содержимого, полученного через GitHub file retrieval. Она не является git checkout и не подтверждает состояние рабочего дерева/CI.

В локальной среде выполнены:
- 19 unit test cases по сценариям PLAN-015—018 — **19 passed, 0 failed**;
- PLAN-015 exact Decimal path sweep — **1 616 checks passed**;
- PLAN-016 exact Decimal invariant sweep — **15 015 checks passed**.

Unit tests охватывали:
- сценарии 1/3 с возвратом к P1;
- сценарии 2/4 с продолжением;
- T2 endpoint;
- отдельность OPEN и FULL ledgers;
- первоначальный realized loss ровно один раз;
- по-ноговую сумму против closed-form на сетке параметров;
- монотонность и нижнюю границу open-book результата;
- отказ на недопустимой ветке/параметрах.

## 2. Контрольные значения, повторно подтверждённые

Для A=500, K=2:
- T2: OPEN=+1000, realized close=−1000, FULL=0;
- возврат к P1: ноги 0 / −200 / +900, OPEN=+700, FULL=−300;
- continuation H=100: ноги +1200 / +40 / −180, OPEN=+1060, FULL=+60.

Сценарии зеркальны по направлению при использовании directed displacement u=s(P−P2).

## 3. Ограничение доказательства

Эти результаты подтверждают проверенную локальную копию математической логики. Но:
- Git clone не состоялся из-за недоступности github.com по DNS;
- фактическое выполнение непосредственно из полного checkout репозитория не подтверждено;
- GitHub Actions не подтверждён;
- PLAN-017 отдельный standalone test проверен в составе 19 unit tests, но CI отсутствует;
- broker/execution, Bid/Ask, spread, commission, swap, FX, slippage и margin не проверялись.

Поэтому статус не повышается до полного repository verification или broker validation. До запуска в полном checkout результаты считать **isolated validation PASS / repository execution NOT CONFIRMED**.

## 4. Следующий шаг

Получить доступный git checkout/CI-runner и выполнить точные файлы ветки work без реконструкции; сравнить результаты с этим isolated validation. После этого можно переходить к следующему математическому этапу. Не менять структуру позиций и не рассчитывать истинный BE без отдельного согласования базы.
