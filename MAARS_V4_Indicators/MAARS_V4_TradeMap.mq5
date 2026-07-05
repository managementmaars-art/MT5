//+------------------------------------------------------------------+
//| MAARS V4 Trade Map                                               |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "TradeMap State"
#include "MAARS_V4_DrawCore.mqh"

input bool  InpShowTradeMap = true;          // Show EA-published projection
input int   InpExtendBars   = 50;            // Bars extended right
input int   InpStaleSeconds = 900;           // Hide if EA data is older
input color InpEntryColor   = C'0,200,255';
input color InpSLColor      = C'255,0,0';
input color InpTPColor      = C'0,255,0';
input color InpTriggerColor = C'150,150,150';

double State[];
string gPrefix = "";
string gBridge = "";

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 TradeMap");
   gPrefix = StringFormat("MAARS4_TRADE_%I64d_", ChartID());
   gBridge = StringFormat("MAARS4_BRIDGE_%I64d_", ChartID());
   EventSetTimer(1);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   EventKillTimer();
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

datetime ForwardTime() {
   int secs = PeriodSeconds(_Period);
   if(secs <= 0) secs = 300;
   return (datetime)(TimeCurrent() + MathMax(1, InpExtendBars) * secs);
}

bool GV(const string key, double &value) {
   string name = gBridge + key;
   if(!GlobalVariableCheck(name)) return false;
   value = GlobalVariableGet(name);
   return true;
}

void DrawLine(const string name, const datetime t1, const datetime t2,
              const double price, const color clr, const int style,
              const string labelText) {
   if(t1 <= 0 || t2 <= 0 || price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);

   string label = name + "_L";
   if(ObjectFind(0, label) < 0)
      ObjectCreate(0, label, OBJ_TEXT, 0, t2, price);
   else
      ObjectMove(0, label, 0, t2, price);
   ObjectSetString(0, label, OBJPROP_TEXT, labelText);
   ObjectSetString(0, label, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, label, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, label, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, label, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, label, OBJPROP_HIDDEN, true);
}

void RedrawTradeMap() {
   if(!InpShowTradeMap) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   double updated = 0.0, dir = 0.0, entry = 0.0, sl = 0.0, tp = 0.0, score = 0.0;
   if(!GV("updated", updated) || !GV("dir", dir) || !GV("entry", entry) || !GV("sl", sl)) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   GV("tp", tp);
   GV("score", score);
   if(updated <= 0.0 || TimeCurrent() - (datetime)updated > InpStaleSeconds || dir == 0.0 || entry <= 0.0 || sl <= 0.0) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }

   datetime t1 = TimeCurrent();
   datetime t2 = ForwardTime();
   double sign = (dir > 0.0) ? 1.0 : -1.0;
   double trigger = entry + sign * MathAbs(entry - sl) * 0.25;
   string side = (dir > 0.0) ? "BUY" : "SELL";

   DrawLine(gPrefix + "TRIGGER", t1, t2, trigger, InpTriggerColor, STYLE_DASH, side + " trigger");
   DrawLine(gPrefix + "ENTRY", t1, t2, entry, InpEntryColor, STYLE_SOLID, side + " entry");
   DrawLine(gPrefix + "SL", t1, t2, sl, InpSLColor, STYLE_SOLID, "SL");
   if(tp > 0.0)
      DrawLine(gPrefix + "TP", t1, t2, tp, InpTPColor, STYLE_SOLID, "TP");
   ChartRedraw(0);
}

void OnTimer() {
   RedrawTradeMap();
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
   RedrawTradeMap();
   return rates_total;
}
//+------------------------------------------------------------------+

