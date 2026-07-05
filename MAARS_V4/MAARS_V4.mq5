//+------------------------------------------------------------------+
//| MAARS Scalping EA V4 — Mechanical Strategy                      |
//| Maps to STRATEGY_SPEC.md sections 1-16                           |
//| No AI layer -- AI-only sections replaced with mechanical logic   |
//| Spec ??12: stop_pips = atr*mult, be/trail from inputs             |
//+------------------------------------------------------------------+
#property copyright "MAARS"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>
#include <Canvas\Canvas.mqh>

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                  |
//+------------------------------------------------------------------+

input group "=== STRATEGY CONTROL ==="
input double   ScoreThreshold     = 60.0;      // Minimum composite score to allow entry (0-100)
input string   ConvictionLevel    = "normal";  // Conviction filter: "normal" | "high" | "very_high"
input int      MagicNumber        = 20250101;  // Unique magic number ??? change if running multiple EAs
input ENUM_TIMEFRAMES SignalTF    = PERIOD_M5; // Timeframe used for signal math (closed bars only)

input group "=== CRT OVERLAY (Candle Range Theory) ==="
input bool     UseCRTLogic        = true;      // Master switch for CRT overlay
input ENUM_TIMEFRAMES CRT_Timeframe = PERIOD_H4; // The "Key" timeframe (H4 recommended)
input int      CRT_StartHourUTC   = 9;         // UTC hour when the CRT candle starts
input double   CRT_SweepBuffer    = 1.0;       // Pips buffer for CRT sweep confirmation
input color    CRT_ColorHigh      = C'255,200,100'; // CRT high line colour
input color    CRT_ColorLow       = C'100,200,255'; // CRT low line colour
input color    CRT_ColorMid       = C'150,150,150'; // CRT midpoint line colour
input bool     DrawCRTLevels      = true;      // Draw CRT high/low/mid levels on chart
input int      CRT_LineWidth      = 2;         // CRT high/low line width

input group "=== RISK MANAGEMENT ==="
input double   BaseRiskPct        = 0.005;     // Target risk per trade as fraction of balance (0.01 = 1%)
input double   MaxRiskPct         = 0.015;     // Hard ceiling on risk per trade (0.02 = 2%)
input double   MinLot             = 0.01;      // Minimum allowed lot size
input double   MaxLot             = 0.05;      // Maximum allowed lot size (set equal to MinLot to fix size)
input double   FixedLot           = 0.02;      // Auto-entry lot used in FIXED mode (bypasses the % risk cap)
input double   DailyLossLimit     = -0.05;     // Daily drawdown halt: stops trading if day P/L < this fraction (-0.03 = -3%)
input bool     CloseOnRiskHalt    = true;      // Close all MAARS positions for this magic and disarm when a risk halt fires
input bool     UseTrailingDrawdown= true;      // Prop-style halt from today's peak equity, not just day-start balance
input double   TrailingDrawdownLimit = -0.05;  // Max intraday equity drop from peak before halt (-0.05 = -5%)
input int      MaxConsecutiveLosses = 3;       // Disarm after this many consecutive losing closes (0 = disabled)
input bool     NewsFilterEnabled  = false;     // Basic high-impact news pause (currently NFP window, UTC)
input int      NewsMinutesBefore  = 30;        // Minutes before high-impact news to pause entries
input int      NewsMinutesAfter   = 30;        // Minutes after high-impact news to pause entries
input double   MaxEntrySlippageWarnPips = 5.0; // Journal warning threshold for filled-vs-requested entry slippage
input bool     WeekendEntryBlock  = true;      // Block new entries late Friday and early Sunday UTC
input bool     FridayFlatEnabled  = false;     // Optional: close MAARS positions before weekend gap risk
input int      FridayFlatHourUTC  = 20;        // UTC hour on Friday to close/disarm if FridayFlatEnabled
input bool     EquityCurveLogging = true;      // Append balance/equity telemetry to Files\Common\MAARS\equity_curve.csv
input bool     SignalAuditLogging = true;      // Append scored-bar diagnostics to Files\Common\MAARS\signals.csv
input bool     DynamicCorrelationBlock = true; // Add rolling price-correlation block on top of static pair map
input double   CorrelationBlockThreshold = 0.80; // Absolute rolling correlation threshold for dynamic block
input int      CorrelationLookbackBars = 50;   // M5 closes used for dynamic correlation
input bool     TimeDecaySizingEnabled = true;  // Reduce RISK% lot multiplier late in active sessions

input group "=== AUTO-ENTRY BEHAVIOUR ==="
input int      MaxConcurrentTrades   = 1;      // Max open positions before auto-entry pauses (was hard-locked to 1)
input int      CooldownBars          = 0;      // Bars to wait after a close before re-entering (0 = immediate)
input bool     OneEntryPerBar        = true;   // true = at most one auto-entry per M5 bar
input int      MinSecsBetweenEntries = 30;     // Minimum seconds between auto-entries (anti-spam throttle)

input group "=== STOP & TRAIL ==="
input bool     ATRStopEnabled     = true;      // true = ATR-based stop; false = fixed pip stop
input double   InitialStopATRMult = 1.0;       // Stop = ATR ?? this multiplier (ATR mode)
input double   InitialStopPips    = 2.0;       // Stop distance in pips (fixed mode only)
input double   BETriggerPips      = 3.0;       // Profit in pips that fires the break-even lock
input double   BELockMargin       = 1.0;       // Pips above spread locked in at break-even
input double   TrailPips          = 5.0;       // Trail stop distance behind the running peak (pips)
input double   BrokerStopBuffer   = 2.0;       // Extra buffer pips beyond broker minimum stop distance
input double   MaxStopPips        = 40.0;      // Hard stop ceiling: auto-entry SKIPPED if computed stop exceeds this (0 = no cap)
input double   TrailATRMult       = 0.5;       // Trail distance = TrailATRMult x ATR at entry
input double   TrailMinPips       = 8.0;       // Trail distance floor (pips)
input bool     TrailTightenLive   = true;      // Trail may TIGHTEN as ATR contracts intra-trade (never widens)
input bool     TrailMFEGateEnabled= false;     // Optional: require MFE to reach TrailMFE_R x initial risk before trailing
input double   TrailMFE_R         = 1.5;       // MFE:R required before optional MFE trail gate opens
input bool     TPEnabled          = true;      // Enable a fixed take-profit level
input double   TPPips             = 20.0;      // FIXED take-profit distance (pips) -- used only when TPUseATR=false
input bool     TPUseATR           = true;      // TP scales with ATR (couples to the ATR stop -> constant R:R)
input double   TPATRMult          = 1.2;       // TP = TPATRMult x ATR (1.2 = 2x the 0.6 gold stop mult -> structural 2R)
input double   TPMinPips          = 28.0;      // TP floor: covers commission at the 12p floor stop
input bool     GateBasedExitEnabled = true;   // Exit if entry conditions collapse (score, regime, bias, ATR spike)
input int      GateExitMinBars    = 3;         // Minimum bars held before gate exits are allowed
input double   GateExitScoreDrop  = 20.0;     // Score must drop by this many points to trigger exit
input bool     ExitOnBiasFlip     = true;      // Exit: M15 bias opposes the trade for ExitConfirmBars CLOSED bars
input bool     ExitOnEMALoss      = true;      // Exit: price closes on the wrong side of EMA20 for ExitConfirmBars CLOSED bars
input int      ExitConfirmBars    = 2;         // Consecutive closed-M5-bar confirmations required (hysteresis)
input bool     ExitOnRegimeChange = false;     // LEGACY: exit on ranging/volatile regime or ATR spike (audited: cuts winners)

input group "=== ENTRY GATES ==="
input double   MaxSpreadRatio     = 0.5;       // Gate 1: reject if spread > ATR ?? this ratio
input double   MinATRPips         = 10.0;      // Gate 2: reject if ATR below this pip floor
input double   CandleBreakBufferPips = 1.5;    // Buffer for previous-candle breakouts (pips)
input int      MaxSimultaneous    = 10;        // Gate 9: maximum open positions across all pairs
input int      SamePairMax        = 1;         // Gate 6: maximum concurrent positions on one symbol
input double   SamePairRiskCap    = 0.02;      // Gate 6: maximum cumulative risk on one symbol (fraction)
input bool     EnableCorrelBlock  = true;      // Gate 7: block entry when a correlated pair is already open
input bool     UseMTFBiasGate     = true;      // Gate 5.5: block if entry direction disagrees with M15 bias

input group "=== AMD STRUCTURE ==="
input int      AMDScanCandles     = 30;        // Candles to scan for FVG / AMD structure
input int      AMDAccumCandles    = 12;        // Lookback bars for accumulation range detection
input double   AMDAccumATRMult    = 2.5;       // Accumulation: range must be < ATR ?? this to qualify
input int      AMDManipCandles    = 3;         // Recent bars checked for manipulation fakeout spike
input double   AMDManipMinATRFrac = 0.5;       // Minimum fakeout excursion as fraction of ATR

input group "=== GOLD-SPECIFIC TUNING ==="
input bool     GoldOptimized      = true;      // Master switch: XAUUSD gold-optimized mode
input double   Gold_StopATRMult   = 0.6;       // Stop distance multiplier (replaces InitialStopATRMult for gold)
input double   Gold_BETriggerPips = 3.0;       // Break-even trigger distance in pips (gold)
input double   Gold_TrailPips     = 4.0;       // Trail distance in pips (gold)
input double   Gold_MaxSpreadRatio= 0.7;       // Max spread/ATR ratio allowed for gold entries
input double   Gold_ATRSpikeMult  = 3.0;       // ATR5/median ratio that triggers spike block
input int      Gold_ATRSpikeBars  = 3;         // M5 bars of cooldown after ATR spike detected
input double   Gold_MinScore      = 60.0;      // Minimum score threshold when GoldOptimized

input group "=== PANEL / UI ==="
input bool     ShowPanel          = true;      // Show the on-chart command-center panel
input int      PanelCorner        = 0;         // Sidebar anchor corner (0=top-left, 1=top-right)
input int      SidebarX           = 8;         // Sidebar X offset from corner (pixels)
input int      SidebarY           = 28;        // Sidebar Y offset from corner (pixels)

input group "=== CHART VISUALIZATION ==="
input bool     AutoLoadChartMap   = true;      // Auto-attach the modular Indicators\MAARS_V4 visual suite when this EA loads
input bool     DrawChartSignals   = false;     // Enable legacy EA chart drawing (off when using the modular indicator suite)
input bool     DrawPredictedLevels= true;      // Draw TP/SL lines on entry
input bool     DrawHistoricalStructure = true; // Draw live historical BOS/CHOCH/EQH/EQL and OB/FVG zones
input bool     DrawPredictiveTradeMap = true;  // Draw forward entry/SL/TP1-TP3 projection from current calculations
input int      StructureLookbackBars = 160;    // Closed bars scanned for historical chart structure
input int      StructureExtendBars = 80;       // Bars to extend structure zones/levels into the future
input int      StructureSwingSpan = 2;         // Bars on each side required to confirm a swing point
input double   EqualLevelTolerancePips = 5.0;  // EQH/EQL tolerance in pips; also floored by ATR context
input color    ColorBull          = C'0,255,100';   // Bullish signal colour
input color    ColorBear          = C'255,50,50';   // Bearish signal colour
input color    ColorNeutral       = C'0,200,255';   // Neutral signal colour
input color    ColorTP            = C'0,255,0';     // Take-profit colour
input color    ColorSL            = C'255,0,0';     // Stop-loss colour
input int      DrawBarsForward    = 50;             // Bars to extend predictive lines

input group "=== CHART STYLE ==="
input int      LabelFontSize      = 14;             // Font size for chart labels
input int      LineWidth          = 2;              // Default width of chart lines
input bool     UseBoldFont        = true;           // Use bold chart label text
input color    BgBull             = C'0,40,20';     // Background for bullish labels
input color    BgBear             = C'40,0,20';     // Background for bearish labels

// Multi-provider AI council (keys, models & control toggle live in this file).
// Declared after the input groups above so its own inputs append at the end.
#include "MAARS_AI_Council.mqh"

//+------------------------------------------------------------------+
//| STRUCTS                                                          |
//+------------------------------------------------------------------+

struct TrailState {
   ulong    ticket;
   string   symbol;
   int      direction;    // 1=BUY, -1=SELL
   double   entryAsk;     // ask at entry (BUY fill price)
   double   entryBid;     // bid at entry (SELL fill price)
   double   spreadPips;   // spread at entry in pips
   double   beTrigPips;   // be trigger in pips (copy of BETriggerPips)
   double   trailPips;    // trail distance in pips (copy of TrailPips)
   double   initialRiskPips; // absolute initial SL distance from entry
   double   peakPrice;    // highest bid (BUY) / lowest ask (SELL) seen
   double   mfePrice;     // LEDGER-ONLY tick MFE extreme (never drives the trail)
   double   maePrice;     // LEDGER-ONLY tick MAE extreme (never drives the trail)
   double   lastSentSL;   // last SL value transmitted to broker
   double   entryScore;   // composite score at time of entry
   int      exBiasN;      // consecutive closed bars with M15 bias opposing the trade
   int      exEmaN;       // consecutive closed bars with price on the wrong side of EMA20
   bool     trailManual;  // true = user typed a trail value in the panel; auto-ratchet keeps hands off
   bool     beTriggered;  // has BE-lock fired?
   double   pip;          // pip size for this symbol
   int      barsHeld;     // M5 bars elapsed since entry (minimum hold gate)
   datetime entryBarTime; // open time of the M5 bar at entry
};

struct RegimeResult {
   string type;       // trending_up | trending_down | breakout | volatile | ranging
   string momentum;   // strong | weak | neutral
   double strength;   // 0.0 - 1.0
   double volRatio;   // current ATR / avg ATR
};

struct AMDResult {
   bool   manipulationDetected;
   string distributionDir;   // "BUY" | "SELL" | ""
   bool   hasInversedFVG;
   bool   isAccumulation;
};

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+

CTrade        gTrade;
CPositionInfo gPos;

#define MAX_TRAILS 100
TrailState gTrails[MAX_TRAILS];
int        gTrailCount = 0;

double   gDayStartBalance   = 0;
double   gDayPeakEquity     = 0;
datetime gLastDayReset      = 0;
datetime gLastTrailBarTime  = 0;
datetime gLastEntryBarTime  = 0;  // one entry per M5 bar
datetime gLastEntryTime     = 0;  // wall-clock time of last auto-entry (throttle)
int      gCooldownBarsLeft  = 0;  // bars left in post-trade cooldown
datetime gLastCooldownBar   = 0;  // last bar seen by cooldown countdown
int      gLastDayKey        = 0;  // UTC yyyymmdd for daily risk reset
datetime gLastDrawTime      = 0;  // last bar time used for chart drawings
bool     gDrawNewBar        = false;
double   gDrawEntry         = 0.0;
double   gDrawSL            = 0.0;
double   gDrawTP            = 0.0;
int      gDrawDir           = 0;
datetime gLastPredictionBarTime = 0; // prediction map is anchored to SignalTF bars
int      gLastPredictionDir     = 0;
double   gLastPredictionEntry   = 0.0;
double   gLastPredictionSL      = 0.0;
double   gLastPredictionTP      = 0.0;
double   gCRT_High          = 0.0;
double   gCRT_Low           = 0.0;
double   gCRT_Mid           = 0.0;
double   gCRT_Open          = 0.0;
double   gCRT_Close         = 0.0;
datetime gCRT_Time          = 0;
datetime gCRT_EndTime       = 0;
double   gCRT_LiveOpen      = 0.0;
double   gCRT_LiveHigh      = 0.0;
double   gCRT_LiveLow       = 0.0;
double   gCRT_LiveClose     = 0.0;
datetime gCRT_LiveTime      = 0;
datetime gCRT_LiveEndTime   = 0;
bool     gCRT_Valid         = false;

#define DRAW_PREFIX "MAARS_"
#define CHARTMAP_MODULE_COUNT 18

int  gChartMapHandles[CHARTMAP_MODULE_COUNT];
bool gChartMapAddedByEA[CHARTMAP_MODULE_COUNT];
bool gChartMapEnabled[CHARTMAP_MODULE_COUNT];
bool gChartMapExtra[CHARTMAP_MODULE_COUNT];
int  gChartMapScan[CHARTMAP_MODULE_COUNT];
int  gChartMapExtend[CHARTMAP_MODULE_COUNT];
int  gChartMapMax[CHARTMAP_MODULE_COUNT];
int  gChartMapSelected = 0;
bool gChartMapDefaultsReady = false;

struct ClosedTradeInfo {
   ulong  ticket;
   int    direction;
   double entryPx;
   double peakPx;
   double mfePx;        // ledger tick MFE extreme
   double maePx;        // ledger tick MAE extreme
   double spreadPips;   // spread at entry
   int    barsHeld;     // M5 bars held at close
   double entryScore;   // composite score at entry
};
#define MAX_CLOSED_CACHE 32
ClosedTradeInfo gClosedCache[MAX_CLOSED_CACHE];
int             gClosedHead = 0;

