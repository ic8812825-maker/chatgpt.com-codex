#ifndef LTE_OPERATION_JOURNAL_MQH
#define LTE_OPERATION_JOURNAL_MQH

#include "LTEIdentity.mqh"

// Append-only operation journal. This module performs file I/O only.
// It never sends, modifies or closes a trading request.

enum LTE_OPERATION_STATUS
{
   LTE_OP_PREPARED = 0,
   LTE_OP_SENT,
   LTE_OP_UNKNOWN,
   LTE_OP_PARTIAL,
   LTE_OP_CONFIRMED,
   LTE_OP_REJECTED,
   LTE_OP_CANCELLED,
   LTE_OP_EXPIRED
};

struct LTE_OperationRecord
{
   string operation_id;
   string operation_type;
   LTE_OPERATION_STATUS status;
   ulong request_id;
   ulong order_ticket;
   ulong deal_ticket;
   double requested_volume;
   double executed_volume;
   double requested_price;
   double executed_price;
   uint server_retcode;
   long event_time;
};

bool LTE_IsSafeJournalToken(const string value)
{
   if(StringLen(value) < 1 || StringLen(value) > 48)
      return false;

   for(int i = 0; i < StringLen(value); i++)
   {
      ushort ch = StringGetCharacter(value, i);
      bool digit = (ch >= 48 && ch <= 57);
      bool upper = (ch >= 65 && ch <= 90);
      bool lower = (ch >= 97 && ch <= 122);
      bool dash = (ch == 45);
      bool underscore = (ch == 95);
      if(!digit && !upper && !lower && !dash && !underscore)
         return false;
   }
   return true;
}

string LTE_OperationStatusText(const LTE_OPERATION_STATUS status)
{
   switch(status)
   {
      case LTE_OP_PREPARED:  return "PREPARED";
      case LTE_OP_SENT:      return "SENT";
      case LTE_OP_UNKNOWN:   return "UNKNOWN";
      case LTE_OP_PARTIAL:   return "PARTIAL";
      case LTE_OP_CONFIRMED: return "CONFIRMED";
      case LTE_OP_REJECTED:  return "REJECTED";
      case LTE_OP_CANCELLED: return "CANCELLED";
      case LTE_OP_EXPIRED:   return "EXPIRED";
      default:               return "INVALID";
   }
}

bool LTE_ParseOperationStatus(const string value,
                              LTE_OPERATION_STATUS &status)
{
   if(value == "PREPARED") status = LTE_OP_PREPARED;
   else if(value == "SENT") status = LTE_OP_SENT;
   else if(value == "UNKNOWN") status = LTE_OP_UNKNOWN;
   else if(value == "PARTIAL") status = LTE_OP_PARTIAL;
   else if(value == "CONFIRMED") status = LTE_OP_CONFIRMED;
   else if(value == "REJECTED") status = LTE_OP_REJECTED;
   else if(value == "CANCELLED") status = LTE_OP_CANCELLED;
   else if(value == "EXPIRED") status = LTE_OP_EXPIRED;
   else return false;
   return true;
}

// FILE_COMMON is shared by all terminal installations on the machine.
// Every operation journal must therefore be partitioned by account login AND
// broker server. Two independent 32-bit fingerprints make accidental server
// name collisions substantially less likely than a single short checksum.
string LTE_OperationJournalAccountScope(const LTE_CycleIdentity &identity)
{
   if(!identity.valid ||
      identity.symbol == "" ||
      identity.magic == 0)
      return "";

   long account_login = (long)AccountInfoInteger(ACCOUNT_LOGIN);
   string account_server = AccountInfoString(ACCOUNT_SERVER);
   if(account_login <= 0 || account_server == "")
      return "";

   uint hash_a = 2166136261;
   uint hash_b = 5381;

   // Hash server and symbol into the same scope so a repeated Cycle ID/Magic
   // on another instrument cannot reuse this journal either.
   for(int i = 0; i < StringLen(account_server); i++)
   {
      uint ch = (uint)StringGetCharacter(account_server, i);
      hash_a ^= ch;
      hash_a *= 16777619;
      hash_b = ((hash_b << 5) + hash_b) ^ ch;
   }

   // A reserved separator distinguishes server text from symbol text.
   hash_a ^= 65535;
   hash_a *= 16777619;
   hash_b = ((hash_b << 5) + hash_b) ^ 65535;

   for(int i = 0; i < StringLen(identity.symbol); i++)
   {
      uint ch = (uint)StringGetCharacter(identity.symbol, i);
      hash_a ^= ch;
      hash_a *= 16777619;
      hash_b = ((hash_b << 5) + hash_b) ^ ch;
   }

   return (string)account_login + "_" +
          (string)hash_a + "_" + (string)hash_b;
}

