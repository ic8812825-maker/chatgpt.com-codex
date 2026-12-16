#ifndef LTE_OBJECT_REGISTRY_MQH
#define LTE_OBJECT_REGISTRY_MQH

#include "LTEIdentity.mqh"

// Durable append-only registry for broker object identifiers.
// File I/O only: this module never sends or modifies trading requests.

#define LTE_OBJECT_REGISTRY_VERSION 1

enum LTE_OBJECT_TYPE
{
   LTE_OBJECT_ORDER = 1,
   LTE_OBJECT_DEAL = 2,
   LTE_OBJECT_POSITION = 3
};

enum LTE_OBJECT_SOURCE
{
   LTE_OBJECT_SOURCE_TRADE_RESULT = 1,
   LTE_OBJECT_SOURCE_TRANSACTION = 2,
   LTE_OBJECT_SOURCE_HISTORY = 3
};

struct LTE_ObjectRegistryEntry
{
   int version;
   string cycle_id;
   string symbol;
   ulong magic;
   long account_login;
   string account_server;
   ulong sequence;
   LTE_OBJECT_TYPE object_type;
   ulong object_id;
   ulong related_order_id;
   ulong related_deal_id;
   ulong related_position_id;
   LTE_OBJECT_SOURCE source;
   long event_time_msc;
};

string LTE_ObjectTypeText(const LTE_OBJECT_TYPE value)
{
   if(value == LTE_OBJECT_ORDER) return "ORDER";
   if(value == LTE_OBJECT_DEAL) return "DEAL";
   if(value == LTE_OBJECT_POSITION) return "POSITION";
   return "INVALID";
}

bool LTE_ParseObjectType(const string value, LTE_OBJECT_TYPE &result)
{
   if(value == "ORDER") result = LTE_OBJECT_ORDER;
   else if(value == "DEAL") result = LTE_OBJECT_DEAL;
   else if(value == "POSITION") result = LTE_OBJECT_POSITION;
   else return false;
   return true;
}

string LTE_ObjectSourceText(const LTE_OBJECT_SOURCE value)
{
   if(value == LTE_OBJECT_SOURCE_TRADE_RESULT) return "TRADE_RESULT";
   if(value == LTE_OBJECT_SOURCE_TRANSACTION) return "TRANSACTION";
   if(value == LTE_OBJECT_SOURCE_HISTORY) return "HISTORY";
   return "INVALID";
}

bool LTE_ParseObjectSource(const string value, LTE_OBJECT_SOURCE &result)
{
   if(value == "TRADE_RESULT") result = LTE_OBJECT_SOURCE_TRADE_RESULT;
   else if(value == "TRANSACTION") result = LTE_OBJECT_SOURCE_TRANSACTION;
   else if(value == "HISTORY") result = LTE_OBJECT_SOURCE_HISTORY;
   else return false;
   return true;
}

uint LTE_ObjectRegistryChecksumText(const string value)
{
   uint hash = 2166136261;
   for(int i = 0; i < StringLen(value); i++)
   {
      hash ^= (uint)StringGetCharacter(value, i);
      hash *= 16777619;
   }
   return hash;
}

string LTE_ObjectRegistryEncodeSymbol(const string symbol)
{
   string encoded = "";
   for(int i = 0; i < StringLen(symbol); i++)
      encoded += StringFormat("%04X", (int)StringGetCharacter(symbol, i));
   return encoded;
}

string LTE_ObjectRegistryBaseName(const LTE_CycleIdentity &identity)
{
   if(!identity.valid || !LTE_IsSafeIdentityToken(identity.cycle_id) ||
      identity.symbol == "" || identity.magic == 0 ||
      (long)AccountInfoInteger(ACCOUNT_LOGIN) <= 0 ||
      AccountInfoString(ACCOUNT_SERVER) == "")
      return "";

   // One account-wide registry prevents the same broker object ID from
   // being assigned to different symbols, magic numbers or cycle IDs.
   return "LTE_OBJECT_REGISTRY_V1_" +
          (string)AccountInfoInteger(ACCOUNT_LOGIN) + "_" +
          (string)LTE_ObjectRegistryChecksumText(AccountInfoString(ACCOUNT_SERVER));
}

