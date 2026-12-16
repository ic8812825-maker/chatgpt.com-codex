#ifndef LTE_RECOVERY_MQH
#define LTE_RECOVERY_MQH

#include "LTEFinancialLedger.mqh"
#include "LTEStateMachine.mqh"

// Append-only checkpoint storage and read-only recovery reconciliation.
// This module never sends or modifies trading requests.

#define LTE_CHECKPOINT_VERSION 1

struct LTE_RecoveryCheckpoint
{
   int version;
   string cycle_id;
   string symbol;
   ulong magic;
   ulong sequence;
   long saved_time;
   LTE_ENGINE_STATE saved_state;
   int buy_positions;
   int sell_positions;
   int pending_orders;
   double buy_volume;
   double sell_volume;
   double pending_buy_volume;
   double pending_sell_volume;
   double peak_net_equity;
   double max_drawdown_money;
   double max_drawdown_percent;
};

uint LTE_ChecksumText(const string value)
{
   uint hash = 2166136261;
   for(int i = 0; i < StringLen(value); i++)
   {
      hash ^= (uint)StringGetCharacter(value, i);
      hash *= 16777619;
   }
   return hash;
}

string LTE_CheckpointFileName(const LTE_CycleIdentity &identity)
{
   if(!identity.valid)
      return "";
   return "LTE_CHECKPOINT_" +
          IntegerToString((long)identity.magic) + "_" +
          identity.cycle_id + ".log";
}

string LTE_CheckpointPayload(const LTE_RecoveryCheckpoint &checkpoint)
{
   return IntegerToString(checkpoint.version) + "\t" +
          checkpoint.cycle_id + "\t" +
          checkpoint.symbol + "\t" +
          (string)checkpoint.magic + "\t" +
          (string)checkpoint.sequence + "\t" +
          (string)checkpoint.saved_time + "\t" +
          IntegerToString((int)checkpoint.saved_state) + "\t" +
          IntegerToString(checkpoint.buy_positions) + "\t" +
          IntegerToString(checkpoint.sell_positions) + "\t" +
          IntegerToString(checkpoint.pending_orders) + "\t" +
          DoubleToString(checkpoint.buy_volume, 8) + "\t" +
          DoubleToString(checkpoint.sell_volume, 8) + "\t" +
          DoubleToString(checkpoint.pending_buy_volume, 8) + "\t" +
          DoubleToString(checkpoint.pending_sell_volume, 8) + "\t" +
          DoubleToString(checkpoint.peak_net_equity, 8) + "\t" +
          DoubleToString(checkpoint.max_drawdown_money, 8) + "\t" +
          DoubleToString(checkpoint.max_drawdown_percent, 8);
}

bool LTE_ValidateCheckpoint(const LTE_RecoveryCheckpoint &checkpoint,
                            const LTE_CycleIdentity &identity,
                            string &error_message)
{
   error_message = "";
   if(!identity.valid ||
      checkpoint.version != LTE_CHECKPOINT_VERSION ||
      checkpoint.cycle_id != identity.cycle_id ||
      checkpoint.symbol != identity.symbol ||
      checkpoint.magic != identity.magic)
   {
      error_message = "Checkpoint version or cycle identity mismatch.";
      return false;
   }

   if(checkpoint.sequence == 0 || checkpoint.saved_time <= 0 ||
      !LTE_IsKnownEngineState(checkpoint.saved_state))
   {
      error_message = "Checkpoint sequence/time/state is invalid.";
      return false;
   }

   if(checkpoint.buy_positions < 0 ||
      checkpoint.sell_positions < 0 ||
      checkpoint.pending_orders < 0 ||
      checkpoint.buy_volume < 0.0 ||
      checkpoint.sell_volume < 0.0 ||
      checkpoint.pending_buy_volume < 0.0 ||
      checkpoint.pending_sell_volume < 0.0 ||
      checkpoint.max_drawdown_money < 0.0 ||
      checkpoint.max_drawdown_percent < 0.0 ||
      !MathIsValidNumber(checkpoint.buy_volume) ||
      !MathIsValidNumber(checkpoint.sell_volume) ||
      !MathIsValidNumber(checkpoint.pending_buy_volume) ||
      !MathIsValidNumber(checkpoint.pending_sell_volume) ||
      !MathIsValidNumber(checkpoint.peak_net_equity) ||
      !MathIsValidNumber(checkpoint.max_drawdown_money) ||
      !MathIsValidNumber(checkpoint.max_drawdown_percent))
   {
      error_message = "Checkpoint contains negative inventory/risk values.";
      return false;
   }
   return true;
}

