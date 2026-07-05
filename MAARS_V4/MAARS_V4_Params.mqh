#ifndef MAARS_V4_PARAMS_MQH
#define MAARS_V4_PARAMS_MQH

#define PARAM_PAGES 13
#define PARAM_ROWS  6

bool gParamLoading = false;

string TFToString(ENUM_TIMEFRAMES tf){
   if(tf==PERIOD_M1) return "M1";
   if(tf==PERIOD_M5) return "M5";
   if(tf==PERIOD_M15) return "M15";
   if(tf==PERIOD_M30) return "M30";
   if(tf==PERIOD_H1) return "H1";
   if(tf==PERIOD_H4) return "H4";
   if(tf==PERIOD_D1) return "D1";
   return IntegerToString((int)tf);
}

ENUM_TIMEFRAMES ParseTF(string v){
   StringTrimLeft(v); StringTrimRight(v); StringToUpper(v);
   if(v=="M1") return PERIOD_M1;
   if(v=="M5") return PERIOD_M5;
   if(v=="M15") return PERIOD_M15;
   if(v=="M30") return PERIOD_M30;
   if(v=="H1") return PERIOD_H1;
   if(v=="H4") return PERIOD_H4;
   if(v=="D1") return PERIOD_D1;
   int n=(int)StringToInteger(v);
   if(n==1) return PERIOD_M1;
   if(n==5) return PERIOD_M5;
   if(n==15) return PERIOD_M15;
   if(n==30) return PERIOD_M30;
   if(n==60) return PERIOD_H1;
   if(n==240) return PERIOD_H4;
   if(n==1440) return PERIOD_D1;
   return PERIOD_M5;
}

string BoolText(bool v){ return v ? "true" : "false"; }

bool ParseBool(string v){
   StringTrimLeft(v); StringTrimRight(v); StringToUpper(v);
   return (v=="1" || v=="TRUE" || v=="ON" || v=="YES" || v=="Y");
}

string ParamFileName(){ return "MAARS\\params_v4.csv"; }

bool ParamHasOpenManagedPositions(){
   return (gTrailCount>0 || CountTotalPositions()>0);
}

void ParamApplyBEToOpen(){
   for(int i=0;i<gTrailCount;i++)
      if(!gTrails[i].beTriggered) gTrails[i].beTrigPips = BETriggerPips;
}

void ParamApplyTrailToOpen(){
   for(int i=0;i<gTrailCount;i++) {
      gTrails[i].trailPips = TrailPips;
      gTrails[i].trailManual = true;
   }
}

void ParamClampPanelLot(){
   if(MaxLot > 0 && MinLot > MaxLot) MaxLot = MinLot;
   double nl = NormalizeVolumeDown(_Symbol, gPanelLot, true);
   if(nl <= 0) nl = NormalizeVolumeDown(_Symbol, MathMax(MinLot, SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)), true);
   if(nl > 0) gPanelLot = nl;
}

string ParamPageName(int p){
   string n[PARAM_PAGES]={"STRATEGY","RISK","AUTO","STOPS A","STOPS B","TP/EXIT","EXIT/GATES","GATES","AMD/GOLD","GOLD","AI CORE","AI NET+","CRT"};
   if(p<0) p=0;
   if(p>=PARAM_PAGES) p=PARAM_PAGES-1;
   return n[p];
}