string LTE_ObjectRegistryFileName(const LTE_CycleIdentity &identity)
{
   string base = LTE_ObjectRegistryBaseName(identity);
   if(base == "") return "";
   return base + ".log";
}

string LTE_ObjectRegistryLockName(const LTE_CycleIdentity &identity)
{
   string base = LTE_ObjectRegistryBaseName(identity);
   if(base == "") return "";
   return base + ".lck";
}

bool LTE_ObjectRegistryAcquire(const LTE_CycleIdentity &identity,
                               int &lock_handle,
                               string &error_message)
{
   error_message = "";
   lock_handle = INVALID_HANDLE;
   string lock_name = LTE_ObjectRegistryLockName(identity);
   if(lock_name == "")
   {
      error_message = "Invalid identity; registry lock name unavailable.";
      return false;
   }

   // No FILE_SHARE flags: the open handle is the exclusive lock.
   lock_handle = FileOpen(lock_name,
                          FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON);
   if(lock_handle == INVALID_HANDLE)
   {
      error_message = "Registry is locked or lock file cannot be opened. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   return true;
}

void LTE_ObjectRegistryRelease(int &lock_handle)
{
   if(lock_handle != INVALID_HANDLE)
   {
      FileClose(lock_handle);
      lock_handle = INVALID_HANDLE;
   }
}

bool LTE_ObjectRegistryValidEntry(const LTE_ObjectRegistryEntry &entry,
                                  const LTE_CycleIdentity &identity,
                                  string &error_message)
{
   error_message = "";
   if(entry.version != LTE_OBJECT_REGISTRY_VERSION ||
      !LTE_IsSafeIdentityToken(entry.cycle_id) ||
      entry.symbol == "" ||
      entry.magic == 0 ||
      entry.account_login <= 0 ||
      entry.account_server == "" ||
      entry.account_login != (long)AccountInfoInteger(ACCOUNT_LOGIN) ||
      entry.account_server != AccountInfoString(ACCOUNT_SERVER))
   {
      error_message = "Registry row identity/version mismatch.";
      return false;
   }
   if(entry.sequence == 0 || entry.object_id == 0 ||
      entry.event_time_msc <= 0 ||
      LTE_ObjectTypeText(entry.object_type) == "INVALID" ||
      LTE_ObjectSourceText(entry.source) == "INVALID")
   {
      error_message = "Registry row contains invalid required fields.";
      return false;
   }
   if(entry.object_type == LTE_OBJECT_ORDER &&
      (entry.related_order_id != 0 ||
       entry.related_deal_id != 0 ||
       entry.related_position_id != 0))
   {
      error_message = "ORDER row cannot contain downstream identifiers.";
      return false;
   }
   if(entry.object_type == LTE_OBJECT_DEAL &&
      (entry.related_order_id == 0 ||
       entry.related_position_id == 0 ||
       entry.related_deal_id != 0))
   {
      error_message = "DEAL row requires DEAL_ORDER and DEAL_POSITION_ID; related_deal_id is reserved and must be zero.";
      return false;
   }
   if(entry.object_type == LTE_OBJECT_POSITION &&
      (entry.related_order_id != 0 ||
       entry.related_deal_id != 0 ||
       entry.related_position_id != 0))
   {
      error_message = "POSITION row stores its stable identifier only; all relation fields must be zero.";
      return false;
   }
   return true;
}

string LTE_ObjectRegistryPayload(const LTE_ObjectRegistryEntry &entry)
{
   return IntegerToString(entry.version) + "\t" +
          entry.cycle_id + "\t" +
          entry.symbol + "\t" +
          (string)entry.magic + "\t" +
          (string)entry.account_login + "\t" +
          entry.account_server + "\t" +
          (string)entry.sequence + "\t" +
          LTE_ObjectTypeText(entry.object_type) + "\t" +
          (string)entry.object_id + "\t" +
          (string)entry.related_order_id + "\t" +
          (string)entry.related_deal_id + "\t" +
          (string)entry.related_position_id + "\t" +
          LTE_ObjectSourceText(entry.source) + "\t" +
          (string)entry.event_time_msc;
}

bool LTE_ObjectRegistryParseRow(const string line,
                                const LTE_CycleIdentity &identity,
                                LTE_ObjectRegistryEntry &entry,
                                string &error_message)
{
   error_message = "";
   string fields[];
   int count = StringSplit(line, (ushort)9, fields);
   if(count != 15)
   {
      error_message = "Malformed registry row; the entire registry is blocked.";
      return false;
   }

   LTE_ObjectRegistryEntry candidate;
   candidate.version = (int)StringToInteger(fields[0]);
   candidate.cycle_id = fields[1];
   candidate.symbol = fields[2];
   candidate.magic = (ulong)StringToInteger(fields[3]);
   candidate.account_login = StringToInteger(fields[4]);
   candidate.account_server = fields[5];
   candidate.sequence = (ulong)StringToInteger(fields[6]);

   if(!LTE_ParseObjectType(fields[7], candidate.object_type) ||
      !LTE_ParseObjectSource(fields[12], candidate.source))
   {
      error_message = "Unknown registry object type/source.";
      return false;
   }

   candidate.object_id = (ulong)StringToInteger(fields[8]);
   candidate.related_order_id = (ulong)StringToInteger(fields[9]);
   candidate.related_deal_id = (ulong)StringToInteger(fields[10]);
   candidate.related_position_id = (ulong)StringToInteger(fields[11]);
   candidate.event_time_msc = StringToInteger(fields[13]);

   string payload = "";
   for(int i = 0; i < 14; i++)
   {
      if(i > 0) payload += "\t";
      payload += fields[i];
   }

   uint stored_checksum = (uint)StringToInteger(fields[14]);
   if(LTE_ObjectRegistryChecksumText(payload) != stored_checksum)
   {
      error_message = "Registry checksum mismatch; recovery is blocked.";
      return false;
   }

   if(!LTE_ObjectRegistryValidEntry(candidate, identity, error_message))
      return false;

   entry = candidate;
   return true;
}

bool LTE_ObjectRegistryLoadUnlocked(const LTE_CycleIdentity &identity,
                                    LTE_ObjectRegistryEntry &entries[],
                                    int &entry_count,
                                    ulong &last_sequence,
                                    string &error_message)
{
   error_message = "";
   entry_count = 0;
   last_sequence = 0;
   ArrayResize(entries, 0);

   string filename = LTE_ObjectRegistryFileName(identity);
   if(filename == "")
   {
      error_message = "Invalid identity; registry filename unavailable.";
      return false;
   }

   if(!FileIsExist(filename, FILE_COMMON))
      return true;

   int handle = FileOpen(filename, FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Cannot read object registry. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   while(!FileIsEnding(handle))
   {
      string line = FileReadString(handle);
      if(line == "")
      {
         if(!FileIsEnding(handle))
         {
            error_message = "Unexpected empty registry row; registry blocked.";
            FileClose(handle);
            return false;
         }
         continue;
      }

      LTE_ObjectRegistryEntry entry;
      if(!LTE_ObjectRegistryParseRow(line, identity, entry, error_message))
      {
         FileClose(handle);
         return false;
      }
      if(entry.sequence != last_sequence + 1)
      {
         error_message = "Registry sequence gap/repetition; registry blocked.";
         FileClose(handle);
         return false;
      }

      for(int i = 0; i < entry_count; i++)
      {
         if(entries[i].object_type == entry.object_type &&
            entries[i].object_id == entry.object_id)
         {
            error_message = "Duplicate object identifier in registry.";
            FileClose(handle);
            return false;
         }
      }

      if(ArrayResize(entries, entry_count + 1) != entry_count + 1)
      {
         error_message = "Cannot allocate registry index.";
         FileClose(handle);
         return false;
      }
      entries[entry_count] = entry;
      entry_count++;
      last_sequence = entry.sequence;
   }

   FileClose(handle);
   return true;
}

bool LTE_ObjectRegistrySameLinks(const LTE_ObjectRegistryEntry &a,
                                 const LTE_ObjectRegistryEntry &b)
{
   return (a.cycle_id == b.cycle_id &&
           a.symbol == b.symbol &&
           a.magic == b.magic &&
           a.account_login == b.account_login &&
           a.account_server == b.account_server &&
           a.related_order_id == b.related_order_id &&
           a.related_deal_id == b.related_deal_id &&
           a.related_position_id == b.related_position_id);
}


bool LTE_ObjectRegistrySameOwner(const LTE_ObjectRegistryEntry &a,
                                 const LTE_ObjectRegistryEntry &b)
{
   return (a.cycle_id == b.cycle_id &&
           a.symbol == b.symbol &&
           a.magic == b.magic &&
           a.account_login == b.account_login &&
           a.account_server == b.account_server);
}

// Validates edges without guessing ownership. Missing targets are counted as
// unresolved; a caller must not leave RECOVERY while either count is non-zero.
bool LTE_ObjectRegistryValidateGraph(const LTE_ObjectRegistryEntry &entries[],
                                     const int entry_count,
                                     const LTE_CycleIdentity &requested_identity,
                                     int &unresolved_order_links,
                                     int &unresolved_position_links,
                                     string &error_message)
{
   error_message = "";
   unresolved_order_links = 0;
   unresolved_position_links = 0;

   for(int i = 0; i < entry_count; i++)
   {
      if(entries[i].object_type != LTE_OBJECT_DEAL)
         continue;

      bool order_found = false;
      for(int j = 0; j < entry_count; j++)
      {
         if(entries[j].object_type != LTE_OBJECT_ORDER ||
            entries[j].object_id != entries[i].related_order_id)
            continue;

         if(!LTE_ObjectRegistrySameOwner(entries[i], entries[j]))
         {
            error_message = "DEAL -> ORDER edge crosses cycle/symbol/magic/account ownership.";
            return false;
         }
         order_found = true;
         break;
      }
      bool belongs_to_requested_cycle =
         entries[i].cycle_id == requested_identity.cycle_id &&
         entries[i].symbol == requested_identity.symbol &&
         entries[i].magic == requested_identity.magic;
      if(!order_found && belongs_to_requested_cycle)
         unresolved_order_links++;

      if(entries[i].related_position_id == 0)
         continue;

      bool position_found = false;
      for(int j = 0; j < entry_count; j++)
      {
         if(entries[j].object_type != LTE_OBJECT_POSITION ||
            entries[j].object_id != entries[i].related_position_id)
            continue;

         if(!LTE_ObjectRegistrySameOwner(entries[i], entries[j]))
         {
            error_message = "DEAL -> POSITION edge crosses cycle/symbol/magic/account ownership.";
            return false;
         }
         position_found = true;
         break;
      }
      if(!position_found && belongs_to_requested_cycle)
         unresolved_position_links++;
   }
   return true;
}

// Returns only records belonging to the requested Cycle ID + Symbol + Magic.
// The complete account-wide journal is parsed under the lock before filtering.
bool LTE_ObjectRegistryLoadCycle(const LTE_CycleIdentity &identity,
                                 LTE_ObjectRegistryEntry &cycle_entries[],
                                 int &cycle_entry_count,
                                 int &unresolved_order_links,
                                 int &unresolved_position_links,
                                 string &error_message)
{
   error_message = "";
   cycle_entry_count = 0;
   unresolved_order_links = 0;
   unresolved_position_links = 0;
   ArrayResize(cycle_entries, 0);

   if(!identity.valid || !LTE_IsSafeIdentityToken(identity.cycle_id) ||
      identity.symbol == "" || identity.magic == 0)
   {
      error_message = "Cycle load requires a valid Cycle ID, symbol and magic.";
      return false;
   }

   int lock_handle = INVALID_HANDLE;
   if(!LTE_ObjectRegistryAcquire(identity, lock_handle, error_message))
      return false;

   LTE_ObjectRegistryEntry all_entries[];
   int all_count = 0;
   ulong last_sequence = 0;
   bool loaded = LTE_ObjectRegistryLoadUnlocked(identity, all_entries,
                                                 all_count, last_sequence,
                                                 error_message);
   if(!loaded)
   {
      LTE_ObjectRegistryRelease(lock_handle);
      return false;
   }

   if(!LTE_ObjectRegistryValidateGraph(all_entries, all_count, identity,
                                       unresolved_order_links,
                                       unresolved_position_links,
                                       error_message))
   {
      LTE_ObjectRegistryRelease(lock_handle);
      return false;
   }

   for(int i = 0; i < all_count; i++)
   {
      if(all_entries[i].cycle_id != identity.cycle_id ||
         all_entries[i].symbol != identity.symbol ||
         all_entries[i].magic != identity.magic)
         continue;

      if(ArrayResize(cycle_entries, cycle_entry_count + 1) != cycle_entry_count + 1)
      {
         error_message = "Cannot allocate cycle registry view.";
         LTE_ObjectRegistryRelease(lock_handle);
         return false;
      }
      cycle_entries[cycle_entry_count] = all_entries[i];
      cycle_entry_count++;
   }

   LTE_ObjectRegistryRelease(lock_handle);

   if(unresolved_order_links != 0 || unresolved_position_links != 0)
   {
      error_message = "Cycle object graph is incomplete; unresolved ORDER/POSITION links remain.";
      return false;
   }
   return true;
}

bool LTE_ObjectRegistryRegister(const LTE_CycleIdentity &identity,
                                const LTE_OBJECT_TYPE object_type,
                                const ulong object_id,
                                const ulong related_order_id,
                                const ulong related_deal_id,
                                const ulong related_position_id,
                                const LTE_OBJECT_SOURCE source,
                                const long event_time_msc,
                                string &error_message)
{
   error_message = "";
   if(!identity.valid || object_id == 0)
   {
      error_message = "Registration requires valid identity and non-zero object ID.";
      return false;
   }

   LTE_ObjectRegistryEntry candidate;
   candidate.version = LTE_OBJECT_REGISTRY_VERSION;
   candidate.cycle_id = identity.cycle_id;
   candidate.symbol = identity.symbol;
   candidate.magic = identity.magic;
   candidate.account_login = (long)AccountInfoInteger(ACCOUNT_LOGIN);
   candidate.account_server = AccountInfoString(ACCOUNT_SERVER);
   candidate.sequence = 1;
   candidate.object_type = object_type;
   candidate.object_id = object_id;
   candidate.related_order_id = related_order_id;
   candidate.related_deal_id = related_deal_id;
   candidate.related_position_id = related_position_id;
   candidate.source = source;
   candidate.event_time_msc = event_time_msc;

   if(!LTE_ObjectRegistryValidEntry(candidate, identity, error_message))
      return false;

   int lock_handle = INVALID_HANDLE;
   if(!LTE_ObjectRegistryAcquire(identity, lock_handle, error_message))
      return false;

   LTE_ObjectRegistryEntry entries[];
   int count = 0;
   ulong last_sequence = 0;
   bool loaded = LTE_ObjectRegistryLoadUnlocked(identity, entries, count,
                                                 last_sequence, error_message);
   if(!loaded)
   {
      LTE_ObjectRegistryRelease(lock_handle);
      return false;
   }

   for(int i = 0; i < count; i++)
   {
      if(entries[i].object_type != object_type ||
         entries[i].object_id != object_id)
         continue;

      bool same = LTE_ObjectRegistrySameLinks(entries[i], candidate);
      LTE_ObjectRegistryRelease(lock_handle);
      if(!same)
      {
         error_message = "Object ID already exists with conflicting cycle/links.";
         return false;
      }
      // Exact identity/link repeat is idempotent: no duplicate row is written.
      return true;
   }

   candidate.sequence = last_sequence + 1;
   string payload = LTE_ObjectRegistryPayload(candidate);
   string line = payload + "\t" +
                 (string)LTE_ObjectRegistryChecksumText(payload) + "\r\n";
   string filename = LTE_ObjectRegistryFileName(identity);

   int handle = FileOpen(filename,
                         FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Cannot open object registry for append. Error=" +
                      IntegerToString(GetLastError());
      LTE_ObjectRegistryRelease(lock_handle);
      return false;
   }

   if(!FileSeek(handle, 0, SEEK_END))
   {
      error_message = "Cannot seek object registry to end.";
      FileClose(handle);
      LTE_ObjectRegistryRelease(lock_handle);
      return false;
   }

   uint written = FileWriteString(handle, line);
   FileFlush(handle);
   FileClose(handle);
   LTE_ObjectRegistryRelease(lock_handle);

   if(written != StringLen(line))
   {
      error_message = "Registry append was incomplete; manual recovery required.";
      return false;
   }
   return true;
}

bool LTE_ObjectRegistryFind(const LTE_CycleIdentity &identity,
                            const LTE_OBJECT_TYPE object_type,
                            const ulong object_id,
                            LTE_ObjectRegistryEntry &found_entry,
                            bool &found,
                            string &error_message)
{
   error_message = "";
   found = false;
   if(!identity.valid || object_id == 0)
   {
      error_message = "Lookup requires valid identity and non-zero object ID.";
      return false;
   }

   int lock_handle = INVALID_HANDLE;
   if(!LTE_ObjectRegistryAcquire(identity, lock_handle, error_message))
      return false;

   LTE_ObjectRegistryEntry entries[];
   int count = 0;
   ulong last_sequence = 0;
   bool loaded = LTE_ObjectRegistryLoadUnlocked(identity, entries, count,
                                                 last_sequence, error_message);
   LTE_ObjectRegistryRelease(lock_handle);
   if(!loaded)
      return false;

   for(int i = 0; i < count; i++)
   {
      if(entries[i].cycle_id == identity.cycle_id &&
         entries[i].symbol == identity.symbol &&
         entries[i].magic == identity.magic &&
         entries[i].object_type == object_type &&
         entries[i].object_id == object_id)
      {
         found_entry = entries[i];
         found = true;
         break;
      }
   }
   return true;
}


// Find an account-wide object by its typed broker identifier.
bool LTE_ObjectRegistryFindInArray(const LTE_ObjectRegistryEntry &entries[],
                                   const int entry_count,
                                   const LTE_OBJECT_TYPE object_type,
                                   const ulong object_id,
                                   int &found_index)
{
   found_index = -1;
   if(object_id == 0) return false;

   for(int i = 0; i < entry_count; i++)
   {
      if(entries[i].object_type == object_type &&
         entries[i].object_id == object_id)
      {
         found_index = i;
         return true;
      }
   }
   return false;
}

// Validate graph edges against the complete account-wide registry.
// Missing target rows are reported as unresolved, not silently accepted.
bool LTE_ObjectRegistryValidateGraph(const LTE_ObjectRegistryEntry &entries[],
                                     const int entry_count,
                                     bool &graph_complete,
                                     int &unresolved_links,
                                     string &error_message)
{
   graph_complete = true;
   unresolved_links = 0;
   error_message = "";

   for(int i = 0; i < entry_count; i++)
   {
      if(entries[i].object_type != LTE_OBJECT_DEAL)
         continue;

      int order_index = -1;
      if(!LTE_ObjectRegistryFindInArray(entries, entry_count,
                                        LTE_OBJECT_ORDER,
                                        entries[i].related_order_id,
                                        order_index))
      {
         graph_complete = false;
         unresolved_links++;
      }
      else if(entries[order_index].cycle_id != entries[i].cycle_id ||
              entries[order_index].symbol != entries[i].symbol ||
              entries[order_index].magic != entries[i].magic)
      {
         error_message = "DEAL_ORDER edge crosses Cycle ID, Symbol or Magic.";
         return false;
      }

      if(entries[i].related_position_id != 0)
      {
         int position_index = -1;
         if(!LTE_ObjectRegistryFindInArray(entries, entry_count,
                                           LTE_OBJECT_POSITION,
                                           entries[i].related_position_id,
                                           position_index))
         {
            graph_complete = false;
            unresolved_links++;
         }
         else if(entries[position_index].cycle_id != entries[i].cycle_id ||
                 entries[position_index].symbol != entries[i].symbol ||
                 entries[position_index].magic != entries[i].magic)
         {
            error_message = "DEAL_POSITION_ID edge crosses Cycle ID, Symbol or Magic.";
            return false;
         }
      }
   }

   return true;
}

// Loads the selected cycle only after the whole account-wide journal has
// passed row/checksum/sequence validation. A valid but incomplete graph is
// returned with graph_complete=false; callers must not use it for recovery.
bool LTE_ObjectRegistryLoadCycle(const LTE_CycleIdentity &identity,
                                 LTE_ObjectRegistryEntry &cycle_entries[],
                                 int &cycle_count,
                                 bool &graph_complete,
                                 int &unresolved_links,
                                 string &error_message)
{
   error_message = "";
   cycle_count = 0;
   graph_complete = false;
   unresolved_links = 0;
   ArrayResize(cycle_entries, 0);

   if(!identity.valid || !LTE_IsSafeIdentityToken(identity.cycle_id) ||
      identity.symbol == "" || identity.magic == 0)
   {
      error_message = "Cycle load requires a valid Cycle ID, Symbol and Magic.";
      return false;
   }

   int lock_handle = INVALID_HANDLE;
   if(!LTE_ObjectRegistryAcquire(identity, lock_handle, error_message))
      return false;

   LTE_ObjectRegistryEntry all_entries[];
   int all_count = 0;
   ulong last_sequence = 0;
   bool loaded = LTE_ObjectRegistryLoadUnlocked(identity, all_entries,
                                                 all_count, last_sequence,
                                                 error_message);
   if(!loaded)
   {
      LTE_ObjectRegistryRelease(lock_handle);
      return false;
   }

   bool complete = false;
   int unresolved = 0;
   bool graph_valid = LTE_ObjectRegistryValidateGraph(all_entries,
                                                        all_count,
                                                        complete,
                                                        unresolved,
                                                        error_message);
   if(!graph_valid)
   {
      LTE_ObjectRegistryRelease(lock_handle);
      return false;
   }

   for(int i = 0; i < all_count; i++)
   {
      if(all_entries[i].cycle_id != identity.cycle_id ||
         all_entries[i].symbol != identity.symbol ||
         all_entries[i].magic != identity.magic)
         continue;

      if(ArrayResize(cycle_entries, cycle_count + 1) != cycle_count + 1)
      {
         error_message = "Cannot allocate cycle registry snapshot.";
         LTE_ObjectRegistryRelease(lock_handle);
         ArrayResize(cycle_entries, 0);
         cycle_count = 0;
         return false;
      }

      cycle_entries[cycle_count] = all_entries[i];
      cycle_count++;
   }

   graph_complete = complete;
   unresolved_links = unresolved;
   LTE_ObjectRegistryRelease(lock_handle);
   return true;
}

#endif // LTE_OBJECT_REGISTRY_MQH
