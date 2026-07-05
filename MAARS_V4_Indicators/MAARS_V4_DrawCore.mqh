//+------------------------------------------------------------------+
//| MAARS V4 Draw Core                                               |
//| Central object API for all MAARS_V4 visual indicator modules.    |
//+------------------------------------------------------------------+
#ifndef __MAARS_V4_DRAW_CORE_MQH__
#define __MAARS_V4_DRAW_CORE_MQH__

bool MD_ObjectCreate(const long chart_id,
                     const string name,
                     const ENUM_OBJECT type,
                     const int sub_window,
                     const datetime time1,
                     const double price1,
                     const datetime time2 = 0,
                     const double price2 = 0.0,
                     const datetime time3 = 0,
                     const double price3 = 0.0) {
   bool ok = ObjectCreate(chart_id, name, type, sub_window, time1, price1, time2, price2, time3, price3);
   if(ok) {
      ObjectSetInteger(chart_id, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(chart_id, name, OBJPROP_HIDDEN, true);
   }
   return ok;
}

bool MD_ObjectMove(const long chart_id,
                   const string name,
                   const int point_index,
                   const datetime time,
                   const double price) {
   return ObjectMove(chart_id, name, point_index, time, price);
}

bool MD_ObjectSetInteger(const long chart_id,
                         const string name,
                         const ENUM_OBJECT_PROPERTY_INTEGER prop_id,
                         const long value) {
   return ObjectSetInteger(chart_id, name, prop_id, value);
}

bool MD_ObjectSetInteger(const long chart_id,
                         const string name,
                         const ENUM_OBJECT_PROPERTY_INTEGER prop_id,
                         const int modifier,
                         const long value) {
   return ObjectSetInteger(chart_id, name, prop_id, modifier, value);
}

bool MD_ObjectSetDouble(const long chart_id,
                        const string name,
                        const ENUM_OBJECT_PROPERTY_DOUBLE prop_id,
                        const double value) {
   return ObjectSetDouble(chart_id, name, prop_id, value);
}

bool MD_ObjectSetString(const long chart_id,
                        const string name,
                        const ENUM_OBJECT_PROPERTY_STRING prop_id,
                        const string value) {
   return ObjectSetString(chart_id, name, prop_id, value);
}

int MD_ObjectsDeleteAll(const long chart_id,
                        const string prefix = "",
                        const int sub_window = -1,
                        const int object_type = -1) {
   return ObjectsDeleteAll(chart_id, prefix, sub_window, object_type);
}

void MD_ChartRedraw(const long chart_id = 0) {
   ChartRedraw(chart_id);
}

string MD_TimeKey(datetime t) {
   string s = TimeToString(t, TIME_DATE | TIME_MINUTES);
   StringReplace(s, ".", "");
   StringReplace(s, ":", "");
   StringReplace(s, " ", "_");
   return s;
}

double MD_PipSize(const string symbol) {
   string s = symbol;
   StringToUpper(s);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(StringFind(s, "XAU") >= 0 || StringFind(s, "XAG") >= 0) return 0.01;
   if(StringFind(s, "JPY") >= 0) return 0.01;
   if(StringFind(s, "BTC") >= 0 || StringFind(s, "ETH") >= 0 ||
      StringFind(s, "NAS") >= 0 || StringFind(s, "US30") >= 0 ||
      StringFind(s, "SPX") >= 0 || StringFind(s, "US500") >= 0) return 1.0;
   if(digits == 3 || digits == 5) return point * 10.0;
   return (point > 0.0 ? point : 0.0001);
}

datetime MD_ForwardTime(datetime fromTime, int bars, ENUM_TIMEFRAMES tf = PERIOD_CURRENT) {
   int secs = PeriodSeconds(tf);
   if(secs <= 0) secs = PeriodSeconds(_Period);
   if(secs <= 0) secs = 300;
   return (datetime)(fromTime + MathMax(1, bars) * secs);
}

bool MD_IsSwingHigh(const double &high[], const int total, const int idx, const int span) {
   if(idx < span || idx >= total - span) return false;
   for(int k = 1; k <= span; k++) {
      if(high[idx] <= high[idx - k]) return false;
      if(high[idx] <  high[idx + k]) return false;
   }
   return true;
}

bool MD_IsSwingLow(const double &low[], const int total, const int idx, const int span) {
   if(idx < span || idx >= total - span) return false;
   for(int k = 1; k <= span; k++) {
      if(low[idx] >= low[idx - k]) return false;
      if(low[idx] >  low[idx + k]) return false;
   }
   return true;
}

// WARNING: The #define macros below globally replace standard MQL5 chart-object
// functions with wrappers that auto-set SELECTABLE=false + HIDDEN=true on every
// created object.  This is safe ONLY because:
//   1. The C preprocessor "paints blue" a macro currently being expanded, so
//      MD_ObjectCreate → ObjectCreate inside the wrapper body calls the REAL
//      function (not itself) — no infinite recursion.
//   2. Every MAARS_V4 indicator module #includes THIS file and is authored to
//      expect the wrappers.
//   3. These macros MUST stay at the BOTTOM of this file (after all MD_*
//      function definitions) or the wrappers will call themselves recursively.
// If you add a third-party include that also calls ObjectCreate/ObjectsDeleteAll,
// include it BEFORE this file or undefine the macros temporarily.
#define ObjectCreate     MD_ObjectCreate
#define ObjectMove       MD_ObjectMove
#define ObjectSetInteger MD_ObjectSetInteger
#define ObjectSetDouble  MD_ObjectSetDouble
#define ObjectSetString  MD_ObjectSetString
#define ObjectsDeleteAll MD_ObjectsDeleteAll
#define ChartRedraw      MD_ChartRedraw

#endif
