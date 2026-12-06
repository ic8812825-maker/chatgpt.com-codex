# Проверка событийной модели — ТЗ №3
Независимая абстрактная Python-модель покрывает уникальные deal tickets, partial volumes, active remainder, rejected order и authoritative reconciliation snapshot. Она не является MT5 server simulator.

Инварианты: повторный ticket не добавляет объём; один child fill не завершает пару; partial ниже target; active remainder отдельно; accepted/placed/restart/delayed/position update не создают fill; reconciliation заменяет локальный объём авторитетным снимком, а не суммирует его.

Фактические unit tests: два STOP partial deals 0.40+0.30; LIMIT 1.00; duplicate ticket; другая доставка тех же уникальных deals; одиночный fill. Assertions прошли. Это PASS только для этих абстрактных unit cases.

Ограничения: не моделируются все MQL5 transaction types, DEAL_UPDATE/DELETE version history, серверная очередь, брокерский execution mode, timeout semantics, persistent operation journal и реальный restart. Delayed callback безопасен не сортировкой времени прихода, а идентичностью факта и reconciliation истории. После рестарта повторное торговое намерение невозможно исключить без durable journal, которого в EA нет. RoleResolver не реализован.