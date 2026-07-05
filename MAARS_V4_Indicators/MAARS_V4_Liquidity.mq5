//+------------------------------------------------------------------+
//| MAARS V4 Liquidity                                               |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Liquidity State"
#include "MAARS_V4_DrawCore.mqh"

input bool  InpShowLiquidity = true;          // Show latest swing liquidity
input int   InpSwingSpan     = 2;             // Swing bars on each side
input int   InpLookbackBars  = 180;           // Bars scanned
input int   InpExtendBars    = 70;            // Bars extended right
input color InpBuyColor      = C'0,255,120';
input color InpSellColor     = C'255,80,80';

double State[];
string gPrefix = "";
datetime gLastBarTime = 0;
int gLastRatesTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Liquidity");
   gPrefix = StringFormat("MAARS4_LIQ_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

bool IsSwingHighAt(const double &high[], const int rates_total, const int idx, const int span) {
   if(idx < span || idx >= rates_total - span) return false;
   for(int k = 1; k <= span; k++) {
      if(high[idx] <= high[idx - k]) return false;
      if(high[idx] <  high[idx + k]) return false;
   }
   return true;
}

bool IsSwingLowAt(const double &low[], const int rates_total, const int idx, const int span) {
   if(idx < span || idx >= rates_total - span) return false;
   for(int k = 1; k <= span; k++) {
      if(low[idx] >= low[idx - k]) return false;
      if(low[idx] >  low[idx + k]) return false;
   }
   return true;
}

datetime ForwardTime(const datetime fromTime) {
   int secs = PeriodSeconds(_Period);
   if(secs <= 0) secs = 300;
   return (datetime)(fromTime + MathMax(1, InpExtendBars) * secs);
}

void DrawLine(const string name, const datetime t1, const datetime t2,
              const double price, const color clr, const string text) {
   if(t1 <= 0 || t2 <= 0 || price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASHDOT);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);

   string label = name + "_L";
   if(ObjectFind(0, label) < 0)
      ObjectCreate(0, label, OBJ_TEXT, 0, t2, price);
   else
      ObjectMove(0, label, 0, t2, price);
   ObjectSetString(0, label, OBJPROP_TEXT, text);
   ObjectSetString(0, label, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, label, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, label, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, label, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, label, OBJPROP_HIDDEN, true);
}

void RedrawLiquidity(const datetime &time[], const double &high[],
                     const double &low[], const int rates_total) {
   if(!InpShowLiquidity || rates_total < 20) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   datetime newest = time[rates_total - 1];
   if(newest == gLastBarTime && rates_total == gLastRatesTotal) return;
   gLastBarTime = newest;
   gLastRatesTotal = rates_total;
   ObjectsDeleteAll(0, gPrefix);

   int span = MathMax(1, InpSwingSpan);
   int start = MathMax(span, rates_total - MathMax(20, InpLookbackBars));
   double lastHigh = 0.0, lastLow = 0.0;
   datetime lastHighTime = 0, lastLowTime = 0;
   for(int i = rates_total - span - 1; i >= start && (lastHigh == 0.0 || lastLow == 0.0) && !IsStopped(); i--) {
      if(lastHigh == 0.0 && IsSwingHighAt(high, rates_total, i, span)) {
         lastHigh = high[i];
         lastHighTime = time[i];
      }
      if(lastLow == 0.0 && IsSwingLowAt(low, rates_total, i, span)) {
         lastLow = low[i];
         lastLowTime = time[i];
      }
   }
   datetime t2 = ForwardTime(time[rates_total - 1]);
   if(lastHigh > 0.0) DrawLine(gPrefix + "SELL", lastHighTime, t2, lastHigh, InpSellColor, "SELL Liq");
   if(lastLow > 0.0) DrawLine(gPrefix + "BUY", lastLowTime, t2, lastLow, InpBuyColor, "BUY Liq");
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
   RedrawLiquidity(time, high, low, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

