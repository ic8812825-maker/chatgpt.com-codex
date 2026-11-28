# Трассировка и обязательный математический контроль

Деньги в центах, цены в пунктах. Для номинальных границ действуют нормативные пары и стоимость 1 USD/(лот·пункт). Для событийных выводов предполагается неизменная база, корректно объявленный корень, валидированные события и заданные цены. Статус программного исполнения всех перечисленных регрессий NOT_RUN.

| ID | Утверждение | Доказательство или условие | Модуль | Регрессия | Статус |
|---|---|---|---|---|---|
| P01 | 3825 пар | Σ претендентов по m=51·75 | lot_space | test_lot_space | PROVEN |
| P02 | Минимум A 1496 центов | При q=1 минимальная пара (100,99), L возрастает | nominal_transition | test_nominal_transition | PROVEN |
| P03 | Минимум A со строгим OWN_BE 2384 | q≤3 исключены, (100,96) имеет C=1184 | be_model | test_nominal_transition | PROVEN |
| P04 | Максимум F 28800 | G возрастает на обеих ветвях C_min, максимум при (150,50) | nominal_transition | test_nominal_transition | PROVEN |
| P05 | Максимальный U для строгого входа 28799 | U<G и целые центы | be_model | test_r3a_boundaries | PROVEN |
| P06 | U=28800 не проходит | Даже при максимальном G BE=600, граница строгая | be_model | test_be_model | PROVEN |
| P07 | Снятие оценки не создаёт g | Δk=−e, ΔE=0, ΔW=e | cost_model | test_expense_lifecycle | PROVEN |
| P08 | Резерв нейтрален | B_available+R=B, проводка не входит в B,E,W | capital_events | test_r3a_phase_grid | PROVEN |
| P09 | При закрытии по mark g+v сохраняется | Закрытая нога переносит v_i в g, Δg+Δv=0 | phase_transition | test_conservation | PROVEN |
| P10 | Повторное признание запрещено | REALIZED терминален, replay сверяет обе суммы | cost_model | test_expense_lifecycle | PROVEN для описанного автомата |
| P11 | Терминальный ключ не используется повторно | REALIZED/RELEASED остаются в индексе replay | cost_model | test_expense_lifecycle | PROVEN для описанного автомата |
| P12 | Типизированный переход не принимает необоснованный realized | Только закрытие добавляет s·l·(f−p₀); сверяется сертификат | capital_events | test_capital_provenance | PROVEN для нормативного интерфейса |
| P13 | Ориентация завершённого хода сохраняется | Двойная смена знаков даёт s′Δp′=sΔp | price_geometry | test_scenario_separation | PROVEN в MODEL-FIXED |
| P14 | Dmax не сбрасывается при перевороте | Наблюдение берёт max со старым Dmax, rollover сохраняет ledger | capital_ledger | test_r3a_phase_grid | PROVEN для событийного интерфейса |
| P15 | Согласование номинального и событийного W | Достаточно равенства граничной базы, движения, исполнений, расходов и Δk | nominal_transition | test_nominal_event_equivalence | CONDITIONAL |
| P16 | Бесконечный активный A даёт неограниченные потери | При номинале и строгом OWN_BE сумма ≥2384·N | nominal_transition | test_nominal_transition | PROVEN при указанных предпосылках |
| P17 | Историческое U=46720 не подтверждено | Нужен исходный отчёт, событие и правило оценки; порог 17921 доказан только номинально | источники | историческая регрессия | BLOCKED_SOURCE_MISSING |
| P18 | Гарантированный внутренний J пока не доказан | Переклассификация нейтральна для E, непарная экспозиция допускает потери | conservation | test_event_conservation | OPEN |

Альтернативы при снятии предпосылок: q=0 меняет нижнюю границу; слабый BE включает равенство 600; разные fill и mark дают поправку исполнения; переменные якоря или направление меняют A/F; ослабление положительного минимума требует отдельного исследования суммы потерь. Равенство граничных W не означает равенства Dmax.

[Расходы](R3A_EXPENSE_REPLAY_CERTIFICATE.md) · [Сохранение](R3A_CAPITAL_CONSERVATION_CERTIFICATE.md) · [Геометрия](R3A_REACHABILITY_CERTIFICATE.md) · [Номинальные границы](R3A_NOMINAL_EVENT_RECONCILIATION.md) · [Покрытие](R3A_REGRESSION_COVERAGE_MATRIX.md)
