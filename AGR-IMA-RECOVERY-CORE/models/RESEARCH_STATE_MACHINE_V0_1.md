# Исследовательская машина состояний AGR-IMA v0.1

**Статус:** SPECIFICATION DRAFT / NO EXECUTION CODE / NOT TRADING-READY  
**Baseline:** A — закрыть всю старую корзину, затем открыть новую комбинацию.  
**Ограничения:** максимум 5 открытых позиций; INITIAL_WIN_PROCEEDS исключён из Recovery.

## 1. Состояния
| Код | Состояние | Смысл |
|---|---|---|
| S0 | INITIAL_LOCK | BUY 1.00 и SELL 1.00 подтверждены |
| S1 | WINNING_LEG_CLOSED | Движение D достигнуто; закрытие выигравшей ноги и fills сверены |
| S2 | RECOVERY_ANALYSIS | Рассчитываются PnL остатка, ledger, риск и кандидат перехода |
| S3 | TRANSITION_PRECHECK | Проверены provenance, лимит позиций, цены, лоты, расходы и возможность close |
| S4 | OLD_BOOK_CLOSED | Старая книга полностью закрыта и reconciled |
| S5 | NEW_BOOK_OPENING | Новая комбинация открывается; fills учитываются отдельно |
| S6 | RECOVERY_MONITORING | Новая корзина подтверждена; мониторинг и триггеры |
| S7 | RECOVERY_TERMINAL | Все обязательства закрыты; критерий T3-A/T3-B проверен |
| SX | SAFE_HALT | Неопределённость/нарушение; новые рискованные действия запрещены |

## 2. Инварианты
1. Открытых позиций не более пяти после каждого подтверждённого события.
2. INITIAL_WIN_PROCEEDS не финансирует Recovery, комиссии, маржу, collateral или резерв.
3. Неизвестный статус заявки/fill переводит в SAFE_HALT.
4. Следующий переход невозможен до reconciliation предыдущих исполнений.
5. Локальный BE корзины не является доказательством Recovery.
6. Терминальный успех требует закрытых позиций, нулевых неурегулированных обязательств и отдельной проверки T3-A/T3-B.
7. Полный close/open — две фазы, а не атомарная транзакция; gap и отказ открытия моделируются явно.

## 3. Переходы
- S0 → S1: триггер D достигнут по определённому источнику цены; закрытие выигравшей ноги подтверждено fills.
- S1 → S2: прибыль выигравшей ноги изолирована в provenance ledger; остаток переоценён.
- S2 → S3: сформирован кандидат A/B/C с точными направлениями, объёмами, денежными потоками и risk bounds.
- S3 → S4: precheck пройден; закрытия всё равно могут быть частичными или отклонёнными.
- S4 → S5: старая книга пуста, fills и costs сверены.
- S5 → S6: новая целевая книга полностью подтверждена.
- S6 → S2: наступил следующий триггер пересчёта.
- Любое состояние → SX: нарушен инвариант, данные устарели, неизвестно исполнение, не подтверждён капитал или превышен лимит.
- S6 → S7: все обязательства закрыты и терминальный критерий доказан.

## 4. Варианты архитектуры
A (baseline): полное закрытие старой книги, reconciliation, затем открытие новой. Преимущество — чистая смена книги; риск — разрыв между фазами и необходимость покрыть расходы закрытия до открытия новой.
B: частичная корректировка старой книги; сохраняет часть экспозиции и усложняет provenance.
C: гибрид; отдельная спецификация и явные правила выбора.
A/B/C сравниваются на одинаковых траекториях, котировках, расходах и начальном Recovery Capital.

## 5. Псевдокод последовательности
    on_event(event):
        validate_schema_and_freshness(event)
        if validation_failed: SAFE_HALT
        reconcile_positions_and_event_ledger()
        if reconciliation_failed: SAFE_HALT
        assert open_positions <= 5
        assert forbidden_source_unavailable_to_recovery
        if INITIAL_LOCK and trigger_D_confirmed:
            close_winning_leg()
            wait_for_confirmed_fills()
            state = WINNING_LEG_CLOSED
        if RECOVERY_ANALYSIS:
            candidate = evaluate_transition_A()
            compare_B_and_C_for_research_only()
            if no_candidate_passes_precheck: SAFE_HALT
            state = TRANSITION_PRECHECK
        if TRANSITION_PRECHECK:
            close_all_old_positions()
            reconcile_close_fills_and_costs()
            if old_book_not_empty: SAFE_HALT
            open_new_book()
            reconcile_each_open_fill()
            if target_book_not_confirmed: SAFE_HALT
            state = RECOVERY_MONITORING

Это порядок проверок, не исполняемый код. Он не выбирает лоты и не отправляет реальные заявки.

## 6. Нерешённые вопросы до lot sizing
Точный R_0 и provenance; спецификация инструмента; правило определения D; резерв на close/open; функция выбора объёмов; adverse/gap пределы; поведение при закрытой старой книге и отказе открытия новой; доказуемость T1/T2/T3.

## 7. Статус
Это исследовательская спецификация, не доказанный алгоритм восстановления и не пригодная для реального исполнения система.
