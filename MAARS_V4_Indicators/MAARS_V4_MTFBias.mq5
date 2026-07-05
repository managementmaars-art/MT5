//+------------------------------------------------------------------+
//| MAARS V4 MTF Bias                                                |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "MTF Bias State"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowMTFBias = true; // Show compact MTF bias strip
input int  InpX           = 12;   // X offset
input int  InpY           = 12;   // Y offset

double State[];
string gPrefix = "";
string gBridge = "";

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 MTFBias");
   gPrefix = StringFormat("MAARS4_MTF_%I64d_", ChartID());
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

string BiasText(const int b) {
   if(b > 0) return "B";
   if(b < 0) return "S";
   return "-";
}

color BiasColor(const int b) {
   if(b > 0) return C'0,255,120';
   if(b < 0) return C'255,80,80';
   return C'160,160,160';
}

int ChartSafeWidth(const int desired) {
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS, 0);
   if(chartW <= 0) return desired;
   int maxW = chartW - MathMax(0, InpX) - 12;
   if(maxW < 120) maxW = 120;
   return MathMin(desired, maxW);
}

void DrawPanelBg(const string name, const int x, const int y, const int w, const int h) {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, C'10,14,18');
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, C'58,70,82');
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 24);
}

void DrawChip(const string name, const string text, int x, int y, color clr) {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 25);
}

void DrawMTF() {
   if(!InpShowMTFBias) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   int panelW = ChartSafeWidth(260);
   int panelH = 24;
   int x0 = MathMax(0, InpX);
   int y0 = MathMax(0, InpY);
   DrawPanelBg(gPrefix + "BG", x0, y0, panelW, panelH);

   string tf[6] = {"M1","M5","M15","H1","H4","D1"};
   int chipW = MathMax(30, (panelW - 14) / 6);
   for(int i = 0; i < 6; i++) {
      int b = (int)GV("bias" + IntegerToString(i));
      string txt = tf[i] + ":" + BiasText(b);
      DrawChip(gPrefix + IntegerToString(i), txt, x0 + 7 + i * chipW, y0 + 7, BiasColor(b));
   }
   ChartRedraw(0);
}

void OnTimer() { DrawMTF(); }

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
   DrawMTF();
   return rates_total;
}
//+------------------------------------------------------------------+

