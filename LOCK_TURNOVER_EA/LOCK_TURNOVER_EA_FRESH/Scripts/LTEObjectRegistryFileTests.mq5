#property strict
#property script_show_inputs
#property version   "1.00"
#property description "Изолированные FILE_COMMON проверки LTE Object Registry; только LTE_TEST_ONLY_* файлы."

#include "../Include/LTE/LTEObjectRegistry.mqh"

int g_passed = 0;
int g_failed = 0;

void Check(const string test_id, const bool condition, const string details)
{
   if(condition)
   {
      g_passed++;
      Print("[PASS] ", test_id, " | ", details);
   }
   else
   {
      g_failed++;
      Print("[FAIL] ", test_id, " | ", details);
   }
}

bool CreateEmptyTestFile(const string filename, string &error_message)
{
   int handle = FileOpen(filename, FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Cannot create isolated test file. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }
   FileClose(handle);
   return true;
}

bool AppendRawTestLine(const string filename,
                       const string line,
                       string &error_message)
{
   int handle = FileOpen(filename,
                         FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Cannot open isolated test file for append. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   if(!FileSeek(handle, 0, SEEK_END))
   {
      error_message = "Cannot seek isolated test file. Error=" +
                      IntegerToString(GetLastError());
      FileClose(handle);
      return false;
   }

   uint written = FileWriteString(handle, line);
   FileFlush(handle);
   FileClose(handle);

   if(written != StringLen(line))
   {
      error_message = "Test append length mismatch; expected=" +
                      IntegerToString(StringLen(line)) +
                      ", written=" + IntegerToString((int)written);
      return false;
   }
   return true;
}

void FillTestEntry(LTE_ObjectRegistryEntry &entry,
                   const LTE_CycleIdentity &identity,
                   const LTE_OBJECT_TYPE object_type,
                   const ulong object_id,
                   const ulong related_order_id,
                   const ulong related_position_id)
{
   entry.version = LTE_OBJECT_REGISTRY_VERSION;
   entry.cycle_id = identity.cycle_id;
   entry.symbol = identity.symbol;
   entry.magic = identity.magic;
   entry.account_login = (long)AccountInfoInteger(ACCOUNT_LOGIN);
   entry.account_server = AccountInfoString(ACCOUNT_SERVER);
   entry.sequence = 1;
   entry.object_type = object_type;
   entry.object_id = object_id;
   entry.related_order_id = related_order_id;
   entry.related_deal_id = 0;
   entry.related_position_id = related_position_id;
   entry.source = LTE_OBJECT_SOURCE_HISTORY;
   entry.event_time_msc = (long)TimeLocal() * 1000;
}

bool AppendTestEntry(const string filename,
                     LTE_ObjectRegistryEntry &entry,
                     const LTE_CycleIdentity &identity,
                     const ulong sequence,
                     string &error_message)
{
   entry.sequence = sequence;
   if(!LTE_ObjectRegistryValidEntry(entry, identity, error_message))
      return false;

   string payload = LTE_ObjectRegistryPayload(entry);
   string line = payload + "\t" +
                 (string)LTE_ObjectRegistryChecksumText(payload) + "\r\n";
   return AppendRawTestLine(filename, line, error_message);
}

// This reader deliberately uses the production row parser, checksum and
// entry validator, while keeping the filename supplied by this test script.
bool LoadIsolatedTestFile(const string filename,
                         const LTE_CycleIdentity &identity,
                         LTE_ObjectRegistryEntry &entries[],
                         int &entry_count,
                         ulong &last_sequence,
                         string &error_message)
{
   error_message = "";
   entry_count = 0;
   last_sequence = 0;
   ArrayResize(entries, 0);

   if(!FileIsExist(filename, FILE_COMMON))
   {
      error_message = "Isolated test file does not exist.";
      return false;
   }

   int handle = FileOpen(filename, FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Cannot read isolated test file. Error=" +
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
            error_message = "Unexpected empty row in isolated test file.";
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
         error_message = "Sequence gap/repetition detected in isolated test file.";
         FileClose(handle);
         return false;
      }

      for(int i = 0; i < entry_count; i++)
      {
         if(entries[i].object_type == entry.object_type &&
            entries[i].object_id == entry.object_id)
         {
            error_message = "Duplicate typed object ID in isolated test file.";
            FileClose(handle);
            return false;
         }
      }

      if(ArrayResize(entries, entry_count + 1) != entry_count + 1)
      {
         error_message = "Cannot allocate isolated test index.";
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

bool TryOpenIsolatedLock(const string lock_filename, int &handle)
{
   handle = FileOpen(lock_filename,
                     FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON);
   return (handle != INVALID_HANDLE);
}

void OnStart()
{
   Print("=== LTE OBJECT REGISTRY: ISOLATED FILE TESTS ===");
   Print("Only LTE_TEST_ONLY_* names are used. No production registry path is called.");
   Print("No trade requests. No order/position changes. Test files are intentionally retained.");

   long login = (long)AccountInfoInteger(ACCOUNT_LOGIN);
   string server = AccountInfoString(ACCOUNT_SERVER);
   if(login <= 0 || server == "")
   {
      Print("[BLOCKED] A connected trading account/server is required for entry validation.");
      return;
   }

   string run_suffix = IntegerToString((long)TimeLocal()) + "_" +
                       IntegerToString((long)GetTickCount());
   string cycle_id = "IO" + IntegerToString((long)TimeLocal());
   LTE_CycleIdentity identity;
   string error = "";
   bool identity_ok = LTE_InitCycleIdentity(cycle_id, _Symbol, 987654,
                                             (long)TimeLocal(),
                                             identity, error);
   Check("IO-000", identity_ok, identity_ok ? "test identity initialized" : error);
   if(!identity_ok)
      return;

   string base = "LTE_TEST_ONLY_" + IntegerToString(login) + "_" + run_suffix;
   string data_file = base + ".log";
   string bad_checksum_file = base + "_BADSUM.log";
   string bad_sequence_file = base + "_BADSEQ.log";
   string lock_file = base + ".lck";

   Check("IO-001", StringFind(data_file, "LTE_TEST_ONLY_") == 0,
         "test storage uses isolated LTE_TEST_ONLY_ namespace");

   error = "";
   bool created = CreateEmptyTestFile(data_file, error);
   Check("IO-002", created, created ? "isolated journal file created" : error);
   if(!created)
      return;

   LTE_ObjectRegistryEntry order;
   LTE_ObjectRegistryEntry position;
   LTE_ObjectRegistryEntry deal_a;
   LTE_ObjectRegistryEntry deal_b;
   FillTestEntry(order, identity, LTE_OBJECT_ORDER, 70000001, 0, 0);
   FillTestEntry(position, identity, LTE_OBJECT_POSITION, 80000001, 0, 0);
   FillTestEntry(deal_a, identity, LTE_OBJECT_DEAL, 90000001, 70000001, 80000001);
   FillTestEntry(deal_b, identity, LTE_OBJECT_DEAL, 90000002, 70000001, 80000001);

   error = "";
   bool appended = AppendTestEntry(data_file, order, identity, 1, error);
   if(appended) appended = AppendTestEntry(data_file, position, identity, 2, error);
   if(appended) appended = AppendTestEntry(data_file, deal_a, identity, 3, error);
   if(appended) appended = AppendTestEntry(data_file, deal_b, identity, 4, error);
   Check("IO-003", appended, appended ?
         "ORDER, POSITION and two partial-fill DEAL rows appended" : error);

   LTE_ObjectRegistryEntry loaded_entries[];
   int loaded_count = 0;
   ulong last_sequence = 0;
   error = "";
   bool loaded = LoadIsolatedTestFile(data_file, identity, loaded_entries,
                                      loaded_count, last_sequence, error);
   Check("IO-004", loaded && loaded_count == 4 && last_sequence == 4,
         loaded ? "four rows reloaded with strict sequence 1..4" : error);

   int unresolved_orders = -1;
   int unresolved_positions = -1;
   error = "";
   bool graph_ok = false;
   if(loaded)
      graph_ok = LTE_ObjectRegistryValidateGraph(loaded_entries, loaded_count,
                                                  identity, unresolved_orders,
                                                  unresolved_positions, error);
   Check("IO-005", graph_ok && unresolved_orders == 0 &&
                   unresolved_positions == 0,
         graph_ok ? "reloaded partial-fill graph resolves completely" : error);

   error = "";
   bool badsum_created = CreateEmptyTestFile(bad_checksum_file, error);
   LTE_ObjectRegistryEntry corrupt_entry = order;
   corrupt_entry.sequence = 1;
   string corrupt_payload = LTE_ObjectRegistryPayload(corrupt_entry);
   string corrupt_line = corrupt_payload + "\t" +
                         (string)(LTE_ObjectRegistryChecksumText(corrupt_payload) + 1) +
                         "\r\n";
   bool badsum_written = badsum_created &&
                         AppendRawTestLine(bad_checksum_file, corrupt_line, error);
   int bad_count = 0;
   ulong bad_last_sequence = 0;
   LTE_ObjectRegistryEntry bad_entries[];
   bool badsum_accepted = badsum_written &&
      LoadIsolatedTestFile(bad_checksum_file, identity, bad_entries,
                           bad_count, bad_last_sequence, error);
   Check("IO-006", badsum_written && !badsum_accepted,
         badsum_written ? "corrupted checksum rejected by production parser" : error);

   error = "";
   bool badseq_created = CreateEmptyTestFile(bad_sequence_file, error);
   LTE_ObjectRegistryEntry gap_entry = order;
   gap_entry.sequence = 2;
   string gap_payload = LTE_ObjectRegistryPayload(gap_entry);
   string gap_line = gap_payload + "\t" +
                     (string)LTE_ObjectRegistryChecksumText(gap_payload) +
                     "\r\n";
   bool badseq_written = badseq_created &&
                         AppendRawTestLine(bad_sequence_file, gap_line, error);
   int gap_count = 0;
   ulong gap_last_sequence = 0;
   LTE_ObjectRegistryEntry gap_entries[];
   bool badseq_accepted = badseq_written &&
      LoadIsolatedTestFile(bad_sequence_file, identity, gap_entries,
                           gap_count, gap_last_sequence, error);
   Check("IO-007", badseq_written && !badseq_accepted,
         badseq_written ? "sequence starting at 2 rejected" : error);

   error = "";
   bool lock_file_created = CreateEmptyTestFile(lock_file, error);
   int lock_one = INVALID_HANDLE;
   int lock_two = INVALID_HANDLE;
   bool first_lock = lock_file_created && TryOpenIsolatedLock(lock_file, lock_one);
   bool second_lock = first_lock && TryOpenIsolatedLock(lock_file, lock_two);
   bool collision_rejected = first_lock && !second_lock;
   Check("LCK-001", collision_rejected,
         collision_rejected ? "second exclusive open rejected while first handle is held" :
         "exclusive-open collision was not demonstrated; inspect terminal/filesystem behavior");
   if(lock_two != INVALID_HANDLE)
      FileClose(lock_two);
   if(lock_one != INVALID_HANDLE)
      FileClose(lock_one);

   int lock_after_release = INVALID_HANDLE;
   bool reacquired = lock_file_created &&
                     TryOpenIsolatedLock(lock_file, lock_after_release);
   Check("LCK-002", reacquired,
         reacquired ? "lock file can be opened after prior handle release" :
         "lock could not be reopened after release");
   if(lock_after_release != INVALID_HANDLE)
      FileClose(lock_after_release);

   Print("DATA FILE: ", data_file);
   Print("BAD CHECKSUM FILE: ", bad_checksum_file);
   Print("BAD SEQUENCE FILE: ", bad_sequence_file);
   Print("LOCK FILE: ", lock_file);
   Print("Location: terminal shared FILE_COMMON folder; files are intentionally not deleted.");
   Print("=== SUMMARY: PASS=", g_passed, " FAIL=", g_failed, " ===");
   if(g_failed == 0)
      Print("ISOLATED FILE TEST SET PASSED. This does NOT test production Register/LoadCycle wrappers, two terminals, crash recovery or broker reconciliation.");
   else
      Print("ISOLATED FILE TEST SET FAILED. Do not connect registry to Inventory.");
}
