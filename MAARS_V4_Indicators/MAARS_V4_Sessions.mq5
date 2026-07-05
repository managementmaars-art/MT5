//+------------------------------------------------------------------+
//| MAARS V4 Sessions                                                |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Session State"
#include "MAARS_V4_DrawCore.mqh"

input bool  InpShowSessions = true;          // Show London/New York markers
input int   InpLondonHourUTC = 8;            // London marker UTC hour
input int   InpNewYorkHourUTC = 13;          // New York marker UTC hour
input color InpLondonColor = C'50,150,255';
input color InpNewYorkColor = C'255,150,50';

double State[];
string gPrefix = "";
int gLastDayKey = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Sessions");
   gPrefix = StringFormat("MAARS4_SESS_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

int DateKeyUTC(const datetime t) {
   MqlDateTime d;
   TimeToStruct(t, d);
   return d.year * 10000 + d.mon * 100 + d.day;
}

datetime SessionTimeServer(const datetime nowUTC, const int hourUTC) {
   MqlDateTime d;
   TimeToStruct(nowUTC, d);
   d.hour = MathMax(0, MathMin(23, hourUTC));
   d.min = 0;
   d.sec = 0;
   int offset = (int)(TimeCurrent() - TimeGMT());
   return (datetime)(StructToTime(d) + offset);
}

void DrawVLine(const string name, const datetime t, const color clr) {
   if(t <= 0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_VLINE, 0, t, 0.0);
   else
      ObjectMove(0, name, 0, t, 0.0);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void RedrawSessions() {
   if(!InpShowSessions) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   datetime nowUTC = TimeGMT();
   int key = DateKeyUTC(nowUTC);
   if(key == gLastDayKey) return;
   gLastDayKey = key;
   ObjectsDeleteAll(0, gPrefix);
   DrawVLine(gPrefix + "LDN_" + IntegerToString(key), SessionTimeServer(nowUTC, InpLondonHourUTC), InpLondonColor);
   DrawVLine(gPrefix + "NY_" + IntegerToString(key), SessionTimeServer(nowUTC, InpNewYorkHourUTC), InpNewYorkColor);
   ChartRedraw(0);
}

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[]) {
   ArrayInitialize(State, EMPTY_VALUE);
   RedrawSessions();
   return rates_total;
}
//+------------------------------------------------------------------+

