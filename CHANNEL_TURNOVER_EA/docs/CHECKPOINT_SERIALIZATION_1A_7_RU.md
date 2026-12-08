# SystemCheckpoint serialization — ТЗ №1A-7

Serializer version: 1. Schema version: 2. Канонический payload — ASCII token stream с разделителем ;. Строки кодируются как UTF-8 bytes в hex, поэтому разделители, переводы строк и Unicode не меняют границы полей. Каждое поле сериализуется явно; FileWriteStruct не применяется.

Порядок полей: marker CTCP, serializer/schema versions, sequence/generation/checkpoint ID, owner identity (symbol/magic/account login/server/company), timestamp, Controller state/cycle/points/T2 evidence/role approval, Tracker pair and both legs, Rebuild record and flags, event watermarks, counts, Registry records, ticket history, tracked deals, pending events.

Коллекции сериализуются по каждому полю каждой записи:
- Registry: logical ID, cycle/generation, origin/open points, role/direction, initial/current volume, position identifier/current ticket/origin order/origin deal, timestamps, survivor/active/identity-confirmed.
- Ticket history: logical ID, position identifier, previous/current ticket, timestamp.
- Deal: deal/order/position identifiers and volume.
- Event: sequence/key/kind/order/deal/position tickets/time_msc.

Лимиты: payload 16 MiB; Registry 10,000; ticket history 50,000; deals 50,000; pending events 4,096; decoded string token 4,096 UTF-8 bytes. CRC-32 рассчитывается по точным ASCII bytes payload. Размеры коллекций проверяются до ArrayResize.

Добавлен CT_Checkpoint_RoundTrip_SelfTest.mq5 с Registry, ticket history, Tracker, deals, Rebuild и pending EventJournal record. Он сравнивает содержимое полей и коллекций после serialize/deserialize. Исходник добавлен, но MetaEditor/MT5 запуск не выполнялся: NOT RUN.

CRC-32 обнаруживает случайное повреждение, но не является криптографической аутентификацией. Аппаратная durability не заявляется.