string LTE_OperationJournalIdentityToken(const LTE_CycleIdentity &identity)
{
   string scope = LTE_OperationJournalAccountScope(identity);
   if(scope == "")
      return "";
   return identity.cycle_id + "_" + scope + "_" + (string)identity.magic;
}

// Name used by releases before account-scoped journals. It is read only as a
// migration safety sentinel; its records cannot be attributed to an account.
string LTE_LegacyJournalFileName(const LTE_CycleIdentity &identity)
{
   if(!identity.valid)
      return "";
   return "LTE_JOURNAL_" +
          IntegerToString((long)identity.magic) + "_" +
          identity.cycle_id + ".log";
}

string LTE_JournalFileName(const LTE_CycleIdentity &identity)
{
   string scope = LTE_OperationJournalAccountScope(identity);
   if(scope == "")
      return "";

   return "LTE_JOURNAL_V2_" + scope + "_" +
          (string)identity.magic + "_" +
          identity.cycle_id + ".log";
}

bool LTE_ReadLastOperationStatus(const int handle,
                                 const string operation_id,
                                 bool &found,
                                 LTE_OPERATION_STATUS &last_status,
                                 string &error_message)
{
   found = false;
   last_status = LTE_OP_PREPARED;
   error_message = "";

   if(!FileSeek(handle, 0, SEEK_SET))
   {
      error_message = "Cannot seek journal to beginning.";
      return false;
   }

   while(!FileIsEnding(handle))
   {
      string line = FileReadString(handle);
      if(line == "")
         continue;

      string fields[];
      ushort separator = 9; // TAB
      int count = StringSplit(line, separator, fields);
      if(count != 13)
      {
         error_message = "Malformed journal row detected; append blocked.";
         return false;
      }

      if(fields[1] != operation_id)
         continue;

      LTE_OPERATION_STATUS parsed;
      if(!LTE_ParseOperationStatus(fields[3], parsed))
      {
         error_message = "Unknown operation status in journal; append blocked.";
         return false;
      }

      found = true;
      last_status = parsed;
   }

   return true;
}


bool LTE_ParseOperationRecordFields(string &fields[],
                                    LTE_OperationRecord &record)
{
   if(ArraySize(fields) != 13)
      return false;

   LTE_OPERATION_STATUS parsed;
   if(!LTE_ParseOperationStatus(fields[3], parsed))
      return false;

   record.operation_id = fields[1];
   record.operation_type = fields[2];
   record.status = parsed;
   record.request_id = (ulong)StringToInteger(fields[4]);
   record.order_ticket = (ulong)StringToInteger(fields[5]);
   record.deal_ticket = (ulong)StringToInteger(fields[6]);
   record.requested_volume = StringToDouble(fields[7]);
   record.executed_volume = StringToDouble(fields[8]);
   record.requested_price = StringToDouble(fields[9]);
   record.executed_price = StringToDouble(fields[10]);
   record.server_retcode = (uint)StringToInteger(fields[11]);
   record.event_time = (long)StringToInteger(fields[12]);

   return (record.operation_id != "" &&
           record.operation_type != "" &&
           record.event_time > 0 &&
           record.requested_volume >= 0.0 &&
           record.executed_volume >= 0.0 &&
           record.requested_price >= 0.0 &&
           record.executed_price >= 0.0 &&
           MathIsValidNumber(record.requested_volume) &&
           MathIsValidNumber(record.executed_volume) &&
           MathIsValidNumber(record.requested_price) &&
           MathIsValidNumber(record.executed_price));
}

bool LTE_IsAllowedOperationStatusChange(const bool found,
                                        const LTE_OPERATION_STATUS previous,
                                        const LTE_OPERATION_STATUS next,
                                        const bool reconciliation_confirmed);

