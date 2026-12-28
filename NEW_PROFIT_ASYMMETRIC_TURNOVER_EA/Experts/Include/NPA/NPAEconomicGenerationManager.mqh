#ifndef NPA_ECONOMIC_GENERATION_MANAGER_MQH
#define NPA_ECONOMIC_GENERATION_MANAGER_MQH

// Economic strategy generations are deliberately separate from broker
// POSITION_IDENTIFIER and the legacy technical generation registry.
// A position can be linked to exactly one economic generation.
enum ENUM_NPA_ECONOMIC_GENERATION_STATUS
{
   NPA_EGEN_CREATED = 0,
   NPA_EGEN_ACTIVE = 1,
   NPA_EGEN_PARTIALLY_REDUCED = 2,
   NPA_EGEN_CLOSED = 3,
   NPA_EGEN_CANCELLED = 4
};

struct NPAEconomicGeneration
{
   long   generation_id;
   long   parent_generation_id;
   ulong  operation_id;
   datetime created_at;
   ENUM_NPA_ECONOMIC_GENERATION_STATUS status;
};

struct NPAEconomicPositionLink
{
   ulong position_id;
   long  generation_id;
};

struct NPAEconomicGenerationManager
{
   NPAEconomicGeneration generations[];
   NPAEconomicPositionLink links[];
   long next_generation_id;
   string file_name;
   bool loaded;
};

void NPAEconomicReset(NPAEconomicGenerationManager &manager)
{
   ArrayResize(manager.generations, 0);
   ArrayResize(manager.links, 0);
   manager.next_generation_id = 1;
   manager.file_name = "";
   manager.loaded = false;
}

int NPAEconomicFindGeneration(const NPAEconomicGenerationManager &manager,
                              const long generation_id)
{
   for(int i = 0; i < ArraySize(manager.generations); ++i)
      if(manager.generations[i].generation_id == generation_id)
         return i;
   return -1;
}

int NPAEconomicFindPosition(const NPAEconomicGenerationManager &manager,
                            const ulong position_id)
{
   for(int i = 0; i < ArraySize(manager.links); ++i)
      if(manager.links[i].position_id == position_id)
         return i;
   return -1;
}