// ---- Panel / armed state ----
bool   gArmed       = false;   // DISARMED on startup (safety default)
double gPanelLot    = 0.01;    // lot size shown in manual lot selector
bool   gPanelRisk   = false;   // false = fixed lot, true = % risk sizing
// Signal cache ??? refreshed in OnTick before armed gate
double gCSc  = 0;   double gCEMA = 0;   double gCATR = 0;
string gCAMD = "--"; string gCSes = "--"; string gCDirS = "--";
double gCSMCBonus = 0;
string gCSMCPatterns = "";
double gCAdaptiveThreshold = 60.0;
string gCCandlePattern = "NONE";
string gCChartPattern  = "NONE";
string gCPatternBar    = "--";
string gCSetupReason   = "";
// EMA 50/200 pullback scalping confluence
double gEMA50    = 0.0;
double gEMA200   = 0.0;
double gEMA50Prev = 0.0;
double gEMA200Prev = 0.0;
bool   gEMA50Above200 = false;
bool   gPriceAboveEMA50 = false;
bool   gPriceAboveEMA200 = false;
string gEMATrend = "neutral";
string gEMAScalpSetup = "none";
// Live stats ??? accumulated in OnTradeTransaction
int    gSTot = 0;  int    gSWin = 0;   int    gSLos = 0;
double gSWPips = 0; double gSLPips = 0; double gSTodPL = 0;
// Unified panel ??? position, drag, section state
int    gPanelX         = 20;
int    gPanelY         = 30;
bool   gPanelHidden    = false;
bool   gPanelCollapsed = false;
bool   gSecAnalytics   = true;
bool   gSecControls    = true;
bool   gSecAI          = false;   // collapsed by default to save space
bool   gDragging       = false;
int    gDragOffX       = 0;
int    gDragOffY       = 0;
int    gPW             = 344;   // runtime panel width  (resizable 296..560)
int    gPH             = 484;   // runtime panel height (resizable 200..720)
// ?????? DASHBOARD (all-in-one) mode ??????
bool   gDashMode = false;       // false = tabbed panel, true = 6-module dashboard
#define DASH_W  980             // dashboard canvas width
#define DASH_H  860             // dashboard canvas height
int    gTabPW = 344, gTabPH = 484;   // remembers your tabbed size while in dash
bool   gResizing       = false; // dragging the bottom-right resize grip
int    gRzStartX       = 0;     // mouse X at resize start
int    gRzStartY       = 0;     // mouse Y at resize start
int    gRzStartW       = 0;     // panel width at resize start
int    gRzStartH       = 0;     // panel height at resize start
string gAIComment      = "Awaiting analysis...";
// Live-editable trade params (shadow the input vars ??? can be set from panel at runtime)
bool   gTPEnabled       = false;
double gTPPips          = 20.0;
double gTrailPips       = 2.0;
double gBETriggerPips   = 5.0;
double gBELockMargin    = 2.0;
double gInitialStopPips = 2.0;
double gScoreThreshold  = 60.0;
string gConvictionLevel = "normal";
int    gMagicNumber     = 20250101;
ENUM_TIMEFRAMES gSignalTF = PERIOD_M5;
bool   gUseCRTLogic     = true;
ENUM_TIMEFRAMES gCRT_Timeframe = PERIOD_H4;
int    gCRT_StartHourUTC = 9;
double gCRT_SweepBuffer = 1.0;
color  gCRT_ColorHigh   = C'255,200,100';
color  gCRT_ColorLow    = C'100,200,255';
color  gCRT_ColorMid    = C'150,150,150';
bool   gDrawCRTLevels   = true;
int    gCRT_LineWidth   = 2;
double gBaseRiskPct     = 0.005;
double gMaxRiskPct      = 0.015;
double gMinLot          = 0.01;
double gMaxLot          = 0.05;
double gFixedLot        = 0.02;
double gDailyLossLimit  = -0.05;
bool   gCloseOnRiskHalt = true;
bool   gUseTrailingDrawdown = true;
double gTrailingDrawdownLimit = -0.05;
int    gMaxConsecutiveLosses = 3;
bool   gNewsFilterEnabled = false;
int    gNewsMinutesBefore = 30;
int    gNewsMinutesAfter = 30;
double gMaxEntrySlippageWarnPips = 5.0;
bool   gWeekendEntryBlock = true;
bool   gFridayFlatEnabled = false;
int    gFridayFlatHourUTC = 20;
bool   gEquityCurveLogging = true;
bool   gSignalAuditLogging = true;
bool   gDynamicCorrelationBlock = true;
double gCorrelationBlockThreshold = 0.80;
int    gCorrelationLookbackBars = 50;
bool   gTimeDecaySizingEnabled = true;
int    gMaxConcurrentTrades = 1;
int    gCooldownBars    = 0;
bool   gOneEntryPerBar  = true;
int    gMinSecsBetweenEntries = 30;
bool   gATRStopEnabled  = true;
double gInitialStopATRMult = 1.0;
double gBrokerStopBuffer = 2.0;
double gMaxStopPips     = 40.0;
double gTrailATRMult    = 0.5;
double gTrailMinPips    = 8.0;
bool   gTrailTightenLive = true;
bool   gTrailMFEGateEnabled = false;
double gTrailMFE_R      = 1.5;
bool   gTPUseATR        = true;
double gTPATRMult       = 1.2;
double gTPMinPips       = 28.0;
bool   gGateBasedExitEnabled = true;
int    gGateExitMinBars = 3;
double gGateExitScoreDrop = 20.0;
bool   gExitOnBiasFlip  = true;
bool   gExitOnEMALoss   = true;
int    gExitConfirmBars = 2;
bool   gExitOnRegimeChange = false;
double gMaxSpreadRatio  = 0.5;
double gMinATRPips      = 10.0;
double gCandleBreakBufferPips = 1.5;
int    gMaxSimultaneous = 10;
int    gSamePairMax     = 1;
double gSamePairRiskCap = 0.02;
bool   gEnableCorrelBlock = true;
bool   gUseMTFBiasGate  = true;
int    gAMDScanCandles  = 30;
int    gAMDAccumCandles = 12;
double gAMDAccumATRMult = 2.5;
int    gAMDManipCandles = 3;
double gAMDManipMinATRFrac = 0.5;
bool   gGoldOptimized   = true;
double gGold_StopATRMult = 0.6;
double gGold_BETriggerPips = 3.0;
double gGold_TrailPips  = 4.0;
double gGold_MaxSpreadRatio = 0.7;
double gGold_ATRSpikeMult = 3.0;
int    gGold_ATRSpikeBars = 3;
double gGold_MinScore   = 60.0;
int    gParamPage       = 0;
double gAutoMaxLotCap   = 0.0;   // runtime-only broker/symbol cap; never persisted to params
int    gConsecLosses    = 0;
bool   gRiskHaltActive  = false;
string gRiskHaltReason  = "";
double gAvgSlippagePips = 0.0;
int    gSlippageCount   = 0;
double gMaxSlippageRecorded = 0.0;

void RuntimeParamsInit(){
   gScoreThreshold=ScoreThreshold; gConvictionLevel=ConvictionLevel; gMagicNumber=MagicNumber; gSignalTF=SignalTF;
   gUseCRTLogic=UseCRTLogic; gCRT_Timeframe=CRT_Timeframe; gCRT_StartHourUTC=CRT_StartHourUTC; gCRT_SweepBuffer=CRT_SweepBuffer;
   gCRT_ColorHigh=CRT_ColorHigh; gCRT_ColorLow=CRT_ColorLow; gCRT_ColorMid=CRT_ColorMid; gDrawCRTLevels=DrawCRTLevels; gCRT_LineWidth=CRT_LineWidth;
   gBaseRiskPct=BaseRiskPct; gMaxRiskPct=MaxRiskPct; gMinLot=MinLot; gMaxLot=MaxLot; gFixedLot=FixedLot; gDailyLossLimit=DailyLossLimit;
   gCloseOnRiskHalt=CloseOnRiskHalt; gUseTrailingDrawdown=UseTrailingDrawdown; gTrailingDrawdownLimit=TrailingDrawdownLimit;
   gMaxConsecutiveLosses=MaxConsecutiveLosses; gNewsFilterEnabled=NewsFilterEnabled; gNewsMinutesBefore=NewsMinutesBefore; gNewsMinutesAfter=NewsMinutesAfter;
   gMaxEntrySlippageWarnPips=MaxEntrySlippageWarnPips; gWeekendEntryBlock=WeekendEntryBlock; gFridayFlatEnabled=FridayFlatEnabled; gFridayFlatHourUTC=FridayFlatHourUTC;
   gEquityCurveLogging=EquityCurveLogging; gSignalAuditLogging=SignalAuditLogging; gDynamicCorrelationBlock=DynamicCorrelationBlock;
   gCorrelationBlockThreshold=CorrelationBlockThreshold; gCorrelationLookbackBars=CorrelationLookbackBars; gTimeDecaySizingEnabled=TimeDecaySizingEnabled;
   gMaxConcurrentTrades=MaxConcurrentTrades; gCooldownBars=CooldownBars; gOneEntryPerBar=OneEntryPerBar; gMinSecsBetweenEntries=MinSecsBetweenEntries;
   gATRStopEnabled=ATRStopEnabled; gInitialStopATRMult=InitialStopATRMult; gInitialStopPips=InitialStopPips; gBETriggerPips=BETriggerPips; gBELockMargin=BELockMargin;
   gTrailPips=TrailPips; gBrokerStopBuffer=BrokerStopBuffer; gMaxStopPips=MaxStopPips; gTrailATRMult=TrailATRMult; gTrailMinPips=TrailMinPips; gTrailTightenLive=TrailTightenLive;
   gTrailMFEGateEnabled=TrailMFEGateEnabled; gTrailMFE_R=TrailMFE_R;
   gTPEnabled=TPEnabled; gTPPips=TPPips; gTPUseATR=TPUseATR; gTPATRMult=TPATRMult; gTPMinPips=TPMinPips;
   gGateBasedExitEnabled=GateBasedExitEnabled; gGateExitMinBars=GateExitMinBars; gGateExitScoreDrop=GateExitScoreDrop; gExitOnBiasFlip=ExitOnBiasFlip; gExitOnEMALoss=ExitOnEMALoss;
   gExitConfirmBars=ExitConfirmBars; gExitOnRegimeChange=ExitOnRegimeChange;
   gMaxSpreadRatio=MaxSpreadRatio; gMinATRPips=MinATRPips; gCandleBreakBufferPips=CandleBreakBufferPips; gMaxSimultaneous=MaxSimultaneous; gSamePairMax=SamePairMax; gSamePairRiskCap=SamePairRiskCap;
   gEnableCorrelBlock=EnableCorrelBlock; gUseMTFBiasGate=UseMTFBiasGate;
   gAMDScanCandles=AMDScanCandles; gAMDAccumCandles=AMDAccumCandles; gAMDAccumATRMult=AMDAccumATRMult; gAMDManipCandles=AMDManipCandles; gAMDManipMinATRFrac=AMDManipMinATRFrac;
   gGoldOptimized=GoldOptimized; gGold_StopATRMult=Gold_StopATRMult; gGold_BETriggerPips=Gold_BETriggerPips; gGold_TrailPips=Gold_TrailPips;
   gGold_MaxSpreadRatio=Gold_MaxSpreadRatio; gGold_ATRSpikeMult=Gold_ATRSpikeMult; gGold_ATRSpikeBars=Gold_ATRSpikeBars; gGold_MinScore=Gold_MinScore;
}

//+------------------------------------------------------------------+
//| RUNTIME-PARAM ALIASES                                            |
//| IMPORTANT — ORDERING RULE:                                       |
//| RuntimeParamsInit() (above) copies the REAL input variables into  |
//| the g* runtime globals.  The #defines below redirect EVERY        |
//| subsequent reference to the runtime global, so ParamSet() in      |
//| MAARS_V4_Params.mqh mutates the live value at runtime.           |
//| DO NOT move the #define block above RuntimeParamsInit() — it     |
//| would turn the copy into a self-assignment (gXxx = gXxx).        |
//| DO NOT reorder the #include statements that follow this block.   |
//+------------------------------------------------------------------+
#define ScoreThreshold gScoreThreshold
#define ConvictionLevel gConvictionLevel
#define MagicNumber gMagicNumber
#define SignalTF gSignalTF
#define UseCRTLogic gUseCRTLogic
#define CRT_Timeframe gCRT_Timeframe
#define CRT_StartHourUTC gCRT_StartHourUTC
#define CRT_SweepBuffer gCRT_SweepBuffer
#define CRT_ColorHigh gCRT_ColorHigh
#define CRT_ColorLow gCRT_ColorLow
#define CRT_ColorMid gCRT_ColorMid
#define DrawCRTLevels gDrawCRTLevels
#define CRT_LineWidth gCRT_LineWidth
#define BaseRiskPct gBaseRiskPct
#define MaxRiskPct gMaxRiskPct
#define MinLot gMinLot
#define MaxLot gMaxLot
#define FixedLot gFixedLot
#define DailyLossLimit gDailyLossLimit
#define CloseOnRiskHalt gCloseOnRiskHalt
#define UseTrailingDrawdown gUseTrailingDrawdown
#define TrailingDrawdownLimit gTrailingDrawdownLimit
#define MaxConsecutiveLosses gMaxConsecutiveLosses
#define NewsFilterEnabled gNewsFilterEnabled
#define NewsMinutesBefore gNewsMinutesBefore
#define NewsMinutesAfter gNewsMinutesAfter
#define MaxEntrySlippageWarnPips gMaxEntrySlippageWarnPips
#define WeekendEntryBlock gWeekendEntryBlock
#define FridayFlatEnabled gFridayFlatEnabled
#define FridayFlatHourUTC gFridayFlatHourUTC
#define EquityCurveLogging gEquityCurveLogging
#define SignalAuditLogging gSignalAuditLogging
#define DynamicCorrelationBlock gDynamicCorrelationBlock
#define CorrelationBlockThreshold gCorrelationBlockThreshold
#define CorrelationLookbackBars gCorrelationLookbackBars
#define TimeDecaySizingEnabled gTimeDecaySizingEnabled
#define MaxConcurrentTrades gMaxConcurrentTrades
#define CooldownBars gCooldownBars
#define OneEntryPerBar gOneEntryPerBar
#define MinSecsBetweenEntries gMinSecsBetweenEntries
#define ATRStopEnabled gATRStopEnabled
#define InitialStopATRMult gInitialStopATRMult
#define InitialStopPips gInitialStopPips
#define BETriggerPips gBETriggerPips
#define BELockMargin gBELockMargin
#define TrailPips gTrailPips
#define BrokerStopBuffer gBrokerStopBuffer
#define MaxStopPips gMaxStopPips
#define TrailATRMult gTrailATRMult
#define TrailMinPips gTrailMinPips
#define TrailTightenLive gTrailTightenLive
#define TrailMFEGateEnabled gTrailMFEGateEnabled
#define TrailMFE_R gTrailMFE_R
#define TPEnabled gTPEnabled
#define TPPips gTPPips
#define TPUseATR gTPUseATR
#define TPATRMult gTPATRMult
#define TPMinPips gTPMinPips
#define GateBasedExitEnabled gGateBasedExitEnabled
#define GateExitMinBars gGateExitMinBars
#define GateExitScoreDrop gGateExitScoreDrop
#define ExitOnBiasFlip gExitOnBiasFlip
#define ExitOnEMALoss gExitOnEMALoss
#define ExitConfirmBars gExitConfirmBars
#define ExitOnRegimeChange gExitOnRegimeChange
#define MaxSpreadRatio gMaxSpreadRatio
#define MinATRPips gMinATRPips
#define CandleBreakBufferPips gCandleBreakBufferPips
#define MaxSimultaneous gMaxSimultaneous
#define SamePairMax gSamePairMax
#define SamePairRiskCap gSamePairRiskCap
#define EnableCorrelBlock gEnableCorrelBlock
#define UseMTFBiasGate gUseMTFBiasGate
#define AMDScanCandles gAMDScanCandles
#define AMDAccumCandles gAMDAccumCandles
#define AMDAccumATRMult gAMDAccumATRMult
#define AMDManipCandles gAMDManipCandles
#define AMDManipMinATRFrac gAMDManipMinATRFrac
#define GoldOptimized gGoldOptimized
#define Gold_StopATRMult gGold_StopATRMult
#define Gold_BETriggerPips gGold_BETriggerPips
#define Gold_TrailPips gGold_TrailPips
#define Gold_MaxSpreadRatio gGold_MaxSpreadRatio
#define Gold_ATRSpikeMult gGold_ATRSpikeMult
#define Gold_ATRSpikeBars gGold_ATRSpikeBars
#define Gold_MinScore gGold_MinScore
// Tabbed panel + gate/AMD/bias display state
int    gPanelTab     = 3;      // active tab: 0=SIGNAL 1=ACCT 2=GATES 3=TRADE 4=AI 5=BIAS
bool   gGate[10];              // gates in pipeline order: 1-5, 5.5, 6-9
int    gGatesPass    = 0;
bool   gAMDManip     = false;
string gAMDDistDir   = "";
bool   gAMDInvFVG    = false;
bool   gAMDAccum     = false;
int    gBias[6];               // MTF bias -1=BEAR 0=NEUT +1=BULL [M1,M5,M15,H1,H4,D1]
int    gBiasEMA[6];            // per-TF price vs EMA20: +1 above / -1 below
double gScoreATR     = 0;
double gScoreRegime  = 0;
double gScoreSpread  = 0;
double gScoreSession = 0;
double gScoreMomentum= 0;
// Rich SIGNAL-tab indicator cache (engine already computes these each tick)
string gCRegime      = "--";   // reg.type
string gCMomentum    = "--";   // reg.momentum
double gCStrength    = 0;      // reg.strength 0-1
double gCVolRatio    = 1.0;    // reg.volRatio
double gCRSI         = 50.0;   // RSI14
string gCZone        = "--";   // RSI zone
string gCBBBreak     = "none"; // Bollinger break dir
bool   gCVolSpike    = false;  // volume spike
string gCEMASlope    = "flat"; // EMA20 3-bar slope dir
double gCSessQual    = 0;      // GetSessionQuality(session)
string gCConv        = "normal"; // ConvictionLevel
string gGateVal[10];           // per-gate right-aligned value/comparison strings
bool   gCooldownReady = true;  // status snapshot for GATES banner
// Gold-mode runtime state
bool   gGoldParamsApplied = false;
double gATR5History[20];
int    gATR5HistIdx       = 0;
bool   gATRSpikeActive    = false;
int    gATRSpikeBarsLeft  = 0;
bool   gGoldOverrideActive = false;
double gGoldPrevBETriggerPips = 0.0;
double gGoldPrevTrailPips = 0.0;
string gCSesDN            = "--"; // session display name for panel
// Engine liveness ??? set by OnTick; "" = signal engine computed this pass
string   gEngineHalt   = "AWAITING FIRST TICK";
datetime gEngineLastOK = 0;   // 0 = engine has never completed a pass
// Entry trace ??? last reason auto-entry was blocked AFTER the entry gates ("" = none)
string   gLastBlock    = "";
datetime gLastBlockBar = 0;
string   gLastBlockPrn = "";
void EntryBlocked(const string why, const bool prn=true){
   gLastBlock = why;
   if(!prn) return;
   datetime _b = iTime(_Symbol, SignalTF, 0);
   if(_b != gLastBlockBar || why != gLastBlockPrn){   // once per bar per reason
      gLastBlockBar = _b; gLastBlockPrn = why;
      Print("ENTRY TRACE | blocked: ", why);
   }
}

//+------------------------------------------------------------------+
//| SYMBOL HELPERS (Spec ??1)                                        |
//+------------------------------------------------------------------+

bool SymbolHas(const string s, const string token) {
   string u = s;
   string t = token;
   StringToUpper(u);
   StringToUpper(t);
   return (StringFind(u, t) >= 0);
}

