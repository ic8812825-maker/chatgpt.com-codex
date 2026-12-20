#ifndef NPA_GENERATION_MANAGER_MQH
#define NPA_GENERATION_MANAGER_MQH

// Технический реестр: каждому впервые обнаруженному POSITION_IDENTIFIER
// назначается отдельный provisional generation ID.
// Это НЕ объединение нескольких позиций в экономическое поколение.
struct NPAGenerationLink
{
   ulong position_id;
   long  generation_id;
};

struct NPAGenerationManager
{
   NPAGenerationLink links[];
   long next_generation_id;
   string file_name;
   bool loaded;
};

void NPAResetGenerationManager(NPAGenerationManager &manager)
{
   ArrayResize(manager.links, 0);
   manager.next_generation_id = 1;
   manager.file_name = "";
   manager.loaded = false;
}

bool NPASaveGenerationManager(NPAGenerationManager &manager)
{
   if(!manager.loaded || manager.file_name == "")
      return false;

   int handle = FileOpen(manager.file_name,
                         FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      PrintFormat("NPA generation: не удалось открыть файл для записи. error=%d",
                  GetLastError());
      return false;
   }

   FileWriteString(handle,
                   StringFormat("NPA_GEN_V1|%I64d\r\n",
                                manager.next_generation_id));

   for(int i = 0; i < ArraySize(manager.links); ++i)
   {
      FileWriteString(handle,
                      StringFormat("P|%I64u|%I64d\r\n",
                                   manager.links[i].position_id,
                                   manager.links[i].generation_id));
   }

   FileFlush(handle);
   FileClose(handle);
   return true;
}

bool NPALoadGenerationManager(NPAGenerationManager &manager,
                              const string symbol,
                              const ulong magic)
{
   NPAResetGenerationManager(manager);

   const long login = AccountInfoInteger(ACCOUNT_LOGIN);
   manager.file_name = StringFormat("NPA_Generation_%I64d_%I64u_%s.csv",
                                    login, magic, symbol);

   int handle = FileOpen(manager.file_name,
                         FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      // Новый файл: отсутствие файла не является ошибкой.
      ResetLastError();
      manager.loaded = true;
      return NPASaveGenerationManager(manager);
   }

   bool header_seen = false;
   while(!FileIsEnding(handle))
   {
      const string line = FileReadString(handle);
      if(line == "")
         continue;

      string fields[];
      const ushort separator = (ushort)StringGetCharacter("|", 0);
      const int count = StringSplit(line, separator, fields);
      if(count <= 0)
         continue;

      if(fields[0] == "NPA_GEN_V1" && count >= 2)
      {
         manager.next_generation_id = (long)StringToInteger(fields[1]);
         if(manager.next_generation_id < 1)
            manager.next_generation_id = 1;
         header_seen = true;
      }
      else if(fields[0] == "P" && count >= 3)
      {
         const ulong position_id = (ulong)StringToInteger(fields[1]);
         const long generation_id = (long)StringToInteger(fields[2]);
         if(position_id == 0 || generation_id <= 0)
            continue;

         const int index = ArraySize(manager.links);
         if(ArrayResize(manager.links, index + 1) != index + 1)
         {
            FileClose(handle);
            return false;
         }
         manager.links[index].position_id = position_id;
         manager.links[index].generation_id = generation_id;

         if(generation_id >= manager.next_generation_id)
            manager.next_generation_id = generation_id + 1;
      }
   }

   FileClose(handle);
   manager.loaded = true;

   if(!header_seen)
      Print("NPA generation: заголовок версии отсутствовал; реестр восстановлен по доступным записям.");

   return NPASaveGenerationManager(manager);
}

long NPAFindGeneration(const NPAGenerationManager &manager,
                       const ulong position_id)
{
   for(int i = 0; i < ArraySize(manager.links); ++i)
   {
      if(manager.links[i].position_id == position_id)
         return manager.links[i].generation_id;
   }
   return 0;
}

long NPAResolveGeneration(NPAGenerationManager &manager,
                          const ulong position_id)
{
   if(!manager.loaded || position_id == 0)
      return 0;

   const long existing = NPAFindGeneration(manager, position_id);
   if(existing > 0)
      return existing;

   const int index = ArraySize(manager.links);
   if(ArrayResize(manager.links, index + 1) != index + 1)
      return 0;

   const long assigned = manager.next_generation_id++;
   manager.links[index].position_id = position_id;
   manager.links[index].generation_id = assigned;

   if(!NPASaveGenerationManager(manager))
   {
      // Не возвращаем неперсистентный ID как подтверждённый.
      ArrayResize(manager.links, index);
      manager.next_generation_id = assigned;
      return 0;
   }

   return assigned;
}

#endif // NPA_GENERATION_MANAGER_MQH
