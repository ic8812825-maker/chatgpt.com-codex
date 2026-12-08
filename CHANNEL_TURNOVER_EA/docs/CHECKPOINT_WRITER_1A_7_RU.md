# SystemCheckpoint Writer — ТЗ №1A-7

CT_CheckpointWrite — единственная новая точка записи согласованного системного состояния.

Алгоритм:
1. Установить reentrancy guard и проверить кандидат.
2. Найти последний однозначный валидный committed slot.
3. Если слотов нет — generation 0 / sequence 1. Иначе увеличить generation и sequence и выбрать противоположный слот.
4. Сформировать canonical payload и CRC-32.
5. Перезаписать только неактивный data slot и выполнить FileFlush.
6. Повторно прочитать data slot, проверить header/size/checksum, десериализовать и валидировать.
7. Записать отдельный commit record: format, generation, sequence, checkpoint ID, payload size, payload checksum, commit checksum.
8. Flush, read-back и проверить commit record.
9. Повторно прочитать полную committed пару data+commit через loader.

Файлы имеют вид CTEA_SYS_<owner>_S1.dat/.commit и S2.dat/.commit в FILE_COMMON. Единого mutable active_slot pointer нет. Старый committed slot не перезаписывается до успешной фиксации другого слота. FileMove как доказательство атомарности не используется.

При ошибке сериализации, записи, flush, read-back, checksum, deserialization или commit verification Writer возвращает false с причиной. Старый слот не трогается; кандидатный слот может остаться неподтверждённым.

Протокол рассчитан на обнаружение неполной записи/аварийного завершения процесса при сохранности предыдущего слота и файловой системы. Он не обещает атомарность файловой системы, сохранность при отказе накопителя, torn writes на уровне носителя или гарантированную сохранность при потере питания. FileFlush не является доказательством аппаратного fsync.