string ParamKey(const int idx){
   switch(idx){
      case 0: return "ScoreThreshold"; case 1: return "ConvictionLevel"; case 2: return "MagicNumber"; case 3: return "SignalTF"; case 4: return "AI Control"; case 5: return "AI FastOnly";
      case 6: return "BaseRiskPct"; case 7: return "MaxRiskPct"; case 8: return "MinLot"; case 9: return "MaxLot"; case 10: return "FixedLot"; case 11: return "DailyLossLimit";
      case 12: return "MaxConcurrent"; case 13: return "CooldownBars"; case 14: return "OneEntryPerBar"; case 15: return "MinSecsBetween";
      case 18: return "ATRStopEnabled"; case 19: return "InitialStopATR"; case 20: return "InitialStopPips"; case 21: return "BETriggerPips"; case 22: return "BELockMargin"; case 23: return "BrokerStopBuffer";
      case 24: return "MaxStopPips"; case 25: return "TrailPips"; case 26: return "TrailATRMult"; case 27: return "TrailMinPips"; case 28: return "TrailTighten"; case 29: return "TPEnabled";
      case 30: return "TPPips"; case 31: return "TPUseATR"; case 32: return "TPATRMult"; case 33: return "TPMinPips"; case 34: return "GateExitEnabled"; case 35: return "GateExitMinBars";
      case 36: return "GateExitScoreDrop"; case 37: return "ExitOnBiasFlip"; case 38: return "ExitOnEMALoss"; case 39: return "ExitConfirmBars"; case 40: return "ExitOnRegime"; case 41: return "MaxSpreadRatio";
      case 42: return "MinATRPips"; case 43: return "MaxSimultaneous"; case 44: return "SamePairMax"; case 45: return "SamePairRiskCap"; case 46: return "CorrelBlock"; case 47: return "MTFBiasGate";
      case 48: return "AMDScanCandles"; case 49: return "AMDAccumCandles"; case 50: return "AMDAccumATRMult"; case 51: return "AMDManipCandles"; case 52: return "AMDManipATRFrac"; case 53: return "GoldOptimized";
      case 54: return "Gold_StopATR"; case 55: return "Gold_BETrigger"; case 56: return "Gold_TrailPips"; case 57: return "Gold_SpreadRatio"; case 58: return "Gold_ATRSpike"; case 59: return "Gold_SpikeBars";
      case 60: return "AICouncil_On"; case 61: return "AI ApprovalPct"; case 62: return "AI MinSize"; case 63: return "AI MaxSize"; case 64: return "AI TimeoutMs"; case 65: return "AI Temp";
      case 66: return "AI UseProxy"; case 67: return "AI ProxyURL"; case 68: return "AI ExtraCtx"; case 69: return "Gold_MinScore"; case 70: return "CandleBreakBuf";
      case 72: return "UseCRTLogic"; case 73: return "CRT_Timeframe"; case 74: return "CRT_StartHourUTC"; case 75: return "CRT_SweepBuf"; case 76: return "DrawCRTLevels"; case 77: return "CRT_LineWidth";
   }
   return "";
}

string ParamVal(const int idx){
   switch(idx){
      case 0: return DoubleToString(ScoreThreshold,1); case 1: return ConvictionLevel; case 2: return IntegerToString(MagicNumber); case 3: return TFToString(SignalTF); case 4: return BoolText(gAIControlStart); case 5: return BoolText(gAIFastOnly);
      case 6: return DoubleToString(BaseRiskPct,4); case 7: return DoubleToString(MaxRiskPct,4); case 8: return DoubleToString(MinLot,2); case 9: return DoubleToString(MaxLot,2); case 10: return DoubleToString(FixedLot,2); case 11: return DoubleToString(DailyLossLimit,4);
      case 12: return IntegerToString(MaxConcurrentTrades); case 13: return IntegerToString(CooldownBars); case 14: return BoolText(OneEntryPerBar); case 15: return IntegerToString(MinSecsBetweenEntries);
      case 18: return BoolText(ATRStopEnabled); case 19: return DoubleToString(InitialStopATRMult,2); case 20: return DoubleToString(InitialStopPips,1); case 21: return DoubleToString((gGoldOverrideActive?gGoldPrevBETriggerPips:BETriggerPips),1); case 22: return DoubleToString(BELockMargin,1); case 23: return DoubleToString(BrokerStopBuffer,1);
      case 24: return DoubleToString(MaxStopPips,1); case 25: return DoubleToString((gGoldOverrideActive?gGoldPrevTrailPips:TrailPips),1); case 26: return DoubleToString(TrailATRMult,2); case 27: return DoubleToString(TrailMinPips,1); case 28: return BoolText(TrailTightenLive); case 29: return BoolText(TPEnabled);
      case 30: return DoubleToString(TPPips,1); case 31: return BoolText(TPUseATR); case 32: return DoubleToString(TPATRMult,2); case 33: return DoubleToString(TPMinPips,1); case 34: return BoolText(GateBasedExitEnabled); case 35: return IntegerToString(GateExitMinBars);
      case 36: return DoubleToString(GateExitScoreDrop,1); case 37: return BoolText(ExitOnBiasFlip); case 38: return BoolText(ExitOnEMALoss); case 39: return IntegerToString(ExitConfirmBars); case 40: return BoolText(ExitOnRegimeChange); case 41: return DoubleToString(MaxSpreadRatio,2);
      case 42: return DoubleToString(MinATRPips,1); case 43: return IntegerToString(MaxSimultaneous); case 44: return IntegerToString(SamePairMax); case 45: return DoubleToString(SamePairRiskCap,4); case 46: return BoolText(EnableCorrelBlock); case 47: return BoolText(UseMTFBiasGate);
      case 48: return IntegerToString(AMDScanCandles); case 49: return IntegerToString(AMDAccumCandles); case 50: return DoubleToString(AMDAccumATRMult,2); case 51: return IntegerToString(AMDManipCandles); case 52: return DoubleToString(AMDManipMinATRFrac,2); case 53: return BoolText(GoldOptimized);
      case 54: return DoubleToString(Gold_StopATRMult,2); case 55: return DoubleToString(Gold_BETriggerPips,1); case 56: return DoubleToString(Gold_TrailPips,1); case 57: return DoubleToString(Gold_MaxSpreadRatio,2); case 58: return DoubleToString(Gold_ATRSpikeMult,2); case 59: return IntegerToString(Gold_ATRSpikeBars);
      case 60: return BoolText(gAICouncilOn); case 61: return IntegerToString(gAIApprovalPct); case 62: return DoubleToString(gAIMinSizeMult,2); case 63: return DoubleToString(gAIMaxSizeMult,2); case 64: return IntegerToString(gAITimeoutMs); case 65: return DoubleToString(gAITemp,2);
      case 66: return BoolText(gAIUseProxy); case 67: return gAIProxyURL; case 68: return gAIExtraCtx; case 69: return DoubleToString(Gold_MinScore,1); case 70: return DoubleToString(CandleBreakBufferPips,1);
      case 72: return BoolText(UseCRTLogic); case 73: return TFToString(CRT_Timeframe); case 74: return IntegerToString(CRT_StartHourUTC); case 75: return DoubleToString(CRT_SweepBuffer,1); case 76: return BoolText(DrawCRTLevels); case 77: return IntegerToString(CRT_LineWidth);
   }
   return "";
}

