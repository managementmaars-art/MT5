//+------------------------------------------------------------------+
//| MAARS V4 Premium/Discount                                        |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "PremiumDiscount State"
#include "MAARS_V4_DrawCore.mqh"

input bool  InpShowPremiumDiscount = true; // Draw range midpoint
input int   InpSwingSpan           = 2;    // Swing bars on each side
input int   InpLookbackBars        = 180;  // Bars scanned
input int   InpExtendBars          = 70;   // Bars extended
input color InpMidColor            = C'150,150,150';

double State[];
string gPrefix = "";
datetime gLastBar = 0;
int gLastTotal = 0;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 PremiumDiscount");
   gPrefix = StringFormat("MAARS4_PD_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

bool IsHigh(const double &h[], int total, int i, int span) {
   if(i < span || i >= total - span) return false;
   for(int k = 1; k <= span; k++) if(h[i] <= h[i-k] || h[i] < h[i+k]) return false;
   return true;
}

bool IsLow(const double &l[], int total, int i, int span) {
   if(i < span || i >= total - span) return false;
   for(int k = 1; k <= span; k++) if(l[i] >= l[i-k] || l[i] > l[i+k]) return false;
   return true;
}

datetime ForwardTime(datetime fromTime) {
   int secs = PeriodSeconds(_Period);
   if(secs <= 0) secs = 300;
   return (datetime)(fromTime + MathMax(1, InpExtendBars) * secs);
}

void DrawLine(const string name, datetime t1, datetime t2, double price) {
   if(price <= 0.0 || t1 <= 0 || t2 <= 0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, InpMidColor);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void Redraw(const datetime &time[], const double &high[], const double &low[], int total) {
   if(!InpShowPremiumDiscount || total < 30) {
      ObjectsDeleteAll(0, gPrefix);
      return;
   }
   if(time[total - 1] == gLastBar && total == gLastTotal) return;
   gLastBar = time[total - 1];
   gLastTotal = total;
   ObjectsDeleteAll(0, gPrefix);

   int span = MathMax(1, InpSwingSpan);
   int start = MathMax(span, total - MathMax(30, InpLookbackBars));
   double lastHigh = 0.0, lastLow = 0.0;
   datetime highTime = 0, lowTime = 0;
   for(int i = total - span - 1; i >= start && (lastHigh == 0.0 || lastLow == 0.0) && !IsStopped(); i--) {
      if(lastHigh == 0.0 && IsHigh(high, total, i, span)) {
         lastHigh = high[i]; highTime = time[i];
      }
      if(lastLow == 0.0 && IsLow(low, total, i, span)) {
         lastLow = low[i]; lowTime = time[i];
      }
   }
   if(lastHigh <= lastLow || lastHigh <= 0.0 || lastLow <= 0.0) return;
   datetime t1 = (highTime < lowTime ? highTime : lowTime);
   datetime t2 = ForwardTime(time[total - 1]);
   DrawLine(gPrefix + "MID", t1, t2, (lastHigh + lastLow) * 0.5);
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
   Redraw(time, high, low, rates_total);
   return rates_total;
}
//+------------------------------------------------------------------+

