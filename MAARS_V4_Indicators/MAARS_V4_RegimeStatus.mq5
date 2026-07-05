//+------------------------------------------------------------------+
//| MAARS V4 Regime Status                                           |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Regime State"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowStatus = true; // Show compact status strip
input int  InpX          = 12;   // X offset
input int  InpY          = 40;   // Y offset

double State[];
string gPrefix = "";
string gBridge = "";

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 RegimeStatus");
   gPrefix = StringFormat("MAARS4_STAT_%I64d_", ChartID());
   gBridge = StringFormat("MAARS4_BRIDGE_%I64d_", ChartID());
   EventSetTimer(1);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   EventKillTimer();
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

double GV(const string key) {
   string name = gBridge + key;
   if(!GlobalVariableCheck(name)) return 0.0;
   return GlobalVariableGet(name);
}

string RegimeText(int code) {
   if(code == 1) return "TREND UP";
   if(code == -1) return "TREND DN";
   if(code == 2) return "BREAKOUT";
   if(code == 3) return "VOLATILE";
   if(code == 4) return "RANGING";
   return "WAIT";
}

int ChartSafeWidth(const int desired) {
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS, 0);
   if(chartW <= 0) return desired;
   int maxW = chartW - MathMax(0, InpX) - 12;
   if(maxW < 140) maxW = 140;
   return MathMin(desired, maxW);
}

void DrawPanelBg(const string name, const int x, const int y, const int w, const int h, const color borderColor) {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, C'10,14,18');
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, borderColor);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 24);
}

void DrawStatus() {
   if(!InpShowStatus) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   int regime = (int)GV("regime");
   double score = GV("score");
   double atr = GV("atr");
   double rsi = GV("rsi");
   double gates = GV("gates");
   string txt = StringFormat("%s  S%.0f  ATR %.0f  RSI %.0f  G%.0f/10",
                             RegimeText(regime), score, atr, rsi, gates);
   color clr = (regime == 1 || regime == 2) ? C'0,255,120' :
               (regime == -1 ? C'255,80,80' : C'180,180,180');
   int x0 = MathMax(0, InpX);
   int y0 = MathMax(0, InpY);
   int panelW = ChartSafeWidth(292);
   DrawPanelBg(gPrefix + "BG", x0, y0, panelW, 24, clr);

   string name = gPrefix + "LABEL";
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x0 + 8);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y0 + 7);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 25);
   ChartRedraw(0);
}

void OnTimer() { DrawStatus(); }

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
   DrawStatus();
   return rates_total;
}
//+------------------------------------------------------------------+