// Returns the complete latest row for an operation. This is used during
// restart reconciliation so later status rows cannot erase original intent.
bool LTE_GetLastOperationRecordUnlocked(const LTE_CycleIdentity &identity,
                                const string operation_id,
                                bool &found,
                                LTE_OperationRecord &last_record,
                                string &error_message)
{
   found = false;
   error_message = "";

   if(!identity.valid || !LTE_IsSafeJournalToken(operation_id))
   {
      error_message = "Invalid identity or operation ID for journal record lookup.";
      return false;
   }

   // Never silently start a new journal when an older unscoped journal
   // exists. The old FILE_COMMON name contains no account/server identity,
   // so importing it could bind broker tickets from another account.
   string legacy_filename = LTE_LegacyJournalFileName(identity);
   if(legacy_filename != "" && FileIsExist(legacy_filename, FILE_COMMON))
   {
      error_message = "Legacy unscoped operation journal detected. Its broker tickets cannot be assigned safely to this account; manual recovery is required.";
      return false;
   }

   string filename = LTE_JournalFileName(identity);
   if(filename == "")
   {
      error_message = "Cannot construct account-scoped operation journal name; account login/server identity is unavailable.";
      return false;
   }

   int handle = FileOpen(filename, FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      if(!FileIsExist(filename, FILE_COMMON))
         return true;
      error_message = "Cannot open operation journal for record lookup. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   if(!FileSeek(handle, 0, SEEK_SET))
   {
      FileClose(handle);
      error_message = "Cannot seek operation journal for record lookup.";
      return false;
   }

   LTE_OPERATION_STATUS previous_status = LTE_OP_PREPARED;
   while(!FileIsEnding(handle))
   {
      string line = FileReadString(handle);
      if(line == "")
         continue;

      string fields[];
      int count = StringSplit(line, (ushort)9, fields);
      if(count != 13)
      {
         FileClose(handle);
         error_message = "Malformed journal row detected during record lookup.";
         return false;
      }

      string expected_identity_token = LTE_OperationJournalIdentityToken(identity);
      if(expected_identity_token == "" || fields[0] != expected_identity_token)
      {
         FileClose(handle);
         error_message = "Journal row account/server/cycle identity does not match the active account.";
         return false;
      }

      // Validate every row in the cycle journal, not only the requested
      // operation. A corrupt unrelated row must not be hidden by a lookup.
      if(!LTE_IsSafeJournalToken(fields[1]) ||
         !LTE_IsSafeJournalToken(fields[2]))
      {
         FileClose(handle);
         error_message = "Unsafe operation ID/type found in journal.";
         return false;
      }

      LTE_OperationRecord parsed_record;
      if(!LTE_ParseOperationRecordFields(fields, parsed_record))
      {
         FileClose(handle);
         error_message = "Invalid operation record fields.";
         return false;
      }

      if(fields[1] != operation_id)
         continue;

      if(found)
      {
         if(parsed_record.operation_type != last_record.operation_type ||
            MathAbs(parsed_record.requested_volume - last_record.requested_volume) > 0.00000001 ||
            MathAbs(parsed_record.requested_price - last_record.requested_price) > 0.000000000001)
         {
            FileClose(handle);
            error_message = "Immutable operation type/initial request parameters changed.";
            return false;
         }
         if(parsed_record.executed_volume + 0.00000001 < last_record.executed_volume)
         {
            FileClose(handle);
            error_message = "Cumulative executed volume regressed in operation history.";
            return false;
         }
         if(last_record.executed_volume > 0.0 &&
            MathAbs(parsed_record.executed_volume - last_record.executed_volume) <= 0.00000001 &&
            parsed_record.executed_price > 0.0 && last_record.executed_price > 0.0 &&
            MathAbs(parsed_record.executed_price - last_record.executed_price) > 0.00000001)
         {
            FileClose(handle);
            error_message = "Cumulative execution price changed without a volume increase.";
            return false;
         }
         if(last_record.request_id != 0 && parsed_record.request_id != 0 &&
            parsed_record.request_id != last_record.request_id)
         {
            FileClose(handle);
            error_message = "Broker request ID changed in operation history.";
            return false;
         }
         if(last_record.order_ticket != 0 && parsed_record.order_ticket != 0 &&
            parsed_record.order_ticket != last_record.order_ticket)
         {
            FileClose(handle);
            error_message = "Broker order ticket changed in operation history.";
            return false;
         }
         if(!LTE_IsAllowedOperationStatusChange(true, previous_status,
                                                parsed_record.status, true))
         {
            FileClose(handle);
            error_message = "Illegal status transition found in operation history.";
            return false;
         }
      }
      else if(parsed_record.status != LTE_OP_PREPARED)
      {
         FileClose(handle);
         error_message = "Operation history does not begin with PREPARED.";
         return false;
      }

      previous_status = parsed_record.status;
      last_record = parsed_record;
      found = true;
   }

   FileClose(handle);
   return true;
}

bool LTE_GetLastOperationStatus(const LTE_CycleIdentity &identity,
                                  const string operation_id,
                                  bool &found,
                                  LTE_OPERATION_STATUS &last_status,
                                  string &error_message)
{
   found = false;
   last_status = LTE_OP_PREPARED;
   LTE_OperationRecord last_record;

   if(!LTE_GetLastOperationRecord(identity, operation_id, found,
                                  last_record, error_message))
      return false;

   if(found)
      last_status = last_record.status;
   return true;
}

bool LTE_IsAllowedOperationStatusChange(const bool found,
                                        const LTE_OPERATION_STATUS previous,
                                        const LTE_OPERATION_STATUS next,
                                        const bool reconciliation_confirmed)
{
   if(!found)
      return (next == LTE_OP_PREPARED);

   if(previous == LTE_OP_PREPARED)
      return (next == LTE_OP_SENT);

   if(previous == LTE_OP_SENT)
      return (next == LTE_OP_UNKNOWN ||
              next == LTE_OP_PARTIAL ||
              next == LTE_OP_CONFIRMED ||
              next == LTE_OP_REJECTED ||
              next == LTE_OP_CANCELLED ||
              next == LTE_OP_EXPIRED);

   if(previous == LTE_OP_PARTIAL)
      return (next == LTE_OP_PARTIAL ||
              next == LTE_OP_UNKNOWN ||
              next == LTE_OP_CONFIRMED ||
              next == LTE_OP_REJECTED ||
              next == LTE_OP_CANCELLED ||
              next == LTE_OP_EXPIRED);

   if(previous == LTE_OP_UNKNOWN)
      return (reconciliation_confirmed &&
              (next == LTE_OP_PARTIAL ||
               next == LTE_OP_CONFIRMED ||
               next == LTE_OP_REJECTED ||
               next == LTE_OP_CANCELLED ||
               next == LTE_OP_EXPIRED));

   // CONFIRMED, REJECTED, CANCELLED and EXPIRED are terminal outcomes.
   // PARTIAL is deliberately non-terminal: a broker may fill more volume
   // before the remainder is cancelled or expires.
   return false;
}

string LTE_OperationJournalLockName(const LTE_CycleIdentity &identity)
{
   string journal_name = LTE_JournalFileName(identity);
   if(journal_name == "")
      return "";
   return journal_name + ".lck";
}

// Exclusive OS-managed file handle serializes writers for this cycle journal.
// The lock is released automatically by the terminal if an EA instance exits.
bool LTE_OperationJournalAcquire(const LTE_CycleIdentity &identity,
                                 int &lock_handle,
                                 string &error_message)
{
   lock_handle = INVALID_HANDLE;
   string lock_name = LTE_OperationJournalLockName(identity);
   if(lock_name == "")
   {
      error_message = "Cannot construct operation journal lock name.";
      return false;
   }

   ResetLastError();
   lock_handle = FileOpen(lock_name,
                          FILE_READ|FILE_WRITE|FILE_BIN|FILE_COMMON);
   if(lock_handle == INVALID_HANDLE)
   {
      error_message = "Operation journal is locked or lock file cannot be opened. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }
   return true;
}

void LTE_OperationJournalRelease(int &lock_handle)
{
   if(lock_handle != INVALID_HANDLE)
   {
      FileClose(lock_handle);
      lock_handle = INVALID_HANDLE;
   }
}

// Public reads share the writer lock so a reader cannot observe a row while
// another EA instance is appending it.
bool LTE_GetLastOperationRecord(const LTE_CycleIdentity &identity,
                                const string operation_id,
                                bool &found,
                                LTE_OperationRecord &last_record,
                                string &error_message)
{
   int journal_lock = INVALID_HANDLE;
   if(!LTE_OperationJournalAcquire(identity, journal_lock, error_message))
      return false;

   bool result = LTE_GetLastOperationRecordUnlocked(identity, operation_id,
                                                      found, last_record,
                                                      error_message);
   LTE_OperationJournalRelease(journal_lock);
   return result;
}

bool LTE_AppendOperationRecord(const LTE_CycleIdentity &identity,
                               const LTE_OperationRecord &record,
                               const bool reconciliation_confirmed,
                               string &error_message)
{
   error_message = "";

   if(!identity.valid)
   {
      error_message = "Invalid cycle identity.";
      return false;
   }
   if(!LTE_IsSafeJournalToken(record.operation_id) ||
      !LTE_IsSafeJournalToken(record.operation_type))
   {
      error_message = "Operation ID/type contains unsafe characters.";
      return false;
   }
   if(record.event_time <= 0)
   {
      error_message = "Operation event time must be positive.";
      return false;
   }
   if(record.requested_volume < 0.0 ||
      record.executed_volume < 0.0 ||
      record.requested_price < 0.0 ||
      record.executed_price < 0.0)
   {
      error_message = "Journal numeric values cannot be negative.";
      return false;
   }

   string status_text = LTE_OperationStatusText(record.status);
   if(status_text == "INVALID")
   {
      error_message = "Invalid operation status.";
      return false;
   }

   string filename = LTE_JournalFileName(identity);
   if(filename == "")
   {
      error_message = "Cannot construct journal filename.";
      return false;
   }

   // Acquire before reading the previous row: the entire read/validate/
   // append sequence must be one critical section, not just the final write.
   int journal_lock = INVALID_HANDLE;
   if(!LTE_OperationJournalAcquire(identity, journal_lock, error_message))
      return false;

   bool found = false;
   LTE_OperationRecord previous_record;
   if(!LTE_GetLastOperationRecordUnlocked(identity, record.operation_id,
                                  found, previous_record, error_message))
   {
      LTE_OperationJournalRelease(journal_lock);
      return false;
   }

   if(found)
   {
      if(record.operation_type != previous_record.operation_type ||
         MathAbs(record.requested_volume - previous_record.requested_volume) > 0.00000001 ||
         MathAbs(record.requested_price - previous_record.requested_price) > 0.000000000001)
      {
         error_message = "Operation ID cannot change its type or original requested volume/price.";
         LTE_OperationJournalRelease(journal_lock);
         return false;
      }

      if(record.executed_volume + 0.00000001 < previous_record.executed_volume)
      {
         error_message = "Cumulative executed volume cannot decrease.";
         LTE_OperationJournalRelease(journal_lock);
         return false;
      }

      if(previous_record.executed_volume > 0.0 &&
         MathAbs(record.executed_volume - previous_record.executed_volume) <= 0.00000001 &&
         record.executed_price > 0.0 && previous_record.executed_price > 0.0 &&
         MathAbs(record.executed_price - previous_record.executed_price) > 0.00000001)
      {
         error_message = "Cumulative execution price cannot change without a volume increase.";
         LTE_OperationJournalRelease(journal_lock);
         return false;
      }

      if(previous_record.request_id != 0 && record.request_id != 0 &&
         record.request_id != previous_record.request_id)
      {
         error_message = "Broker request ID cannot change within one operation.";
         LTE_OperationJournalRelease(journal_lock);
         return false;
      }

      if(previous_record.order_ticket != 0 && record.order_ticket != 0 &&
         record.order_ticket != previous_record.order_ticket)
      {
         error_message = "Broker order ticket cannot change within one operation.";
         LTE_OperationJournalRelease(journal_lock);
         return false;
      }
   }

   if(!LTE_IsAllowedOperationStatusChange(found,
                                          (found ? previous_record.status : LTE_OP_PREPARED),
                                          record.status,
                                          reconciliation_confirmed))
   {
      error_message = "Illegal journal status transition; record not appended.";
      LTE_OperationJournalRelease(journal_lock);
      return false;
   }

   int handle = FileOpen(filename,
                         FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Cannot open common operation journal. Error=" +
                      IntegerToString(GetLastError());
      LTE_OperationJournalRelease(journal_lock);
      return false;
   }

   if(!FileSeek(handle, 0, SEEK_END))
   {
      error_message = "Cannot seek journal to end.";
      FileClose(handle);
      LTE_OperationJournalRelease(journal_lock);
      return false;
   }

   string line =
      LTE_OperationJournalIdentityToken(identity) + "\t" +
      record.operation_id + "\t" +
      record.operation_type + "\t" +
      status_text + "\t" +
      (string)record.request_id + "\t" +
      (string)record.order_ticket + "\t" +
      (string)record.deal_ticket + "\t" +
      DoubleToString(record.requested_volume, 8) + "\t" +
      DoubleToString(record.executed_volume, 8) + "\t" +
      DoubleToString(record.requested_price, 12) + "\t" +
      DoubleToString(record.executed_price, 12) + "\t" +
      (string)record.server_retcode + "\t" +
      (string)record.event_time + "\r\n";

   uint written = FileWriteString(handle, line);
   FileFlush(handle);
   FileClose(handle);
   LTE_OperationJournalRelease(journal_lock);

   if(written != StringLen(line))
   {
      error_message = "Journal write was incomplete.";
      return false;
   }

   return true;
}

#endif // LTE_OPERATION_JOURNAL_MQH
