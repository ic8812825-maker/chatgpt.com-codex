#ifndef CHANNEL_TURNOVER_CT_LOGGER_MQH
#define CHANNEL_TURNOVER_CT_LOGGER_MQH
#include "CT_Types.mqh"
void CT_LogState(const string component,const CT_State state,const string detail)
{ PrintFormat("[CTEA][%s][STATE=%d] %s",component,(int)state,detail); }
void CT_LogEvent(const string component,const ulong key,const CT_ServerEventKind kind,const string detail)
{ PrintFormat("[CTEA][%s][EVENT=%d][KEY=%I64u] %s",component,(int)kind,key,detail); }
void CT_LogBlock(const string component,const string reason)
{ PrintFormat("[CTEA][%s][BLOCKED] %s",component,reason); }
#endif
