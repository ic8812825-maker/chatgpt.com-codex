# ТЗ №3A-V — итог независимого аудита

**Общий статус: PARTIAL — ТЗ №3A не принимается как полностью доказанное.**

- База branch `work`: `9f0dcb407432dd84fc933b2fee434d7d8dbec5a7` — подтверждена, совпала с заданным base SHA.
- Архив ТЗ №3A: SHA-256 совпал с заявленным; 19/19 файлов присутствуют.
- Независимый Fraction oracle: 4 траектории × A/B, T1–T9; 128 позиций и 56 snapshot comparisons; финансовых расхождений с T3A model — 0.
- OPEN-03 A: `Total(T_n)=KA[0.30-0.70(n-4)]`, (n\ge4), поэтому в идеальной модели Total стремится к (-\infty).
- OPEN-03 B: приращения чередуются (-0.70KA/+1.30KA); двухшаговая сумма (+0.60KA).
- OPEN-04: gross 2.70 → 4.40 → 2.70 подтверждён при полных fills/closes.
- Bid/Ask: одиночный trigger возможен; атомарность пары не доказана.
- Повторный запуск прежнего набора: 22/22 PASSED.
- Независимый набор T3A-V: 24/24 PASSED.
- Mutation testing прежнего набора: 4 мутации убиты, 2 критические мутации пережили все 22 теста.
- Обнаружены дефекты T3A ledger: конфликтующий adjustment key silently ignored; смешанные валюты суммируются без FX conversion/rejection.
- Intent/Event/Restart остаётся in-memory abstraction; durable crash recovery и MT5 lifecycle не проверены.
- MetaEditor/MQL5 compile и MT5 Strategy Tester: NOT EXECUTED — MT5 environment unavailable.

Полный комплект из 15 отчётов и 6 тестовых материалов (включая независимый oracle, 24 теста, test cases и execution log) вложен в архив `T3AV_AUDIT_BUNDLE.tar.xz` в этом каталоге.

Торговые исходники не изменялись. Реальные торговые вызовы не добавлялись. `REAL_TRADING_ALLOWED=NO`; `EnableTrading=false`.

**Остановка:** не переходить к ТЗ №4 и не начинать торговую реализацию до отдельного решения владельца.
