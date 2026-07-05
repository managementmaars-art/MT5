//+------------------------------------------------------------------+
//| MAARS V4 CRT                                                     |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_NONE
#property indicator_label1  "CRT State"
#include "MAARS_V4_DrawCore.mqh"

input bool            InpShowCRT       = true;        // Show CRT levels
input bool            InpShowCandles   = true;        // Show CRT/NOW candle overlay
input ENUM_TIMEFRAMES InpCRTTimeframe  = PERIOD_H4;   // CRT window length
input int             InpStartHourUTC  = 9;           // UTC anchor hour
input int             InpExtendBars    = 80;          // Bars extended right
input color           InpHighColor     = C'255,200,100';
input color           InpLowColor      = C'100,200,255';
input color           InpMidColor      = C'150,150,150';
input color           InpBullColor     = C'0,255,100';
input color           InpBearColor     = C'255,50,50';
input int             InpLevelWidth    = 3;           // CRT high/low line width
input int             InpMidWidth      = 2;           // CRT midpoint line width
input int             InpCandleOffsetBars = 2;        // CRT candle display offset after current CRT window
input int             InpCandleWidthBars  = 2;        // CRT candle display width in chart bars
input int             InpCandleGapBars    = 1;        // Gap between CRT and NOW display candles

double State[];
string gPrefix = "";
datetime gLastKeyStart = 0;
bool gObjectsVisible = false;

int OnInit() {
   SetIndexBuffer(0, State, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "MAARS V4 CRT");
   gPrefix = StringFormat("MAARS4_CRT_%I64d_", ChartID());
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, gPrefix);
   ChartRedraw(0);
}

bool AggregateWindow(const datetime startServer, const datetime endServer,
                     const ENUM_TIMEFRAMES srcTf,
                     double &open, double &high, double &low, double &close) {
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int copied = CopyRates(_Symbol, srcTf, startServer, (datetime)(endServer - 1), r);
   if(copied <= 0) return false;
   open = r[0].open;
   high = r[0].high;
   low = r[0].low;
   close = r[copied - 1].close;
   for(int i = 0; i < copied; i++) {
      if(r[i].high > high) high = r[i].high;
      if(r[i].low < low) low = r[i].low;
   }
   return (high > low);
}

bool AggregateWindow(const datetime startServer, const datetime endServer,
                     double &open, double &high, double &low, double &close) {
   if(AggregateWindow(startServer, endServer, PERIOD_M1, open, high, low, close)) return true;
   if(AggregateWindow(startServer, endServer, PERIOD_M5, open, high, low, close)) return true;
   return AggregateWindow(startServer, endServer, PERIOD_M15, open, high, low, close);
}

datetime AnchorUTCForToday(const datetime nowUTC, const int hourUTC) {
   MqlDateTime d;
   TimeToStruct(nowUTC, d);
   d.hour = MathMax(0, MathMin(23, hourUTC));
   d.min = 0;
   d.sec = 0;
   return StructToTime(d);
}

string TimeKey(const datetime t) {
   string s = TimeToString(t, TIME_DATE | TIME_MINUTES);
   StringReplace(s, ".", "");
   StringReplace(s, ":", "");
   StringReplace(s, " ", "_");
   return s;
}

datetime ForwardTime(const datetime fromTime) {
   int secs = PeriodSeconds(_Period);
   if(secs <= 0) secs = 300;
   return (datetime)(fromTime + MathMax(1, InpExtendBars) * secs);
}