void ParamSave(){
   FolderCreate("MAARS");
   int fh = FileOpen(ParamFileName(), FILE_WRITE|FILE_CSV|FILE_ANSI, '\t');
   if(fh == INVALID_HANDLE) {
      Print("PARAM SAVE failed: ", GetLastError());
      return;
   }
   for(int i=0;i<PARAM_PAGES*PARAM_ROWS;i++){
      if(ParamKey(i)=="") continue;
      FileWrite(fh, i, ParamVal(i));
   }
   FileClose(fh);
}

void ParamSet(const int idx,string v){
   StringTrimLeft(v); StringTrimRight(v);
   if(ParamKey(idx)=="") return;

   switch(idx){
      case 0: ScoreThreshold=MathMax(0,MathMin(100,StringToDouble(v))); break;
      case 1: ConvictionLevel=v; break;
      case 2: {
         int m=(int)StringToInteger(v);
         if(m<=0) { Print("PARAM: MagicNumber must be > 0."); break; }
         if(m!=MagicNumber && ParamHasOpenManagedPositions()) {
            Print("PARAM: MagicNumber change blocked while EA positions are open.");
            break;
         }
         MagicNumber=m; gTrade.SetExpertMagicNumber(MagicNumber); break;
      }
      case 3: {
         ENUM_TIMEFRAMES tf=ParseTF(v);
         if(tf!=SignalTF && gTrailCount>0) {
            Print("PARAM: SignalTF change blocked while tracked positions are open.");
            break;
         }
         SignalTF=tf; gLastEntryBarTime=0; gLastTrailBarTime=0; gLastCooldownBar=0; break;
      }
      case 4: gAIControlStart=ParseBool(v); gAICtl=(gAIControlStart && AICouncilCanRun()); break;
      case 5: gAIFastOnly=ParseBool(v); break;
      case 6: BaseRiskPct=MathMax(0,StringToDouble(v)); break;
      case 7: MaxRiskPct=MathMax(0,StringToDouble(v)); break;
      case 8: MinLot=MathMax(0,StringToDouble(v)); ParamClampPanelLot(); break;
      case 9: MaxLot=MathMax(0,StringToDouble(v)); ParamClampPanelLot(); break;
      case 10: FixedLot=MathMax(0,StringToDouble(v)); break;
      case 11: DailyLossLimit=StringToDouble(v); break;
      case 12: MaxConcurrentTrades=MathMax(1,(int)StringToInteger(v)); break;
      case 13: CooldownBars=MathMax(0,(int)StringToInteger(v)); break;
      case 14: OneEntryPerBar=ParseBool(v); break;
      case 15: MinSecsBetweenEntries=MathMax(0,(int)StringToInteger(v)); break;
      case 18: ATRStopEnabled=ParseBool(v); break;
      case 19: InitialStopATRMult=MathMax(0,StringToDouble(v)); break;
      case 20: InitialStopPips=MathMax(0.1,StringToDouble(v)); break;
      case 21: {
         double be=MathMax(0.1,StringToDouble(v));
         if(UseGoldMode(_Symbol) && gGoldOverrideActive) {
            gGoldPrevBETriggerPips=be;
            BETriggerPips=Gold_BETriggerPips;
         } else {
            BETriggerPips=be;
         }
         ParamApplyBEToOpen();
         break;
      }
      case 22: BELockMargin=MathMax(0,StringToDouble(v)); break;
      case 23: BrokerStopBuffer=MathMax(0,StringToDouble(v)); break;
      case 24: MaxStopPips=MathMax(0,StringToDouble(v)); break;
      case 25: {
         double tr=MathMax(0.1,StringToDouble(v));
         if(UseGoldMode(_Symbol) && gGoldOverrideActive) {
            gGoldPrevTrailPips=tr;
            TrailPips=Gold_TrailPips;
         } else {
            TrailPips=tr;
         }
         ParamApplyTrailToOpen();
         break;
      }
      case 26: TrailATRMult=MathMax(0,StringToDouble(v)); break;
      case 27: TrailMinPips=MathMax(0.1,StringToDouble(v)); break;
      case 28: TrailTightenLive=ParseBool(v); break;
      case 29: TPEnabled=ParseBool(v); break;
      case 30: TPPips=MathMax(0,StringToDouble(v)); break;
      case 31: TPUseATR=ParseBool(v); break;
      case 32: TPATRMult=MathMax(0,StringToDouble(v)); break;
      case 33: TPMinPips=MathMax(0,StringToDouble(v)); break;
      case 34: GateBasedExitEnabled=ParseBool(v); break;
      case 35: GateExitMinBars=MathMax(0,(int)StringToInteger(v)); break;
      case 36: GateExitScoreDrop=MathMax(0,StringToDouble(v)); break;
      case 37: ExitOnBiasFlip=ParseBool(v); break;
      case 38: ExitOnEMALoss=ParseBool(v); break;
      case 39: ExitConfirmBars=MathMax(1,(int)StringToInteger(v)); break;
      case 40: ExitOnRegimeChange=ParseBool(v); break;
      case 41: MaxSpreadRatio=MathMax(0,StringToDouble(v)); break;
      case 42: MinATRPips=MathMax(0,StringToDouble(v)); break;
      case 43: MaxSimultaneous=MathMax(1,(int)StringToInteger(v)); break;
      case 44: SamePairMax=MathMax(1,(int)StringToInteger(v)); break;
      case 45: SamePairRiskCap=MathMax(0,StringToDouble(v)); break;
      case 46: EnableCorrelBlock=ParseBool(v); break;
      case 47: UseMTFBiasGate=ParseBool(v); break;
      case 48: AMDScanCandles=MathMax(5,(int)StringToInteger(v)); break;
      case 49: AMDAccumCandles=MathMax(2,(int)StringToInteger(v)); break;
      case 50: AMDAccumATRMult=MathMax(0,StringToDouble(v)); break;
      case 51: AMDManipCandles=MathMax(1,(int)StringToInteger(v)); break;
      case 52: AMDManipMinATRFrac=MathMax(0,StringToDouble(v)); break;
      case 53: GoldOptimized=ParseBool(v); break;
      case 54: Gold_StopATRMult=MathMax(0,StringToDouble(v)); break;
      case 55: Gold_BETriggerPips=MathMax(0.1,StringToDouble(v)); if(UseGoldMode(_Symbol)){ BETriggerPips=Gold_BETriggerPips; ParamApplyBEToOpen(); } break;
      case 56: Gold_TrailPips=MathMax(0.1,StringToDouble(v)); if(UseGoldMode(_Symbol)){ TrailPips=Gold_TrailPips; ParamApplyTrailToOpen(); } break;
      case 57: Gold_MaxSpreadRatio=MathMax(0,StringToDouble(v)); break;
      case 58: Gold_ATRSpikeMult=MathMax(0,StringToDouble(v)); break;
      case 59: Gold_ATRSpikeBars=MathMax(0,(int)StringToInteger(v)); break;
      case 60: gAICouncilOn=ParseBool(v); AICouncilInit(); break;
      case 61: gAIApprovalPct=MathMax(0,MathMin(100,(int)StringToInteger(v))); break;
      case 62: gAIMinSizeMult=MathMax(0.01,StringToDouble(v)); if(gAIMaxSizeMult<gAIMinSizeMult) gAIMaxSizeMult=gAIMinSizeMult; break;
      case 63: gAIMaxSizeMult=MathMax(gAIMinSizeMult,StringToDouble(v)); break;
      case 64: gAITimeoutMs=MathMax(500,(int)StringToInteger(v)); break;
      case 65: gAITemp=MathMax(0.0,MathMin(2.0,StringToDouble(v))); break;
      case 66: gAIUseProxy=ParseBool(v); AICouncilInit(); break;
      case 67: gAIProxyURL=v; AICouncilInit(); break;
      case 68: gAIExtraCtx=v; break;
      case 69: Gold_MinScore=MathMax(0,MathMin(100,StringToDouble(v))); break;
      case 70: CandleBreakBufferPips=MathMax(0,StringToDouble(v)); break;
      case 72: UseCRTLogic=ParseBool(v); break;
      case 73: CRT_Timeframe=ParseTF(v); break;
      case 74: CRT_StartHourUTC=MathMax(0,MathMin(23,(int)StringToInteger(v))); break;
      case 75: CRT_SweepBuffer=MathMax(0,StringToDouble(v)); break;
      case 76: DrawCRTLevels=ParseBool(v); break;
      case 77: CRT_LineWidth=MathMax(1,MathMin(5,(int)StringToInteger(v))); break;
   }

   if(!gParamLoading) ParamSave();
}