bool NPAEconomicSave(NPAEconomicGenerationManager &manager)
{
   if(!manager.loaded || manager.file_name == "")
      return false;

   int handle = FileOpen(manager.file_name,
                         FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
      return false;

   FileWriteString(handle,
      StringFormat("NPA_EGEN_V1|%I64d\r\n", manager.next_generation_id));
   for(int i = 0; i < ArraySize(manager.generations); ++i)
   {
      const NPAEconomicGeneration g = manager.generations[i];
      FileWriteString(handle,
         StringFormat("G|%I64d|%I64d|%I64u|%I64d|%d\r\n",
                      g.generation_id, g.parent_generation_id,
                      g.operation_id, (long)g.created_at, (int)g.status));
   }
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

bool NPAEconomicLoad(NPAEconomicGenerationManager &manager,
                     const string symbol,
                     const ulong magic)
{
   NPAEconomicReset(manager);
   manager.file_name = StringFormat("NPA_EconomicGenerations_%I64d_%I64u_%s.csv",
                                    AccountInfoInteger(ACCOUNT_LOGIN),
                                    magic, symbol);

   int handle = FileOpen(manager.file_name,
                         FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      ResetLastError();
      manager.loaded = true;
      return NPAEconomicSave(manager);
   }

   bool header_seen = false;
   bool valid = true;
   while(!FileIsEnding(handle))
   {
      const string line = FileReadString(handle);
      if(line == "")
         continue;
      string fields[];
      const int count = StringSplit(line, (ushort)StringGetCharacter("|", 0), fields);
      if(count <= 0)
         continue;

      if(fields[0] == "NPA_EGEN_V1" && count == 2)
      {
         manager.next_generation_id = (long)StringToInteger(fields[1]);
         header_seen = (manager.next_generation_id > 0);
      }
      else if(fields[0] == "G" && count == 6)
      {
         NPAEconomicGeneration g;
         g.generation_id = (long)StringToInteger(fields[1]);
         g.parent_generation_id = (long)StringToInteger(fields[2]);
         g.operation_id = (ulong)StringToInteger(fields[3]);
         g.created_at = (datetime)StringToInteger(fields[4]);
         g.status = (ENUM_NPA_ECONOMIC_GENERATION_STATUS)StringToInteger(fields[5]);
         bool duplicate_operation = false;
         for(int j = 0; j < ArraySize(manager.generations); ++j)
         {
            if(manager.generations[j].operation_id == g.operation_id)
               duplicate_operation = true;
         }
         if(g.generation_id <= 0 || g.operation_id == 0 ||
            g.parent_generation_id < 0 ||
            g.parent_generation_id == g.generation_id ||
            g.status < NPA_EGEN_CREATED || g.status > NPA_EGEN_CANCELLED ||
            duplicate_operation ||
            NPAEconomicFindGeneration(manager, g.generation_id) >= 0)
         {
            valid = false;
            break;
         }
         const int n = ArraySize(manager.generations);
         if(ArrayResize(manager.generations, n + 1) != n + 1)
         {
            valid = false;
            break;
         }
         manager.generations[n] = g;
      }
      else if(fields[0] == "P" && count == 3)
      {
         const ulong position_id = (ulong)StringToInteger(fields[1]);
         const long generation_id = (long)StringToInteger(fields[2]);
         if(position_id == 0 || generation_id <= 0 ||
            NPAEconomicFindPosition(manager, position_id) >= 0)
         {
            valid = false;
            break;
         }
         const int n = ArraySize(manager.links);
         if(ArrayResize(manager.links, n + 1) != n + 1)
         {
            valid = false;
            break;
         }
         manager.links[n].position_id = position_id;
         manager.links[n].generation_id = generation_id;
      }
   }
   FileClose(handle);

   // Validate references after all generation rows have been loaded.
   for(int i = 0; i < ArraySize(manager.generations); ++i)
   {
      const long parent = manager.generations[i].parent_generation_id;
      if(parent > 0 && NPAEconomicFindGeneration(manager, parent) < 0)
         valid = false;
   }
   for(int i = 0; i < ArraySize(manager.links); ++i)
      if(NPAEconomicFindGeneration(manager, manager.links[i].generation_id) < 0)
         valid = false;

   if(!valid || !header_seen)
   {
      Print("NPA economic generations: invalid or unsupported registry; fail-closed.");
      return false;
   }

   for(int i = 0; i < ArraySize(manager.generations); ++i)
      if(manager.generations[i].generation_id >= manager.next_generation_id)
         manager.next_generation_id = manager.generations[i].generation_id + 1;

   manager.loaded = true;
   return NPAEconomicSave(manager);
}

long NPAEconomicCreateGeneration(NPAEconomicGenerationManager &manager,
                                 const long parent_generation_id,
                                 const ulong operation_id)
{
   if(!manager.loaded || operation_id == 0 || parent_generation_id < 0)
      return 0;
   if(parent_generation_id > 0 &&
      NPAEconomicFindGeneration(manager, parent_generation_id) < 0)
      return 0;

   // operation_id is the idempotency key. A retried create request
   // must return the already persisted generation, never create a duplicate.
   for(int i = 0; i < ArraySize(manager.generations); ++i)
   {
      if(manager.generations[i].operation_id == operation_id)
      {
         if(manager.generations[i].parent_generation_id != parent_generation_id)
            return 0;
         return manager.generations[i].generation_id;
      }
   }

   const long id = manager.next_generation_id;
   const int n = ArraySize(manager.generations);
   if(ArrayResize(manager.generations, n + 1) != n + 1)
      return 0;

   manager.generations[n].generation_id = id;
   manager.generations[n].parent_generation_id = parent_generation_id;
   manager.generations[n].operation_id = operation_id;
   manager.generations[n].created_at = TimeCurrent();
   manager.generations[n].status = NPA_EGEN_CREATED;
   manager.next_generation_id++;

   if(!NPAEconomicSave(manager))
   {
      ArrayResize(manager.generations, n);
      manager.next_generation_id = id;
      return 0;
   }
   return id;
}

bool NPAEconomicLinkPosition(NPAEconomicGenerationManager &manager,
                             const ulong position_id,
                             const long generation_id)
{
   if(!manager.loaded || position_id == 0 ||
      NPAEconomicFindGeneration(manager, generation_id) < 0)
      return false;

   const int generation_index =
      NPAEconomicFindGeneration(manager, generation_id);
   if(generation_index < 0)
      return false;
   if(manager.generations[generation_index].status == NPA_EGEN_CLOSED ||
      manager.generations[generation_index].status == NPA_EGEN_CANCELLED)
      return false;

   const int existing = NPAEconomicFindPosition(manager, position_id);
   if(existing >= 0)
      return (manager.links[existing].generation_id == generation_id);

   const int n = ArraySize(manager.links);
   if(ArrayResize(manager.links, n + 1) != n + 1)
      return false;
   manager.links[n].position_id = position_id;
   manager.links[n].generation_id = generation_id;

   if(!NPAEconomicSave(manager))
   {
      ArrayResize(manager.links, n);
      return false;
   }
   return true;
}

long NPAEconomicResolvePosition(const NPAEconomicGenerationManager &manager,
                                const ulong position_id)
{
   if(!manager.loaded || position_id == 0)
      return 0;
   const int index = NPAEconomicFindPosition(manager, position_id);
   return index < 0 ? 0 : manager.links[index].generation_id;
}

bool NPAEconomicSetStatus(NPAEconomicGenerationManager &manager,
                          const long generation_id,
                          const ENUM_NPA_ECONOMIC_GENERATION_STATUS status)
{
   if(!manager.loaded || status < NPA_EGEN_CREATED || status > NPA_EGEN_CANCELLED)
      return false;
   const int index = NPAEconomicFindGeneration(manager, generation_id);
   if(index < 0)
      return false;
   const ENUM_NPA_ECONOMIC_GENERATION_STATUS old_status =
      manager.generations[index].status;

   bool transition_allowed = false;
   if(old_status == NPA_EGEN_CREATED)
      transition_allowed = (status == NPA_EGEN_ACTIVE ||
                            status == NPA_EGEN_CANCELLED);
   else if(old_status == NPA_EGEN_ACTIVE)
      transition_allowed = (status == NPA_EGEN_PARTIALLY_REDUCED ||
                            status == NPA_EGEN_CLOSED);
   else if(old_status == NPA_EGEN_PARTIALLY_REDUCED)
      transition_allowed = (status == NPA_EGEN_PARTIALLY_REDUCED ||
                            status == NPA_EGEN_CLOSED);

   if(!transition_allowed)
      return false;

   manager.generations[index].status = status;
   if(!NPAEconomicSave(manager))
   {
      manager.generations[index].status = old_status;
      return false;
   }
   return true;
}

#endif // NPA_ECONOMIC_GENERATION_MANAGER_MQH
