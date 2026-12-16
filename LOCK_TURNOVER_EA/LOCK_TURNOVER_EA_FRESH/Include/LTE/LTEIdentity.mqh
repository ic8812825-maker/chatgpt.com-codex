#ifndef LTE_IDENTITY_MQH
#define LTE_IDENTITY_MQH

// Stable identity envelope for one strategy cycle.
// This module does not open, modify or close trading objects.

struct LTE_CycleIdentity
{
   string cycle_id;
   string symbol;
   ulong  magic;
   long   created_time;
   bool   valid;
};

bool LTE_IsSafeIdentityToken(const string value)
{
   if(StringLen(value) < 8 || StringLen(value) > 24)
      return false;

   for(int i = 0; i < StringLen(value); i++)
   {
      ushort ch = StringGetCharacter(value, i);
      bool digit = (ch >= 48 && ch <= 57);
      bool upper = (ch >= 65 && ch <= 90);
      bool lower = (ch >= 97 && ch <= 122);
      bool dash  = (ch == 45);
      if(!digit && !upper && !lower && !dash)
         return false;
   }
   return true;
}

// The caller supplies the ID. Generation/persistence policy must be agreed
// before automatic cycle creation is connected to the EA.
bool LTE_InitCycleIdentity(const string cycle_id,
                           const string symbol,
                           const ulong magic,
                           const long created_time,
                           LTE_CycleIdentity &identity,
                           string &error_message)
{
   error_message = "";
   identity.cycle_id = "";
   identity.symbol = "";
   identity.magic = 0;
   identity.created_time = 0;
   identity.valid = false;

   if(!LTE_IsSafeIdentityToken(cycle_id))
   {
      error_message = "Cycle ID must contain 8-24 safe ASCII characters.";
      return false;
   }
   if(symbol == "")
   {
      error_message = "Cycle symbol is empty.";
      return false;
   }
   if(magic == 0)
   {
      error_message = "Cycle Magic Number must be non-zero.";
      return false;
   }
   if(created_time <= 0)
   {
      error_message = "Cycle creation time must be positive.";
      return false;
   }

   identity.cycle_id = cycle_id;
   identity.symbol = symbol;
   identity.magic = magic;
   identity.created_time = created_time;
   identity.valid = true;
   return true;
}

string LTE_CycleCommentPrefix(const LTE_CycleIdentity &identity)
{
   if(!identity.valid)
      return "";
   return "LTE:" + identity.cycle_id + ":";
}


string LTE_InitialLockLegComment(const LTE_CycleIdentity &identity,
                                 const bool buy_leg)
{
   if(!identity.valid)
      return "";
   // Compact suffix keeps the full comment within common broker limits:
   // "LTE:" + 24-char Cycle ID + ":" + one-character leg token.
   return LTE_CycleCommentPrefix(identity) + (buy_leg ? "B" : "S");
}

int LTE_InitialLockCommentLeg(const string comment,
                              const LTE_CycleIdentity &identity)
{
   string prefix = LTE_CycleCommentPrefix(identity);
   if(prefix == "" || StringFind(comment, prefix) != 0)
      return 0;
   string suffix = StringSubstr(comment, StringLen(prefix));
   if(suffix == "B") return 1;
   if(suffix == "S") return -1;
   return 0;
}

bool LTE_IdentityMatches(const LTE_CycleIdentity &identity,
                         const string symbol,
                         const ulong magic,
                         const string object_comment)
{
   if(!identity.valid)
      return false;
   if(symbol != identity.symbol || magic != identity.magic)
      return false;

   string prefix = LTE_CycleCommentPrefix(identity);
   if(prefix == "")
      return false;

   return (StringFind(object_comment, prefix) == 0);
}

#endif // LTE_IDENTITY_MQH