bool IsCryptoSymbol(const string s) {
   string u = s;
   StringToUpper(u);
   return (StringFind(u, "BTC") >= 0 ||
           StringFind(u, "ETH") >= 0 ||
           StringFind(u, "LTC") >= 0 ||
           StringFind(u, "XRP") >= 0 ||
           StringFind(u, "BCH") >= 0 ||
           StringFind(u, "ADA") >= 0 ||
           StringFind(u, "DOGE") >= 0 ||
           StringFind(u, "SOL") >= 0 ||
           StringFind(u, "CRYPTO") >= 0);
}

bool IsIndexSymbol(const string s) {
   string u = s;
   StringToUpper(u);
   return (StringFind(u, "NAS") >= 0 ||
           StringFind(u, "US30") >= 0 ||
           StringFind(u, "DJ30") >= 0 ||
           StringFind(u, "SPX") >= 0 ||
           StringFind(u, "US500") >= 0 ||
           StringFind(u, "GER40") >= 0 ||
           StringFind(u, "DAX") >= 0 ||
           StringFind(u, "UK100") >= 0 ||
           StringFind(u, "JP225") >= 0 ||
           StringFind(u, "HK50") >= 0);
}

bool IsOilSymbol(const string s) {
   string u = s;
   StringToUpper(u);
   return (StringFind(u, "USOIL") >= 0 ||
           StringFind(u, "UKOIL") >= 0 ||
           StringFind(u, "WTI") >= 0 ||
           StringFind(u, "BRENT") >= 0 ||
           StringFind(u, "XTI") >= 0 ||
           StringFind(u, "XBR") >= 0);
}

double BrokerPointPipSize(const string s) {
   double point = SymbolInfoDouble(s, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(s, SYMBOL_DIGITS);
   if(point <= 0.0) return 0.0001;
   if(digits == 3 || digits == 5) return point * 10.0; // fractional-pip FX quotes
   return point;
}

double GetPipSize(const string s) {
   string u = s;
   StringToUpper(u);
   if(StringFind(u, "XAU") >= 0 || StringFind(u, "XAG") >= 0) return 0.01;
   if(StringFind(u, "JPY") >= 0) return 0.01;
   if(IsCryptoSymbol(u) || IsIndexSymbol(u)) return 1.0;
   if(IsOilSymbol(u)) return 0.01;
   return BrokerPointPipSize(s);
}

bool IsGoldSymbol(const string s) {
   string u = s;
   StringToUpper(u);
   return (StringFind(u, "XAU") >= 0 || StringFind(u, "GOLD") >= 0);
}

bool UseGoldMode(const string s) {
   return (GoldOptimized && IsGoldSymbol(s));
}

double GetNormalSpread(const string s) {
   string u = s;
   StringToUpper(u);
   if(StringFind(u, "XAU") >= 0 || StringFind(u, "GOLD") >= 0) return 20.0;
   if(StringFind(u, "EURUSD") >= 0) return 0.3;
   if(StringFind(u, "GBPUSD") >= 0) return 0.5;
   if(StringFind(u, "USDJPY") >= 0) return 0.4;
   if(StringFind(u, "GBPJPY") >= 0) return 1.2;
   if(StringFind(u, "AUDUSD") >= 0) return 0.5;
   if(StringFind(u, "EURJPY") >= 0) return 0.8;
   if(StringFind(u, "XAG")    >= 0) return 2.5;
   if(StringFind(u, "BTC")    >= 0) return 30.0;
   if(IsCryptoSymbol(u)) return 5.0;
   if(StringFind(u, "NAS100") >= 0 || StringFind(u, "NAS") >= 0) return 1.5;
   if(IsIndexSymbol(u)) return 2.0;
   if(IsOilSymbol(u)) return 3.0;

   double pip = GetPipSize(s);
   double ask = SymbolInfoDouble(s, SYMBOL_ASK);
   double bid = SymbolInfoDouble(s, SYMBOL_BID);
   if(pip > 0.0 && ask > bid)
      return MathMax((ask - bid) / pip, 1.0);
   return 1.0;
}

double GetPipValueFallback(const string s) {
   string u = s;
   StringToUpper(u);
   if(StringFind(u, "XAU") >= 0 || StringFind(u, "GOLD") >= 0) return 1.0;
   if(StringFind(u, "XAG") >= 0) return 5.0;
   if(StringFind(u, "JPY") >= 0) return 9.0;
   if(IsCryptoSymbol(u) || IsIndexSymbol(u) || IsOilSymbol(u)) return 1.0;
   return 10.0;
}

// Broker-accurate pip value per 1.0 lot in account currency (Spec ??9.1)
double GetPipValue(const string s) {
   double pip = GetPipSize(s);
   double px  = SymbolInfoDouble(s, SYMBOL_BID);
   if(px <= 0) px = SymbolInfoDouble(s, SYMBOL_ASK);
   if(px > 0 && pip > 0) {
      int digs = (int)SymbolInfoInteger(s, SYMBOL_DIGITS);
      double profit = 0.0;
      double closePx = NormalizeDouble(px + pip, digs);
      if(OrderCalcProfit(ORDER_TYPE_BUY, s, 1.0, px, closePx, profit) && profit != 0.0)
         return MathAbs(profit);
   }
   double tickVal  = SymbolInfoDouble(s, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(s, SYMBOL_TRADE_TICK_SIZE);
   if(tickVal > 0 && tickSize > 0 && pip > 0)
      return tickVal * (pip / tickSize);
   return GetPipValueFallback(s);
}

int VolumeDigitsFromStep(double step) {
   for(int d = 0; d <= 8; d++) {
      if(MathAbs(NormalizeDouble(step, d) - step) < 0.000000001) return d;
   }
   return 2;
}

double NormalizeVolumeDown(const string symbol, double lot, const bool applyUserMax=true) {
   double vmin  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(vmin <= 0)  vmin  = 0.01;
   if(vmax <= 0)  vmax  = 100.0;
   if(vstep <= 0) vstep = 0.01;

   double floorLot = MathMax(vmin, MinLot);
   double capLot   = vmax;
   if(applyUserMax) {
      if(MaxLot > 0) capLot = MathMin(capLot, MaxLot);
      if(gAutoMaxLotCap > 0) capLot = MathMin(capLot, gAutoMaxLotCap);
   }
   if(capLot < floorLot) return 0.0;
   if(lot > capLot) lot = capLot;
   lot = MathFloor((lot + 0.000000001) / vstep) * vstep;
   if(lot < floorLot) return 0.0;
   return NormalizeDouble(lot, VolumeDigitsFromStep(vstep));
}

double StopFloorPips(const string symbol, const double pip, const double spreadPips) {
   long   stopsLevel = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double pointSize  = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double brokerMin  = (pip > 0 && pointSize > 0) ? (stopsLevel * pointSize) / pip : 0.0;
   return MathMax(spreadPips + 1.0, brokerMin + spreadPips + BrokerStopBuffer);
}

double BrokerModifyFloorPips(const string symbol, const double pip) {
   long stopsLevel  = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freezeLevel = SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double pointSize = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double brokerMin = (pip > 0.0 && pointSize > 0.0)
                      ? ((double)MathMax(stopsLevel, freezeLevel) * pointSize) / pip
                      : 0.0;
   return brokerMin + BrokerStopBuffer;
}

void AutoCalibrateSymbolLimits(){
   static string lastSymbol = "";
   if(lastSymbol == _Symbol) return;
   lastSymbol = _Symbol;

   Print("AUTO-CALIBRATING for ", _Symbol);
   int h = iATR(_Symbol, SignalTF, 14);
   if(h == INVALID_HANDLE) return;
   double atrBuf[];
   ArraySetAsSeries(atrBuf,true);
   if(CopyBuffer(h, 0, 1, 1, atrBuf) > 0 && atrBuf[0] > 0.0) {
      double cap = (atrBuf[0] > 0.5) ? 0.02 : 0.05;
      if(MaxLot > cap) {
         PrintFormat("AUTO-CALIBRATION: runtime MaxLot cap %.2f applied under user MaxLot %.2f based on ATR %.5f", cap, MaxLot, atrBuf[0]);
         gAutoMaxLotCap = cap;
         double nl = NormalizeVolumeDown(_Symbol, gPanelLot, true);
         if(nl > 0.0) gPanelLot = nl;
      } else {
         gAutoMaxLotCap = 0.0;
      }
   }
   IndicatorRelease(h);
}

int DateKeyUTC(const datetime t) {
   MqlDateTime d;
   TimeToStruct(t, d);
   return d.year * 10000 + d.mon * 100 + d.day;
}

void ResetDailyPanelStats() {
   gSTot = 0; gSWin = 0; gSLos = 0;
   gSWPips = 0; gSLPips = 0; gSTodPL = 0;
}

ulong FindPositionTicket(const string symbol, const int dir) {
   ulong bestTicket = 0;
   long  bestTime   = -1;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Symbol() != symbol || gPos.Magic() != MagicNumber) continue;
      int pdir = (gPos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      if(pdir != dir) continue;
      long ptime = (long)PositionGetInteger(POSITION_TIME_MSC);
      if(ptime > bestTime) {
         bestTime = ptime;
         bestTicket = gPos.Ticket();
      }
   }
   return bestTicket;
}

ulong FindPositionTicketByIdentifier(const long identifier) {
   if(identifier <= 0) return 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Magic() != MagicNumber) continue;
      long posId = (long)PositionGetInteger(POSITION_IDENTIFIER);
      if(posId == identifier || (long)gPos.Ticket() == identifier)
         return gPos.Ticket();
   }
   return 0;
}

ulong ResolveFilledPositionTicket(const string symbol, const int dir,
                                  const int attempts=6) {
   int tries = MathMax(1, attempts);
   for(int attempt=0; attempt<tries; attempt++) {
      ulong ticket = FindPositionTicket(symbol, dir);
      if(ticket > 0) return ticket;

      ulong deal = gTrade.ResultDeal();
      if(deal > 0 && HistoryDealSelect(deal)) {
         long posId = HistoryDealGetInteger(deal, DEAL_POSITION_ID);
         ticket = FindPositionTicketByIdentifier(posId);
         if(ticket > 0) return ticket;
      }

      ulong order = gTrade.ResultOrder();
      if(order > 0 && gPos.SelectByTicket(order)) {
         int posDir = (gPos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
         if(gPos.Symbol() == symbol && gPos.Magic() == MagicNumber && posDir == dir)
            return order;
      }

      if(attempt < tries - 1)
         Sleep(50);
   }
   return 0;
}

bool TradingAllowedForDirection(const string symbol, const int direction,
                                string &why) {
   why = "";
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) {
      why = "terminal auto-trading disabled";
      return false;
   }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) {
      why = "EA trading permission disabled";
      return false;
   }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)) {
      why = "account trading disabled";
      return false;
   }

   long mode = SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);
   if(mode == SYMBOL_TRADE_MODE_DISABLED) {
      why = "symbol trading disabled";
      return false;
   }
   if(mode == SYMBOL_TRADE_MODE_CLOSEONLY) {
      why = "symbol close-only";
      return false;
   }
   if(direction == 1 && mode == SYMBOL_TRADE_MODE_SHORTONLY) {
      why = "symbol short-only";
      return false;
   }
   if(direction == -1 && mode == SYMBOL_TRADE_MODE_LONGONLY) {
      why = "symbol long-only";
      return false;
   }
   return true;
}

// ComputeTPPips -- one source of truth for take-profit distance.
// Fixed mode: gTPPips (panel-editable). ATR mode: TPATRMult x ATR, floored at
// TPMinPips AND stop+14p so net win > net loss always survives the 7-pip
// round-turn commission. Returns 0 = TP disabled.
double ComputeTPPips(const double atrP, const double stopP,
                     const string regime = "", const string momentum = "") {
   if(!gTPEnabled) return 0.0;
   if(!TPUseATR)   return gTPPips;
   double tpMult = (regime == "") ? TPATRMult : GetRegimeTPMult(regime, momentum);
   if(tpMult <= 0.0) return 0.0;
   double tp = tpMult * MathMax(atrP, 0.0);
   if(tp < TPMinPips)      tp = TPMinPips;
   if(tp < stopP + 14.0)   tp = stopP + 14.0;   // commission-aware net-R:R guard
   return tp;
}

void CalculateProjectedDaily() {
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskPct = BaseRiskPct * 100.0;
   double stopMult = UseGoldMode(_Symbol) ? Gold_StopATRMult : InitialStopATRMult;
   if(bal <= 0.0 || stopMult <= 0.0) {
      PrintFormat("PROJECTION | unavailable | balance=%.2f stop_mult=%.2f", bal, stopMult);
      return;
   }

   double rr = TPATRMult / stopMult;
   double winRate = 0.58;   // Conservative planning estimate
   double avgTrades = 2.0;  // Average trades per day

   double riskAmt = bal * riskPct / 100.0;
   double rewardAmt = riskAmt * rr;
   double evPerTrade = (winRate * rewardAmt) - ((1.0 - winRate) * riskAmt);
   double dailyEV = evPerTrade * avgTrades;

   PrintFormat("PROJECTION | Bal: $%.2f | Risk: %.2f%% | R:R: %.2f | EV/Trade: $%.2f | Daily EV: $%.2f (%.2f%%)",
               bal, riskPct, rr, evPerTrade, dailyEV, (dailyEV / bal) * 100.0);
}

