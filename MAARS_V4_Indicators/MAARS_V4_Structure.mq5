//+------------------------------------------------------------------+
//| MAARS V4 Structure                                               |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "Structure State"
#include "MAARS_V4_DrawCore.mqh"

input bool InpShowStructure  = true; // Draw BOS/CHOCH
input int  InpSwingSpan      = 2;    // Swing bars on each side
input int  InpLookbackBars   = 180;  // Bars scanned
input int  InpMaxEvents      = 6;    // Max visible events
input bool InpShowText       = true; // Show compact labels

double State[];
string gPrefix = "";
datetime gLastBarTime = 0;
int gLastRatesTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 Structure");
   gPrefix = StringFormat("MAARS4_STRUCT_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

double PipSize() {
   string s = _Symbol;
   StringToUpper(s);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(StringFind(s, "XAU") >= 0 || StringFind(s, "XAG") >= 0) return 0.01;
   if(StringFind(s, "JPY") >= 0) return 0.01;
   if(StringFind(s, "BTC") >= 0 || StringFind(s, "ETH") >= 0 ||
      StringFind(s, "NAS") >= 0 || StringFind(s, "US30") >= 0) return 1.0;
   if(digits == 3 || digits == 5) return point * 10.0;
   return (point > 0.0 ? point : 0.0001);
}

string TimeKey(const datetime t) {
   string s = TimeToString(t, TIME_DATE | TIME_MINUTES);
   StringReplace(s, ".", "");
   StringReplace(s, ":", "");
   StringReplace(s, " ", "_");
   return s;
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

void DrawSegment(const string name, const datetime t1, const datetime t2,
                 const double price, const color clr,
                 const int width = 1, const int style = STYLE_SOLID) {
   if(t1 <= 0 || t2 <= 0 || price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void DrawText(const string name, const datetime t, const double price,
              const string text, const color clr) {
   if(!InpShowText || t <= 0 || price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   else
      ObjectMove(0, name, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void RedrawStructure(const datetime &time[], const double &high[],
                     const double &low[], const double &close[],
                     const int rates_total) {
   if(!InpShowStructure || rates_total < 40) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   datetime newest = time[rates_total - 1];
   if(newest == gLastBarTime && rates_total == gLastRatesTotal) return;
   gLastBarTime = newest;
   gLastRatesTotal = rates_total;

   ObjectsDeleteAll(0, gPrefix);
   int span = MathMax(1, InpSwingSpan);
   int start = MathMax(span, rates_total - MathMax(40, InpLookbackBars));
   int seedStart = MathMax(span, start - 60);
   int maxEvents = MathMax(0, InpMaxEvents);
   int drawn = 0;
   int trend = 0;
   double lastHigh = 0.0, lastLow = 0.0;
   datetime lastHighTime = 0, lastLowTime = 0;
   double pad = MathMax(5.0 * PipSize(), SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 30.0);

   for(int i = seedStart; i < rates_total - span && !IsStopped(); i++) {
      if(IsSwingHighAt(high, rates_total, i, span)) {
         lastHigh = high[i];
         lastHighTime = time[i];
      }
      if(IsSwingLowAt(low, rates_total, i, span)) {
         lastLow = low[i];
         lastLowTime = time[i];
      }
      if(i < start || i <= 0) continue;

      bool brokeUp = (lastHigh > 0.0 && close[i] > lastHigh && close[i - 1] <= lastHigh);
      bool brokeDn = (lastLow > 0.0 && close[i] < lastLow && close[i - 1] >= lastLow);

      if(brokeUp && drawn < maxEvents) {
         string text = (trend < 0) ? "CHOCH" : "BOS";
         color clr = (trend < 0) ? C'0,200,255' : C'0,255,120';
         string key = TimeKey(time[i]);
         DrawSegment(gPrefix + "UP_" + key, lastHighTime, time[i], lastHigh, clr, 1, STYLE_SOLID);
         DrawText(gPrefix + "UP_L_" + key, time[i], high[i] + pad, text, clr);
         trend = 1;
         drawn++;
      }

      if(brokeDn && drawn < maxEvents) {
         string text = (trend > 0) ? "CHOCH" : "BOS";
         color clr = (trend > 0) ? C'0,200,255' : C'255,80,80';
         string key = TimeKey(time[i]);
         DrawSegment(gPrefix + "DN_" + key, lastLowTime, time[i], lastLow, clr, 1, STYLE_SOLID);
         DrawText(gPrefix + "DN_L_" + key, time[i], low[i] - pad, text, clr);
         trend = -1;
         drawn++;
      }
   }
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
   RedrawStructure(time, high, low, close, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

