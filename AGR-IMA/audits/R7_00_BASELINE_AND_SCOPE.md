# Исходная база R7

Фактический HEAD work 9485737caaf5daa706a0cb00fd459bd156fc9c1c совпал с контрольной точкой. После R5 124240ec69f90291d45f3fd90077473672fffdce установлено 10 последовательных коммитов R6. Проверены родители и пути.

- [63471e70127d97c88127232b45fae87037219923](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/63471e70127d97c88127232b45fae87037219923) agr-ima(r6-irb-00): derive limit anchor and liquidation-aware B contract
- [5d2c7137d18fe26ee64ba716a9ced1801a6e9d81](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/5d2c7137d18fe26ee64ba716a9ced1801a6e9d81) agr-ima(r6-irb-01): prove exposure integral and recovery distance tradeoff
- [8b4a47a3247ee9b976e522a29a06793447d36875](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/8b4a47a3247ee9b976e522a29a06793447d36875) agr-ima(r6-irb-02): derive causal risk-token reactivation and exact feasibility
- [1c09ec367b1a3453132336f73d2dd07404cd58c9](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/1c09ec367b1a3453132336f73d2dd07404cd58c9) agr-ima(r6-irb-03): formalize conditional repeated-reactivation turnover obstruction
- [7960491afb57884f850cd1adcdf7fde2480ef3f0](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/7960491afb57884f850cd1adcdf7fde2480ef3f0) agr-ima(r6-irb-04): derive exact reactivation budget and finite horizon
- [1e6f90644143f0063fc24372103a95808a7b2d1a](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/1e6f90644143f0063fc24372103a95808a7b2d1a) agr-ima(r6-irb-05): derive partial recovery contraction and variable-distance fallback
- [066a343c02d94bb3812ba1bce40f9697f98a7391](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/066a343c02d94bb3812ba1bce40f9697f98a7391) agr-ima(r6-irb-06): prove mixed-path turnover bound and strict-loss counterexamples
- [6768f2d9af883eb00c6e10774960fa3678ab395d](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/6768f2d9af883eb00c6e10774960fa3678ab395d) agr-ima(r6-irb-07): derive adaptive geometry frontier and causal horizon kernel
- [5d2e5ceddf763344842cc97f014456501a5200e4](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/5d2e5ceddf763344842cc97f014456501a5200e4) agr-ima(r6-irb-08): add exact rational finite-horizon reference kernel
- [9485737caaf5daa706a0cb00fd459bd156fc9c1c](https://github.com/ic8812825-maker/chatgpt.com-codex/commit/9485737caaf5daa706a0cb00fd459bd156fc9c1c) agr-ima(r6-irb-09): publish final mathematical verdict and grid controls

Получены R6-00…07, reference/r6_irb_discrete.py и R6-09. R6-08 представлен исследовательским Python-модулем. Прочитаны нормативный контракт, ограничения исполнения, статусы, исходы R5 и контрольные случаи IRB. Исторические оригиналы имеют BLOCKED_SOURCE_MISSING. R6 фиксирует только аналитические доказательства и NOT_RUN. Реестр гипотез R7: предельный якорь и ликвидация B, интегральная обратимость D, реactivation E, сжатие и оборот E+, горизонты R6-04, однооконная допустимость R6-07, условное ядро R6-DP. Реальная торговля CLOSED, отправная точка неизменна.
