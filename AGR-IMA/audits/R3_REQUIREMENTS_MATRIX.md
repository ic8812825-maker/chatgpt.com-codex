# Требования R3

| Требование | Источник | Формула | Единицы | Предпосылки | Модуль | Тест |
|---|---|---|---|---|---|---|
| Точная граница | BE_DEFINITIONS | n<600d | пункты | d>0 | exact_units | exact_units |
| Лоты | LOT_GEOMETRY | q=m−h | сотые лота | сетка | lot_space | lot_space |
| Позиции | EXECUTION_ACCOUNTING | v=s·m·Δp | центы | номинал | position | positions |
| Ledger | MONEY_CONSERVATION | W=B_start+g−a+v−k | центы | замкнутый счёт | capital_ledger | capital_ledger |
| Расходы | EXECUTION_ACCOUNTING | C=4(m+h)+400 | центы | раздельное признание | cost_model | cost_accounting |
| Фазы | PROJECT_CONTRACT | H↓, M↓, FLAT, M′↑, H′↑ | позиции | полный переворот | phase_transition | phase_transitions |
| Сохранение | MONEY_CONSERVATION | ΔW=Δg+Δv−Δa−Δk | центы | единая база | conservation | conservation |
| Экспозиция | PRICE_GEOMETRY | ΣnᵢΔpᵢ | центы | фиксированный объём на интервале | price_geometry | price_geometry |
| BE | BE_DEFINITIONS | (T−W)/q | пункты | фиксированный q | be_model | be_model |
| Просадка | DRAWDOWN_INVARIANT | D=P−W | центы | согласованные наблюдения | drawdown | drawdown |
| Вход | ACCEPTANCE_RULES | BE<600 и лимиты | центы, пункты | явная модель | eligibility | eligibility |
| A/F | MODEL_SEPARATION | U′=U+C±300q | центы | номинальная модель | nominal_transition | nominal_transition |
| Эталон | R2A_FINAL_VERDICT | независимое сравнение | исходные единицы | разрешённое исполнение | reference | reference_equivalence, counterexamples |