bool LTE_SaveRecoveryCheckpoint(const LTE_CycleIdentity &identity,
                                const LTE_InventorySnapshot &inventory,
                                const LTE_FinancialSnapshot &ledger,
                                const LTE_ENGINE_STATE state,
                                const ulong sequence,
                                LTE_RecoveryCheckpoint &checkpoint,
                                string &error_message)
{
   error_message = "";
   if(!identity.valid || !inventory.history_loaded ||
      !LTE_IsKnownEngineState(state) || state == LTE_ENGINE_RECOVERY ||
      sequence == 0)
   {
      error_message = "Checkpoint save rejected: incomplete identity/inventory or invalid state/sequence.";
      return false;
   }

   checkpoint.version = LTE_CHECKPOINT_VERSION;
   checkpoint.cycle_id = identity.cycle_id;
   checkpoint.symbol = identity.symbol;
   checkpoint.magic = identity.magic;
   checkpoint.sequence = sequence;
   checkpoint.saved_time = (long)TimeCurrent();
   checkpoint.saved_state = state;
   checkpoint.buy_positions = inventory.buy_positions;
   checkpoint.sell_positions = inventory.sell_positions;
   checkpoint.pending_orders = inventory.pending_orders;
   checkpoint.buy_volume = inventory.buy_volume;
   checkpoint.sell_volume = inventory.sell_volume;
   checkpoint.pending_buy_volume = inventory.pending_buy_volume;
   checkpoint.pending_sell_volume = inventory.pending_sell_volume;
   checkpoint.peak_net_equity = ledger.peak_net_equity;
   checkpoint.max_drawdown_money = ledger.max_drawdown_money;
   checkpoint.max_drawdown_percent = ledger.max_drawdown_percent;

   if(!LTE_ValidateCheckpoint(checkpoint, identity, error_message))
      return false;

   string filename = LTE_CheckpointFileName(identity);
   if(FileIsExist(filename, FILE_COMMON))
   {
      LTE_RecoveryCheckpoint previous;
      string previous_error = "";
      if(!LTE_LoadLatestRecoveryCheckpoint(identity, previous, previous_error))
      {
         error_message = "Existing checkpoint cannot be trusted: " + previous_error;
         return false;
      }
      if(sequence <= previous.sequence)
      {
         error_message = "Checkpoint sequence must increase monotonically.";
         return false;
      }
   }

   string payload = LTE_CheckpointPayload(checkpoint);
   string line = payload + "\t" +
                 (string)LTE_ChecksumText(payload) + "\r\n";
   int handle = FileOpen(filename,
                         FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Cannot open checkpoint file. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   if(!FileSeek(handle, 0, SEEK_END))
   {
      error_message = "Cannot seek checkpoint file to end.";
      FileClose(handle);
      return false;
   }

   uint written = FileWriteString(handle, line);
   FileFlush(handle);
   FileClose(handle);

   if(written != StringLen(line))
   {
      error_message = "Checkpoint append was incomplete.";
      return false;
   }
   return true;
}

bool LTE_LoadLatestRecoveryCheckpoint(const LTE_CycleIdentity &identity,
                                      LTE_RecoveryCheckpoint &checkpoint,
                                      string &error_message)
{
   error_message = "";
   string filename = LTE_CheckpointFileName(identity);
   if(filename == "")
   {
      error_message = "Invalid identity; checkpoint filename unavailable.";
      return false;
   }

   int handle = FileOpen(filename,
                         FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(handle == INVALID_HANDLE)
   {
      error_message = "Checkpoint file is unavailable. Error=" +
                      IntegerToString(GetLastError());
      return false;
   }

   bool found = false;
   ulong last_sequence = 0;
   while(!FileIsEnding(handle))
   {
      string line = FileReadString(handle);
      if(line == "")
         continue;

      string fields[];
      int count = StringSplit(line, (ushort)9, fields);
      if(count != 18)
      {
         error_message = "Malformed checkpoint row; recovery blocked.";
         FileClose(handle);
         return false;
      }

      string payload = "";
      for(int i = 0; i < 17; i++)
      {
         if(i > 0) payload += "\t";
         payload += fields[i];
      }

      uint stored_checksum = (uint)StringToInteger(fields[17]);
      if(LTE_ChecksumText(payload) != stored_checksum)
      {
         error_message = "Checkpoint checksum mismatch; recovery blocked.";
         FileClose(handle);
         return false;
      }

      LTE_RecoveryCheckpoint candidate;
      candidate.version = (int)StringToInteger(fields[0]);
      candidate.cycle_id = fields[1];
      candidate.symbol = fields[2];
      candidate.magic = (ulong)StringToInteger(fields[3]);
      candidate.sequence = (ulong)StringToInteger(fields[4]);
      candidate.saved_time = StringToInteger(fields[5]);
      candidate.saved_state = (LTE_ENGINE_STATE)StringToInteger(fields[6]);
      candidate.buy_positions = (int)StringToInteger(fields[7]);
      candidate.sell_positions = (int)StringToInteger(fields[8]);
      candidate.pending_orders = (int)StringToInteger(fields[9]);
      candidate.buy_volume = StringToDouble(fields[10]);
      candidate.sell_volume = StringToDouble(fields[11]);
      candidate.pending_buy_volume = StringToDouble(fields[12]);
      candidate.pending_sell_volume = StringToDouble(fields[13]);
      candidate.peak_net_equity = StringToDouble(fields[14]);
      candidate.max_drawdown_money = StringToDouble(fields[15]);
      candidate.max_drawdown_percent = StringToDouble(fields[16]);

      if(!LTE_ValidateCheckpoint(candidate, identity, error_message))
      {
         FileClose(handle);
         return false;
      }
      if(candidate.sequence <= last_sequence)
      {
         error_message = "Checkpoint sequence is not strictly increasing.";
         FileClose(handle);
         return false;
      }

      checkpoint = candidate;
      last_sequence = candidate.sequence;
      found = true;
   }

   FileClose(handle);
   if(!found)
   {
      error_message = "Checkpoint file contains no valid records.";
      return false;
   }
   return true;
}

bool LTE_ReconcileRecoveryCheckpoint(
   const LTE_RecoveryCheckpoint &checkpoint,
   const LTE_InventorySnapshot &live_inventory,
   const double volume_tolerance,
   LTE_ENGINE_STATE &recovered_state,
   string &error_message)
{
   error_message = "";
   recovered_state = LTE_ENGINE_RECOVERY;

   if(!live_inventory.history_loaded || volume_tolerance < 0.0)
   {
      error_message = "Recovery blocked: live inventory/history is incomplete.";
      return false;
   }

   bool counts_match =
      (checkpoint.buy_positions == live_inventory.buy_positions &&
       checkpoint.sell_positions == live_inventory.sell_positions &&
       checkpoint.pending_orders == live_inventory.pending_orders);

   bool volumes_match =
      (MathAbs(checkpoint.buy_volume - live_inventory.buy_volume) <= volume_tolerance &&
       MathAbs(checkpoint.sell_volume - live_inventory.sell_volume) <= volume_tolerance &&
       MathAbs(checkpoint.pending_buy_volume - live_inventory.pending_buy_volume) <= volume_tolerance &&
       MathAbs(checkpoint.pending_sell_volume - live_inventory.pending_sell_volume) <= volume_tolerance);

   bool stable_state =
      (checkpoint.saved_state == LTE_ENGINE_IDLE ||
       checkpoint.saved_state == LTE_ENGINE_LOCK_ACTIVE ||
       checkpoint.saved_state == LTE_ENGINE_PARTIAL_VERIFY ||
       checkpoint.saved_state == LTE_ENGINE_FLIP_ACTIVE ||
       checkpoint.saved_state == LTE_ENGINE_PROTECTION ||
       checkpoint.saved_state == LTE_ENGINE_TREND_MANAGEMENT ||
       checkpoint.saved_state == LTE_ENGINE_FLAT_WAIT ||
       checkpoint.saved_state == LTE_ENGINE_REENTRY_WAIT ||
       checkpoint.saved_state == LTE_ENGINE_ENTRY_ACTIVE ||
       checkpoint.saved_state == LTE_ENGINE_LOCKED);

   if(!counts_match || !volumes_match)
   {
      error_message = "Live positions/orders do not match checkpoint; remain in RECOVERY.";
      return false;
   }
   if(!stable_state)
   {
      error_message = "Checkpoint captured an in-flight state; manual reconciliation is required.";
      return false;
   }

   recovered_state = checkpoint.saved_state;
   return true;
}

#endif // LTE_RECOVERY_MQH