// Pick a fill mode the broker actually supports (FOK is silently rejected on
// many gold/CFD symbols ??? orders fail with no position). FOK ??? IOC ??? RETURN.
ENUM_ORDER_TYPE_FILLING PickFilling(const string s) {
   long modes = (long)SymbolInfoInteger(s, SYMBOL_FILLING_MODE);
   if((modes & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   if((modes & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| SESSION HELPERS (Spec ??10)                                      |
//+------------------------------------------------------------------+

string GetSession(const int utcHour, const int utcMin) {
   if(utcHour >= 21)  return "dead";
   if(utcHour >= 19)  return "us_afternoon";
   if(utcHour >= 17)  return "ny_late";
   if(utcHour >= 14)  return "ny_mid";
   if(utcHour >= 12)  return "ny_open";
   if(utcHour >= 11)  return "london_late";
   if(utcHour >= 9)   return "london_mid";
   if(utcHour >= 7)   return "london_open";
   return "asian";
}

double GetSessionQuality(const string session) {
   if(session == "london_open")  return 1.00;
   if(session == "ny_open")      return 0.95;
   if(session == "london_mid")   return 0.85;
   if(session == "ny_mid")       return 0.80;
   if(session == "us_afternoon") return 0.70;
   if(session == "london_late")  return 0.60;
   if(session == "ny_late")      return 0.55;
   if(session == "asian")        return 0.40;
   return 0.15;
}

double GetSessionLotMult(const string session) {
   if(session == "london_open")  return 1.00;
   if(session == "ny_open")      return 1.00;
   if(session == "london_mid")   return 0.90;
   if(session == "ny_mid")       return 0.85;
   if(session == "us_afternoon") return 0.70;
   if(session == "london_late")  return 0.60;
   if(session == "ny_late")      return 0.50;
   if(session == "asian")        return 0.50;
   return 0.30;
}

double GetRegimeSizeMult(const string regime, const string momentum) {
   if(regime == "trending_up" || regime == "trending_down")
      return (momentum == "strong") ? 1.10 : 1.00;
   if(regime == "breakout") return 0.90;
   if(regime == "ranging")  return 0.50;
   if(regime == "volatile") return 0.30;
   return 0.80;
}

double GetRegimeTPMult(const string regime, const string momentum) {
   if(regime == "volatile") return 0.0; // no fixed TP; let BE/trail manage noisy spikes
   double mult = TPATRMult;
   if(regime == "trending_up" || regime == "trending_down") {
      if(momentum == "strong") mult *= 1.20;
   } else if(regime == "breakout") {
      mult *= 1.50;
   } else if(regime == "ranging") {
      mult *= 0.80;
   }
   return mult;
}

string GetSessionDisplayName(const string session) {
   if(session == "london_open")  return "LDN OPEN";
   if(session == "ny_open")      return "NY OPEN";
   if(session == "london_mid")   return "LDN MID";
   if(session == "ny_mid")       return "NY MID";
   if(session == "us_afternoon") return "US AFTN";
   if(session == "london_late")  return "LDN LATE";
   if(session == "ny_late")      return "NY LATE";
   if(session == "asian")        return "ASIAN";
   return "DEAD";
}

bool IsFirstFridayNFPWindow(const int minutesBefore, const int minutesAfter) {
   if(!NewsFilterEnabled) return false;
   datetime now = TimeGMT();
   MqlDateTime d;
   TimeToStruct(now, d);

   MqlDateTime e = d;
   e.day = 1; e.hour = 13; e.min = 30; e.sec = 0;
   datetime eventTime = 0;
   for(int day = 1; day <= 7; day++) {
      e.day = day;
      datetime t = StructToTime(e);
      MqlDateTime chk;
      TimeToStruct(t, chk);
      if(chk.day_of_week == 5) { // Friday, UTC
         eventTime = t;
         break;
      }
   }
   if(eventTime <= 0) return false;

   int before = MathMax(0, minutesBefore);
   int after  = MathMax(0, minutesAfter);
   return (now >= eventTime - before * 60 && now <= eventTime + after * 60);
}

bool IsHighImpactNewsWindow() {
   // Conservative built-in fallback: Non-Farm Payrolls, first Friday 13:30 UTC.
   // Calendar-based event feeds vary by broker, so this starts disabled by default.
   return IsFirstFridayNFPWindow(NewsMinutesBefore, NewsMinutesAfter);
}

bool IsWeekendRiskWindow(const string symbol = "") {
   if(!WeekendEntryBlock) return false;
   string sym = (symbol == "") ? _Symbol : symbol;
   if(IsCryptoSymbol(sym)) return false; // crypto trades through the Forex weekend
   MqlDateTime d;
   TimeToStruct(TimeGMT(), d);
   if(d.day_of_week == 5 && d.hour >= 20) return true; // Friday after 20:00 UTC
   if(d.day_of_week == 0 && d.hour < 22)  return true; // Sunday pre-open / thin liquidity
   if(d.day_of_week == 6)                 return true; // Saturday
   return false;
}

bool IsFridayFlatWindow() {
   if(!FridayFlatEnabled) return false;
   MqlDateTime d;
   TimeToStruct(TimeGMT(), d);
   int flatHour = MathMax(0, MathMin(23, FridayFlatHourUTC));
   return (d.day_of_week == 5 && d.hour >= flatHour);
}

double GetTimeDecayMult(const string session, const int utcHour) {
   if(!TimeDecaySizingEnabled) return 1.0;
   if(session == "london_open" && utcHour >= 10) return 0.90;
   if(session == "london_mid"  && utcHour >= 11) return 0.85;
   if(session == "ny_open"     && utcHour >= 13) return 0.90;
   if(session == "ny_mid"      && utcHour >= 16) return 0.80;
   return 1.0;
}

void LogEquityCurve() {
   if(!EquityCurveLogging) return;
   static datetime lastEquityLog = 0;
   datetime now = TimeCurrent();
   if(now - lastEquityLog < 60) return;
   lastEquityLog = now;

   FolderCreate("MAARS", FILE_COMMON);
   int fh = FileOpen("MAARS\\equity_curve.csv", FILE_WRITE|FILE_READ|FILE_TXT|FILE_COMMON);
   if(fh == INVALID_HANDLE) return;
   FileSeek(fh, 0, SEEK_END);
   if(FileSize(fh) == 0)
      FileWriteString(fh, "time,equity,balance,open_positions,day_peak_equity,slip_avg_pips,slip_max_pips\r\n");
   FileWriteString(fh, StringFormat("%s,%.2f,%.2f,%d,%.2f,%.2f,%.2f\r\n",
      TimeToString(now, TIME_DATE|TIME_SECONDS),
      AccountInfoDouble(ACCOUNT_EQUITY),
      AccountInfoDouble(ACCOUNT_BALANCE),
      CountTotalPositions(),
      gDayPeakEquity,
      gAvgSlippagePips,
      gMaxSlippageRecorded));
   FileClose(fh);
}

string FirstGateBlockReason() {
   string gName[10] = {"spread_atr","atr_floor","score_threshold","conviction",
                       "ema_alignment","mtf_bias","same_pair","correlation",
                       "margin","max_simultaneous"};
   for(int i=0;i<10;i++)
      if(!gGate[i]) return gName[i] + ":" + gGateVal[i];
   return "";
}

void LogSignalState(const double score, const int direction, const string regime,
                    const double atr, const double spread, const string blockReason) {
   if(!SignalAuditLogging) return;
   static datetime lastSignalLogBar = 0;
   datetime barTime = iTime(_Symbol, SignalTF, 0);
   if(barTime == lastSignalLogBar) return;
   lastSignalLogBar = barTime;

   FolderCreate("MAARS", FILE_COMMON);
   int fh = FileOpen("MAARS\\signals.csv", FILE_WRITE|FILE_READ|FILE_TXT|FILE_COMMON);
   if(fh == INVALID_HANDLE) return;
   FileSeek(fh, 0, SEEK_END);
   if(FileSize(fh) == 0)
      FileWriteString(fh, "time,bar_time,score,direction,regime,atr,spread,block_reason,ema20,rsi,ema_slope,m15_bias,gates_pass\r\n");
   FileWriteString(fh, StringFormat("%s,%s,%.1f,%d,%s,%.1f,%.1f,%s,%.2f,%.1f,%s,%d,%d\r\n",
      TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS),
      TimeToString(barTime, TIME_DATE|TIME_MINUTES),
      score, direction, regime, atr, spread,
      (blockReason == "" ? "CANDIDATE" : blockReason),
      gCEMA, gCRSI, gCEMASlope, gBias[2], gGatesPass));
   FileClose(fh);
}

bool ValidateStopDistance(const string symbol, const double entryPrice,
                          const double slPrice, const int direction,
                          const int digits) {
   if(entryPrice <= 0.0 || slPrice <= 0.0) return false;
   long stopsLevel = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double minDistance = (double)stopsLevel * point;
   double actualDistance = MathAbs(entryPrice - slPrice);
   if(minDistance <= 0.0) return true;
   if(actualDistance < minDistance * 1.01) {
      PrintFormat("STOP VALIDATION FAIL | %s %s dist=%.5f < broker_min=%.5f (%d pts) entry=%.5f sl=%.5f",
                  symbol, (direction==1?"BUY":"SELL"), actualDistance, minDistance,
                  (int)stopsLevel, NormalizeDouble(entryPrice,digits), NormalizeDouble(slPrice,digits));
      return false;
   }
   return true;
}

bool IsRetryableTradeRetcode(const uint retcode) {
   return (retcode == TRADE_RETCODE_REQUOTE ||
           retcode == TRADE_RETCODE_PRICE_OFF ||
           retcode == TRADE_RETCODE_PRICE_CHANGED);
}

void RecordEntrySlippage(const string symbol, const int direction,
                         const double requestedPrice, const double fillPrice,
                         const double pip) {
   if(requestedPrice <= 0.0 || fillPrice <= 0.0 || pip <= 0.0) return;
   double slipPips = MathAbs(fillPrice - requestedPrice) / pip;
   gAvgSlippagePips = (gAvgSlippagePips * gSlippageCount + slipPips) / (gSlippageCount + 1);
   gSlippageCount++;
   if(slipPips > gMaxSlippageRecorded) gMaxSlippageRecorded = slipPips;
   if(slipPips > MaxEntrySlippageWarnPips) {
      PrintFormat("HIGH SLIPPAGE | %s %s requested=%.5f filled=%.5f slip=%.1fp avg=%.1fp max=%.1fp",
                  symbol, (direction==1?"BUY":"SELL"), requestedPrice, fillPrice,
                  slipPips, gAvgSlippagePips, gMaxSlippageRecorded);
   }
}

bool SendOrderWithRetry(const string symbol, const int direction, const double lot,
                        double &entryPrice, const double stopPips,
                        const double tpPips, const double pip, const int digits,
                        double &slPrice, double &tpPrice,
                        const string comment, const int maxRetries=3) {
   int tries = MathMax(1, maxRetries);
   for(int attempt=0; attempt<tries; attempt++) {
      entryPrice = (direction == 1) ? SymbolInfoDouble(symbol, SYMBOL_ASK)
                                    : SymbolInfoDouble(symbol, SYMBOL_BID);
      if(entryPrice <= 0.0) break;
      if(direction == 1) {
         slPrice = NormalizeDouble(entryPrice - stopPips * pip, digits);
         tpPrice = (tpPips > 0.0) ? NormalizeDouble(entryPrice + tpPips * pip, digits) : 0.0;
      } else {
         slPrice = NormalizeDouble(entryPrice + stopPips * pip, digits);
         tpPrice = (tpPips > 0.0) ? NormalizeDouble(entryPrice - tpPips * pip, digits) : 0.0;
      }
      if(!ValidateStopDistance(symbol, entryPrice, slPrice, direction, digits)) {
         EntryBlocked("broker stop level rejection risk");
         gTrade.SetDeviationInPoints(30);
         return false;
      }

      gTrade.SetDeviationInPoints(30 + attempt * 10);
      bool sent = (direction == 1)
                  ? gTrade.Buy(lot, symbol, entryPrice, slPrice, tpPrice, comment)
                  : gTrade.Sell(lot, symbol, entryPrice, slPrice, tpPrice, comment);
      if(sent) {
         gTrade.SetDeviationInPoints(30);
         return true;
      }

      uint retcode = gTrade.ResultRetcode();
      PrintFormat("ORDER RETRY | attempt %d/%d ret=%u %s",
                  attempt+1, tries, retcode, gTrade.ResultRetcodeDescription());
      if(!IsRetryableTradeRetcode(retcode)) break;
      Sleep(100 * (attempt + 1));
   }
   gTrade.SetDeviationInPoints(30);
   return false;
}

#include "MAARS_Indicators.mqh"

#include "MAARS_TradeManager.mqh"

//+------------------------------------------------------------------+
//| ARRAY BUILDING UTILITY                                          |
//| Converts CopyRates result (series = newest [0]) to              |
//| oldest-first arrays for our calculation functions               |
//+------------------------------------------------------------------+
void BuildOldestFirst(const MqlRates &rates[], const int n,
                      double &closes[], double &highs[],
                      double &lows[], double &opens[], double &vols[]) {
   ArrayResize(closes, n);
   ArrayResize(highs,  n);
   ArrayResize(lows,   n);
   ArrayResize(opens,  n);
   ArrayResize(vols,   n);
   for(int i = 0; i < n; i++) {
      closes[i] = rates[n - 1 - i].close;
      highs[i]  = rates[n - 1 - i].high;
      lows[i]   = rates[n - 1 - i].low;
      opens[i]  = rates[n - 1 - i].open;
      vols[i]   = (double)rates[n - 1 - i].tick_volume;
   }
}

string ChartMapModuleShortName(const int idx);
string ChartMapPanelName(const int idx);
string ChartMapScanLabel(const int idx);
string ChartMapExtendLabel(const int idx);
string ChartMapMaxLabel(const int idx);
string ChartMapExtraLabel(const int idx);
bool   ChartMapIsAttachedIndex(const int idx);
void   ChartMapDefaultsInit();
void   ChartMapAttachModule(const int idx);
void   ChartMapDetachModule(const int idx);
void   ChartMapReloadModule(const int idx);
void   ChartMapApplyAll();

#include "MAARS_Panel.mqh"

#include "MAARS_ChartLegacy.mqh"

string ChartMapModulePath(const int idx) {
   switch(idx) {
      case 0: return "MAARS_V4\\MAARS_V4_EMA";
      case 1: return "MAARS_V4\\MAARS_V4_Bollinger";
      case 2: return "MAARS_V4\\MAARS_V4_Swings";
      case 3: return "MAARS_V4\\MAARS_V4_Structure";
      case 4: return "MAARS_V4\\MAARS_V4_FVG";
      case 5: return "MAARS_V4\\MAARS_V4_CRT";
      case 6: return "MAARS_V4\\MAARS_V4_Sessions";
      case 7: return "MAARS_V4\\MAARS_V4_Liquidity";
      case 8: return "MAARS_V4\\MAARS_V4_TradeMap";
      case 9: return "MAARS_V4\\MAARS_V4_OrderBlocks";
      case 10: return "MAARS_V4\\MAARS_V4_EqualLiquidity";
      case 11: return "MAARS_V4\\MAARS_V4_PremiumDiscount";
      case 12: return "MAARS_V4\\MAARS_V4_Trendlines";
      case 13: return "MAARS_V4\\MAARS_V4_Patterns";
      case 14: return "MAARS_V4\\MAARS_V4_Candles";
      case 15: return "MAARS_V4\\MAARS_V4_Signals";
      case 16: return "MAARS_V4\\MAARS_V4_MTFBias";
      case 17: return "MAARS_V4\\MAARS_V4_RegimeStatus";
   }
   return "";
}

string ChartMapModuleShortName(const int idx) {
   switch(idx) {
      case 0: return "MAARS V4 EMA";
      case 1: return "MAARS V4 Bollinger";
      case 2: return "MAARS V4 Swings";
      case 3: return "MAARS V4 Structure";
      case 4: return "MAARS V4 FVG";
      case 5: return "MAARS V4 CRT";
      case 6: return "MAARS V4 Sessions";
      case 7: return "MAARS V4 Liquidity";
      case 8: return "MAARS V4 TradeMap";
      case 9: return "MAARS V4 OrderBlocks";
      case 10: return "MAARS V4 EqualLiquidity";
      case 11: return "MAARS V4 PremiumDiscount";
      case 12: return "MAARS V4 Trendlines";
      case 13: return "MAARS V4 Patterns";
      case 14: return "MAARS V4 Candles";
      case 15: return "MAARS V4 Signals";
      case 16: return "MAARS V4 MTFBias";
      case 17: return "MAARS V4 RegimeStatus";
   }
   return "";
}

string ChartMapPanelName(const int idx) {
   switch(idx) {
      case 0: return "EMA";
      case 1: return "Bollinger";
      case 2: return "Swings";
      case 3: return "Structure";
      case 4: return "FVG";
      case 5: return "CRT";
      case 6: return "Sessions";
      case 7: return "Liquidity";
      case 8: return "TradeMap";
      case 9: return "OrderBlocks";
      case 10: return "EqualLiq";
      case 11: return "Prem/Disc";
      case 12: return "Trendlines";
      case 13: return "Patterns";
      case 14: return "Candles";
      case 15: return "Signals";
      case 16: return "MTF Bias";
      case 17: return "Regime";
   }
   return "--";
}

void ChartMapDefaultsInit() {
   if(gChartMapDefaultsReady) return;
   for(int i=0; i<CHARTMAP_MODULE_COUNT; i++) {
      gChartMapHandles[i] = INVALID_HANDLE;
      gChartMapAddedByEA[i] = false;
      gChartMapEnabled[i] = true;
      gChartMapExtra[i]   = true;
      gChartMapScan[i]    = 0;
      gChartMapExtend[i]  = 0;
      gChartMapMax[i]     = 0;
   }
   gChartMapScan[1]=20;     gChartMapExtend[1]=20;  gChartMapMax[1]=0;   // BB: period / deviation x10
   gChartMapScan[2]=2;
   gChartMapScan[3]=180;    gChartMapExtend[3]=2;   gChartMapMax[3]=6;
   gChartMapScan[4]=160;    gChartMapExtend[4]=40;  gChartMapMax[4]=5;
   gChartMapScan[5]=9;      gChartMapExtend[5]=80;  gChartMapMax[5]=0;   // CRT: UTC start / extend
   gChartMapScan[6]=8;      gChartMapExtend[6]=13;                    // Sessions: London/NY UTC
   gChartMapScan[7]=180;    gChartMapExtend[7]=70;  gChartMapMax[7]=2;   // Max = swing span
   gChartMapScan[8]=900;    gChartMapExtend[8]=50;
   gChartMapScan[9]=120;    gChartMapExtend[9]=35;  gChartMapMax[9]=4;
   gChartMapScan[10]=160;   gChartMapExtend[10]=5;  gChartMapMax[10]=5;  // Extend = tolerance pips
   gChartMapScan[11]=180;   gChartMapExtend[11]=70; gChartMapMax[11]=2;
   gChartMapScan[12]=160;   gChartMapMax[12]=2;
   gChartMapScan[13]=80;
   gChartMapScan[14]=40;    gChartMapMax[14]=8;
   gChartMapScan[15]=900;
   gChartMapScan[16]=12;    gChartMapExtend[16]=12;                    // X/Y
   gChartMapScan[17]=12;    gChartMapExtend[17]=40;                    // X/Y
   gChartMapExtra[0]=true;  gChartMapExtra[1]=true;  gChartMapExtra[5]=true;
   gChartMapDefaultsReady = true;
}

string ChartMapScanLabel(const int idx) {
   switch(idx) {
      case 1: return "period";
      case 2: return "swing span";
      case 3: case 4: case 7: case 9: case 10: case 11: case 12: case 13: case 14: return "lookback";
      case 5: return "start UTC";
      case 6: return "London UTC";
      case 8: case 15: return "stale sec";
      case 16: case 17: return "X offset";
   }
   return "scan";
}

string ChartMapExtendLabel(const int idx) {
   switch(idx) {
      case 1: return "dev x10";
      case 3: return "swing span";
      case 4: case 5: case 7: case 8: case 9: case 11: return "extend";
      case 6: return "NY UTC";
      case 10: return "tol pips";
      case 16: case 17: return "Y offset";
   }
   return "extend";
}

string ChartMapMaxLabel(const int idx) {
   switch(idx) {
      case 3: return "max events";
      case 4: return "max zones";
      case 7: case 11: case 12: return "swing span";
      case 9: return "max blocks";
      case 10: return "max levels";
      case 14: return "max labels";
   }
   return "max";
}

string ChartMapExtraLabel(const int idx) {
   switch(idx) {
      case 1: return "BB visible";
      case 3: return "text labels";
      case 5: return "CRT candles";
      case 16: case 17: return "status strip";
   }
   return "extra";
}

bool ChartMapIsAttached(const string shortName) {
   int total = ChartIndicatorsTotal(0, 0);
   for(int i = 0; i < total; i++) {
      string name = ChartIndicatorName(0, 0, i);
      if(name == shortName || StringFind(name, shortName) >= 0)
         return true;
   }
   return false;
}

bool ChartMapIsAttachedIndex(const int idx) {
   string shortName = ChartMapModuleShortName(idx);
   string path = ChartMapModulePath(idx);
   string fileName = path;
   StringReplace(fileName, "\\", "/");
   int slash = StringFind(fileName, "/");
   while(slash >= 0) {
      fileName = StringSubstr(fileName, slash + 1);
      slash = StringFind(fileName, "/");
   }
   if(shortName == "" && fileName == "") return false;

   int total = ChartIndicatorsTotal(0, 0);
   for(int i = 0; i < total; i++) {
      string name = ChartIndicatorName(0, 0, i);
      if((shortName != "" && (name == shortName || StringFind(name, shortName) >= 0)) ||
         (fileName  != "" && (name == fileName  || StringFind(name, fileName)  >= 0)))
         return true;
   }
   return false;
}

bool ChartMapIndicatorMatches(const int idx, const string name) {
   string shortName = ChartMapModuleShortName(idx);
   string path = ChartMapModulePath(idx);
   string fileName = path;
   StringReplace(fileName, "\\", "/");
   int slash = StringFind(fileName, "/");
   while(slash >= 0) {
      fileName = StringSubstr(fileName, slash + 1);
      slash = StringFind(fileName, "/");
   }
   return ((shortName != "" && (name == shortName || StringFind(name, shortName) >= 0)) ||
           (fileName  != "" && (name == fileName  || StringFind(name, fileName)  >= 0)));
}

int ChartMapDeleteDuplicatesForIndex(const int idx) {
   int seen = 0;
   int removed = 0;
   for(int i = ChartIndicatorsTotal(0, 0) - 1; i >= 0; i--) {
      string name = ChartIndicatorName(0, 0, i);
      if(!ChartMapIndicatorMatches(idx, name)) continue;
      seen++;
      if(seen <= 1) continue;
      ResetLastError();
      if(ChartIndicatorDelete(0, 0, name)) {
         removed++;
         Print("CHARTMAP: removed duplicate ", name);
      } else {
         PrintFormat("CHARTMAP: duplicate delete failed for %s (err=%d).", name, GetLastError());
      }
   }
   return removed;
}

bool ChartMapDeleteByName(const string shortName) {
   bool removed = false;
   for(int i = ChartIndicatorsTotal(0, 0) - 1; i >= 0; i--) {
      string name = ChartIndicatorName(0, 0, i);
      if(name == shortName || StringFind(name, shortName) >= 0) {
         ResetLastError();
         if(ChartIndicatorDelete(0, 0, name) || ChartIndicatorDelete(0, 0, shortName))
            removed = true;
         else
            PrintFormat("CHARTMAP: ChartIndicatorDelete failed for %s (err=%d).", name, GetLastError());
      }
   }
   return removed;
}

bool ChartMapDeleteByIndex(const int idx) {
   bool removed = false;
   for(int i = ChartIndicatorsTotal(0, 0) - 1; i >= 0; i--) {
      string name = ChartIndicatorName(0, 0, i);
      if(!ChartMapIndicatorMatches(idx, name)) continue;
      ResetLastError();
      if(ChartIndicatorDelete(0, 0, name)) {
         removed = true;
         Print("CHARTMAP: removed ", name);
      } else {
         PrintFormat("CHARTMAP: ChartIndicatorDelete failed for %s (err=%d).", name, GetLastError());
      }
   }
   return removed;
}

//+------------------------------------------------------------------+
//| ChartMapCreateHandle — builds iCustom() calls for 18 modules.    |
//| WARNING: parameters are passed BY POSITION.  If any indicator's   |
//| input{} variable order changes in its .mq5 file, the matching     |
//| case below MUST be updated or the module will receive wrong       |
//| values silently.  Always recompile & visually verify after edits. |
//+------------------------------------------------------------------+
int ChartMapCreateHandle(const int idx) {
   string path = ChartMapModulePath(idx);
   if(path == "") return INVALID_HANDLE;
   ChartMapDefaultsInit();
   bool en = true;
   int scan = MathMax(0, gChartMapScan[idx]);
   int ext  = MathMax(0, gChartMapExtend[idx]);
   int mx   = MathMax(0, gChartMapMax[idx]);
   bool ex  = gChartMapExtra[idx];

   switch(idx) {
      case 0:  return iCustom(_Symbol, _Period, path, true, true, true);
      case 1:  return iCustom(_Symbol, _Period, path, MathMax(2, scan), MathMax(0.1, (double)MathMax(1, ext) / 10.0), en);
      case 2:  return iCustom(_Symbol, _Period, path, MathMax(1, scan), en);
      case 3:  return iCustom(_Symbol, _Period, path, en, MathMax(1, ext), MathMax(20, scan), MathMax(1, mx), ex);
      case 4:  return iCustom(_Symbol, _Period, path, en, MathMax(20, scan), MathMax(1, ext), MathMax(1, mx));
      case 5:  return iCustom(_Symbol, _Period, path, en, ex, CRT_Timeframe, MathMax(0, MathMin(23, scan)), MathMax(1, ext),
                               CRT_ColorHigh, CRT_ColorLow, CRT_ColorMid, ColorBull, ColorBear);
      case 6:  return iCustom(_Symbol, _Period, path, en, MathMax(0, MathMin(23, scan)), MathMax(0, MathMin(23, ext)),
                               (color)C'50,150,255', (color)C'255,150,50');
      case 7:  return iCustom(_Symbol, _Period, path, en, MathMax(1, mx), MathMax(20, scan), MathMax(1, ext),
                               ColorBull, ColorBear);
      case 8:  return iCustom(_Symbol, _Period, path, en, MathMax(1, ext), MathMax(60, scan), ColorNeutral, ColorSL, ColorTP, ColorNeutral);
      case 9:  return iCustom(_Symbol, _Period, path, en, MathMax(20, scan), MathMax(1, ext), MathMax(1, mx));
      case 10: return iCustom(_Symbol, _Period, path, en, 2, MathMax(20, scan), MathMax(0.1, (double)MathMax(1, ext)), MathMax(1, mx));
      case 11: return iCustom(_Symbol, _Period, path, en, MathMax(1, mx), MathMax(20, scan), MathMax(1, ext), ColorNeutral);
      case 12: return iCustom(_Symbol, _Period, path, en, MathMax(1, mx), MathMax(20, scan), ColorBear, ColorBull);
      case 13: return iCustom(_Symbol, _Period, path, en, MathMax(20, scan), (color)C'200,200,0');
      case 14: return iCustom(_Symbol, _Period, path, en, MathMax(10, scan), MathMax(1, mx));
      case 15: return iCustom(_Symbol, _Period, path, en, MathMax(60, scan));
      case 16: return iCustom(_Symbol, _Period, path, en, MathMax(0, scan), MathMax(0, ext));
      case 17: return iCustom(_Symbol, _Period, path, en, MathMax(0, scan), MathMax(0, ext));
   }
   return iCustom(_Symbol, _Period, path);
}

void ChartMapAttachModule(const int idx) {
   if(idx < 0 || idx >= CHARTMAP_MODULE_COUNT) return;
   ChartMapDefaultsInit();
   string shortName = ChartMapModuleShortName(idx);
   string path = ChartMapModulePath(idx);
   if(shortName == "" || path == "") return;

   // Keep the chart deterministic: replacing the module removes stale
   // compiled instances, old inputs, and duplicate hand-attached copies.
   ChartMapDeleteByIndex(idx);
   if(gChartMapHandles[idx] != INVALID_HANDLE) {
      IndicatorRelease(gChartMapHandles[idx]);
      gChartMapHandles[idx] = INVALID_HANDLE;
   }

   ResetLastError();
   int handle = ChartMapCreateHandle(idx);
   if(handle == INVALID_HANDLE) {
      PrintFormat("CHARTMAP: iCustom failed for %s (err=%d). Compile the indicator first.",
                  path, GetLastError());
      return;
   }

   ResetLastError();
   if(!ChartIndicatorAdd(0, 0, handle)) {
      PrintFormat("CHARTMAP: ChartIndicatorAdd failed for %s (err=%d).", shortName, GetLastError());
      IndicatorRelease(handle);
      return;
   }

   gChartMapHandles[idx] = handle;
   gChartMapAddedByEA[idx] = true;
   Print("CHARTMAP: attached ", path);
}

void ChartMapDetachModule(const int idx) {
   if(idx < 0 || idx >= CHARTMAP_MODULE_COUNT) return;
   ChartMapDeleteByIndex(idx);
   if(gChartMapHandles[idx] != INVALID_HANDLE) {
      IndicatorRelease(gChartMapHandles[idx]);
      gChartMapHandles[idx] = INVALID_HANDLE;
   }
   gChartMapAddedByEA[idx] = false;
}

void ChartMapReloadModule(const int idx) {
   if(idx < 0 || idx >= CHARTMAP_MODULE_COUNT) return;
   ChartMapDetachModule(idx);
   if(gChartMapEnabled[idx])
      ChartMapAttachModule(idx);
}

void ChartMapApplyAll() {
   ChartMapDefaultsInit();
   for(int i=0; i<CHARTMAP_MODULE_COUNT; i++) {
      if(gChartMapEnabled[i]) ChartMapReloadModule(i);
      else                    ChartMapDetachModule(i);
   }
}

void ChartMapAttach() {
   ChartMapDefaultsInit();
   if(!AutoLoadChartMap) return;

   // The modular visual suite owns chart drawing. Clear old EA legacy
   // objects first so MAARS_/MAARS4_ visuals cannot overlap after reloads.
   ChartClean();

   for(int i = 0; i < CHARTMAP_MODULE_COUNT; i++) {
      if(gChartMapHandles[i] == 0) gChartMapHandles[i] = INVALID_HANDLE;
      if(!gChartMapEnabled[i]) {
         ChartMapDeleteByIndex(i);
         continue;
      }

      string shortName = ChartMapModuleShortName(i);
      string path = ChartMapModulePath(i);
      if(shortName == "" || path == "") continue;

      // Attach one fresh instance per module on EA load. This also upgrades
      // already-running indicators after recompiles and removes duplicates.
      ChartMapDeleteByIndex(i);
      if(gChartMapHandles[i] != INVALID_HANDLE) {
         IndicatorRelease(gChartMapHandles[i]);
         gChartMapHandles[i] = INVALID_HANDLE;
      }

      ResetLastError();
      int handle = ChartMapCreateHandle(i);
      if(handle == INVALID_HANDLE) {
         PrintFormat("CHARTMAP: iCustom failed for %s (err=%d). Compile the indicator first.",
                     path, GetLastError());
         continue;
      }

      ResetLastError();
      if(!ChartIndicatorAdd(0, 0, handle)) {
         PrintFormat("CHARTMAP: ChartIndicatorAdd failed for %s (err=%d).", shortName, GetLastError());
         IndicatorRelease(handle);
         continue;
      }

      gChartMapHandles[i] = handle;
      gChartMapAddedByEA[i] = true;
      Print("CHARTMAP: attached ", path);
   }
}

void ChartMapDetach() {
   for(int i = 0; i < CHARTMAP_MODULE_COUNT; i++) {
      if(gChartMapAddedByEA[i])
         ChartMapDeleteByIndex(i);

      if(gChartMapHandles[i] != INVALID_HANDLE) {
         IndicatorRelease(gChartMapHandles[i]);
         gChartMapHandles[i] = INVALID_HANDLE;
      }
      gChartMapAddedByEA[i] = false;
   }
}

string ChartBridgePrefix() {
   return StringFormat("MAARS4_BRIDGE_%I64d_", ChartID());
}

void ChartBridgeSet(const string key, const double value) {
   GlobalVariableSet(ChartBridgePrefix() + key, value);
}

void ChartBridgePublish(const int direction, const double score,
                        const double entryPrice, const double slPrice,
                        const double tpPrice) {
   ChartBridgeSet("updated", (double)TimeCurrent());
   ChartBridgeSet("dir", (double)direction);
   ChartBridgeSet("score", score);
   ChartBridgeSet("entry", entryPrice);
   ChartBridgeSet("sl", slPrice);
   ChartBridgeSet("tp", tpPrice);
}

int RegimeBridgeCode(const string regime) {
   if(regime == "trending_up") return 1;
   if(regime == "trending_down") return -1;
   if(regime == "breakout") return 2;
   if(regime == "volatile") return 3;
   if(regime == "ranging") return 4;
   return 0;
}

void ChartBridgeClear() {
   string keys[18] = {"updated", "dir", "score", "entry", "sl", "tp",
                      "atr", "rsi", "gates", "regime", "bias0", "bias1",
                      "bias2", "bias3", "bias4", "bias5", "spread", "volratio"};
   string prefix = ChartBridgePrefix();
   for(int i = 0; i < 18; i++)
      GlobalVariableDel(prefix + keys[i]);
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit() {
   RuntimeParamsInit();
   AICouncilRuntimeInit();
   ParamLoad();
   gTrade.SetExpertMagicNumber(MagicNumber);
   gTrade.SetDeviationInPoints(30);
   gTrade.SetTypeFilling(PickFilling(_Symbol));   // broker-supported fill mode (not hardcoded FOK)

   gDayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   gDayPeakEquity   = AccountInfoDouble(ACCOUNT_EQUITY);
   gLastDayReset    = TimeCurrent();
   gLastDayKey      = DateKeyUTC(TimeGMT());

   Print("MAARS V4 initialized | symbol=", _Symbol,
         " | pip=", GetPipSize(_Symbol),
         " | magic=", MagicNumber);

   // Pip/dollar sanity check ??? run once at startup to verify conversion math
   double _pip = GetPipSize(_Symbol);
   double _tv  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double _ts  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double _pv  = GetPipValue(_Symbol);
   double _cs  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   PrintFormat("PIP_MATH | symbol=%s pip=%.6f tick_val=%.6f tick_sz=%.6f contract=%.0f",
               _Symbol, _pip, _tv, _ts, _cs);
   PrintFormat("PIP_MATH | pip_val=%.6f/pip/lot | 100-pip 0.01lot=$%.4f | 500-pip 0.01lot=$%.4f",
               _pv, _pv * 0.01 * 100.0, _pv * 0.01 * 500.0);

   // MT5 broker stop-level verification
   double _minStop = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) *
                     SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double _freeze  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) *
                     SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   PrintFormat("STOPS | min_dist=%.5f freeze=%.5f | broker_stops=%d pts",
               _minStop, _freeze,
               (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL));

   // Verify calculated stops exceed broker minimum
   double _testStopMult = UseGoldMode(_Symbol) ? Gold_StopATRMult : InitialStopATRMult;
   double _testStop = _testStopMult * 2.0 * _pip;  // rough ATR estimate in price units
   if(_testStop < _minStop) {
      PrintFormat("WARNING: Typical stop (%.5f) < broker minimum (%.5f). "
                  "Stops may be rejected. Increase stop multiplier.",
                  _testStop, _minStop);
   } else {
      PrintFormat("STOPS | typical stop=%.5f ??? OK (above broker min %.5f)",
                  _testStop, _minStop);
   }

   CalculateProjectedDaily();

   gPanelLot       = NormalizeVolumeDown(_Symbol, FixedLot, true);
   if(gPanelLot <= 0) gPanelLot = MinLot;
   gPanelX         = (int)SidebarX;
   gPanelY         = (int)SidebarY;
   gTPEnabled      = TPEnabled;
   gTPPips         = TPPips;
   gTrailPips      = TrailPips;
   gBETriggerPips  = BETriggerPips;
   gBELockMargin   = BELockMargin;
   gInitialStopPips= InitialStopPips;
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, 1);  // enable mouse-move events for drag

   AdoptExistingPositions();   // pick up any trades already open before this load
   AICouncilInit();   // build the AI provider registry + seed the control flag

   Print("EVIDENCE LEDGER: appending to <TerminalData>\\MQL5\\Files\\MAARS\\ledger_v4.csv");

   ChartMapAttach();
   PanelCreate();
   EventSetMillisecondTimer(500);

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason) {
   EventKillTimer();
   ChartBridgeClear();
   ChartMapDetach();
   ChartClean();
   PanelDestroy();
   Print("MAARS V4 deinitialized | reason=", reason);
}

//+------------------------------------------------------------------+
//| OnTimer -- panel refresh                                         |
//+------------------------------------------------------------------+
void OnTimer() {
   PanelUpdate();
   // Prediction map is cleared on first paint; engine populates it on first pass.
   if(DrawChartSignals && DrawPredictedLevels && DrawPredictiveTradeMap && gEngineLastOK == 0) {
      ClearPredictiveTradeProjection();
      ChartRedraw();
   }
   static datetime lastClean = 0;
   datetime now = TimeCurrent();
   if(now - lastClean > 3600) {
      ChartCleanOld();
      lastClean = now;
   }
}

//+------------------------------------------------------------------+
//| OnTick -- main loop                                             |
//+------------------------------------------------------------------+
void OnTick() {
   AutoCalibrateSymbolLimits();

   // Always manage open position trails first
   ManageTrails();

   // Cooldown countdown: decrement once per new M5 bar after a trade closes
   if(gCooldownBarsLeft > 0) {
      datetime _cb = iTime(_Symbol, SignalTF, 0);
      if(_cb != gLastCooldownBar) {
         gLastCooldownBar  = _cb;
         gCooldownBarsLeft--;
      }
   }

   // --- Daily balance reset at midnight UTC (Spec ??11.1) ---
   datetime nowUTC = TimeGMT();
   MqlDateTime dtUTC;
   TimeToStruct(nowUTC, dtUTC);
   int todayKey = DateKeyUTC(nowUTC);
   if(gLastDayKey == 0) gLastDayKey = todayKey;
   if(todayKey != gLastDayKey) {
      gDayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      gDayPeakEquity   = AccountInfoDouble(ACCOUNT_EQUITY);
      gLastDayReset    = nowUTC;
      gLastDayKey      = todayKey;
      gConsecLosses    = 0;
      gRiskHaltActive  = false;
      gRiskHaltReason  = "";
      ResetDailyPanelStats();
   }

   // Gold parameter override ??? applied once on first tick when GoldOptimized=true
   bool goldMode = UseGoldMode(_Symbol);
   if(goldMode && !gGoldOverrideActive) {
      Print("GOLD MODE: Activating gold-optimized parameters for XAUUSD");
      PrintFormat("GOLD MODE: BETriggerPips %.1f -> %.1f", gBETriggerPips, Gold_BETriggerPips);
      PrintFormat("GOLD MODE: TrailPips     %.1f -> %.1f", gTrailPips,     Gold_TrailPips);
      PrintFormat("GOLD MODE: StopATRMult   %.2f -> %.2f (Gold_StopATRMult)", InitialStopATRMult, Gold_StopATRMult);
      gGoldPrevBETriggerPips = gBETriggerPips;
      gGoldPrevTrailPips     = gTrailPips;
      gBETriggerPips     = Gold_BETriggerPips;
      gTrailPips         = Gold_TrailPips;
      gGoldParamsApplied = true;
      gGoldOverrideActive = true;
   } else if(!goldMode && gGoldOverrideActive) {
      gBETriggerPips     = gGoldPrevBETriggerPips;
      gTrailPips         = gGoldPrevTrailPips;
      gGoldParamsApplied = false;
      gGoldOverrideActive = false;
      Print("GOLD MODE: Restored non-gold BE/trail parameters.");
   }

   // --- Risk controls (Spec ??11) ---

   // Daily loss limit (??11.1)
   if(gRiskHaltActive) {
      gEngineHalt = gRiskHaltReason;
      return;
   }

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   LogEquityCurve();
   if(gDayStartBalance > 0) {
      double lossPct = (equity - gDayStartBalance) / gDayStartBalance;
      if(lossPct <= DailyLossLimit) {
         TriggerRiskHalt(StringFormat("DAILY LIMIT: %.2f%% <= %.2f%%", lossPct*100.0, DailyLossLimit*100.0));
         return;
      }
   }
   if(IsFridayFlatWindow()) {
      TriggerRiskHalt(StringFormat("FRIDAY FLAT: %02d:00 UTC weekend protection", MathMax(0, MathMin(23, FridayFlatHourUTC))));
      return;
   }
   if(gDayPeakEquity <= 0.0) gDayPeakEquity = equity;
   if(equity > gDayPeakEquity) gDayPeakEquity = equity;
   if(UseTrailingDrawdown && gDayPeakEquity > 0.0) {
      double trailDD = (equity - gDayPeakEquity) / gDayPeakEquity;
      if(trailDD <= TrailingDrawdownLimit) {
         TriggerRiskHalt(StringFormat("TRAILING DD: %.2f%% from peak $%.2f",
                                      trailDD*100.0, gDayPeakEquity));
         return;
      }
   }

   // Max simultaneous positions (??11.2 / Gate 9)
   int totalPositionsNow = CountTotalPositions();
   bool maxSimultaneousBlocked = (totalPositionsNow >= MaxSimultaneous);

   // Margin check (??11.5 / Gate 8)
   double margin = AccountInfoDouble(ACCOUNT_MARGIN);
   double marginLevel = 0.0;
   bool marginEntryBlocked = false;
   if(margin > 0) {
      marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      marginEntryBlocked = (marginLevel < 200.0);
   }

   // --- Symbol and pip ---
   string symbol = _Symbol;
   double pip    = GetPipSize(symbol);
   if(pip <= 0) { gEngineHalt = "PIP SIZE UNKNOWN FOR SYMBOL"; return; }

   datetime curBarTime = iTime(symbol, SignalTF, 0);
   gDrawNewBar = (curBarTime != gLastDrawTime);
   if(gDrawNewBar) gLastDrawTime = curBarTime;

   // --- Session (Spec ??10) ---
   string session = GetSession(dtUTC.hour, dtUTC.min);
   gCSesDN = GetSessionDisplayName(session);

   bool weekendRiskWindow = IsWeekendRiskWindow();
   bool highImpactNewsWindow = IsHighImpactNewsWindow();
   if(weekendRiskWindow)
      EntryBlocked("weekend risk window", false);
   if(highImpactNewsWindow)
      EntryBlocked("high-impact news window", false);

   // --- Fetch enough closed bars for all indicators (EMA200 needs 200) ---
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(symbol, SignalTF, 1, 220, rates);
   if(copied < 200) {
      gEngineHalt = StringFormat("HISTORY: %d/200 %s BARS", (copied<0?0:copied), EnumToString(SignalTF));
      return;
   }

   // Build oldest-first arrays
   double closes[], highs[], lows[], opens[], vols[];
   BuildOldestFirst(rates, copied, closes, highs, lows, opens, vols);
   int n = copied;
   if(UseCRTLogic) GetCRTCandle(symbol, CRT_Timeframe, CRT_StartHourUTC);
   else            gCRT_Valid = false;

   // --- Current tick prices ---
   double ask       = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid       = SymbolInfoDouble(symbol, SYMBOL_BID);
   double spread    = ask - bid;
   double spreadPips = spread / pip;

   // --- EMA20 (Spec ??2.1) ---
   // Current EMA: feed closes[n-20 .. n-1] (last 20 bars)
   double ema20Closes[20];
   for(int i = 0; i < 20; i++) ema20Closes[i] = closes[n - 20 + i];
   double ema20Cur = CalcEMA(ema20Closes, 20);

   // 3-bar-ago EMA: closes[n-23 .. n-4] (20 bars ending 3 bars ago)
   double ema20OldCloses[20];
   for(int i = 0; i < 20; i++) ema20OldCloses[i] = closes[n - 23 + i];
   double ema20ThreeAgo = CalcEMA(ema20OldCloses, 20);

   // 1-bar-ago EMA: closes[n-21 .. n-2] (for regime slope)
   double ema20OneAgoCloses[20];
   for(int i = 0; i < 20; i++) ema20OneAgoCloses[i] = closes[n - 21 + i];
   double ema20OneAgo = CalcEMA(ema20OneAgoCloses, 20);

   double curClose  = closes[n - 1];
   bool   aboveEMA  = (curClose > ema20Cur);

   // --- EMA50 & EMA200 (pullback scalping confluence) ---
   CalcEMA50_200(closes, n, gEMA50, gEMA200);
   CalcEMA50_200(closes, n - 1, gEMA50Prev, gEMA200Prev);
   gPriceAboveEMA50  = (gEMA50 > 0.0 && curClose > gEMA50);
   gPriceAboveEMA200 = (gEMA200 > 0.0 && curClose > gEMA200);
   gEMA50Above200    = (gEMA50 > 0.0 && gEMA200 > 0.0 && gEMA50 > gEMA200);

   if(gEMA50 > 0.0 && gEMA200 > 0.0) {
      if(gEMA50Above200 && gPriceAboveEMA50)       gEMATrend = "bullish";
      else if(!gEMA50Above200 && !gPriceAboveEMA50) gEMATrend = "bearish";
      else                                         gEMATrend = "neutral";
   } else {
      gEMATrend = "neutral";
   }

   // EMA slope (Spec ??2.1) -- 3-bar slope for entry/signal use
   double slopePips3 = (ema20Cur - ema20ThreeAgo) / pip;
   string emaSlope   = "flat";
   if(slopePips3 >  0.5) emaSlope = "up";
   if(slopePips3 < -0.5) emaSlope = "down";

   // --- ATR14 (Spec ??2.4) -- last 15 bars -> 14 TRs ---
   double atrHighs14[14], atrLows14[14], atrPrevCloses14[14];
   for(int i = 0; i < 14; i++) {
      atrHighs14[i]      = highs[n - 14 + i];
      atrLows14[i]       = lows[n - 14 + i];
      atrPrevCloses14[i] = closes[n - 15 + i];
   }
   double atrValue14 = CalcATR14(atrHighs14, atrLows14, atrPrevCloses14);
   double atrPips14  = (pip > 0) ? atrValue14 / pip : 0;

   // --- ATR5 (fast 5-bar) ??? gold spike detection ---
   double atrHighs5[5], atrLows5[5], atrPrevCloses5[5];
   for(int i = 0; i < 5; i++) {
      atrHighs5[i]      = highs[n - 5 + i];
      atrLows5[i]       = lows[n - 5 + i];
      atrPrevCloses5[i] = closes[n - 6 + i];
   }
   double atrValue5 = CalcATR14(atrHighs5, atrLows5, atrPrevCloses5);
   double atrPips5  = (pip > 0) ? atrValue5 / pip : 0;

   // --- ATR spike detection (rolling 20-sample median of ATR5) ---
   gATR5History[gATR5HistIdx % 20] = atrPips5;
   gATR5HistIdx++;
   if(goldMode && gATR5HistIdx >= 20) {
      double sorted[20];
      for(int i = 0; i < 20; i++) sorted[i] = gATR5History[i];
      ArraySort(sorted);
      double atr5Median = (sorted[9] + sorted[10]) * 0.5;
      if(atr5Median > 0 && (atrPips5 / atr5Median) > Gold_ATRSpikeMult) {
         if(!gATRSpikeActive)
            PrintFormat("ATR SPIKE detected: ATR5=%.1fp median=%.1fp ratio=%.2f ??? cooldown %d bars",
                        atrPips5, atr5Median, atrPips5/atr5Median, Gold_ATRSpikeBars);
         gATRSpikeActive   = true;
         gATRSpikeBarsLeft = Gold_ATRSpikeBars;
      }
   }
   // Spike cooldown countdown ??? once per new M5 bar
   static datetime gLastATRSpikeBar = 0;
   if(gATRSpikeActive && gATRSpikeBarsLeft > 0) {
      datetime _sBar = iTime(symbol, SignalTF, 0);
      if(_sBar != gLastATRSpikeBar) {
         gLastATRSpikeBar = _sBar;
         gATRSpikeBarsLeft--;
         if(gATRSpikeBarsLeft == 0) { gATRSpikeActive = false; Print("ATR SPIKE: cooldown ended"); }
      }
   }

   // Active ATR: fast (5-bar) when GoldOptimized, slow (14-bar) otherwise
   double atrValue = goldMode ? atrValue5  : atrValue14;
   double atrPips  = goldMode ? atrPips5   : atrPips14;

   // --- RSI14 (Spec ??2.2) -- last 60 bars ---
   int rsiLen = MathMin(60, n);
   double rsiCloses[];
   ArrayResize(rsiCloses, rsiLen);
   for(int i = 0; i < rsiLen; i++) rsiCloses[i] = closes[n - rsiLen + i];
   double rsiVal  = CalcRSI14(rsiCloses);
   string rsiZone = GetRSIZone(rsiVal);

   // --- Bollinger Bands (Spec ??2.3) ---
   double bb20Closes[20];
   for(int i = 0; i < 20; i++) bb20Closes[i] = closes[n - 20 + i];
   double bbUpper, bbMiddle, bbLower, bandWidth;
   CalcBB20(bb20Closes, bbUpper, bbMiddle, bbLower, bandWidth);

   string breakoutDir = "none";
   if(curClose > bbUpper) breakoutDir = "up";
   if(curClose < bbLower) breakoutDir = "down";

   // Squeeze (context only -- no gate directly on squeeze)
   // bool isSqueeze = IsBBSqueeze(closes, n);

   // --- Volume spike (Spec ??2.5) ---
   double avgVol = 0;
   for(int i = n - 20; i < n; i++) avgVol += vols[i];
   avgVol /= 20.0;
   bool volSpike = (vols[n-1] > 1.5 * avgVol);

   // --- Regime (Spec ??3) ---
   int regBars = MathMin(50, n);
   double regHighs[], regLows[], regCloses[];
   ArrayResize(regHighs,  regBars);
   ArrayResize(regLows,   regBars);
   ArrayResize(regCloses, regBars);
   for(int i = 0; i < regBars; i++) {
      regHighs[i]  = highs[n - regBars + i];
      regLows[i]   = lows[n - regBars + i];
      regCloses[i] = closes[n - regBars + i];
   }
   double atrAvg   = CalcATRAverage(regHighs, regLows, regCloses, regBars);
   RegimeResult reg = ClassifyRegime(ema20Cur, ema20OneAgo, atrValue, atrAvg, aboveEMA, pip);

   // --- Score (Spec ??4) ---
   double score = ScorePair(symbol, atrPips, reg.type, reg.strength,
                             spreadPips, session, reg.momentum, goldMode);

   // --- Direction: previous-candle breakout / rejection confirmation ---
   int direction = 0;
   if(n >= 3) {
      double prevHigh = highs[n - 2];
      double prevLow  = lows[n - 2];
      double atrPx    = atrPips * pip;
      double bufferPx = MathMax(1.0, CandleBreakBufferPips) * pip;
      string dirTrace = "";

      // Safer breakout: the latest closed candle must close through the
      // previous candle's level plus a pip-sized noise buffer.
      if(curClose > prevHigh + bufferPx) {
         direction = 1;
         dirTrace = StringFormat("CANDLE_BREAK | BUY close %.5f > prev high %.5f + %.1fp",
                                 curClose, prevHigh, bufferPx / pip);
      } else if(curClose < prevLow - bufferPx) {
         direction = -1;
         dirTrace = StringFormat("CANDLE_BREAK | SELL close %.5f < prev low %.5f - %.1fp",
                                 curClose, prevLow, bufferPx / pip);
      }

      // If no strict break occurred, allow rejection/bounce reads near the
      // prior candle's extremes when RSI confirms exhaustion.
      if(direction == 0 && atrPx > 0.0) {
         double highRejectionZone = prevHigh - 0.3 * atrPx;
         double lowBounceZone     = prevLow  + 0.3 * atrPx;
         if(curClose > highRejectionZone && rsiVal >= 55.0) {
            direction = -1;
            dirTrace = StringFormat("CANDLE_REJECT | SELL near prev high %.5f RSI=%.1f",
                                    prevHigh, rsiVal);
         } else if(curClose < lowBounceZone && rsiVal <= 45.0) {
            direction = 1;
            dirTrace = StringFormat("CANDLE_BOUNCE | BUY near prev low %.5f RSI=%.1f",
                                    prevLow, rsiVal);
         }
      }

      if(dirTrace != "") {
         static datetime lastCandleDirPrintBar = 0;
         static string   lastCandleDirPrintSig = "";
         datetime candleDirBar = iTime(symbol, SignalTF, 0);
         if(candleDirBar != lastCandleDirPrintBar || dirTrace != lastCandleDirPrintSig) {
            Print(dirTrace);
            lastCandleDirPrintBar = candleDirBar;
            lastCandleDirPrintSig = dirTrace;
         }
      }
   }

   // --- AMD/FVG (Spec ??7) ---
   int amdLen = MathMin(AMDScanCandles + 5, n);
   double amdH[], amdL[], amdC[], amdO[];
   ArrayResize(amdH, amdLen); ArrayResize(amdL, amdLen);
   ArrayResize(amdC, amdLen); ArrayResize(amdO, amdLen);
   for(int i = 0; i < amdLen; i++) {
      amdH[i] = highs[n - amdLen + i];
      amdL[i] = lows[n - amdLen + i];
      amdC[i] = closes[n - amdLen + i];
      amdO[i] = opens[n - amdLen + i];
   }
   AMDResult amd = DetectAMD(amdH, amdL, amdC, amdLen, atrValue);

   // --- SMC 2.0 / complete pattern-library confluence bonus ---
   double smcBonus = 0.0;
   string detectedPatterns = "";
   double swingHigh = 0.0, swingLow = 0.0;
   FindRecentSwingLevels(highs, lows, n, swingHigh, swingLow);

   if(DetectLiquiditySweep(highs, lows, closes, n, direction, swingHigh, swingLow)) {
      smcBonus += 5.0; detectedPatterns += "Sweep ";
   }
   if(DetectLiquidityRun(highs, lows, closes, n, direction, swingHigh, swingLow)) {
      smcBonus += 8.0; detectedPatterns += (direction == 1 ? "Run-B " : "Run-S ");
   }
   if(DetectCHOCH(closes, n, direction, emaSlope, swingHigh, swingLow)) {
      smcBonus += 8.0; detectedPatterns += "CHOCH ";
   }
   if((direction == 1 && swingHigh > 0.0 && highs[n-1] > swingHigh) ||
      (direction == -1 && swingLow > 0.0 && lows[n-1] < swingLow)) {
      smcBonus += 3.0; detectedPatterns += "BOS ";
   }

   string candle = DetectAllCandles(highs, lows, closes, opens, n-1);
   if(candle != "NONE") {
      if(IsBullishCandlePattern(candle) && direction == 1) {
         smcBonus += 7.0; detectedPatterns += candle + " ";
      } else if(IsBearishCandlePattern(candle) && direction == -1) {
         smcBonus += 7.0; detectedPatterns += candle + " ";
      } else if(candle == "SPINNING_TOP" || candle == "DOJI") {
         smcBonus += 2.0; detectedPatterns += candle + " ";
      }
   }

   gEMAScalpSetup = DetectEMAScalpSetup(highs, lows, closes, opens, n, rsiVal, gEMA50, gEMA200, pip);
   if(gEMAScalpSetup == "pullback_buy" && direction == 1) {
      smcBonus += 8.0; detectedPatterns += "ScalpBuy ";
   }
   if(gEMAScalpSetup == "pullback_sell" && direction == -1) {
      smcBonus += 8.0; detectedPatterns += "ScalpSell ";
   }

   // --- COMPLETE CHART PATTERNS (30+ pattern detector) ---
   string chart = DetectAllChartPatterns(highs, lows, closes, n);
   if(chart != "NONE") {
      bool bullishPattern = (chart == "FALLING_WEDGE" || chart == "RISING_CHANNEL" ||
                             chart == "BULL_PENNANT" || chart == "TRIPLE_BOTTOM" ||
                             chart == "ROUNDING_BOTTOM" || chart == "V_BOTTOM" ||
                             chart == "CUP_HANDLE" || chart == "INV_H_SHOULDERS" ||
                             chart == "ASC_TRI");
      bool bearishPattern = (chart == "RISING_WEDGE" || chart == "FALLING_CHANNEL" ||
                             chart == "BEAR_PENNANT" || chart == "TRIPLE_TOP" ||
                             chart == "ROUNDING_TOP" || chart == "V_TOP" ||
                             chart == "INV_CUP_HANDLE" || chart == "H_SHOULDERS" ||
                             chart == "DESC_TRI");
      if((bullishPattern && direction == 1) || (bearishPattern && direction == -1)) {
         smcBonus += 6.0; detectedPatterns += chart + " ";
      } else if(chart == "SYM_TRI" || chart == "RECTANGLE" || chart == "BROADENING" ||
                chart == "DIAMOND_TOP" || chart == "DIAMOND_BOTTOM" || chart == "ISLAND_REVERSAL") {
         smcBonus += 4.0; detectedPatterns += chart + " ";
      }
   }

   if(EqualLiquiditySwept(highs, lows, n, direction)) {
      smcBonus += 5.0; detectedPatterns += "EqLiq ";
   }

   if(BreakoutRetest(highs, lows, closes, n, direction, swingHigh, swingLow)) {
      smcBonus += 6.0; detectedPatterns += "BkRet ";
   }
   if(TrendlineBreak(highs, lows, closes, n, direction)) {
      smcBonus += 6.0; detectedPatterns += "TrBrk ";
   }
   if(IsRejectionWick(highs, lows, closes, opens, n-1, true) && direction == 1) {
      smcBonus += 6.0; detectedPatterns += "Rej ";
   }
   if(IsRejectionWick(highs, lows, closes, opens, n-1, false) && direction == -1) {
      smcBonus += 6.0; detectedPatterns += "Rej ";
   }
   if(DetectDoublePattern(highs, lows, n, true) && direction == -1) {
      smcBonus += 6.0; detectedPatterns += "D-Top ";
   }
   if(DetectDoublePattern(highs, lows, n, false) && direction == 1) {
      smcBonus += 6.0; detectedPatterns += "D-Bot ";
   }

   double fib618 = GetFibonacciLevel(highs, lows, n, 0.618);
   double currentPrice = closes[n-1];
   double lastRange = highs[n-1] - lows[n-1];
   if(fib618 > 0.0 && lastRange > 0.0 && MathAbs(currentPrice - fib618) / lastRange < 0.5) {
      smcBonus += 5.0; detectedPatterns += "Fib ";
   }
   if(DetectOBRetest(highs, lows, closes, opens, direction, n)) {
      smcBonus += 5.0; detectedPatterns += "OB ";
   }
   if(amd.hasInversedFVG && amd.distributionDir == (direction == 1 ? "BUY" : "SELL")) {
      smcBonus += 10.0; detectedPatterns += "InvFVG ";
   }
   if(volSpike) {
      smcBonus += 3.0; detectedPatterns += "Vol ";
   }

   // --- CRT overlay: HTF key-candle sweep and close-back confirmation ---
   if(UseCRTLogic && gCRT_Valid) {
      double crtBuffer = MathMax(0.0, CRT_SweepBuffer) * pip;
      bool bearishCSD = (highs[n-1] > gCRT_High + crtBuffer && closes[n-1] < gCRT_High - crtBuffer);
      bool bullishCSD = (lows[n-1]  < gCRT_Low  - crtBuffer && closes[n-1] > gCRT_Low  + crtBuffer);
      int minutesSinceCRT = (gCRT_Time > 0) ? (int)((TimeCurrent() - gCRT_Time) / 60) : 999;
      double crtBonus = (minutesSinceCRT >= 0 && minutesSinceCRT < 90) ? 5.0 : 10.0;

      if(bearishCSD && direction == -1) {
         smcBonus += crtBonus; detectedPatterns += "CRT_CSD_Bear ";
         static datetime lastCRTBearBar = 0;
         datetime crtBar = iTime(symbol, SignalTF, 0);
         if(crtBar != lastCRTBearBar) {
            Print("CRT | Bearish CSD detected (Swept High)");
            lastCRTBearBar = crtBar;
         }
      }
      if(bullishCSD && direction == 1) {
         smcBonus += crtBonus; detectedPatterns += "CRT_CSD_Bull ";
         static datetime lastCRTBullBar = 0;
         datetime crtBar = iTime(symbol, SignalTF, 0);
         if(crtBar != lastCRTBullBar) {
            Print("CRT | Bullish CSD detected (Swept Low)");
            lastCRTBullBar = crtBar;
         }
      }
   }

   double adaptiveThreshold = AdaptiveEntryThreshold(goldMode, reg.volRatio, session);
   if(smcBonus > 0.0) {
      score += smcBonus;
      static datetime lastSMCPrintBar = 0;
      static string   lastSMCPrintSig = "";
      datetime smcBar = iTime(symbol, SignalTF, 0);
      string smcSig = StringFormat("%.1f|%s|%.1f", smcBonus, detectedPatterns, adaptiveThreshold);
      if(smcBar != lastSMCPrintBar || smcSig != lastSMCPrintSig) {
         PrintFormat("SMC 2.0 | score=%.1f bonus=%.1f patterns=%s adaptiveThr=%.1f",
                     score, smcBonus, detectedPatterns, adaptiveThreshold);
         lastSMCPrintBar = smcBar;
         lastSMCPrintSig = smcSig;
      }
   }

   // Signal engine completed a full pass ??? clear any halt state
   gEngineHalt   = "";
   gEngineLastOK = TimeCurrent();

   // Cache signal values for panel display (before armed gate so panel shows data even when disarmed)
   gCSc   = score;
   gCSMCBonus = smcBonus;
   gCSMCPatterns = detectedPatterns;
   gCAdaptiveThreshold = adaptiveThreshold;
   gCCandlePattern = candle;
   gCChartPattern = chart;
   gCPatternBar = TimeToString(iTime(symbol, SignalTF, 0), TIME_DATE|TIME_MINUTES);
   gCSetupReason = StringFormat("S:%.0f R:%s A:%.0fp", score, reg.type, atrPips);
   gCEMA  = ema20Cur;
   gCATR  = atrPips;
   gCAMD  = amd.manipulationDetected ? "MANIP" : (amd.isAccumulation ? "ACCUM" : "SCAN");
   gCSes  = session;
   gCSesDN= GetSessionDisplayName(session);
   gCDirS = (direction == 1) ? "BUY" : (direction == -1) ? "SELL" : "--";
   // AMD globals for GATES tab display
   gAMDManip   = amd.manipulationDetected;
   gAMDDistDir = amd.distributionDir;
   gAMDInvFVG  = amd.hasInversedFVG;
   gAMDAccum   = amd.isAccumulation;
   // Score sub-components for SIGNAL tab breakdown bars
   gScoreATR    = MathMin(25.0, atrPips * 2.5);
   gScoreRegime = ((reg.type=="trending_up"||reg.type=="trending_down")?25.0:10.0)*reg.strength;
   gScoreSpread = (spreadPips<=2)?20.0:(spreadPips<=5)?15.0:(spreadPips<=10)?10.0:5.0;
   gScoreSession= GetSessionQuality(session)*15.0;
   gScoreMomentum = MathMax(0.0,MathMin(15.0,score-gScoreATR-gScoreRegime-gScoreSpread-gScoreSession));
   // Rich SIGNAL-tab indicators (surface what the engine already computed)
   gCRegime    = reg.type;
   gCMomentum  = reg.momentum;
   gCStrength  = reg.strength;
   gCVolRatio  = reg.volRatio;
   gCRSI       = rsiVal;
   gCZone      = rsiZone;
   gCBBBreak   = breakoutDir;
   gCVolSpike  = volSpike;
   gCEMASlope  = emaSlope;
   gCSessQual  = GetSessionQuality(session);
   gCConv      = ConvictionLevel;
   gCooldownReady = (gCooldownBarsLeft<=0);
   // MTF bias via EMA20 slope on CLOSED bars only (shift=1 skips the forming bar).
   // _r[0] is now bar index 1 (most recent closed); indices match the old shift=0 layout.
   { ENUM_TIMEFRAMES _tfs[6]={PERIOD_M1,PERIOD_M5,PERIOD_M15,PERIOD_H1,PERIOD_H4,PERIOD_D1};
     for(int _t=0;_t<6;_t++){
        MqlRates _r[]; ArraySetAsSeries(_r,true);
        if(CopyRates(_Symbol,_tfs[_t],1,25,_r)>=23){
           double _k=2.0/21.0,_eN=_r[19].close,_e3=_r[22].close;
           for(int _i=18;_i>=0;_i--) _eN=_r[_i].close*_k+_eN*(1-_k);
           for(int _i=21;_i>=3;_i--) _e3=_r[_i].close*_k+_e3*(1-_k);
           double _slp=(_eN-_e3)/pip;
           gBias[_t]=(_slp>0.3)?1:(_slp<-0.3)?-1:0;
           gBiasEMA[_t]=(_r[0].close>_eN)?1:-1;   // price vs EMA20 for arrow column
        } else {
           gBias[_t]=0;
           gBiasEMA[_t]=0;
        }
     }
   }
   // Gate states for GATES tab (pipeline order; index 5 = Gate 5.5 MTF)
   double _g0mult=goldMode?Gold_MaxSpreadRatio:MaxSpreadRatio;
   double _g0ref=_g0mult*MathMax(atrPips,gInitialStopPips);
   gGate[0]=(spreadPips<=_g0ref);
   gGateVal[0]=StringFormat("%.1f <= %.1fp (x%.1f)",spreadPips,_g0ref,_g0mult);
   double _g1flr=MathMax(MinATRPips,GetNormalSpread(symbol));
   gGate[1]=(atrPips>=_g1flr);
   gGateVal[1]=StringFormat("%.1f >= %.1fp",atrPips,_g1flr);
   double _g2thr=adaptiveThreshold;
   // Gold_MinScore is a hard floor — adaptive threshold can only raise, never lower below it.
   if(goldMode && _g2thr < Gold_MinScore) _g2thr = Gold_MinScore;
   gGate[2]=(score>=_g2thr);
   gGateVal[2]=StringFormat("%.1f >= %.0f dyn",score,_g2thr);
   { double _cvBase=adaptiveThreshold;
     double _cvThr=_cvBase;
     if(ConvictionLevel=="high")      _cvThr=MathMax(_cvBase,80.0);
     if(ConvictionLevel=="very_high") _cvThr=MathMax(_cvBase,85.0);
     gGate[3]=(score>=_cvThr);
     gGateVal[3]=StringFormat("%.0f >= %.0f",score,_cvThr);
   }
   gGate[4]=((direction==1&&aboveEMA)||(direction==-1&&!aboveEMA));
   gGateVal[4]=(direction==1?"BUY-":(direction==-1?"SELL-":"--"))+(aboveEMA?"above":"below");
   // Gate 5.5 -- MTF bias agreement (same formula as the entry check)
   if(!UseMTFBiasGate){ gGate[5]=true; gGateVal[5]="off"; }
   else {
      int _m15=gBias[2];
      gGate[5]=(direction!=0 && (_m15==0 || _m15==direction));
      string _mS=(_m15==1)?"BUY":(_m15==-1)?"SELL":"NEUT";
      string _dS=(direction==1)?"BUY":(direction==-1)?"SELL":"NONE";
      gGateVal[5]=StringFormat("M15 %s vs %s",_mS,_dS);
   }
   int _g5n=CountPositionsBySymbol(symbol);
   gGate[6]=(_g5n<SamePairMax);
   gGateVal[6]=StringFormat("%d/%d %s",_g5n,SamePairMax,gGate[6]?"ok":"max");
   gGate[7]=!IsCorrelationBlocked(symbol);
   gGateVal[7]=gGate[7]?"clear":"blocked";
   gGate[8]=!marginEntryBlocked;
   gGateVal[8]=(margin<=0.0)?"n/a":StringFormat("%.0f%%",marginLevel);
   gGate[9]=!maxSimultaneousBlocked;
   gGateVal[9]=StringFormat("%d/%d",totalPositionsNow,MaxSimultaneous);
   gGatesPass=0;
   for(int _g=0;_g<10;_g++) if(gGate[_g]) gGatesPass++;
   LogSignalState(score, direction, reg.type, atrPips, spreadPips,
                  (gGatesPass >= 10 ? "" : FirstGateBlockReason()));

   double entryPx = 0.0, slPx = 0.0, tpPx = 0.0;
   double predStopMult = goldMode ? Gold_StopATRMult : InitialStopATRMult;
   double predStop = ATRStopEnabled ? atrPips * predStopMult : gInitialStopPips;
   predStop = MathMax(predStop, StopFloorPips(symbol, pip, spreadPips));
   if(goldMode && predStop < 12.0) predStop = 12.0;
   if(MaxStopPips > 0 && predStop > MaxStopPips) predStop = MaxStopPips;
   double predTPPips = ComputeTPPips(atrPips, predStop, reg.type, reg.momentum);

   if(score > 60.0) {
      if(direction == 1) {
         entryPx = ask;
         slPx = ask - predStop * pip;
         tpPx = (predTPPips > 0.0) ? ask + predTPPips * pip : 0.0;
      } else if(direction == -1) {
         entryPx = bid;
         slPx = bid + predStop * pip;
         tpPx = (predTPPips > 0.0) ? bid - predTPPips * pip : 0.0;
      }
   }

   double dEntry = (gDrawEntry > 0.0) ? gDrawEntry : entryPx;
   double dSL    = (gDrawSL > 0.0)    ? gDrawSL    : slPx;
   double dTP    = (gDrawTP > 0.0)    ? gDrawTP    : tpPx;
   int    dDir   = (gDrawDir != 0)    ? gDrawDir   : direction;
   ChartBridgePublish(dDir, score, dEntry, dSL, dTP);
   ChartBridgeSet("atr", atrPips);
   ChartBridgeSet("rsi", rsiVal);
   ChartBridgeSet("gates", (double)gGatesPass);
   ChartBridgeSet("regime", (double)RegimeBridgeCode(reg.type));
   ChartBridgeSet("spread", spreadPips);
   ChartBridgeSet("volratio", reg.volRatio);
   for(int _bi = 0; _bi < 6; _bi++)
      ChartBridgeSet("bias" + IntegerToString(_bi), (double)gBias[_bi]);

   if(DrawChartSignals) {
      string reason = gCSetupReason;
      bool relevantDraw = PredictionDrawRelevant(curBarTime, dDir, dEntry, dSL, dTP, pip);

      // Chart drawings are anchored to SignalTF bars. They refresh immediately
      // only when the setup/position geometry changes enough to matter.
      if(gDrawNewBar || relevantDraw) {
         ChartDraw(dDir, score, dEntry, dSL, dTP, swingHigh, swingLow,
                   detectedPatterns, atrPips, highs, lows, closes, opens, n, reason);
         RememberPredictionDraw(curBarTime, dDir, dEntry, dSL, dTP);
      }
   }

   // Armed gate: when DISARMED skip auto-entry (ManageTrails still runs above this point)
   if(!gArmed) { EntryBlocked("disarmed (tap ARM)", false); return; }
   if(weekendRiskWindow) { EntryBlocked("weekend risk window"); return; }
   if(highImpactNewsWindow) { EntryBlocked("high-impact news window"); return; }
   if(direction == 0) { EntryBlocked("no candle breakout/rejection direction", false); return; }

   // =====================================================================
   // ENTRY GATES (Spec ??6 in order)
   // =====================================================================

   // Bar gate: optional one-entry-per-M5-bar, plus a wall-clock throttle
   datetime curEntryBar = iTime(symbol, SignalTF, 0);
   if(OneEntryPerBar && curEntryBar == gLastEntryBarTime) { EntryBlocked("one entry per M5 bar", false); return; }
   if(MinSecsBetweenEntries > 0 && (TimeCurrent() - gLastEntryTime) < MinSecsBetweenEntries)
      { EntryBlocked(StringFormat("throttle: %ds between entries",MinSecsBetweenEntries), false); return; }

   // Concurrency + cooldown (both now configurable)
   if(gTrailCount >= MaxConcurrentTrades)
      { EntryBlocked(StringFormat("positions open %d >= MaxConcurrent %d",gTrailCount,MaxConcurrentTrades)); return; }
   if(gCooldownBarsLeft > 0)
      { EntryBlocked(StringFormat("cooldown: %d bar(s) left",gCooldownBarsLeft)); return; }
   // Gate 1 -- Spread/ATR ratio (??6 Gate 1) -- gold mode uses Gold_MaxSpreadRatio (matches panel)
   double ref = (atrPips > 0) ? atrPips : gInitialStopPips;
   double _sprMult = goldMode ? Gold_MaxSpreadRatio : MaxSpreadRatio;
   if(spreadPips > _sprMult * ref)
      { EntryBlocked(StringFormat("G1 spread %.1fp > %.1fp",spreadPips,_sprMult*ref), false); return; }

   // Gate 2 -- ATR floor (??6 Gate 2)
   double atrFloor = MathMax(MinATRPips, GetNormalSpread(symbol));
   if(atrPips < atrFloor)
      { EntryBlocked(StringFormat("G2 ATR %.1fp < floor %.1fp",atrPips,atrFloor), false); return; }

   // Gate 3 -- Score threshold (??6 Gate 3)
   // Gold_MinScore is a hard floor; adaptive threshold only raises, never lowers below it.
   double _gate3Thr = adaptiveThreshold;
   if(goldMode && _gate3Thr < Gold_MinScore) _gate3Thr = Gold_MinScore;
   if(score < _gate3Thr)
      { EntryBlocked(StringFormat("G3 score %.1f < dyn thr %.0f",score,_gate3Thr), false); return; }

   // Gate 4 -- Conviction level (??6 Gate 4)
   int extraSig  = 0;
   string dirStr = (direction == 1) ? "BUY" : "SELL";
   if(direction == 1) {
      if(rsiZone == "momentum_up") extraSig++;
      if(breakoutDir == "up")       extraSig++;
      if(emaSlope == "up")          extraSig++;
   } else {
      if(rsiZone == "momentum_down") extraSig++;
      if(breakoutDir == "down")       extraSig++;
      if(emaSlope == "down")          extraSig++;
   }
   if(amd.manipulationDetected && amd.distributionDir == dirStr) extraSig++;
   if(volSpike) extraSig++;

   double _convBase = adaptiveThreshold;
   double convScoreThr = _convBase;
   int    minExtra     = 0;
   if(ConvictionLevel == "high")      { convScoreThr = MathMax(_convBase, 80.0); minExtra = 2; }
   if(ConvictionLevel == "very_high") { convScoreThr = MathMax(_convBase, 85.0); minExtra = 3; }
   if(score < convScoreThr)
      { EntryBlocked(StringFormat("G4 conviction score %.1f < %.0f",score,convScoreThr)); return; }
   if(extraSig < minExtra)
      { EntryBlocked(StringFormat("G4 conviction extras %d < %d",extraSig,minExtra)); return; }

   // Gate 5 -- EMA alignment (??6 Gate 5)
   if(direction == 1  && !aboveEMA) { EntryBlocked("G5 BUY below EMA20", false); return; }
   if(direction == -1 &&  aboveEMA) { EntryBlocked("G5 SELL above EMA20", false); return; }

   // Gate 5.5 -- MTF Bias (M15 agreement)
   if(UseMTFBiasGate) {
      int m15Bias = gBias[2];   // gBias array: [M1,M5,M15,H1,H4,D1]
      if(m15Bias != 0 && m15Bias != direction) {
         EntryBlocked(StringFormat("G5.5 M15 bias %s vs entry %s",(m15Bias==1?"BUY":"SELL"),dirStr));
         return;
      }
   }

   // Gate 6 -- Same-pair limits (??6 Gate 6 / ??11.3)
   if(CountPositionsBySymbol(symbol) >= SamePairMax)
      { EntryBlocked(StringFormat("G6 same-pair %d/%d",CountPositionsBySymbol(symbol),SamePairMax)); return; }
   if(CumulativeRiskBySymbol(symbol, balance) >= SamePairRiskCap)
      { EntryBlocked("G6 same-pair risk cap"); return; }
   if(SamePairDirectionBlocked(symbol, direction))
      { EntryBlocked("G6 opposite position open (no hedge)"); return; }

   // Gate 7 -- Correlation block (??6 Gate 7 / ??11.4)
   if(IsCorrelationBlocked(symbol))
      { EntryBlocked("G7 correlated pair open"); return; }

   // Gate 8 -- Margin
   if(marginEntryBlocked)
      { EntryBlocked(StringFormat("G8 margin level %.0f%% < 200%%", marginLevel)); return; }

   // Gate 9 -- Max simultaneous positions
   if(maxSimultaneousBlocked)
      { EntryBlocked(StringFormat("G9 max simultaneous %d/%d", totalPositionsNow, MaxSimultaneous)); return; }

   string tradeAllowedWhy = "";
   if(!TradingAllowedForDirection(symbol, direction, tradeAllowedWhy))
      { EntryBlocked("trade disabled: " + tradeAllowedWhy); return; }

   // ATR spike gate (gold mode only): block entry during spike cooldown
   if(goldMode && gATRSpikeActive) {
      PrintFormat("ENTRY BLOCKED: ATR spike cooldown active ??? %d bars remaining", gATRSpikeBarsLeft);
      EntryBlocked(StringFormat("ATR spike cooldown %d bar(s)",gATRSpikeBarsLeft), false);
      return;
   }

   // =====================================================================
   // STOP CALCULATION (Spec ??8.1 / ??12 mechanical replacement)
   // stop_pips = atr_pips * InitialStopATRMult, clamped to [floor, 3*ATR]
   // =====================================================================
   double floorStop    = StopFloorPips(symbol, pip, spreadPips);

   double cstop;
   if(ATRStopEnabled) {
      // Untenable check (Spec ??8.1): cannot place valid SL
       if(floorStop > atrPips * 3.0)
          { EntryBlocked(StringFormat("untenable stop: floor %.1fp > 3xATR %.1fp",floorStop,atrPips*3.0)); return; }
      double activeStopMult = goldMode ? Gold_StopATRMult : InitialStopATRMult;
      double rawStop = atrPips * activeStopMult;
      double maxStop = atrPips * 3.0;
      cstop = MathMax(floorStop, MathMin(rawStop, maxStop));
   } else {
      cstop = MathMax(gInitialStopPips, floorStop);
   }
   if(goldMode && cstop < 12.0) cstop = 12.0;  // 12-pip minimum floor for gold low-ATR sessions
   cstop = MathMax(floorStop, cstop);
   if(goldMode && cstop < 12.0) cstop = 12.0;

   // Hard stop ceiling (min-loss guard): if a valid stop does not fit inside
   // MaxStopPips, the market is too wide for this scalp -- stand aside.
   // VETO, not clamp: clamping would plant the SL inside noise.
   if(MaxStopPips > 0 && cstop > MaxStopPips) {
      EntryBlocked(StringFormat("stop %.0fp > MaxStopPips %.0f (ATR %.0fp)",cstop,MaxStopPips,atrPips));
      return;
   }

   // =====================================================================
   // LOT SIZING (Spec ??9)
   // FIXED mode (panel toggle) trades gPanelLot and bypasses the % risk cap;
   // RISK% mode uses SizeLot and now prints WHY when it vetoes to 0.
   // =====================================================================
   double lot;
   if(!gPanelRisk) {
      lot = NormalizeVolumeDown(symbol, gPanelLot, true);
      if(lot <= 0) { EntryBlocked("FIXED lot outside broker/user limits"); return; }
   } else {
      double lotMult = GetSessionLotMult(session) *
                       GetRegimeSizeMult(reg.type, reg.momentum) *
                       GetTimeDecayMult(session, dtUTC.hour);
      lot = SizeLot(symbol, cstop, balance, lotMult);
      if(lot == 0.0) {
         double rpl = cstop * GetPipValue(symbol);
         double minTradable = NormalizeVolumeDown(symbol, MathMax(MinLot, SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN)), true);
         PrintFormat("ENTRY VETO (risk): min lot %.2f risks %.1f%% > MaxRiskPct %.1f%% | stop=%.0fp bal=%.2f "
                      "-- switch panel to FIXED or raise MaxRiskPct/lower stop.",
                      minTradable, (balance>0 ? (minTradable*rpl/balance*100.0) : 0.0), MaxRiskPct*100.0, cstop, balance);
         EntryBlocked("RISK% sizing veto (see journal)", false);
         return;
      }
   }

   // Spread-adaptive lot reduction (gold mode): cut size when spread widens vs normal
   if(goldMode) {
      double normSp = GetNormalSpread(symbol);
      if(normSp > 0 && spreadPips > normSp) {
         double spRatio = spreadPips / normSp;
         if(spRatio > 1.5) {
            double origLot = lot;
            lot = NormalizeVolumeDown(symbol, lot * 0.75, true);
            if(lot <= 0) { EntryBlocked("SPREAD-ADAPT volume veto"); return; }
            PrintFormat("SPREAD-ADAPT: spread=%.1fp normal=%.1fp ratio=%.2f ??? lot %.2f -> %.2f",
                        spreadPips, normSp, spRatio, origLot, lot);
         }
      }
   }

   // =====================================================================
   // AI COUNCIL ??? veto + size adjustment (only when it controls automation)
   // Fires at most once per fresh M5 bar (guarded above), and only on a
   // candidate that already cleared all mechanical gates. WebRequest is
   // blocking, so this deliberately never runs on ordinary ticks.
   // =====================================================================
   if(AICouncilCanRun() && gAICtl) {
      string aiCtx = AI_BuildGateContext(symbol, dirStr, score, reg.type,
                                         atrPips, spreadPips, cstop, lot);
      AICouncilRun(AI_SystemPrompt(), aiCtx, true);

      if(gAICR.responded == 0) {
         Print("AI COUNCIL: no provider responses ??? entry skipped (fail-safe).");
         EntryBlocked("AI COUNCIL: 0 responses (check WebRequest whitelist)", false);
         return;
      }
      if(gAICR.approvalPct < gAIApprovalPct) {
         PrintFormat("AI COUNCIL VETO: %d%% approve (< %d%%) ??? entry skipped.",
                     gAICR.approvalPct, gAIApprovalPct);
         EntryBlocked(StringFormat("AI COUNCIL veto %d%% < %d%%",gAICR.approvalPct,gAIApprovalPct), false);
         return;
      }
      // Approved: apply the size multiplier, then re-clamp to MaxRiskPct.
      double aiMult = gAICR.avgSizeMult;
      if(aiMult < gAIMinSizeMult) aiMult = gAIMinSizeMult;
      if(aiMult > gAIMaxSizeMult) aiMult = gAIMaxSizeMult;
      double aiLot = NormalizeVolumeDown(symbol, lot * aiMult, true);
      if(aiLot <= 0) { EntryBlocked("AI COUNCIL volume veto", false); return; }
      double riskPerLot = cstop * GetPipValue(symbol);
      double minTradable = NormalizeVolumeDown(symbol, MathMax(MinLot, SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN)), true);
      double vstep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      if(vstep <= 0) vstep = 0.01;
      while(gPanelRisk && aiLot > minTradable && (aiLot * riskPerLot / balance) > MaxRiskPct)
         aiLot = NormalizeVolumeDown(symbol, aiLot - vstep, true);
      if(gPanelRisk && (aiLot * riskPerLot / balance) > MaxRiskPct) { EntryBlocked("AI COUNCIL risk veto", false); return; }
      PrintFormat("AI COUNCIL APPROVE: %d%% approve ?? size x%.2f ?? lot %.2f -> %.2f",
                  gAICR.approvalPct, aiMult, lot, aiLot);
      lot = aiLot;
   }

   // =====================================================================
   // COMPUTE SL / TP PRICES (Spec ??13)
   // =====================================================================
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

   double tpPips = ComputeTPPips(atrPips, cstop, reg.type, reg.momentum);   // ATR-coupled or fixed (0 = disabled)
   double slPrice, tpPrice;
   if(direction == 1) {
      slPrice = NormalizeDouble(ask - cstop * pip, digits);
      tpPrice = (tpPips > 0) ? NormalizeDouble(ask + tpPips * pip, digits) : 0;
   } else {
      slPrice = NormalizeDouble(bid + cstop * pip, digits);
      tpPrice = (tpPips > 0) ? NormalizeDouble(bid - tpPips * pip, digits) : 0;
   }

   // =====================================================================
   // PLACE ORDER (Spec ??13)
   // =====================================================================
   string comment = StringFormat("MAARS V4|%s|sc=%.1f|%s|s=%.1fp|a=%.1fp",
                                  dirStr, score, reg.type, cstop, atrPips);
   gTrade.SetTypeFilling(PickFilling(symbol));   // ensure a fill mode the broker accepts
   double requestedEntry = (direction == 1) ? ask : bid;
   bool sent = SendOrderWithRetry(symbol, direction, lot, requestedEntry, cstop,
                                  tpPips, pip, digits, slPrice, tpPrice, comment, 3);
   if(!sent) {
      Print("MAARS V4 order FAILED: ", gTrade.ResultRetcodeDescription(),
            " lot=", lot, " SL=", slPrice, " score=", score);
      return;
   }

   double fillPrice = gTrade.ResultPrice();
   if(fillPrice <= 0.0) fillPrice = requestedEntry;
   RecordEntrySlippage(symbol, direction, requestedEntry, fillPrice, pip);
   ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   bid = SymbolInfoDouble(symbol, SYMBOL_BID);

   gDrawEntry = fillPrice;
   gDrawSL    = slPrice;
   gDrawTP    = tpPrice;
   gDrawDir   = direction;
   if(DrawChartSignals)
      ChartDraw(direction, score, gDrawEntry, gDrawSL, gDrawTP,
                swingHigh, swingLow, detectedPatterns, atrPips,
                highs, lows, closes, opens, n,
                StringFormat("S:%.0f R:%s A:%.0fp", score, reg.type, atrPips));
   RememberPredictionDraw(iTime(symbol, SignalTF, 0), direction, gDrawEntry, gDrawSL, gDrawTP);

   ulong ticket = ResolveFilledPositionTicket(symbol, direction);
   if(ticket == 0) {
      Print("MAARS V4 warning: order filled but position ticket could not be resolved; trailing not attached.");
      return;
   }

   // Initial peak at fill price so MFE starts at 0, not -spread
   double entryAskForTrail = (direction == 1) ? fillPrice : ask;
   double entryBidForTrail = (direction == 1) ? bid : fillPrice;
   double initPeak = fillPrice;

   // >>> DYNAMIC TRAIL <<< floor TrailMinPips, otherwise TrailATRMult x ATR (ATR5 in gold mode)
   double dynamicTrail = MathMax(TrailMinPips, TrailATRMult * atrPips);
   AddTrail(ticket, symbol, direction, entryAskForTrail, entryBidForTrail, spreadPips, initPeak, slPrice, pip,
            dynamicTrail, score);
   gLastEntryBarTime = curEntryBar;      // one-per-bar guard (when OneEntryPerBar)
   gLastEntryTime    = TimeCurrent();    // wall-clock throttle
   gLastBlock        = "";               // trace: entry went through

   PrintFormat("MAARS V4 ENTRY | %s %.2f %s | score=%.1f | regime=%s | "
               "stop=%.1fp | SL=%.5f | session=%s | rsi=%.1f | extra=%d",
               dirStr, lot, symbol, score, reg.type,
               cstop, slPrice, session, rsiVal, extraSig);

   // --- Per-trade stop-loss diagnostic ---
   double _pv     = GetPipValue(symbol);
   double _entry  = fillPrice;
   double _distPx = MathAbs(_entry - slPrice);
   double _riskUsd = cstop * _pv * lot;
   PrintFormat("ENTRY_SL | %s entry=%.5f SL_sent=%.5f | dist_px=%.5f dist_pips=%.2f risk_$=%.4f",
               dirStr, _entry, slPrice, _distPx, cstop, _riskUsd);
   PrintFormat("ENTRY_SL | atr_raw=%.5f atr_pips=%.2f stopmult=%.2f lot=%.2f pip=%.6f pipval=%.6f",
               atrValue, atrPips, (ATRStopEnabled ? (goldMode ? Gold_StopATRMult : InitialStopATRMult) : 0.0),
               lot, pip, _pv);

   // Read SL back from broker to confirm it was accepted
   bool _posOk = PositionSelectByTicket(ticket);
   if(!_posOk) _posOk = PositionSelect(symbol);
   if(_posOk) {
      double _brSL = PositionGetDouble(POSITION_SL);
      PrintFormat("SL_VERIFY | sent=%.5f broker=%.5f %s",
                  slPrice, _brSL,
                  (MathAbs(_brSL - slPrice) < pip * 0.5 ? "OK" : "*** MISMATCH ***"));
   } else {
      Print("SL_VERIFY | WARNING: cannot read position (ticket=", ticket, ") to verify SL");
   }
}

