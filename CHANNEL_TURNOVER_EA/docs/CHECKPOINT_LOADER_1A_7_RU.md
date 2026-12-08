# SystemCheckpoint Loader — ТЗ №1A-7

CT_CheckpointLoad проверяет два slot commit files независимо, валидирует commit record и checksum, сопоставляет generation/sequence/checkpoint ID/payload size/checksum с data header, пересчитывает CRC-32 фактического payload, десериализует полный SystemCheckpoint и выполняет cross-component validation. Выбирается самое высокое sequence среди валидных committed поколений; одинаковое sequence с разными ID означает отказ. Затем сверяются symbol/magic и account login/server/company.

Загрузка возвращает объект в staging и не меняет runtime Registry/Controller. В OnInit отдельно выполняются account book preflight, history reconciliation и Registry/live-book reconciliation на staging копиях. Только после этого staging переносится в runtime. Неуспех оставляет Controller в ERROR_RECOVERY.

Pending events сейчас не replay-ятся: наличие хотя бы одного pending event приводит к RECOVERY_REQUIRED/fail-closed. Автоматический импорт legacy RegistryStore/StateStore не выполняется. При отсутствии unified checkpoint, но наличии legacy state или broker positions/pending, пустой старт запрещён.

In-memory install не является одной атомарной операцией; при ошибке установки EA остаётся заблокированным. Полный transactional in-memory swap не доказан. История/книга сверяются до runtime install; при неоднозначной идентичности роли не назначаются.