void DrawLine(const string name, const datetime t1, const datetime t2,
              const double price, const color clr, const int style, const int width) {
   if(price <= 0.0 || t1 <= 0 || t2 <= 0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
   else {
      ObjectMove(0, name, 0, t1, price);
      ObjectMove(0, name, 1, t2, price);
   }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, MathMax(1, width));
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void DrawLabel(const string name, const datetime t, const double price,
               const string text, const color clr) {
   if(price <= 0.0 || t <= 0) return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   else
      ObjectMove(0, name, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void ClearCandleGlyph(const string pfx) {
   ObjectDelete(0, pfx + "_WICK");
   ObjectDelete(0, pfx + "_BODY");
   ObjectDelete(0, pfx + "_LBL");
}

void DrawCandleGlyph(const string pfx, const datetime tLeft, const datetime tRight,
                     const double open, const double high, const double low,
                     const double close, const string label) {
   if(open <= 0.0 || high <= 0.0 || low <= 0.0 || close <= 0.0 || high <= low ||
      tLeft <= 0 || tRight <= tLeft) {
      ClearCandleGlyph(pfx);
      return;
   }

   double pip = MD_PipSize(_Symbol);
   color clr = (close >= open) ? InpBullColor : InpBearColor;
   color bg  = (close >= open) ? (color)C'0,70,35' : (color)C'70,20,25';
   datetime tMid = (datetime)((long)tLeft + ((long)tRight - (long)tLeft) / 2);
   double bodyHigh = MathMax(open, close);
   double bodyLow  = MathMin(open, close);
   double minBody  = MathMax(pip * 2.0, (high - low) * 0.025);
   if(bodyHigh - bodyLow < minBody) {
      double mid = (bodyHigh + bodyLow) * 0.5;
      bodyHigh = mid + minBody * 0.5;
      bodyLow  = mid - minBody * 0.5;
   }

   string wick = pfx + "_WICK";
   if(ObjectFind(0, wick) < 0)
      ObjectCreate(0, wick, OBJ_TREND, 0, tMid, high, tMid, low);
   else {
      ObjectMove(0, wick, 0, tMid, high);
      ObjectMove(0, wick, 1, tMid, low);
   }
   ObjectSetInteger(0, wick, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, wick, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, wick, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, wick, OBJPROP_BACK, false);
   ObjectSetInteger(0, wick, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, wick, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, wick, OBJPROP_ZORDER, 20);

   string body = pfx + "_BODY";
   if(ObjectFind(0, body) < 0)
      ObjectCreate(0, body, OBJ_RECTANGLE, 0, tLeft, bodyHigh, tRight, bodyLow);
   else {
      ObjectMove(0, body, 0, tLeft, bodyHigh);
      ObjectMove(0, body, 1, tRight, bodyLow);
   }
   ObjectSetInteger(0, body, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, body, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, body, OBJPROP_FILL, true);
   ObjectSetInteger(0, body, OBJPROP_BACK, false);
   ObjectSetInteger(0, body, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, body, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, body, OBJPROP_ZORDER, 19);

   DrawLabel(pfx + "_LBL", tMid, high + MathMax(pip * 8.0, (high - low) * 0.06), label, clr);
}

void RedrawCRT() {
   if(!InpShowCRT) {
      if(gObjectsVisible || gLastKeyStart != 0)
         ObjectsDeleteAll(0, gPrefix);
      gObjectsVisible = false;
      gLastKeyStart = 0;
      return;
   }
   int periodSec = PeriodSeconds(InpCRTTimeframe);
   if(periodSec <= 0) periodSec = 4 * 60 * 60;

   datetime nowUTC = TimeGMT();
   datetime anchorUTC = AnchorUTCForToday(nowUTC, InpStartHourUTC);
   while(anchorUTC > nowUTC) anchorUTC = (datetime)(anchorUTC - periodSec);
   while((datetime)(anchorUTC + periodSec) <= nowUTC) anchorUTC = (datetime)(anchorUTC + periodSec);

   datetime keyStartUTC = (datetime)(anchorUTC - periodSec);
   datetime keyEndUTC = anchorUTC;
   datetime liveStartUTC = anchorUTC;
   int serverGmtOffset = (int)(TimeCurrent() - TimeGMT());
   datetime keyStartServer = (datetime)(keyStartUTC + serverGmtOffset);
   datetime keyEndServer = (datetime)(keyEndUTC + serverGmtOffset);
   datetime liveStartServer = (datetime)(liveStartUTC + serverGmtOffset);
   datetime liveEndServer = (datetime)(liveStartServer + periodSec);

   // CRT must be fixed to the selected CRT timeframe, not the chart timeframe.
   // Example: PERIOD_M30 redraws only when the M30 CRT window rolls.
   if(gObjectsVisible && keyStartServer == gLastKeyStart)
      return;

   double o = 0.0, h = 0.0, l = 0.0, c = 0.0;
   if(!AggregateWindow(keyStartServer, keyEndServer, o, h, l, c)) return;
   if(keyStartServer != gLastKeyStart) {
      ObjectsDeleteAll(0, gPrefix);
      gLastKeyStart = keyStartServer;
   }

   int chartSec = PeriodSeconds(_Period);
   if(chartSec <= 0) chartSec = 300;
   datetime t2 = (datetime)(keyEndServer + MathMax(1, InpExtendBars) * chartSec);
   string key = TimeKey(keyStartServer);
   double mid = (h + l) * 0.5;
   double pad = MathMax((h - l) * 0.035, SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 50.0);
   int levelWidth = MathMax(2, InpLevelWidth);
   int midWidth = MathMax(1, InpMidWidth);

   DrawLine(gPrefix + "H_" + key, keyStartServer, t2, h, InpHighColor, STYLE_SOLID, levelWidth);
   DrawLine(gPrefix + "L_" + key, keyStartServer, t2, l, InpLowColor, STYLE_SOLID, levelWidth);
   DrawLine(gPrefix + "M_" + key, keyStartServer, t2, mid, InpMidColor, STYLE_SOLID, midWidth);
   DrawLabel(gPrefix + "HL_" + key, t2, h + pad, "CRT HIGH", InpHighColor);
   DrawLabel(gPrefix + "LL_" + key, t2, l - pad, "CRT LOW", InpLowColor);
   DrawLabel(gPrefix + "ML_" + key, t2, mid + pad * 0.35, "CRT 50%", InpMidColor);

   if(InpShowCandles) {
      int candleOffsetBars = MathMax(0, InpCandleOffsetBars);
      int candleWidthBars = MathMax(1, InpCandleWidthBars);
      int candleGapBars = MathMax(0, InpCandleGapBars);
      int candleWidthSec = MathMax(60, MathMin(chartSec * candleWidthBars, MathMax(60, periodSec / 2)));
      int candleGapSec = MathMax(60, chartSec * candleGapBars);
      datetime crtLeft  = (datetime)(liveEndServer + candleOffsetBars * chartSec);
      datetime crtRight = (datetime)(crtLeft + candleWidthSec);
      datetime nowLeft  = (datetime)(crtRight + candleGapSec);
      datetime nowRight = (datetime)(nowLeft + candleWidthSec);

      DrawCandleGlyph(gPrefix + "KEY_CANDLE", crtLeft, crtRight, o, h, l, c, "CRT");

      double lo = 0.0, lh = 0.0, ll = 0.0, lc = 0.0;
      if(AggregateWindow(liveStartServer, (datetime)(TimeCurrent() + 1), lo, lh, ll, lc)) {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         if(bid > 0.0) {
            lc = bid;
            if(lc > lh) lh = lc;
            if(lc < ll) ll = lc;
         }
         DrawCandleGlyph(gPrefix + "NOW_CANDLE", nowLeft, nowRight, lo, lh, ll, lc, "NOW");
      } else {
         ClearCandleGlyph(gPrefix + "NOW_CANDLE");
      }
   } else {
      ClearCandleGlyph(gPrefix + "KEY_CANDLE");
      ClearCandleGlyph(gPrefix + "NOW_CANDLE");
   }

   gObjectsVisible = true;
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
   RedrawCRT();
   return rates_total;
}
//+------------------------------------------------------------------+