//+------------------------------------------------------------------+
//| EVIDENCE LEDGER -- one CSV row per closed trade                  |
//| File: <TerminalData>\MQL5\Files\MAARS\ledger_v4.csv              |
//| Opened per event and closed immediately (crash-safe append).     |
//+------------------------------------------------------------------+
void LedgerWrite(const string sym, const ulong posTicket, const string dirStr,
                 const double lot, const double entryPx, const double exitPx,
                 const string reason, const double capturedPips,
                 const double mfePips, const double maePips,
                 const double spreadPips, const int barsHeld, const double entryScore,
                 const double profit, const double swap, const double comm,
                 const double totalPnl, const string winLoss) {
   const string path = "MAARS\\ledger_v4.csv";
   FolderCreate("MAARS");   // no-op if the folder already exists
   ResetLastError();
   int fh = FileOpen(path, FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(fh == INVALID_HANDLE) {
      PrintFormat("LEDGER ERROR: cannot open %s (err=%d) -- row lost", path, GetLastError());
      return;
   }
   if(FileSize(fh) == 0)
      FileWriteString(fh, "close_time,symbol,ticket,dir,lot,entry_px,exit_px,reason,"
                          "captured_pips,mfe_pips,mae_pips,spread_entry_pips,bars_held,entry_score,"
                          "profit,swap,commission,total_pnl,win_loss\r\n");
   FileSeek(fh, 0, SEEK_END);
   FileWriteString(fh, StringFormat(
      "%s,%s,%I64u,%s,%.2f,%.5f,%.5f,%s,%.1f,%.1f,%.1f,%.1f,%d,%.1f,%.2f,%.2f,%.2f,%.2f,%s\r\n",
      TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS), sym, posTicket, dirStr,
      lot, entryPx, exitPx, reason, capturedPips, mfePips, maePips,
      spreadPips, barsHeld, entryScore, profit, swap, comm, totalPnl, winLoss));
   FileClose(fh);
}

