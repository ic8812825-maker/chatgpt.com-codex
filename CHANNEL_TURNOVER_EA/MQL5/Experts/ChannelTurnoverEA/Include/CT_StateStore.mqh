#ifndef CHANNEL_TURNOVER_CT_STATE_STORE_MQH
#define CHANNEL_TURNOVER_CT_STATE_STORE_MQH
#include "CT_Types.mqh"
// Metadata checkpoint only. The server-side book remains authoritative.
string CT_StateKey(const string symbol,const long magic,const string suffix)
{ return "CTEA_"+IntegerToString((int)magic)+"_"+symbol+"_"+suffix; }
bool CT_SaveCycleState(const string symbol,const long magic,const CT_State state,
                       const int cycle_id,const int generation,const double t1,const double t2,const double t3)
{
 if(symbol==""||cycle_id<0||generation<0) return false;
 if(GlobalVariableSet(CT_StateKey(symbol,magic,"STATE"),(double)state)<=0) return false;
 if(GlobalVariableSet(CT_StateKey(symbol,magic,"CYCLE"),(double)cycle_id)<=0) return false;
 if(GlobalVariableSet(CT_StateKey(symbol,magic,"GEN"),(double)generation)<=0) return false;
 if(GlobalVariableSet(CT_StateKey(symbol,magic,"T1"),t1)<=0) return false;
 if(GlobalVariableSet(CT_StateKey(symbol,magic,"T2"),t2)<=0) return false;
 if(GlobalVariableSet(CT_StateKey(symbol,magic,"T3"),t3)<=0) return false;
 GlobalVariablesFlush(); return true;
}
bool CT_LoadCycleState(const string symbol,const long magic,CT_State &state,
                       int &cycle_id,int &generation,double &t1,double &t2,double &t3)
{
 string keys[6]={"STATE","CYCLE","GEN","T1","T2","T3"};
 for(int i=0;i<6;i++) if(!GlobalVariableCheck(CT_StateKey(symbol,magic,keys[i]))) return false;
 state=(CT_State)(int)GlobalVariableGet(CT_StateKey(symbol,magic,"STATE"));
 cycle_id=(int)GlobalVariableGet(CT_StateKey(symbol,magic,"CYCLE"));
 generation=(int)GlobalVariableGet(CT_StateKey(symbol,magic,"GEN"));
 t1=GlobalVariableGet(CT_StateKey(symbol,magic,"T1"));
 t2=GlobalVariableGet(CT_StateKey(symbol,magic,"T2"));
 t3=GlobalVariableGet(CT_StateKey(symbol,magic,"T3"));
 return true;
}
#endif
