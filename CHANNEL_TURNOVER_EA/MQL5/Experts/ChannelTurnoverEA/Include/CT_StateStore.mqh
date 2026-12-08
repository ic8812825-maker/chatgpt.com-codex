#ifndef CHANNEL_TURNOVER_CT_STATE_STORE_MQH
#define CHANNEL_TURNOVER_CT_STATE_STORE_MQH
#include "CT_Types.mqh"

// Two-slot metadata checkpoint. Slot data is flushed before the active-slot pointer is switched.
// This is crash-tolerant metadata storage, not a substitute for broker history reconciliation.
#define CT_CHECKPOINT_VERSION 2

string CT_StateKey(const string symbol,const long magic,const string suffix)
{ return "CTEA_"+IntegerToString((int)magic)+"_"+symbol+"_"+suffix; }

string CT_StateSlotKey(const string symbol,const long magic,const int slot,const string suffix)
{
   return CT_StateKey(symbol,magic,"S"+IntegerToString(slot)+"_"+suffix);
}

uint CT_StateHash(const string value)
{
   uint h=2166136261;
   for(int i=0;i<StringLen(value);i++)
      h=(h^(uint)StringGetCharacter(value,i))*16777619;
   return h;
}

string CT_StatePayload(const CT_State state,const int cycle_id,const int generation,
                       const double t1,const double t2,const double t3)
{
   return StringFormat("%d|%d|%d|%.16g|%.16g|%.16g", (int)state,cycle_id,generation,t1,t2,t3);
}

bool CT_WriteStateSlot(const string symbol,const long magic,const int slot,
                       const CT_State state,const int cycle_id,const int generation,
                       const double t1,const double t2,const double t3)
{
   if(slot!=1 && slot!=2) return false;
   string suffixes[8]={"VER","STATE","CYCLE","GEN","T1","T2","T3","HASH"};
   double values[8];
   values[0]=(double)CT_CHECKPOINT_VERSION; values[1]=(double)state;
   values[2]=(double)cycle_id; values[3]=(double)generation;
   values[4]=t1; values[5]=t2; values[6]=t3;
   values[7]=(double)CT_StateHash(CT_StatePayload(state,cycle_id,generation,t1,t2,t3));
   for(int i=0;i<8;i++)
      if(GlobalVariableSet(CT_StateSlotKey(symbol,magic,slot,suffixes[i]),values[i])<=0)
         return false;
   GlobalVariablesFlush();
   return true;
}

bool CT_ReadStateSlot(const string symbol,const long magic,const int slot,
                      CT_State &state,int &cycle_id,int &generation,
                      double &t1,double &t2,double &t3)
{
   if(slot!=1 && slot!=2) return false;
   string suffixes[8]={"VER","STATE","CYCLE","GEN","T1","T2","T3","HASH"};
   double values[8];
   for(int i=0;i<8;i++)
   {
      string key=CT_StateSlotKey(symbol,magic,slot,suffixes[i]);
      if(!GlobalVariableCheck(key)) return false;
      values[i]=GlobalVariableGet(key);
   }
   if((int)values[0]!=CT_CHECKPOINT_VERSION) return false;
   if(values[1]<(double)CT_STATE_IDLE || values[1]>(double)CT_STATE_ERROR_RECOVERY ||
      values[2]<0.0 || values[3]<0.0) return false;
   CT_State candidate_state=(CT_State)(int)values[1];
   int candidate_cycle=(int)values[2],candidate_generation=(int)values[3];
   string payload=CT_StatePayload(candidate_state,candidate_cycle,candidate_generation,
                                  values[4],values[5],values[6]);
   if((uint)values[7]!=CT_StateHash(payload)) return false;
   state=candidate_state; cycle_id=candidate_cycle; generation=candidate_generation;
   t1=values[4]; t2=values[5]; t3=values[6];
   return true;
}

bool CT_SaveCycleState(const string symbol,const long magic,const CT_State state,
                       const int cycle_id,const int generation,const double t1,const double t2,const double t3)
{
   if(symbol=="" || cycle_id<0 || generation<0 ||
      !MathIsValidNumber(t1) || !MathIsValidNumber(t2) || !MathIsValidNumber(t3))
      return false;
   string active_key=CT_StateKey(symbol,magic,"ACTIVE_SLOT");
   int active=0;
   if(GlobalVariableCheck(active_key)) active=(int)GlobalVariableGet(active_key);
   int target=(active==1 ? 2 : 1);
   if(!CT_WriteStateSlot(symbol,magic,target,state,cycle_id,generation,t1,t2,t3))
      return false;
   if(GlobalVariableSet(active_key,(double)target)<=0) return false;
   GlobalVariablesFlush();
   return true;
}

bool CT_LoadCycleState(const string symbol,const long magic,CT_State &state,
                       int &cycle_id,int &generation,double &t1,double &t2,double &t3)
{
   string active_key=CT_StateKey(symbol,magic,"ACTIVE_SLOT");
   if(!GlobalVariableCheck(active_key)) return false;
   int active=(int)GlobalVariableGet(active_key);
   if(active!=1 && active!=2) return false;
   if(CT_ReadStateSlot(symbol,magic,active,state,cycle_id,generation,t1,t2,t3))
      return true;
   int fallback=(active==1 ? 2 : 1);
   return CT_ReadStateSlot(symbol,magic,fallback,state,cycle_id,generation,t1,t2,t3);
}
#endif