//+------------------------------------------------------------------+
//| OnTradeTransaction -- log every closed trade with reason + P&L  |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest    &request,
                        const MqlTradeResult     &result) {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;

   long entry = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_INOUT) return;

   long dealMagic = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
   if(dealMagic != MagicNumber) {
      bool trackedClose = false;
      for(int i=0; i<gTrailCount; i++) {
         if(gTrails[i].ticket == trans.position) { trackedClose = true; break; }
      }
      if(!trackedClose) {
         for(int j=0; j<MAX_CLOSED_CACHE; j++) {
            if(gClosedCache[j].ticket == trans.position) { trackedClose = true; break; }
         }
      }
      if(!trackedClose) return;
   }

   string sym    = HistoryDealGetString(trans.deal,  DEAL_SYMBOL);
   double exitPx = HistoryDealGetDouble(trans.deal,  DEAL_PRICE);
   double profit = HistoryDealGetDouble(trans.deal,  DEAL_PROFIT);
   double swap   = HistoryDealGetDouble(trans.deal,  DEAL_SWAP);
   double comm   = HistoryDealGetDouble(trans.deal,  DEAL_COMMISSION);
   double vol    = HistoryDealGetDouble(trans.deal,  DEAL_VOLUME);
   long   reason = HistoryDealGetInteger(trans.deal, DEAL_REASON);
   double psz    = GetPipSize(sym);

   string rstr = "other";
   if(reason == DEAL_REASON_SL)     rstr = "SL";
   else if(reason == DEAL_REASON_TP)     rstr = "TP";
   else if(reason == DEAL_REASON_SO)     rstr = "StopOut";
   else if(reason == DEAL_REASON_EXPERT) rstr = "EA/Trail";
   else if(reason == DEAL_REASON_CLIENT) rstr = "Manual";

   // Locate entry data ??? check active trails first, then closed cache
   double entryPx = 0;
   double peakPx  = 0;
   int    openDir = 0;
   double mfePx   = 0;   // ledger tick MFE extreme
   double maePx   = 0;   // ledger tick MAE extreme
   double spdPips = 0;   // spread at entry
   int    bHeld   = 0;   // bars held
   double eScore  = 0;   // score at entry
   for(int i = 0; i < gTrailCount; i++) {
      if(gTrails[i].ticket == trans.position) {
         entryPx = (gTrails[i].direction == 1) ? gTrails[i].entryAsk : gTrails[i].entryBid;
         openDir = gTrails[i].direction;
         peakPx  = gTrails[i].peakPrice;
         mfePx   = gTrails[i].mfePrice;
         maePx   = gTrails[i].maePrice;
         spdPips = gTrails[i].spreadPips;
         bHeld   = gTrails[i].barsHeld;
         eScore  = gTrails[i].entryScore;
         break;
      }
   }
   if(entryPx == 0) {
      for(int j = 0; j < MAX_CLOSED_CACHE; j++) {
         if(gClosedCache[j].ticket == trans.position) {
            entryPx = gClosedCache[j].entryPx;
            openDir = gClosedCache[j].direction;
            peakPx  = gClosedCache[j].peakPx;
            mfePx   = gClosedCache[j].mfePx;
            maePx   = gClosedCache[j].maePx;
            spdPips = gClosedCache[j].spreadPips;
            bHeld   = gClosedCache[j].barsHeld;
            eScore  = gClosedCache[j].entryScore;
            break;
         }
      }
   }

   double pipMove  = (entryPx > 0 && psz > 0)
                     ? (openDir == 1 ? (exitPx - entryPx) / psz
                                     : (entryPx - exitPx) / psz)
                     : 0;
   double mfe      = (entryPx > 0 && peakPx > 0 && psz > 0)
                     ? (openDir == 1 ? (peakPx - entryPx) / psz
                                     : (entryPx - peakPx) / psz)
                     : 0;
   double totalPnl = profit + swap + comm;
   string dstr     = (openDir == 1) ? "BUY_close" : (openDir == -1) ? "SELL_close" : "?_close";
   string wl       = (totalPnl >= 0) ? "WIN" : "LOSS";

   PrintFormat("CLOSE | %s %s reason=%s | exit=%.5f entry=%.5f captured=%+.1fp mfe=%.1fp pnl=$%.4f lot=%.2f",
               wl, dstr, rstr, exitPx, entryPx, pipMove, mfe, totalPnl, vol);

   // Tick-accurate MFE / MAE for the evidence ledger (positive pips)
   double mfeTick = (entryPx > 0 && mfePx > 0 && psz > 0)
                    ? (openDir == 1 ? (mfePx - entryPx) / psz
                                    : (entryPx - mfePx) / psz)
                    : 0;
   double maeTick = (entryPx > 0 && maePx > 0 && psz > 0)
                    ? (openDir == 1 ? (entryPx - maePx) / psz
                                    : (maePx - entryPx) / psz)
                    : 0;
   if(mfeTick < 0) mfeTick = 0;
   if(maeTick < 0) maeTick = 0;
   string dOnly = (openDir == 1) ? "BUY" : (openDir == -1) ? "SELL" : "?";
   LedgerWrite(sym, trans.position, dOnly, vol, entryPx, exitPx, rstr,
               pipMove, mfeTick, maeTick, spdPips, bHeld, eScore,
               profit, swap, comm, totalPnl, wl);

   // Accumulate panel stats
   gSTot++;
   if(totalPnl >= 0){ gSWin++; gSWPips += MathAbs(pipMove); }
   else             { gSLos++; gSLPips += MathAbs(pipMove); }
   gSTodPL += totalPnl;

   if(MaxConsecutiveLosses > 0) {
      if(totalPnl < 0.0) {
         gConsecLosses++;
         if(gConsecLosses >= MaxConsecutiveLosses)
            TriggerRiskHalt(StringFormat("CIRCUIT BREAKER: %d consecutive losses", gConsecLosses));
      } else if(totalPnl > 0.0) {
         gConsecLosses = 0;
      }
   }

   // Start post-trade cooldown (configurable; 0 = re-enter immediately)
   gCooldownBarsLeft = CooldownBars;
   gLastCooldownBar  = iTime(_Symbol, SignalTF, 0);  // exit bar doesn't count

   if(sym == _Symbol && CountPositionsBySymbol(_Symbol) == 0) {
      gDrawEntry = 0.0;
      gDrawSL    = 0.0;
      gDrawTP    = 0.0;
      gDrawDir   = 0;
   }
}
//+------------------------------------------------------------------+
