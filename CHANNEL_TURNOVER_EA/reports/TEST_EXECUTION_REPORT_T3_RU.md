# Фактический запуск тестов — ТЗ №3
Python standard library reference unit model фактически запускалась. Результат: PASS — 20 конфигураций геометрии (4 траектории × 5 A), T20, integer tick chain 20 000 координат; PASS — верхний/нижний one-sided Bid/Ask; PASS — partial STOP 0.40+0.30 и LIMIT 1.00; PASS — duplicate deal ticket idempotence; PASS — different delivery order of same unique deal facts; PASS — single fill incomplete; PASS — ledger dedup and signed rebate arithmetic.

Вывод модели: geometry cases=20; upper pair [(true,false),(false,false),(false,false)]; lower pair аналогично; event duplicate idempotent=true, delivery order invariant=true, single fill incomplete=true; ledger test realized gross=3, costs=1.55, floating=12, total=13.45.

MQL5 compile NOT RUN. MetaEditor/MT5 Strategy Tester NOT RUN. EA integration NOT RUN. Broker-specific margin/tick value/fees/triggers NOT TESTED. PASS относится только к независимым Python assertions; не переносить на MQL5.