void ParamLoad(){
   int fh = FileOpen(ParamFileName(), FILE_READ|FILE_CSV|FILE_ANSI, '\t');
   if(fh == INVALID_HANDLE) {
      Print("PARAM LOAD: no ", ParamFileName(), " found; using input defaults and creating it.");
      ParamSave();
      return;
   }
   gParamLoading = true;
   while(!FileIsEnding(fh)){
      int idx = (int)FileReadInteger(fh);
      if(FileIsEnding(fh)) break;
      string val = FileReadString(fh);
      ParamSet(idx,val);
   }
   gParamLoading = false;
   FileClose(fh);
   ParamSave(); // backfill newly added keys while preserving loaded values
}

void PanelBuildParams(int cy,int cBot,int x,int W,int PAD,int CW){
   int ix=x+PAD, ir=x+W-PAD, rowH=35;
   _L(PP+"PM_H","PARAMETERS", ix, cy+2, C_MT, 7, 0);
   _LR(PP+"PM_P",StringFormat("%s  %d/%d",ParamPageName(gParamPage),gParamPage+1,PARAM_PAGES), ir, cy+2, C_ACC, 7, 0);
   cy += 20;
   int labelW = 154, editW = CW-labelW-8;
   for(int r=0;r<PARAM_ROWS;r++){
      int idx=gParamPage*PARAM_ROWS+r;
      string k=ParamKey(idx);
      if(k=="") continue;
      int yy=cy+r*rowH;
      _R(PP+"PM_BG"+IntegerToString(r), ix, yy, CW, 29, C_CARD, 0);
      _L(PP+"PM_K"+IntegerToString(r), k, ix+10, yy+10, C_DIM, 7, 0);
      _E(PP+"PM_E"+IntegerToString(r), ParamVal(idx), ix+labelW, yy+5, editW, 20, 0);
   }
   int by = MathMin(cBot-36, cy+PARAM_ROWS*rowH+6);
   _B(PP+"PM_PREV","<", ix, by, 42, 28, C_BTN, C_TXT, 0, 10);
   _B(PP+"PM_NEXT",">", ix+48, by, 42, 28, C_BTN, C_TXT, 0, 10);
   _B(PP+"PM_RST","LOAD INPUTS", ir-92, by, 92, 28, C_BTN, C_YLW, 0, 7);
}

#endif
