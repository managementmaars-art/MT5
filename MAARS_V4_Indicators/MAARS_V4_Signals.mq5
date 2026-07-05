//+------------------------------------------------------------------+
//| MAARS V4 Signals                                                 |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Signal State"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowSignals  = true; // Show EA signal marker
input int  InpStaleSeconds = 900;  // Hide stale EA data

double State[];
string gPrefix = "";
string gBridge = "";

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Signals");
   gPrefix = StringFormat("MAARS4_SIG_%I64d_", ChartID());
   gBridge = StringFormat("MAARS4_BRIDGE_%I64d_", ChartID());
   EventSetTimer(1);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   EventKillTimer();
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

bool GV(const string key, double &value) {
   string name = gBridge + key;
   if(!GlobalVariableCheck(name)) return false;
   value = GlobalVariableGet(name);
   return true;
}

void DrawSignal() {
   if(!InpShowSignals) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   double updated = 0.0, dir = 0.0, entry = 0.0, score = 0.0;
   if(!GV("updated", updated) || !GV("dir", dir) || !GV("entry", entry) || !GV("score", score)) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   if(updated <= 0.0 || TimeCurrent() - (datetime)updated > InpStaleSeconds || dir == 0.0 || entry <= 0.0) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }

   datetime t = TimeCurrent();
   color clr = (dir > 0.0) ? C'0,255,120' : C'255,80,80';
   int arrow = (dir > 0.0) ? 241 : 242;
   string side = (dir > 0.0) ? "BUY" : "SELL";
   string name = gPrefix + "ARROW";
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_ARROW, 0, t, entry);
   else
      ObjectMove(0, name, 0, t, entry);
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, arrow);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);

   string label = gPrefix + "LABEL";
   if(ObjectFind(0, label) < 0)
      ObjectCreate(0, label, OBJ_TEXT, 0, t, entry);
   else
      ObjectMove(0, label, 0, t, entry);
   ObjectSetString(0, label, OBJPROP_TEXT, StringFormat("%s %.0f", side, score));
   ObjectSetString(0, label, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, label, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, label, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, label, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, label, OBJPROP_HIDDEN, true);
   ChartRedraw(0);
}

void OnTimer() { DrawSignal(); }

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
   DrawSignal();
   return rates_total;
}
//+------------------------------------------------------------------+

