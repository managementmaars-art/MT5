//+------------------------------------------------------------------+
//| Extracted include for MAARS_V4.mq5                                |
//| This file is included textually and relies on host EA globals.     |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| PANEL — colours, helpers, create/update/destroy                  |
//+------------------------------------------------------------------+
#define PP       "M_"           // chart-object name prefix
#define SB_W     210            // sidebar width px (legacy, for _SS/_SD helpers)
// unified tabbed panel
#define PW       344            // panel width px
#define PANELTB  40             // title bar height
#define TABSH    34             // tab strip height
#define SBH2     34             // status bar height
#define PFONT    "Arial" // guaranteed on all Windows; original design used "IBM Plex Mono"
// colour palette — exact values from MAARS Compact Panel.dc.html
#define C_BG    ((color)C'11,16,22')    // #0b1016 panel bg
#define C_HDR   ((color)C'13,20,28')    // #0d141c tab strip / dark panel
#define C_CARD  ((color)C'16,24,34')    // #101822 card bg
#define C_CARD2 ((color)C'10,16,23')    // #0a1017 input / inner bg
#define C_SEC   ((color)C'22,32,43')    // #16202b bar track
#define C_DIV   ((color)C'30,39,51')    // #1e2733 card border
#define C_BRD2  ((color)C'40,51,64')    // #283340 input border
#define C_BORD  ((color)C'35,46,59')    // #232e3b panel outer border
#define C_TXT   ((color)C'232,238,244')  // #e8eef4 primary text
#define C_MT    ((color)C'174,185,197')  // #aeb9c5 muted
#define C_MT2   ((color)C'154,167,181')  // #9aa7b5 muted-2
#define C_DIM   ((color)C'100,114,130')  // #647282 dim label
#define C_DIM2  ((color)C'90,104,119')   // #5a6877 dim-2 / off value
#define C_ACC   ((color)C'61,215,196')   // #3dd7c4 accent teal
#define C_GRN   ((color)C'47,191,107')   // #2fbf6b armed / solid green
#define C_GRN2  ((color)C'74,222,128')   // #4ade80 bright green
#define C_RED   ((color)C'229,72,77')    // #e5484d red
#define C_RED2  ((color)C'248,113,113')  // #f87171 bright red
#define C_YLW   ((color)C'230,177,94')   // #e6b15e amber
#define C_BLU   ((color)C'40,130,240')
#define C_BTN   ((color)C'20,27,36')     // #141b24 button bg

// ════════════════════════════════════════════════════════════════════
//  RETAINED-MODE CANVAS RENDERER
//  The whole panel is composited onto one anti-aliased CCanvas bitmap so
//  we get rounded corners / gradients that native chart objects can't do.
//  The _R/_L/_LR/_B helpers keep their old signatures but now record a
//  "widget" instead of creating a chart object; PanelPaint() draws them.
//  Editable fields (_E) stay real OBJ_EDIT objects layered on top.
// ════════════════════════════════════════════════════════════════════
#define WT_RECT  0
#define WT_LBL   1
#define WT_RLBL  2
#define WT_BTN   3
#define CV_NAME  "M_CANVAS"

struct Wgt {
   string name;
   int    type;
   int    x,y,w,h;   // absolute chart coords (corner LEFT_UPPER)
   color  bg, cl;
   int    sz;
   string text;
};
Wgt     gWg[600];
int     gWgN     = 0;
CCanvas gCv;
bool    gCvReady = false;
int     gPanelW  = 0, gPanelH = 0;

int  _wFind(string n){ for(int i=0;i<gWgN;i++) if(gWg[i].name==n) return i; return -1; }
int  _wW(string n){ int k=_wFind(n); return (k>=0) ? gWg[k].w : 0; }   // read stored widget width
int  _wPut(string n){ int k=_wFind(n); if(k<0){ k=gWgN; if(gWgN<600) gWgN++; else { static bool _warned=false; if(!_warned){ Print("PANEL WARNING: widget overflow (600) — increase gWg[] array size."); _warned=true; } k=599; gWg[k].name=n; } } return k; }

// ── record helpers (retained mode) ──
void _R(string n,int x,int y,int w,int h,color bg,int cr=0){
   int k=_wPut(n); gWg[k].type=WT_RECT; gWg[k].x=x; gWg[k].y=y; gWg[k].w=w; gWg[k].h=h; gWg[k].bg=bg;
}
void _L(string n,string t,int x,int y,color cl,int sz=7,int cr=0){
   int k=_wPut(n); gWg[k].type=WT_LBL; gWg[k].x=x; gWg[k].y=y; gWg[k].cl=cl; gWg[k].sz=sz; gWg[k].text=t;
}
void _LR(string n,string t,int x,int y,color cl,int sz=7,int cr=0){
   int k=_wPut(n); gWg[k].type=WT_RLBL; gWg[k].x=x; gWg[k].y=y; gWg[k].cl=cl; gWg[k].sz=sz; gWg[k].text=t;
}
void _B(string n,string t,int x,int y,int w,int h,color bg,color cl,int cr=0,int sz=8){
   int k=_wPut(n); gWg[k].type=WT_BTN; gWg[k].x=x; gWg[k].y=y; gWg[k].w=w; gWg[k].h=h;
   gWg[k].bg=bg; gWg[k].cl=cl; gWg[k].sz=sz; gWg[k].text=t;
}
// Editable field stays a real OBJ_EDIT, layered above the canvas
void _E(string n,string t,int x,int y,int w,int h,int cr=0){
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_EDIT,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,0);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);     ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetString (0,n,OBJPROP_TEXT,t);
   ObjectSetString (0,n,OBJPROP_FONT,"Arial");
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,C_BTN);
   ObjectSetInteger(0,n,OBJPROP_COLOR,C_TXT);
   ObjectSetInteger(0,n,OBJPROP_BORDER_COLOR,C_DIV);
   ObjectSetInteger(0,n,OBJPROP_ALIGN,ALIGN_CENTER);
   ObjectSetInteger(0,n,OBJPROP_READONLY,false);     // explicitly editable
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);        // hide from object list only (not chart)
   ObjectSetInteger(0,n,OBJPROP_ZORDER,100);         // above the canvas (z=50)
}

// ── live-update helpers now mutate the retained widget ──
void _LT(string n,string t){ int k=_wFind(n); if(k>=0) gWg[k].text=t; else if(ObjectFind(0,n)>=0) ObjectSetString(0,n,OBJPROP_TEXT,t); }
void _LC(string n,color c){  int k=_wFind(n); if(k>=0) gWg[k].cl=c; }
void _BC(string n,color c){  int k=_wFind(n); if(k>=0) gWg[k].bg=c; }
void _RW(string n,int w){    int k=_wFind(n); if(k>=0) gWg[k].w=w; }   // live bar-width update
void _ET(string n,string t){ if(ObjectFind(0,n)>=0) ObjectSetString(0,n,OBJPROP_TEXT,t); }

// ── canvas primitives ──
int _radiusFor(const int wdt,const int hgt,const string nm){
   if(StringFind(nm,"PBR")>=0 || StringFind(nm,"PBG")>=0) return 14; // outer shell (design)
   if(hgt<=3)          return 0;        // dividers / underlines / tab marker
   if(wdt>=PW-2)       return 0;        // full-panel structural bands (title/tab/status)
   if(hgt<=14)         return hgt/2;    // bars & pills → rounded caps
   return 7;                             // cards & buttons
}
void cvRR(int x,int y,int w,int h,int r,color c){
   if(w<=0||h<=0) return;
   uint a=ColorToARGB(c,255);
   if(r<=0){ gCv.FillRectangle(x,y,x+w-1,y+h-1,a); return; }
   if(r>w/2) r=w/2;  if(r>h/2) r=h/2;
   gCv.FillRectangle(x+r,   y,       x+w-1-r, y+h-1,   a);
   gCv.FillRectangle(x,     y+r,     x+w-1,   y+h-1-r, a);
   gCv.FillCircle(x+r,      y+r,      r, a);
   gCv.FillCircle(x+w-1-r,  y+r,      r, a);
   gCv.FillCircle(x+r,      y+h-1-r,  r, a);
   gCv.FillCircle(x+w-1-r,  y+h-1-r,  r, a);
}
// Rounded rect with a 1px border ring (border-colored rect + inset fill)
void cvRRb(int x,int y,int w,int h,int r,color fill,color border){
   cvRR(x,   y,   w,   h,   r,                 border);
   cvRR(x+1, y+1, w-2, h-2, (r>0?r-1:0),       fill);
}
// Scale a colour's brightness (f<1 darkens) — for auto button gradients
color cvDim(color c,double f){
   int r=(int)MathMin(255,(c&0xFF)*f), g=(int)MathMin(255,((c>>8)&0xFF)*f), b=(int)MathMin(255,((c>>16)&0xFF)*f);
   return (color)(r|(g<<8)|(b<<16));
}
// Vertical gradient rounded rect (top→bottom), rounded corners via circle inset
void cvGradV(int x,int y,int w,int h,int r,color top,color bot){
   if(w<=0||h<=0) return;
   if(r>w/2) r=w/2;  if(r>h/2) r=h/2;
   int tR=top&0xFF,tG=(top>>8)&0xFF,tB=(top>>16)&0xFF;
   int bR=bot&0xFF,bG=(bot>>8)&0xFF,bB=(bot>>16)&0xFF;
   for(int i=0;i<h;i++){
      double f=(h>1)?(double)i/(h-1):0.0;
      color c=(color)(((int)(tR+(bR-tR)*f))|(((int)(tG+(bG-tG)*f))<<8)|(((int)(tB+(bB-tB)*f))<<16));
      uint a=ColorToARGB(c,255);
      int inset=0;
      if(r>0){
         if(i<r){ int dy=r-i;        inset=r-(int)MathSqrt((double)MathMax(0,r*r-dy*dy)); }
         else if(i>=h-r){ int dy=i-(h-1-r); inset=r-(int)MathSqrt((double)MathMax(0,r*r-dy*dy)); }
      }
      gCv.FillRectangle(x+inset, y+i, x+w-1-inset, y+i, a);
   }
}
// Horizontal gradient rounded rect (left→right) — for the score fill bar
void cvGradH(int x,int y,int w,int h,int r,color lft,color rgt){
   if(w<=0||h<=0) return;
   if(r>w/2) r=w/2;  if(r>h/2) r=h/2;
   int lR=lft&0xFF,lG=(lft>>8)&0xFF,lB=(lft>>16)&0xFF;
   int rR=rgt&0xFF,rG=(rgt>>8)&0xFF,rB=(rgt>>16)&0xFF;
   for(int i=0;i<w;i++){
      double f=(w>1)?(double)i/(w-1):0.0;
      color c=(color)(((int)(lR+(rR-lR)*f))|(((int)(lG+(rG-lG)*f))<<8)|(((int)(lB+(rB-lB)*f))<<16));
      uint a=ColorToARGB(c,255);
      int inset=0;
      if(r>0){
         if(i<r){ int dx=r-i;        inset=r-(int)MathSqrt((double)MathMax(0,r*r-dx*dx)); }
         else if(i>=w-r){ int dx=i-(w-1-r); inset=r-(int)MathSqrt((double)MathMax(0,r*r-dx*dx)); }
      }
      gCv.FillRectangle(x+i, y+inset, x+i, y+h-1-inset, a);
   }
}
void cvText(int x,int y,string t,color c,int sz,bool right){
   gCv.FontSet("Arial", -sz*10);    // Arial guaranteed on all Windows — "IBM Plex Mono" may not be installed
   gCv.TextOut(x, y, t, ColorToARGB(c,255), (right?TA_RIGHT:TA_LEFT)|TA_TOP);
}
void cvTextC(int cx,int cy,string t,color c,int sz){
   gCv.FontSet("Arial", -sz*10);
   int tw=gCv.TextWidth(t), th=gCv.TextHeight(t);
   gCv.TextOut(cx-tw/2, cy-th/2, t, ColorToARGB(c,255), TA_LEFT|TA_TOP);
}
// Measure real pixel width of text at a given size (used to place adjacent
// elements so nothing ever overlaps regardless of the font's metrics).
int cvTW(string t,int sz){
   if(!gCvReady) return (int)(StringLen(t)*sz*0.62);
   gCv.FontSet("Arial", -sz*10);
   return gCv.TextWidth(t);
}

// Composite every recorded widget onto the bitmap
void PanelPaint(){
   if(!gCvReady) return;
   gCv.Erase(0);   // fully transparent → rounded corners show the chart
   for(int i=0;i<gWgN;i++){
      int lx=gWg[i].x-gPanelX, ly=gWg[i].y-gPanelY;
      int t=gWg[i].type;
      if(t==WT_RECT){
         int rad=_radiusFor(gWg[i].w,gWg[i].h,gWg[i].name);
         string nm=gWg[i].name;
         if(StringFind(nm,"PBG")>=0)      cvRRb(lx,ly,gWg[i].w,gWg[i].h,rad,gWg[i].bg,C_BORD); // shell outer border
         else if(StringFind(nm,"PBR")>=0) { /* legacy border rect — shell handles its own */ }
         else if(StringFind(nm,"SC_BF")>=0) cvGradH(lx,ly,gWg[i].w,gWg[i].h,rad,C_ACC,C_GRN2); // score fill: teal→green
         else if(rad==7){
            // Cards: design radius 11; mini-cards / inputs keep a tighter 7.
            bool mini = (StringFind(nm,"SC_C")>=0 || StringFind(nm,"AC_C")>=0 ||
                         StringFind(nm,"_C2")>=0  || StringFind(nm,"CARD2")>=0);
            cvRRb(lx,ly,gWg[i].w,gWg[i].h,(mini?7:11),gWg[i].bg,C_DIV);                        // cards
         }
         else                             cvRR (lx,ly,gWg[i].w,gWg[i].h,rad,gWg[i].bg);        // bars/bands/pills
      } else if(t==WT_BTN){
         int rad=_radiusFor(gWg[i].w,gWg[i].h,gWg[i].name);
         string nmB=gWg[i].name;
         // BUY / SELL use the exact design gradients; everything else keeps the generic top-lit fill
         if(StringFind(nmB,"BB_BY")>=0)      cvGradV(lx,ly,gWg[i].w,gWg[i].h,rad,(color)C'51,207,122',(color)C'47,191,107');
         else if(StringFind(nmB,"BB_SL")>=0) cvGradV(lx,ly,gWg[i].w,gWg[i].h,rad,(color)C'235,90,95',(color)C'229,72,77');
         else cvGradV(lx,ly,gWg[i].w,gWg[i].h,rad,cvDim(gWg[i].bg,1.10),cvDim(gWg[i].bg,0.82));
         // Two-line button: "LABEL\nvalue" renders label 700-weight over a smaller value line
         int nlP=StringFind(gWg[i].text,"\n");
         if(nlP>=0){
            string l1=StringSubstr(gWg[i].text,0,nlP);
            string l2=StringSubstr(gWg[i].text,nlP+1);
            cvTextC(lx+gWg[i].w/2, ly+gWg[i].h/2-8, l1, gWg[i].cl, gWg[i].sz);
            cvTextC(lx+gWg[i].w/2, ly+gWg[i].h/2+9, l2, gWg[i].cl, (gWg[i].sz>3?gWg[i].sz-3:7));
         } else {
            cvTextC(lx+gWg[i].w/2, ly+gWg[i].h/2, gWg[i].text, gWg[i].cl, gWg[i].sz);
         }
      } else if(t==WT_LBL){
         cvText(lx,ly,gWg[i].text,gWg[i].cl,gWg[i].sz,false);
      } else if(t==WT_RLBL){
         cvText(lx,ly,gWg[i].text,gWg[i].cl,gWg[i].sz,true);
      }
   }
   // ── ENGINE STATUS OVERLAY ─────────────────────────────────────
   // Drawn every repaint (timer-driven) so a halted engine is never silent.
   if(gEngineHalt!="" && !gPanelCollapsed && !gPanelHidden){
      int bnY = (gDashMode ? 50 : 88);                 // under title(+tab) chrome, local coords
      int bnW = (gDashMode ? DASH_W : gPW) - 16;
      cvRRb(8, bnY, bnW, 24, 7, (color)C'42,20,22', C_RED);
      string bnTx = (gEngineLastOK==0 ? "\x25CB AWAITING FEED \x00B7 " : "\x25CF ENGINE HALTED \x00B7 ") + gEngineHalt;
      cvTextC(8+bnW/2, bnY+12, bnTx, C_YLW, 8);
   }
   gCv.Update(true);
}

// Sidebar two-column row: dim label on left, value on right
void _SR(string id,string lbl,string val,int y,color vc=C_TXT,int cr=0){
   _L(PP+"SL"+id, lbl, SidebarX+6,   y+3, C_DIM, 7, cr);
   _L(PP+"SV"+id, val, SidebarX+108, y+3, vc,    7, cr);
}
// Section header
void _SS(string id,string hdr,int y,int cr=0){
   _R(PP+"SS"+id, SidebarX, y, SB_W, 14, C_SEC, cr);
   _L(PP+"ST"+id, hdr, SidebarX+6, y+2, C_BLU, 7, cr);
}
// Thin divider
void _SD(string id,int y,int cr=0){
   _R(PP+"SD"+id, SidebarX, y, SB_W, 1, C_DIV, cr);
}

// Move entire panel by (dx,dy) — used during title-bar drag
void PanelMoveBy(int dx, int dy){
   gPanelX += dx;  gPanelY += dy;
   // shift retained widgets (keeps absolute coords consistent)
   for(int i=0;i<gWgN;i++){ gWg[i].x+=dx; gWg[i].y+=dy; }
   // move the canvas bitmap
   if(gCvReady){
      ObjectSetInteger(0,CV_NAME,OBJPROP_XDISTANCE, gPanelX);
      ObjectSetInteger(0,CV_NAME,OBJPROP_YDISTANCE, gPanelY);
   }
   // move any real overlay objects (edit fields, restore button)
   for(int i=ObjectsTotal(0)-1; i>=0; i--){
      string nm=ObjectName(0,i);
      if(StringFind(nm,PP)!=0 || nm==CV_NAME) continue;
      if((int)ObjectGetInteger(0,nm,OBJPROP_CORNER)!=CORNER_LEFT_UPPER) continue;
      ObjectSetInteger(0,nm,OBJPROP_XDISTANCE, ObjectGetInteger(0,nm,OBJPROP_XDISTANCE)+dx);
      ObjectSetInteger(0,nm,OBJPROP_YDISTANCE, ObjectGetInteger(0,nm,OBJPROP_YDISTANCE)+dy);
   }
   ChartRedraw();
}

// ── DASHBOARD draw helpers ──────────────────────────────────────────
// Module shell + header (accent dot + title + optional right meta). Returns content-top Y.
int _DMod(string id,int mx,int my,int mw,int mh,string title,string meta){
   _R(PP+"DM"+id, mx, my, mw, mh, C_BG, 0);            // bordered rounded card
   _L(PP+"Dd"+id, "\x25CF", mx+13, my+12, C_ACC, 7, 0);
   _L(PP+"Dt"+id, title,     mx+27, my+11, C_TXT, 8, 0);
   if(meta!="") _LR(PP+"Dr"+id, meta, mx+mw-13, my+12, C_MT, 8, 0);
   _R(PP+"Dv"+id, mx+1, my+37, mw-2, 1, C_DIV, 0);     // header divider
   return my+37+11;
}
// Small value tile
void _DTile(string id,int tx,int ty,int tw,int th,string lbl,string val,color vc,int vsz){
   _R(PP+"Dc"+id, tx, ty, tw, th, C_CARD, 0);
   _L(PP+"Dl"+id, lbl, tx+9, ty+8,  C_DIM, 7, 0);
   _L(PP+"Dw"+id, val, tx+9, ty+22, vc,   vsz,0);
}

void PanelBuildDashboard(){
   int x=gPanelX, y=gPanelY;
   int PAD=16, gap=16;
   int colW=(DASH_W-2*PAD-2*gap)/3;              // ~305
   int xA=x+PAD, xB=xA+colW+gap, xC=xB+colW+gap;
   int yA, yB, yC;
   int hdrBot = y+PANELTB;                        // dashboard content starts under the title bar
   yA=yB=yC=hdrBot+16;

   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK), bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double bal=AccountInfoDouble(ACCOUNT_BALANCE), eq=AccountInfoDouble(ACCOUNT_EQUITY);
   double flt=eq-bal, freeM=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double pv=GetPipValue(_Symbol);

   // ===== COLUMN A · SIGNAL =====
   { int mw=colW, mh=298, ct=_DMod("SIG",xA,yA,mw,mh,"SIGNAL","");
     int ix=xA+13, iw=mw-26;
     color scC=(gCSc>=ScoreThreshold)?C_GRN2:(gCSc>=ScoreThreshold-10)?C_YLW:C_RED;
     string sv=StringFormat("%.1f",gCSc);
     _L(PP+"D_SC",sv, ix, ct, scC, 18, 0);
     _L(PP+"D_SX","/100", ix+cvTW(sv,18)+8, ct+9, C_DIM, 8, 0);
     color dcb=(gCDirS=="BUY")?C_GRN:(gCDirS=="SELL")?C_RED:C_BTN;
     _B(PP+"D_DC", gCDirS, xA+mw-13-58, ct+1, 58, 22, dcb, clrWhite, 0, 8);
     int by=ct+40; _R(PP+"D_BB", ix, by, iw, 7, C_SEC, 0);
     int fw=(int)(iw*MathMin(gCSc/100.0,1.0));
     if(fw>0) _R(PP+"D_SC_BF", ix, by, fw, 7, C_ACC, 0);      // name has "SC_BF" -> teal->grn gradient
     _R(PP+"D_TM", ix+(int)(iw*ScoreThreshold/100.0)-1, by-2, 2, 11, C_YLW, 0);
     int tw=(iw-14)/3, ty=ct+56;
     _DTile("SE",ix,          ty,tw,38,"EMA20",StringFormat("%.2f",gCEMA),C_TXT,8);
     _DTile("SA",ix+tw+7,     ty,tw,38,"ATR",  StringFormat("%.0fp",gCATR),C_TXT,8);
     _DTile("SM",ix+2*(tw+7), ty,tw,38,"AMD",  gCAMD,C_ACC,8);
     // breakdown
     string bn[5]={"ATR","Regime","Spread","Session","Momentum"};
     double bvv[5]={gScoreATR,gScoreRegime,gScoreSpread,gScoreSession,gScoreMomentum};
     double bmx[5]={25,25,20,15,15};
     int ry=ct+104;
     for(int i=0;i<5;i++){
        _L(PP+"D_BL"+IntegerToString(i),bn[i], ix, ry, C_MT, 8, 0);
        int bx=ix+64, bw2=iw-64-46;
        _R(PP+"D_Bt"+IntegerToString(i), bx, ry+3, bw2, 5, C_SEC, 0);
        int f2=(int)(bw2*MathMin(bvv[i]/bmx[i],1.0));
        if(f2>0)_R(PP+"D_Bf"+IntegerToString(i), bx, ry+3, f2, 5, C_ACC, 0);
        _LR(PP+"D_BV"+IntegerToString(i),StringFormat("%.0f/%.0f",bvv[i],bmx[i]), xA+mw-13, ry, C_MT2, 8, 0);
        ry+=18;
     }
     // session strip
     color ssc=(GetSessionQuality(gCSes)>=0.70)?C_GRN2:C_DIM;
     _R(PP+"D_SSbg", ix, ry+2, iw, 24, C_CARD, 0);
     _L(PP+"D_SSd","\x25CF", ix+9, ry+9, ssc, 7, 0);
     _L(PP+"D_SSn",gCSesDN, ix+22, ry+8, C_TXT, 8, 0);
     _LR(PP+"D_SSq",StringFormat("q %.2f",gCSessQual), xA+mw-13-9, ry+9, C_DIM, 7, 0);
     yA += mh+16;
   }
   // ===== COLUMN A · TRADE =====
   { int mw=colW, mh=356, ct=_DMod("TRD",xA,yA,mw,mh,"TRADE","");
     int ix=xA+13, iw=mw-26, cy=ct;
     _B(PP+"BB_TG", gArmed?"\x25A0 ARMED \x2014 AUTO-ENTRY LIVE":"\x25A1 DISARMED \x2014 TAP TO ARM",
        ix, cy, iw, 40, gArmed?C_GRN:(color)C'42,20,22', gArmed?clrWhite:C_RED2, 0, 8); cy+=48;
     int bw=(iw-8)/2;
     _B(PP+"BB_BY",StringFormat("BUY\n%.2f",ask), ix,      cy, bw, 46, C_GRN, clrWhite,0,11);
     _B(PP+"BB_SL",StringFormat("SELL\n%.2f",bid), ix+bw+8, cy, bw, 46, C_RED, clrWhite,0,11); cy+=54;
     int cw=(iw-14)/3;
     _B(PP+"BB_CA","CLOSE ALL", ix,           cy, cw, 30, C_BTN, C_MT, 0, 8);
     _B(PP+"BB_CP","CLOSE +",   ix+cw+7,      cy, cw, 30, (color)C'16,35,26', C_GRN2, 0, 8);
     _B(PP+"BB_CN","CLOSE \x2212",ix+2*(cw+7),cy, cw, 30, (color)C'34,19,20', C_RED2, 0, 8); cy+=38;
     // LOT card
     _R(PP+"D_LOTbg", ix, cy, iw, 66, C_CARD, 0);
     int lx=ix+11;
     _L(PP+"D_LOTl","LOT", lx, cy+16, C_MT, 8, 0);
     _B(PP+"BB_LM","\x2212", lx+30, cy+10, 28, 28, C_BTN, C_TXT, 0, 12);
     int eW=iw-22-30-28-8-28-8-56;
     _E(PP+"BB_LE",StringFormat("%.2f",gPanelLot), lx+62, cy+11, eW, 26, 0);
     _B(PP+"BB_LP","+", lx+62+eW+4, cy+10, 28, 28, C_BTN, C_TXT, 0, 12);
     _B(PP+"BB_RM",gPanelRisk?"RISK %":"FIXED", lx+iw-22-54, cy+10, 54, 28,
        gPanelRisk?C_YLW:C_BTN, gPanelRisk?(color)C'6,20,12':C_MT2, 0, 8);
     int qw=(iw-22-21)/4, qy=cy+44;
     _B(PP+"BB_L1",".01", lx,           qy, qw, 22, C_CARD2, C_MT2, 0, 8);
     _B(PP+"BB_L5",".05", lx+qw+7,      qy, qw, 22, C_CARD2, C_MT2, 0, 8);
     _B(PP+"BB_L0",".10", lx+2*(qw+7),  qy, qw, 22, C_CARD2, C_MT2, 0, 8);
     _B(PP+"BB_L2",".50", lx+3*(qw+7),  qy, qw, 22, C_CARD2, C_MT2, 0, 8); cy+=74;
     // PARAMS card
     _R(PP+"D_PRMbg", ix, cy, iw, 92, C_CARD, 0);
     int px=ix+11, pr=ix+iw-11;
     _L(PP+"D_PRMh","TRADE PARAMS", px, cy+10, C_DIM, 7, 0);
     _L(PP+"D_TPl","Take Profit", px, cy+30, C_MT2, 8, 0);
     int tpx=px+cvTW("Take Profit",8)+8;
     _B(PP+"BB_TP",gTPEnabled?"ON":"OFF", tpx, cy+27, 34, 20, gTPEnabled?C_GRN:C_BTN, gTPEnabled?clrWhite:C_MT2,0,7);
     _E(PP+"EP_TP",StringFormat("%.0f",gTPPips), tpx+40, cy+27, 40, 20, 0);
     _R(PP+"D_PRMd", px, cy+52, iw-22, 1, C_HDR, 0);
     int colR=px+(pr-px)/2+6;
     _L(PP+"D_SLl","Stop", px, cy+60, C_MT2, 8, 0);
     _E(PP+"EP_SL",StringFormat("%.0f",gInitialStopPips), px+cvTW("Stop",8)+8, cy+58, 36, 20, 0);
     _L(PP+"D_TRl","Trail", colR, cy+60, C_MT2, 8, 0);
     _E(PP+"EP_TR",StringFormat("%.0f",gTrailPips), colR+cvTW("Trail",8)+8, cy+58, 36, 20, 0);
     _L(PP+"D_BEl","BE trig", px, cy+82, C_MT2, 8, 0);
     _E(PP+"EP_BE",StringFormat("%.0f",gBETriggerPips), px+cvTW("BE trig",8)+8, cy+80, 36, 20, 0);
     _L(PP+"D_BKl","BE lock", colR, cy+82, C_MT2, 8, 0);
     _E(PP+"EP_BK",StringFormat("%.1f",gBELockMargin), colR+cvTW("BE lock",8)+8, cy+80, 36, 20, 0);
     yA += mh+16;
   }

   // ===== COLUMN B · ACCOUNT =====
   { int mw=colW, mh=250, ct=_DMod("ACC",xB,yB,mw,mh,"ACCOUNT","");
     int ix=xB+13, iw=mw-26, tw=(iw-8)/2;
     _DTile("AB",ix,       ct,     tw,50,"BALANCE",     StringFormat("$%.2f",bal),C_TXT,12);
     _DTile("AE",ix+tw+8,  ct,     tw,50,"EQUITY",      StringFormat("$%.2f",eq), C_TXT,12);
     _DTile("AF",ix,       ct+58,  tw,50,"FLOATING P/L",StringFormat("%+.2f",flt),flt>=0?C_GRN2:C_RED2,12);
     _DTile("AM",ix+tw+8,  ct+58,  tw,50,"FREE MARGIN", StringFormat("$%.0f",freeM),C_TXT,12);
     double dd=(gDayStartBalance>0)?((eq-gDayStartBalance)/gDayStartBalance*100):0;
     _R(PP+"D_DDbg", ix, ct+118, iw, 74, C_CARD, 0);
     _L(PP+"D_DDh","DRAWDOWN (day)", ix+11, ct+126, C_DIM, 7, 0);
     _LR(PP+"D_DDv",StringFormat("%+.2f%%",dd), xB+mw-13-11, ct+126, (dd<-1.5)?C_RED2:(dd<0)?C_YLW:C_GRN2, 8, 0);
     _R(PP+"D_DDt", ix+11, ct+144, iw-22, 5, C_SEC, 0);
     int ddw=(int)((iw-22)*MathMin(MathAbs(dd)/3.0,1.0));
     _R(PP+"D_DDf", ix+11, ct+144, ddw, 5, (dd<0)?C_YLW:C_GRN2, 0);
     string rl[4]={"Daily limit","Cooldown","Base risk","Max risk"};
     string rv[4]={StringFormat("%.1f%%",DailyLossLimit*100), gCooldownReady?"READY":IntegerToString(gCooldownBarsLeft),
                   StringFormat("%.1f%%",BaseRiskPct*100), StringFormat("%.1f%%",MaxRiskPct*100)};
     int hw=(iw-22-14)/2;
     for(int i=0;i<4;i++){ int rx=ix+11+(i%2)*(hw+14), ryy=ct+158+(i/2)*18;
        _L(PP+"D_RL"+IntegerToString(i),rl[i], rx, ryy, C_DIM, 7, 0);
        _LR(PP+"D_RV"+IntegerToString(i),rv[i], rx+hw, ryy, (i==1&&gCooldownReady)?C_GRN2:C_MT, 8, 0); }
     yB += mh+16;
   }
   // ===== COLUMN B · GATES =====
   { int mw=colW, mh=356, ct=_DMod("GAT",xB,yB,mw,mh,"GATES",StringFormat("%d / 10",gGatesPass));
     int ix=xB+13, iw=mw-26;
     string gN[10]={"Spread / ATR","ATR floor","Score threshold","Conviction","EMA alignment",
                   "MTF bias (M15)","Same-pair limits","Correlation block","Margin level","Max simultaneous"};
     string gNo2[10]={"1","2","3","4","5","5.5","6","7","8","9"};
     int ry=ct, rh=22;
     for(int i=0;i<10;i++){ color gc=gGate[i]?C_GRN2:C_RED;
        _L(PP+"D_GK"+IntegerToString(i),gGate[i]?"\x2713":"\x2717", ix, ry, gc, 8, 0);
        _L(PP+"D_GN"+IntegerToString(i),gNo2[i]+" \x00B7 "+gN[i], ix+16, ry, gGate[i]?C_MT:C_DIM, 7, 0);
        _LR(PP+"D_GS"+IntegerToString(i),gGateVal[i], xB+mw-13, ry, C_DIM2, 7, 0);
        ry+=rh; }
     bool allP=(gGatesPass>=10);
     _R(PP+"D_GBb", ix, ry+2, iw, 24, allP?C_CARD:(color)C'26,20,22', 0);
     _L(PP+"D_GBd","\x25CF", ix+9, ry+9, allP?C_GRN2:C_RED2, 7, 0);
     _L(PP+"D_GBl", allP?"All gates pass":StringFormat("%d/10 - entry blocked",gGatesPass), ix+22, ry+9, allP?C_GRN2:C_YLW, 7, 0);
     yB += mh+16;
   }

   // ===== COLUMN C · AI =====
   { int mw=colW, mh=340, ct=_DMod("AIC",xC,yC,mw,mh,"AI COUNCIL",""), my0=ct-48;
     int ix=xC+13, iw=mw-26, cy=ct, bw=(iw-8)/2;
     _B(PP+"ANA","\x27F3 ANALYZE",  ix,      cy, bw, 30, C_BTN, C_ACC, 0, 8);
     _B(PP+"ARV","\x2726 AI REVIEW", ix+bw+8, cy, bw, 30, (color)C'27,24,16', C_YLW, 0, 8); cy+=38;
     bool ctlOn=(AICouncilCanRun() && gAICtl);
     _B(PP+"AICTL", ctlOn?"\x25A0 AI CONTROL: ON":"\x25A1 AI CONTROL: OFF", ix, cy, iw, 28,
        ctlOn?C_GRN:(color)C'42,20,22', ctlOn?clrWhite:C_RED2, 0, 8); cy+=36;
     int cardH=(my0+mh-11)-cy;                          // fill to 11px above module bottom
     _R(PP+"D_AIbg", ix, cy, iw, cardH, C_HDR, 0);
     _L(PP+"D_AIs", gAICR.ran?gAICR.summary:"tap ANALYZE / AI REVIEW", ix+12, cy+11, gAICR.ran?C_ACC:C_DIM, 7, 0);
     int ry=cy+30, shown=(cardH-30-18)/15; if(shown>gAIPn) shown=gAIPn; if(shown<0) shown=0;
     for(int i=0;i<shown;i++){
        _L (PP+"D_AIn"+IntegerToString(i), gAIP[i].name, ix+12, ry, gAIP[i].fast?C_MT2:C_DIM, 8, 0);
        string mk = gAIP[i].ok?(gAIP[i].approve?"\x2713":"\x2717"):"\x2014";
        color  mc = gAIP[i].ok?(gAIP[i].approve?C_GRN2:C_RED2):C_DIM2;
        _L (PP+"D_AIk"+IntegerToString(i), mk, ix+104, ry, mc, 8, 0);
        _LR(PP+"D_AIc"+IntegerToString(i), gAIP[i].ok?StringFormat("%d%%",gAIP[i].conf):"", xC+mw-13-12, ry, C_MT, 8, 0);
        ry+=15;
     }
     string ftr = (shown<gAIPn)
                    ? StringFormat("\x25CF %d/%d shown \x00B7 min %d%% approve",shown,gAIPn,gAIApprovalPct)
                    : StringFormat("\x25CF %d providers \x00B7 min %d%% approve",gAIPn,gAIApprovalPct);
     _L(PP+"D_AIf", ftr, ix+12, cy+cardH-16, C_DIM2, 7, 0);
     yC += mh+16;
   }
   // ===== COLUMN C · BIAS =====
   { int lc=0,sc=0; for(int i=0;i<6;i++){ if(gBias[i]==1)lc++; if(gBias[i]==-1)sc++; }
     string hw2=(lc>sc)?"LONG":(sc>lc)?"SHORT":"MIXED";
     color hc=(lc>sc)?C_GRN2:(sc>lc)?C_RED:C_YLW;
     int mw=colW, mh=300, ct=_DMod("BIA",xC,yC,mw,mh,"MTF BIAS",StringFormat("%d / 6 TF",MathMax(lc,sc)));
     int ix=xC+13, iw=mw-26;
     _L(PP+"D_BIh",hw2, ix, ct, hc, 18, 0);
     _L(PP+"D_BIc","confluence", ix+cvTW(hw2,18)+9, ct+9, C_DIM, 8, 0);
     int sg=5, sw=(iw-5*sg)/6, sy=ct+34;
     for(int i=0;i<6;i++){ color c=(gBias[i]==1)?C_GRN:(gBias[i]==-1)?C_RED:C_DIV;
        _R(PP+"D_BIs"+IntegerToString(i), ix+i*(sw+sg), sy, sw, 6, c, 0); }
     string tf[6]={"M1","M5","M15","H1","H4","D1"};
     int rh=32, ry=ct+54, barL=ix+40, barR=ix+iw-44-24, bw=barR-barL, cx=barL+bw/2;
     for(int i=0;i<6;i++){ int bc=gBias[i], mid=ry+i*rh+rh/2;
        _L(PP+"D_TN"+IntegerToString(i),tf[i], ix, mid-6, (i==1)?C_TXT:C_MT, (i==1)?8:7, 0);
        _R(PP+"D_Tt"+IntegerToString(i), barL, mid-3, bw, 6, C_SEC, 0);
        _R(PP+"D_Tc"+IntegerToString(i), cx-1, mid-6, 1, 12, C_BRD2, 0);
        if(bc==1)      _R(PP+"D_Tf"+IntegerToString(i), cx, mid-3, bw/4, 6, C_GRN, 0);
        else if(bc==-1)_R(PP+"D_Tf"+IntegerToString(i), cx-bw/4, mid-3, bw/4, 6, C_RED, 0);
        else           _R(PP+"D_Tf"+IntegerToString(i), cx-1, mid-3, 2, 6, C_DIM, 0);
        color pc=(bc==1)?C_GRN:(bc==-1)?C_RED:C_BTN;
        _R(PP+"D_Tp"+IntegerToString(i), ix+iw-44-24, mid-8, 40, 16, pc, 0);
        _L(PP+"D_Td"+IntegerToString(i), (bc==1)?"BUY":(bc==-1)?"SELL":"NEUT", ix+iw-44-24+6, mid-6, clrWhite, 7, 0);
        _LR(PP+"D_Te"+IntegerToString(i), gBiasEMA[i]>0?"\x25B2":"\x25BC", ix+iw, mid-6, gBiasEMA[i]>0?C_GRN2:C_RED2, 8, 0);
     }
     yC += mh+16;
   }
}

// ── POSITIONS tab: live P/L, floating vs locked, stops explainer ────
int _posX(int ix,int w,double pips,double HALF){
   double f=0.5+pips/HALF*0.5; if(f<0.02)f=0.02; if(f>0.98)f=0.98;
   return ix+(int)(w*f);
}

void PanelBuildPositions(int cy,int cBot,int x,int W,int PAD,int CW){
   int ix=x+PAD; double HALF=240.0;
   double tot=0, totLocked=0, totAtRisk=0;
   for(int i=0;i<gTrailCount;i++){
      if(!gPos.SelectByTicket(gTrails[i].ticket)) continue;
      tot += gPos.Profit()+gPos.Swap();
      double _sl=gPos.StopLoss();
      if(_sl>0){ int _d=gTrails[i].direction; double _pip=gTrails[i].pip;
         double _en=(_d==1)?gTrails[i].entryAsk:gTrails[i].entryBid;
         double _slp=(_d==1)?(_sl-_en)/_pip:(_en-_sl)/_pip;
         double _u=_slp*GetPipValue(gTrails[i].symbol)*gPos.Volume();
         if(_slp>=0) totLocked += _u; else totAtRisk += -_u; }
   }
   // header: floating (neutral) vs locked (green)
   _L(PP+"PZ_H",StringFormat("OPEN POSITIONS \x00B7 %d",gTrailCount), ix, cy, C_MT, 7, 0);
   cy+=18;
   int hbw=(CW-8)/2;
   _R(PP+"PZ_FB", ix, cy, hbw, 50, C_CARD, 0);
   _L(PP+"PZ_FL","FLOATING \x00B7 UNREALIZED", ix+11, cy+9,  C_DIM,  6, 0);
   _L(PP+"PZ_FV",StringFormat("%s$%.2f",tot>=0?"+":"-",MathAbs(tot)), ix+11, cy+23, C_TXT, 12, 0);
   _L(PP+"PZ_FS","can still be lost", ix+11, cy+40, C_DIM2, 6, 0);
   int lkx=ix+hbw+8;
   _R(PP+"PZ_LB", lkx, cy, hbw, 50, (color)C'12,26,18', 0);
   _L(PP+"PZ_LL","\x25C6 LOCKED \x00B7 GUARANTEED", lkx+11, cy+9,  C_GRN2, 6, 0);
   _L(PP+"PZ_LV",StringFormat("+$%.2f",totLocked), lkx+11, cy+23, C_GRN2, 12, 0);
   _L(PP+"PZ_LS","safe if price reverses", lkx+11, cy+40, C_DIM2, 6, 0);
   cy+=56;
   // mirror of LOCKED: worst case if every non-guaranteed stop is hit
   _R(PP+"PZ_RB", ix, cy, CW, 20, (color)C'32,18,20', 0);
   _L(PP+"PZ_RL","\x25BC AT RISK IF STOPPED", ix+9, cy+6, C_RED2, 6, 0);
   _LR(PP+"PZ_RV",StringFormat("-$%.2f",totAtRisk), x+W-PAD-9, cy+5, C_RED2, 8, 0);
   cy+=28;
   // cards
   int cardH=126, gp=10;
   int maxCards=(cBot-cy-124)/(cardH+gp); if(maxCards<1) maxCards=1;
   int shown=MathMin(gTrailCount,maxCards);
   for(int i=0;i<shown;i++){
      if(!gPos.SelectByTicket(gTrails[i].ticket)) continue;
      string sym=gTrails[i].symbol, si=IntegerToString(i);
      double pip=gTrails[i].pip; int dir=gTrails[i].direction;
      double bid=SymbolInfoDouble(sym,SYMBOL_BID), ask=SymbolInfoDouble(sym,SYMBOL_ASK);
      double entry=(dir==1)?gTrails[i].entryAsk:gTrails[i].entryBid;
      double plPips=(dir==1)?(bid-entry)/pip:(entry-ask)/pip;
      double plUsd=gPos.Profit()+gPos.Swap();
      double sl=gPos.StopLoss();
      double slPips=(sl>0)?((dir==1)?(sl-entry)/pip:(entry-sl)/pip):-999;
      bool   locked=(slPips>=0), up=(plPips>=0);
      double lockedUsd=(sl>0)? slPips*GetPipValue(sym)*gPos.Volume() : 0.0;
      int px=ix+11, pr=ix+CW-11, iw=CW-22;
      _R(PP+"PZ_C"+si, ix, cy, CW, cardH, C_CARD, 0);
      _B(PP+"PZ_D"+si,(dir==1)?"BUY":"SELL", px, cy+9, 42, 18, (dir==1)?C_GRN:C_RED, clrWhite, 0, 7);
      _L(PP+"PZ_S"+si, sym, px+50, cy+11, C_TXT, 8, 0);
      _L(PP+"PZ_L"+si, DoubleToString(gPos.Volume(),2), px+50+cvTW(sym,8)+8, cy+12, C_DIM, 7, 0);
      _LR(PP+"PZ_U"+si, StringFormat("%s$%.2f",plUsd>=0?"+":"-",MathAbs(plUsd)), pr, cy+9,  C_TXT, 9, 0);
      _LR(PP+"PZ_UF"+si,"FLOATING", pr, cy+24, C_DIM, 6, 0);
      _L (PP+"PZ_E"+si, StringFormat("%.2f -> %.2f",entry,(dir==1)?bid:ask), px, cy+44, C_DIM, 7, 0);
      _LR(PP+"PZ_P"+si, StringFormat("%s%.0fp",plPips>=0?"+":"",plPips), pr, cy+44, up?C_GRN2:C_RED2, 8, 0);
      int my=cy+66, mw=iw, cxp=_posX(px,mw,0,HALF), curp=_posX(px,mw,plPips,HALF);
      _R(PP+"PZ_MB"+si, px, my, mw, 6, C_SEC, 0);
      if(up) _R(PP+"PZ_MF"+si, cxp, my, MathMax(1,curp-cxp), 6, C_GRN, 0);
      else   _R(PP+"PZ_MF"+si, curp, my, MathMax(1,cxp-curp), 6, C_RED, 0);
      _R(PP+"PZ_MC"+si, cxp, my-3, 1, 12, C_BRD2, 0);
      _R(PP+"PZ_MK"+si, _posX(px,mw,gTrails[i].beTrigPips,HALF)-1, my-2, 2, 10, C_YLW, 0);
      if(slPips>-900) _R(PP+"PZ_MS"+si, _posX(px,mw,slPips,HALF)-1, my-2, 2, 10, locked?C_GRN2:C_RED2, 0);
      string st = !gTrails[i].beTriggered ? "INITIAL STOP" : (locked ? "TRAILING" : "BE-LOCKED");
      _L (PP+"PZ_TD"+si,"\x25CF", px, cy+86, gTrails[i].beTriggered?C_GRN2:C_DIM, 7, 0);
      _L (PP+"PZ_TT"+si, st, px+14, cy+86, gTrails[i].beTriggered?C_TXT:C_DIM, 7, 0);
      _LR(PP+"PZ_TS"+si, StringFormat("SL %.2f",sl), pr, cy+86, C_DIM, 7, 0);
      int gy=cy+cardH-24;
      _R (PP+"PZ_GB"+si, px, gy, iw, 18, locked?(color)C'16,32,22':(color)C'32,18,20', 0);
      _L (PP+"PZ_GL"+si, locked?"IF STOPPED NOW \x00B7 LOCKED IN":"IF STOPPED NOW \x00B7 STILL AT RISK", px+9, gy+6, locked?C_GRN2:C_RED2, 6, 0);
      _LR(PP+"PZ_GV"+si, locked?StringFormat("+$%.2f",lockedUsd):StringFormat("-$%.2f",MathAbs(lockedUsd)), px+iw-9, gy+5, locked?C_GRN2:C_RED2, 8, 0);
      cy += cardH+gp;
   }
   if(gTrailCount==0){ _R(PP+"PZ_EB", ix, cy, CW, 40, C_CARD, 0);
      _L(PP+"PZ_EM","No open positions.", ix+11, cy+15, C_DIM, 8, 0); cy+=48; }
   // stops explainer
   _R(PP+"PZ_XBG", ix, cy, CW, 108, C_HDR, 0);
   _L(PP+"PZ_XH","HOW YOUR STOPS WORK", ix+12, cy+11, C_DIM, 7, 0);
   string pt[3]={"1  INITIAL STOP","2  BE TRIGGER","3  TRAILING"};
   color  pcx[3]={C_RED2,C_YLW,C_GRN2};
   double _pxMult = UseGoldMode(_Symbol) ? Gold_StopATRMult : InitialStopATRMult;
   double _stpNow = ATRStopEnabled ? MathMax(gCATR*_pxMult,5.0) : gInitialStopPips;
   string pd[3]={ ATRStopEnabled
                     ? StringFormat("SL = ATR x%.1f (~%.0fp now) from entry - max risk.",_pxMult,_stpNow)
                    : StringFormat("SL sits %.0fp from entry - your max risk.",gInitialStopPips),
                  StringFormat("At +%.0fp profit SL jumps to entry +%.0fp. Risk-free.",gBETriggerPips,gBELockMargin),
                  StringFormat("SL then trails %.0fp behind the peak, banking profit.",gTrailPips) };
   int ry=cy+28;
   for(int k=0;k<3;k++){ _L(PP+"PZ_XT"+IntegerToString(k), pt[k], ix+12, ry, pcx[k], 7, 0);
                         _L(PP+"PZ_XD"+IntegerToString(k), pd[k], ix+12, ry+11, C_DIM, 7, 0); ry+=26; }
}

string PanelClipText(const string text, const int maxChars) {
   int n = MathMax(4, maxChars);
   if(StringLen(text) <= n) return text;
   return StringSubstr(text, 0, n - 3) + "...";
}

void PanelBuildPatterns(int cy,int cBot,int x,int W,int PAD,int CW){
   int gap = 8;
   int ix = x + PAD;
   int ir = x + W - PAD;
   int iw = CW;
   int rowR = ir - 11;
   string smc = (gCSMCPatterns == "") ? "NONE" : gCSMCPatterns;
   string candle = (gCCandlePattern == "") ? "NONE" : gCCandlePattern;
   string chart = (gCChartPattern == "") ? "NONE" : gCChartPattern;
   color dirC = (gCDirS=="BUY") ? C_GRN2 : (gCDirS=="SELL") ? C_RED2 : C_YLW;
   color patC = (smc=="NONE") ? C_DIM : C_ACC;

   _L(PP+"PT_H","PATTERN READ", ix, cy+2, C_MT, 7, 0);
   _LR(PP+"PT_TF", EnumToString(SignalTF), ir, cy+2, C_DIM, 7, 0);
   cy += 18;

   _R(PP+"PT_SUM", ix, cy, iw, 64, C_CARD, 0);
   _L(PP+"PT_DIRL","BIAS", ix+12, cy+10, C_DIM, 7, 0);
   _L(PP+"PT_DIR", gCDirS, ix+12, cy+24, dirC, 18, 0);
   _LR(PP+"PT_BAR", gCPatternBar, rowR, cy+12, C_DIM, 7, 0);
   _LR(PP+"PT_SCORE", StringFormat("score %.1f / thr %.0f",gCSc,ScoreThreshold), rowR, cy+34, C_MT, 8, 0);
   cy += 64 + gap;

   _R(PP+"PT_DET", ix, cy, iw, 102, C_CARD, 0);
   int lx = ix + 12;
   int rx = rowR;
   _L(PP+"PT_DH","DETECTORS", lx, cy+10, C_DIM, 7, 0);
   _L(PP+"PT_CDL","Candle", lx, cy+30, C_MT2, 8, 0);
   _LR(PP+"PT_CDV", PanelClipText(candle, 22), rx, cy+30, (candle=="NONE")?C_DIM:C_TXT, 8, 0);
   _L(PP+"PT_CHL","Chart", lx, cy+48, C_MT2, 8, 0);
   _LR(PP+"PT_CHV", PanelClipText(chart, 22), rx, cy+48, (chart=="NONE")?C_DIM:C_TXT, 8, 0);
   _L(PP+"PT_EML","EMA setup", lx, cy+66, C_MT2, 8, 0);
   _LR(PP+"PT_EMV", PanelClipText(gEMAScalpSetup, 22), rx, cy+66, (gEMAScalpSetup=="none")?C_DIM:C_ACC, 8, 0);
   _L(PP+"PT_SML","SMC bonus", lx, cy+84, C_MT2, 8, 0);
   _LR(PP+"PT_SMV", StringFormat("+%.1f",gCSMCBonus), rx, cy+84, (gCSMCBonus>0.0)?C_GRN2:C_DIM, 8, 0);
   cy += 102 + gap;

   _R(PP+"PT_PAT", ix, cy, iw, 86, C_CARD, 0);
   _L(PP+"PT_PH","ACTIVE CONFLUENCE", lx, cy+10, C_DIM, 7, 0);
   _L(PP+"PT_P1", PanelClipText(smc, 42), lx, cy+30, patC, 8, 0);
   _L(PP+"PT_P2", PanelClipText(gCSetupReason, 42), lx, cy+50, C_MT, 8, 0);
   _L(PP+"PT_P3", StringFormat("adaptive threshold %.1f",gCAdaptiveThreshold), lx, cy+68, C_DIM, 7, 0);
   cy += 86 + gap;

   int remain = cBot - cy - gap;
   if(remain < 58) remain = 58;
   _R(PP+"PT_CTX", ix, cy, iw, remain, C_HDR, 0);
   _L(PP+"PT_XH","STRUCTURE CONTEXT", lx, cy+10, C_DIM, 7, 0);
   _L(PP+"PT_X1", StringFormat("Regime %s / %s",gCRegime,gCMomentum), lx, cy+29, C_MT, 8, 0);
   _L(PP+"PT_X2", StringFormat("ATR %.1fp  Vol x%.2f  RSI %.1f",gCATR,gCVolRatio,gCRSI), lx, cy+47, C_MT, 8, 0);
   string crt = (UseCRTLogic && gCRT_Valid)
      ? StringFormat("CRT H %.2f  L %.2f  50 %.2f",gCRT_High,gCRT_Low,gCRT_Mid)
      : "CRT off / no key candle";
   _L(PP+"PT_X3", PanelClipText(crt, 42), lx, cy+65, (UseCRTLogic && gCRT_Valid)?C_ACC:C_DIM, 7, 0);
}

// ── PanelCreate ─────────────────────────────────────────────────────
void PanelBuildVisuals(int cy,int cBot,int x,int W,int PAD,int CW){
   ChartMapDefaultsInit();
   int ix=x+PAD, ir=x+W-PAD, iw=CW;
   int idx=MathMax(0,MathMin(CHARTMAP_MODULE_COUNT-1,gChartMapSelected));
   bool attached=ChartMapIsAttachedIndex(idx);
   color stC=attached?C_GRN2:C_RED2;
   string name=ChartMapPanelName(idx);

   _L(PP+"VM_H","VISUAL MODULES", ix, cy+2, C_MT, 7, 0);
   _LR(PP+"VM_C",StringFormat("%d/%d",idx+1,CHARTMAP_MODULE_COUNT), ir, cy+2, C_DIM, 7, 0);
   cy+=18;

   _R(PP+"VM_TOP", ix, cy, iw, 64, C_CARD, 0);
   _B(PP+"VM_PREV","<", ix+10, cy+13, 28, 28, C_BTN, C_MT, 0, 10);
   _B(PP+"VM_NEXT",">", ir-38, cy+13, 28, 28, C_BTN, C_MT, 0, 10);
   _L(PP+"VM_NAME",name, ix+48, cy+12, C_TXT, 11, 0);
   _L(PP+"VM_SN",PanelClipText(ChartMapModuleShortName(idx),28), ix+48, cy+31, C_DIM, 7, 0);
   _LR(PP+"VM_ST",attached?"ATTACHED":"DETACHED", ir-48, cy+31, stC, 7, 0);
   cy+=72;

   int bw=(iw-18)/4;
   _B(PP+"VM_TOG", attached?"DETACH":"ATTACH", ix, cy, bw, 28, attached?(color)C'34,19,20':(color)C'16,35,26', attached?C_RED2:C_GRN2,0,7);
   _B(PP+"VM_RELOAD","RELOAD", ix+bw+6, cy, bw, 28, C_BTN, C_ACC,0,7);
   _B(PP+"VM_ALLON","ALL ON", ix+2*(bw+6), cy, bw, 28, C_BTN, C_GRN2,0,7);
   _B(PP+"VM_ALLOFF","ALL OFF", ix+3*(bw+6), cy, bw, 28, C_BTN, C_RED2,0,7);
   cy+=38;

   _R(PP+"VM_SET", ix, cy, iw, 118, C_CARD, 0);
   int lx=ix+12, ex=ix+112, rowH=26;
   _L(PP+"VM_SH","SELECTED INPUTS", lx, cy+10, C_DIM, 7, 0);
   _B(PP+"VM_EXTRA", gChartMapExtra[idx]?"EXTRA ON":"EXTRA OFF", ir-94, cy+7, 82, 22,
      gChartMapExtra[idx]?(color)C'18,30,26':C_BTN, gChartMapExtra[idx]?C_ACC:C_DIM, 0, 7);
   int ry=cy+34;
   _L(PP+"VM_L1",ChartMapScanLabel(idx), lx, ry+5, C_MT2, 8, 0);
   _E(PP+"VM_SCAN",IntegerToString(gChartMapScan[idx]), ex, ry, 74, 20, 0);
   _L(PP+"VM_L2",ChartMapExtendLabel(idx), lx, ry+rowH+5, C_MT2, 8, 0);
   _E(PP+"VM_EXT",IntegerToString(gChartMapExtend[idx]), ex, ry+rowH, 74, 20, 0);
   _L(PP+"VM_L3",ChartMapMaxLabel(idx), lx, ry+2*rowH+5, C_MT2, 8, 0);
   _E(PP+"VM_MAX",IntegerToString(gChartMapMax[idx]), ex, ry+2*rowH, 74, 20, 0);
   _L(PP+"VM_NOTE",PanelClipText(ChartMapExtraLabel(idx)+" / reloads selected module",38), ex+84, ry+2*rowH+6, C_DIM, 7, 0);
   cy+=126;

   int listH=MathMax(76,cBot-cy-8);
   _R(PP+"VM_LIST", ix, cy, iw, listH, C_HDR, 0);
   _L(PP+"VM_LH","MODULE PICKER", ix+12, cy+10, C_DIM, 7, 0);
   int start=idx-3; if(start<0) start=0; if(start>CHARTMAP_MODULE_COUNT-6) start=MathMax(0,CHARTMAP_MODULE_COUNT-6);
   int yy=cy+30;
   for(int r=0;r<6 && start+r<CHARTMAP_MODULE_COUNT;r++){
      int mi=start+r;
      bool isSel=(mi==idx);
      bool isOn=ChartMapIsAttachedIndex(mi);
      color bg=isSel?C_CARD:C_BTN;
      color fg=isSel?C_ACC:(isOn?C_TXT:C_DIM);
      _B(PP+"VM_S"+IntegerToString(mi),PanelClipText(ChartMapPanelName(mi),13), ix+12, yy, 104, 20, bg, fg, 0, 7);
      _L(PP+"VM_D"+IntegerToString(mi),isOn?"on":"off", ix+124, yy+5, isOn?C_GRN2:C_RED2, 7, 0);
      _L(PP+"VM_N"+IntegerToString(mi),PanelClipText(ChartMapModuleShortName(mi),23), ix+158, yy+5, C_DIM, 7, 0);
      yy+=24;
   }
}

#include "MAARS_V4_Params.mqh"

void PanelCreate(){
   if(!ShowPanel) return;

   if(gPanelHidden){
      // restore tab: a real clickable button (no canvas while hidden)
      if(ObjectFind(0,PP+"SHW")<0) ObjectCreate(0,PP+"SHW",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_CORNER,CORNER_RIGHT_UPPER);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_XDISTANCE,4);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_YDISTANCE,4);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_XSIZE,26);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_YSIZE,20);
      ObjectSetString (0,PP+"SHW",OBJPROP_TEXT,"M");
      ObjectSetString (0,PP+"SHW",OBJPROP_FONT,"Arial");
      ObjectSetInteger(0,PP+"SHW",OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_BGCOLOR,(color)C'25,35,55');
      ObjectSetInteger(0,PP+"SHW",OBJPROP_COLOR,C_ACC);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_BORDER_COLOR,C_DIV);
      ObjectSetInteger(0,PP+"SHW",OBJPROP_SELECTABLE,false);
      ChartRedraw(); return;
   }

   gWgN=0;   // fresh retained-mode widget list

   int W=gPW, x=gPanelX, y=gPanelY;   // runtime width → layout reflows on resize
   int totH=gPanelCollapsed?PANELTB:gPH; // user-controlled height; status bar pins to bottom

   // Reuse the existing bitmap when the size is unchanged (tab switches /
   // toggles) — recreating it every click is what made buttons feel laggy.
   bool needNew = (!gCvReady) || (gPanelW!=W) || (gPanelH!=totH) ||
                  (ObjectFind(0,CV_NAME)<0);
  gPanelW=W; gPanelH=totH;
  if(needNew){
     if(gCvReady){ gCv.Destroy(); gCvReady=false; }
     ResetLastError();
     if(gCv.CreateBitmapLabel(CV_NAME, x, y, W, totH, COLOR_FORMAT_ARGB_NORMALIZE)){
        ObjectSetInteger(0,CV_NAME,OBJPROP_CORNER,CORNER_LEFT_UPPER);
        ObjectSetInteger(0,CV_NAME,OBJPROP_SELECTABLE,true);   // needed so OBJECT_CLICK fires; deselected immediately on click
        ObjectSetInteger(0,CV_NAME,OBJPROP_ZORDER,50);   // above chart arrows/candles
        gCvReady=true;
     } else {
         Print("PANEL ERROR: CCanvas.CreateBitmapLabel failed (err=", GetLastError(),
               "). Panel will not render. Check chart object limit and memory.");
      }
   } else {
      ObjectSetInteger(0,CV_NAME,OBJPROP_XDISTANCE,x);
      ObjectSetInteger(0,CV_NAME,OBJPROP_YDISTANCE,y);
   }

   // OUTER SHELL
   _R(PP+"PBR", x-1, y-1, W+2, totH+2, C_DIV, 0);
   _R(PP+"PBG", x,   y,   W,   totH,   C_BG,  0);

   // TITLE BAR
   _R(PP+"PTBG", x, y, W, PANELTB, C_HDR, 0);
   _L(PP+"GRP","· · ·", x+8,  y+14, C_DIM, 7, 0);
   _L(PP+"TTL","MAARS",  x+34, y+12, C_TXT, 10, 0);
   _B(PP+"APL", gArmed?"ARMED":"DISARMED", x+100, y+8, 84, 24,
      gArmed?C_GRN:C_RED, clrWhite, 0, 7);
   _L(PP+"GLD", UseGoldMode(_Symbol)?"GOLD":"", x+193, y+14, C_ACC, 7, 0);
   _B(PP+"BCL", gPanelCollapsed?"[+]":"[-]", x+W-44, y+5, 20, 30, C_BTN, C_DIM, 0, 7);
   _B(PP+"BHS", "X", x+W-22, y+5, 18, 30, C_BTN, C_RED, 0, 7);

   // DASH / TABS toggle (left of the collapse button)
   _B(PP+"DASH", gDashMode?"\x25A4 TABS":"\x25A6 DASH", x+W-96, y+8, 48, 24,
      gDashMode?(color)C'18,30,26':C_BTN, gDashMode?C_ACC:C_DIM, 0, 7);

   if(gDashMode){
      PanelBuildDashboard();
      // status bar pinned to dashboard bottom
      int sby = gPanelY + gPH - SBH2;
      _R(PP+"SBR", x, sby, W, SBH2, C_HDR, 0);
      _L(PP+"BB_SP","Sp:--p", x+8,   sby+11, C_GRN2,7,0);
      _L(PP+"BB_BD","Bid:--", x+66,  sby+11, C_MT,  7,0);
      _L(PP+"BB_TD","Day:--", x+150, sby+11, C_MT,  7,0);
      _L(PP+"BB_PC","Pos:--", x+224, sby+11, C_MT,  7,0);
      _B(PP+"BB_EX","CSV",    x+W-52,sby+6, 34, SBH2-12, C_BTN, C_MT, 0, 7);
      PanelPaint();
      return;
   }

   if(gPanelCollapsed){ PanelPaint(); return; }
   y += PANELTB;

   // TAB STRIP
   _R(PP+"TSBG", x, y, W, TABSH, C_HDR, 0);
   int tabN=10;
   int tw=(W-2)/tabN;
   string tN[10]={"SIG","ACCT","GATE","TRADE","AI","BIAS","POS","PAT","VIS","PARAM"};
   for(int t=0;t<tabN;t++){
      int tx=x+1+t*tw;
      bool act=(t==gPanelTab);
      _B(PP+"TB_"+IntegerToString(t),tN[t],tx,y+5,tw-1,TABSH-6,
         act?C_BG:C_HDR, act?C_ACC:C_DIM, 0, 7);
      if(act) _R(PP+"TBL"+IntegerToString(t),tx,y+TABSH-3,tw-1,3,C_ACC,0);
   }
   y += TABSH;

   int cy=y, PAD=12, CW=W-2*PAD;        // 12px content padding per spec
   int cBot=gPanelY+totH-SBH2;           // content bottom (top of status bar)
   int cTop=y;                            // content top (below tab strip)

   // ── TAB 0: SIGNAL ───────────────────────────────────────────────────
   if(gPanelTab==0){
      // 4 sections; distribute leftover height as equal gaps (top+between+bottom)
      int secA=116, secB=104, secC=98, secD=26, ssum=secA+secB+secC+secD;
      int gap=MathMax(6,(cBot-cTop-ssum)/5);
      cy=cTop+gap;
      // ── A) SCORE GROUP (score card w/ header, bar, mini-cards) ──────
      { int sA=cy;
        _R(PP+"SC_BG", x+PAD, cy, CW, secA, C_CARD, 0);   // enclosing card
        int ix=x+PAD+11, iy=cy+11;
        color scHdrC=(gCSc>=ScoreThreshold)?C_GRN2:(gCSc>=(ScoreThreshold-10))?C_YLW:C_RED;
        string svl=StringFormat("%.1f",gCSc);
        _L(PP+"SC_VL",svl, ix, iy, scHdrC, 18, 0);
        int mxX=ix+cvTW(svl,18)+8;
        _L(PP+"SC_MX","/100", mxX, iy+9, C_DIM, 8, 0);
        int pillX=mxX+cvTW("/100",8)+9;
        string ths=StringFormat("thr %.0f",ScoreThreshold);
        _R(PP+"SC_TP", pillX, iy+6, cvTW(ths,7)+12, 16, C_CARD2, 0);
        _L(PP+"SC_TH",ths, pillX+6, iy+9, C_MT, 7, 0);
        color dChipBg=(gCDirS=="BUY")?C_GRN:(gCDirS=="SELL")?C_RED:C_BTN;
        _B(PP+"SC_DC",gCDirS, x+W-PAD-70, iy+2, 58, 22, dChipBg, clrWhite, 0, 8);
        int by=cy+50;                                   // below the tall 18pt number
        int bwd=CW-22, scFillW=(int)(bwd*MathMin(gCSc/100.0,1.0));
        _R(PP+"SC_BB", ix, by, bwd, 7, C_SEC, 0);
        color scBarC=(gCSc>=80)?C_GRN2:(gCSc>=ScoreThreshold)?C_YLW:C_RED;
        if(scFillW>0) _R(PP+"SC_BF", ix, by, scFillW, 7, scBarC, 0);
        _R(PP+"SC_TM", ix+(int)(bwd*ScoreThreshold/100.0)-1, by-2, 2, 11, C_YLW, 0);
        int cy2=cy+66, cw3=(CW-22-14)/3;
        string ce_l[3]={"EMA20","ATR","AMD"};
        string ce_v[3]={StringFormat("%.2f",gCEMA),StringFormat("%.0fp",gCATR),gCAMD};
        for(int i=0;i<3;i++){
           int cx3=ix+i*(cw3+7);
           _R(PP+"SC_C"+IntegerToString(i), cx3, cy2, cw3, 38, C_CARD2, 0);
           _L(PP+"SC_L"+IntegerToString(i), ce_l[i], cx3+7, cy2+6,  C_DIM, 7, 0);
           _L(PP+"SC_V"+IntegerToString(i), ce_v[i], cx3+7, cy2+20, C_TXT, 8, 0);
        }
        cy=sA+secA+gap;
      }
      // ── B) SCORE BREAKDOWN ─────────────────────────────────────────
      { int sB=cy;
        _L(PP+"SB_H","SCORE BREAKDOWN", x+PAD, cy+2, C_DIM, 7, 0);
        int ry=cy+18;
        string sbNm[5]={"ATR","Regime","Spread","Session","Momentum"};
        double sbVl[5]={gScoreATR,gScoreRegime,gScoreSpread,gScoreSession,gScoreMomentum};
        double sbMx[5]={25,25,20,15,15};
        for(int i=0;i<5;i++){
           _L(PP+"SB_L"+IntegerToString(i),sbNm[i], x+PAD, ry+1, C_MT, 8, 0);
           int bX=x+PAD+cvTW("Momentum",8)+10, bW=(x+W-PAD-cvTW("25.0/25",8)-8)-bX;
           _R(PP+"SB_B"+IntegerToString(i), bX, ry+3, bW, 5, C_SEC, 0);
           int fW=(int)(bW*MathMin(sbVl[i]/sbMx[i],1.0));
           if(fW>0) _R(PP+"SB_F"+IntegerToString(i), bX, ry+3, fW, 5, C_ACC, 0);
           _LR(PP+"SB_V"+IntegerToString(i),StringFormat("%.0f/%.0f",sbVl[i],sbMx[i]),
              x+W-PAD, ry+1, C_MT, 8, 0);
           ry += 18;
        }
        cy=sB+secB+gap;
      }
      // ── C) INDICATOR GRID (5 rows × 2 cols, space-between) ──────────
      { int sC=cy;
        _R(PP+"IN_BG", x+PAD, cy, CW, secC, C_CARD, 0);
        string inLA[5]={"Regime","Strength","RSI14","BB break","Vol spike"};
        string inLB[5]={"Momentum","Vol ratio","Zone","EMA slope","---"};
        int inL=x+PAD+12, inR=x+W-PAD-12;
        int colGap=14, colW=(inR-inL-colGap)/2;
        int aValR=inL+colW, bLabL=inL+colW+colGap;
        int ry=cy+9;
        for(int i=0;i<5;i++){
           _L (PP+"IN_LA"+IntegerToString(i),inLA[i], inL,   ry, C_DIM, 8, 0);
           _LR(PP+"IN_VA"+IntegerToString(i),"---",   aValR, ry, C_TXT, 8, 0);
           _L (PP+"IN_LB"+IntegerToString(i),inLB[i], bLabL, ry, C_DIM, 8, 0);
           _LR(PP+"IN_VB"+IntegerToString(i),"---",   inR,   ry, C_TXT, 8, 0);
           ry += 17;
        }
        cy=sC+secC+gap;
      }
      // ── D) SESSION STRIP ───────────────────────────────────────────
      { _R(PP+"SS_BG", x+PAD, cy, CW, secD, C_CARD, 0);
        color ssCol=(GetSessionQuality(gCSes)>=0.70)?C_GRN2:C_DIM;
        _L (PP+"SS_DT","●",  x+PAD+11,  cy+9, ssCol, 8, 0);
        _L (PP+"SS_NM",gCSesDN, x+PAD+26, cy+9, C_TXT, 9, 0);
        _LR(PP+"SS_QL",StringFormat("quality %.2f · lot x%.1f",gCSessQual,1.0),
            x+W-PAD-11, cy+10, C_DIM, 7, 0);
      }
   }
   // ── TAB 1: ACCT ─────────────────────────────────────────────────────
   else if(gPanelTab==1){
      int secA=114, secB=88, secC=78, ssum=secA+secB+secC;
      int gap=MathMax(8,MathMin(18,(cBot-cTop-ssum)/4));
      cy=cTop+gap;
      // ── A) 2×2 account cards ───────────────────────────────────────
      { int sA=cy, cardW=(CW-8)/2;
        string cLbl[4]={"BALANCE","EQUITY","FLOATING P/L","FREE MARGIN"};
        for(int r=0;r<2;r++) for(int c=0;c<2;c++){
           int idx=r*2+c;
           int cxc=x+PAD+c*(cardW+8), cyc=cy+r*(53+8);
           _R(PP+"AC_C"+IntegerToString(idx), cxc, cyc, cardW, 53, C_CARD, 0);
           _L(PP+"AC_L"+IntegerToString(idx),cLbl[idx], cxc+11, cyc+9,  C_DIM, 7, 0);
           _L(PP+"AC_V"+IntegerToString(idx),"$--",      cxc+11, cyc+26, C_TXT, 12, 0);
        }
        cy=sA+secA+gap;
      }
      // ── B) RISK / DRAWDOWN card ────────────────────────────────────
      { int sB=cy;
        _R(PP+"DR_BG", x+PAD, cy, CW, secB, C_CARD, 0);
        int ix=x+PAD+11, iw=CW-22;
        _L (PP+"DR_H","DRAWDOWN (day)", ix, cy+9, C_DIM, 7, 0);
        _LR(PP+"DR_PV","--",            x+W-PAD-11, cy+8, C_GRN2, 9, 0);
        _R(PP+"DR_BB", ix, cy+26, iw, 5, C_SEC, 0);
        _R(PP+"DR_BF", ix, cy+26, 0,  5, C_GRN2, 0);
        string rkLbl[4]={"Daily limit","Cooldown","Base risk","Max risk"};
        int hw2=(iw-14)/2, ry=cy+40;
        for(int r=0;r<2;r++) for(int c=0;c<2;c++){
           int idx=r*2+c, rxc=ix+c*(hw2+14);
           _L (PP+"RK_L"+IntegerToString(idx),rkLbl[idx], rxc,      ry+r*18, C_DIM, 7, 0);
           _LR(PP+"RK_V"+IntegerToString(idx),"--",        rxc+hw2, ry+r*18, C_MT,  8, 0);
        }
        cy=sB+secB+gap;
      }
      // ── C) TRADES (session) card ───────────────────────────────────
      { int sC=cy;
        _L(PP+"TR_H","TRADES (session)", x+PAD, cy+2, C_DIM, 7, 0);
        _R(PP+"TR_BG", x+PAD, cy+16, CW, secC-16, C_CARD, 0);
        string gLbl[6]={"TRADES","WIN RATE","PROFIT FACTOR","TODAY P/L","AVG WIN","W/L RATIO"};
        int gw3c=(CW-24)/3, gy=cy+26;
        for(int r=0;r<2;r++) for(int c=0;c<3;c++){
           int idx=r*3+c, txc=x+PAD+11+c*gw3c;
           _L(PP+"TG_L"+IntegerToString(idx),gLbl[idx], txc, gy+r*28,    C_DIM, 7, 0);
           _L(PP+"TG_V"+IntegerToString(idx),"--",       txc, gy+r*28+13, C_TXT, 10, 0);
        }
      }
   }
   // ── TAB 2: GATES ────────────────────────────────────────────────────
   else if(gPanelTab==2){
      int secA=20, secB=190, secC=26, secD=80, ssum=secA+secB+secC+secD;
      int gap=MathMax(6,MathMin(16,(cBot-cTop-ssum)/5));
      cy=cTop+gap;
      // ── A) header row ──────────────────────────────────────────────
      { _L(PP+"GT_H","ENTRY GATES", x+PAD, cy+4, C_MT, 7, 0);
        color gpC=(gGatesPass>=10)?C_GRN2:(gGatesPass>=6)?C_YLW:C_RED;
        _LR(PP+"GT_P",StringFormat("%d / 10 PASS",gGatesPass), x+W-PAD, cy+4, gpC, 7, 0);
        cy += secA+gap;
      }
      // ── B) gates card (9 rows w/ dividers) ─────────────────────────
      { int sB=cy;
        _R(PP+"GT_BG", x+PAD, cy, CW, secB, C_CARD, 0);
        int ix=x+PAD+11, ry=cy+8, rh=(secB-16)/10;
        string gNm[10]={"Spread / ATR","ATR floor","Score threshold",
                       "Conviction","EMA alignment","MTF bias (M15)","Same-pair limits",
                       "Correlation block","Margin level","Max simultaneous"};
        string gNo[10]={"1","2","3","4","5","5.5","6","7","8","9"};
        for(int i=0;i<10;i++){
           color gC=gGate[i]?C_GRN2:C_RED;
           int yy=ry+i*rh;
           _L (PP+"GR_K"+IntegerToString(i),gGate[i]?"\x2713":"\x2717", ix, yy, gC, 9, 0);
           _L (PP+"GR_N"+IntegerToString(i),gNo[i]+" · "+gNm[i], ix+18, yy+1, gGate[i]?C_MT:C_DIM, 8, 0);
           _LR(PP+"GR_S"+IntegerToString(i),gGateVal[i], x+W-PAD-11, yy+1, C_DIM2, 7, 0);
           if(i<9) _R(PP+"GR_D"+IntegerToString(i), ix, yy+rh-2, CW-22, 1, C_HDR, 0);
        }
        cy=sB+secB+gap;
      }
      // ── C) live banner ─────────────────────────────────────────────
      { bool allPass=(gGatesPass>=10);
        _R(PP+"GT_AB", x+PAD, cy, CW, secC, allPass?C_CARD:(color)C'26,20,22', 0);
        _L(PP+"GT_AD","●", x+PAD+11, cy+7, allPass?C_GRN2:C_RED2, 8, 0);
        _L(PP+"GT_AL",allPass?"All gates pass — awaiting candidate":StringFormat("%d/10 gates — auto entry blocked",gGatesPass),
           x+PAD+26, cy+7, allPass?C_GRN2:C_YLW, 7, 0);
        _LR(PP+"GT_AR",gCooldownReady?"cd READY":StringFormat("cd %d",gCooldownBarsLeft),
           x+W-PAD-11, cy+7, gCooldownReady?C_GRN2:C_YLW, 7, 0);
        cy += secC+gap;
      }
      // ── D) AMD structure (pill auto-sized to its value, drawn inside) ─
      { _L(PP+"AMD_H","AMD STRUCTURE", x+PAD, cy+2, C_MT, 7, 0);
        int aw=(CW-8)/2, ay0=cy+18;
        string aNm[4]={"Manipulation","Accumulation","Distribution","Inversed FVG"};
        string aVl[4]; bool aOn[4];
        aVl[0]=gAMDManip?"YES":"none";            aOn[0]=gAMDManip;
        aVl[1]=gAMDAccum?"YES":"no";              aOn[1]=gAMDAccum;
        aVl[2]=(gAMDDistDir!="")?gAMDDistDir:"—";  aOn[2]=(gAMDDistDir!="");
        aVl[3]=gAMDInvFVG?"YES":"no";             aOn[3]=gAMDInvFVG;
        for(int r=0;r<2;r++) for(int c=0;c<2;c++){
           int idx=r*2+c, ax=x+PAD+c*(aw+8), ay=ay0+r*32;
           _R(PP+"AMD_C"+IntegerToString(idx), ax, ay, aw, 28, C_CARD, 0);
           _L(PP+"AMD_L"+IntegerToString(idx),aNm[idx], ax+11, ay+10, C_DIM, 7, 0);
           int vw=cvTW(aVl[idx],7), pw=vw+14, plx=ax+aw-11-pw;   // pill right-aligned inside card
           _R(PP+"AMD_P"+IntegerToString(idx), plx, ay+6, pw, 16, aOn[idx]?C_GRN:C_CARD2, 0);
           _L(PP+"AMD_V"+IntegerToString(idx),aVl[idx], plx+7, ay+9, aOn[idx]?(color)C'6,20,12':C_MT2, 7, 0);
        }
      }
   }
   // ── TAB 3: TRADE ────────────────────────────────────────────────────
   else if(gPanelTab==3){
      int secA=40, secB=40, secC=30, secD=72, secE=128, ssum=secA+secB+secC+secD+secE;
      int gap=MathMax(6,MathMin(14,(cBot-cTop-ssum)/6));
      cy=cTop+gap;
      double bAsk=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
      double bBid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      int bwt=(CW-8)/2;
      // ── A) ARM toggle ──────────────────────────────────────────────
      _B(PP+"BB_TG", gArmed?"■  ARMED — AUTO-ENTRY LIVE":"□  DISARMED — TAP TO ARM",
         x+PAD, cy, CW, secA, gArmed?C_GRN:(color)C'42,20,22', gArmed?clrWhite:C_RED2, 0, 9);
      cy += secA+gap;
      // ── B) BUY / SELL ──────────────────────────────────────────────
      _B(PP+"BB_BY",StringFormat("BUY\n%.2f",bAsk),  x+PAD,       cy, bwt, secB, C_GRN, clrWhite, 0, 11);
      _B(PP+"BB_SL",StringFormat("SELL\n%.2f",bBid), x+PAD+bwt+8, cy, bwt, secB, C_RED, clrWhite, 0, 11);
      cy += secB+gap;
      // ── C) CLOSE row (3 buttons) ───────────────────────────────────
      { int cw3=(CW-14)/3;
        _B(PP+"BB_CA","CLOSE ALL", x+PAD,             cy, cw3, secC, C_BTN, C_MT,  0, 8);
        _B(PP+"BB_CP","CLOSE +",   x+PAD+cw3+7,       cy, cw3, secC, (color)C'16,35,26', C_GRN2, 0, 8);
        _B(PP+"BB_CN","CLOSE −",   x+PAD+2*(cw3+7),   cy, cw3, secC, (color)C'34,19,20', C_RED2, 0, 8);
        cy += secC+gap;
      }
      // ── D) LOT card ────────────────────────────────────────────────
      { int sD=cy, ix=x+PAD+11, iw=CW-22;
        _R(PP+"LOT_BG", x+PAD, cy, CW, secD, C_CARD, 0);
        _L(PP+"BB_LLA","LOT", ix, cy+16, C_MT, 8, 0);
        _B(PP+"BB_LM","−", ix+32,     cy+10, 28, 28, C_BTN, C_TXT, 0, 12);
        int eW=iw-32-28-8-28-8-56;
        _E(PP+"BB_LE",StringFormat("%.2f",gPanelLot), ix+64, cy+11, eW, 26, 0);
        _B(PP+"BB_LP","+", ix+64+eW+4, cy+10, 28, 28, C_BTN, C_TXT, 0, 12);
        _B(PP+"BB_RM",gPanelRisk?"RISK %":"FIXED", ix+iw-54, cy+10, 54, 28, gPanelRisk?C_YLW:C_BTN,
           gPanelRisk?(color)C'6,20,12':C_MT2, 0, 8);
        int qwt=(iw-21)/4, qy=cy+44;
        _B(PP+"BB_L1",".01", ix,             qy, qwt, 22, C_CARD2, C_MT2, 0, 8);
        _B(PP+"BB_L5",".05", ix+qwt+7,       qy, qwt, 22, C_CARD2, C_MT2, 0, 8);
        _B(PP+"BB_L0",".10", ix+2*(qwt+7),   qy, qwt, 22, C_CARD2, C_MT2, 0, 8);
        _B(PP+"BB_L2",".50", ix+3*(qwt+7),   qy, qwt, 22, C_CARD2, C_MT2, 0, 8);
        cy=sD+secD+gap;
      }
      // ── E) TRADE PARAMS card ───────────────────────────────────────
      { int sE=cy, ix=x+PAD+11, ir=x+W-PAD-11;
        _R(PP+"PRM_BG", x+PAD, cy, CW, secE, C_CARD, 0);
        _L (PP+"SL_PH","TRADE PARAMS", ix, cy+11, C_DIM, 7, 0);
        _LR(PP+"SL_PHR","overrides inputs live", ir, cy+11, C_DIM2, 7, 0);
        // TP row — place OFF toggle after the measured label, edit after toggle
        int r1=cy+26;
        _L (PP+"SL_TPL","Take Profit", ix, r1+5, C_MT2, 8, 0);
        int tpX=ix+cvTW("Take Profit",8)+8;
        _B (PP+"BB_TP",gTPEnabled?"ON":"OFF", tpX, r1+2, 34, 22, gTPEnabled?C_GRN:C_BTN, gTPEnabled?clrWhite:C_MT2, 0, 7);
        _E (PP+"EP_TP",StringFormat("%.0f",gTPPips), tpX+40, r1+2, 42, 22, 0);
        _L (PP+"SL_TPU","p", tpX+86, r1+5, C_DIM2, 7, 0);
        _LR(PP+"SL_T$","$--", ir, r1+5, C_GRN2, 8, 0);
        _R(PP+"PRM_D", ix, cy+54, ir-ix, 1, C_HDR, 0);
        // 2×2 grid: each edit box placed after its measured label
        int colR=ix+(ir-ix)/2+6, r2=cy+62, r3=cy+86;
        int slX=ix+cvTW("Stop",8)+8;
        _L(PP+"SL_SLL","Stop", ix, r2+5, C_MT2, 8, 0);
        _E(PP+"EP_SL",StringFormat("%.0f",gInitialStopPips), slX, r2+2, 38, 22, 0);
        _L(PP+"SL_SLU","p", slX+42, r2+5, C_DIM2, 7, 0);
        int trX=colR+cvTW("Trail",8)+8;
        _L(PP+"SL_TRL","Trail", colR, r2+5, C_MT2, 8, 0);
        _E(PP+"EP_TR",StringFormat("%.0f",gTrailPips), trX, r2+2, 38, 22, 0);
        _L(PP+"SL_TRP","p", trX+42, r2+5, C_DIM2, 7, 0);
        _LR(PP+"SL_TRU","$--", ir, r2+5, C_MT2, 7, 0);
        int beX=ix+cvTW("BE trig",8)+8;
        _L(PP+"SL_BEL","BE trig", ix, r3+5, C_MT2, 8, 0);
        _E(PP+"EP_BE",StringFormat("%.0f",gBETriggerPips), beX, r3+2, 38, 22, 0);
        _L(PP+"SL_BSL","p", beX+42, r3+5, C_DIM2, 7, 0);
        int bkX=colR+cvTW("BE lock",8)+8;
        _L(PP+"SL_BEL2","BE lock", colR, r3+5, C_MT2, 8, 0);
        _E(PP+"EP_BK",StringFormat("%.1f",gBELockMargin), bkX, r3+2, 38, 22, 0);
        _L(PP+"SL_BKU","p", bkX+42, r3+5, C_DIM2, 7, 0);
        _LR(PP+"SL_BE$","$--", ir, r3+5, C_MT2, 7, 0);
        // ATR stop row
        _R(PP+"PRM_D2", ix, cy+112, ir-ix, 1, C_HDR, 0);
        double stopMult = UseGoldMode(_Symbol)?Gold_StopATRMult:InitialStopATRMult;
        double stp=MathMax((gCATR>0.5?gCATR*stopMult:20.0),5.0);
        if(MaxStopPips>0 && stp>MaxStopPips) stp=MaxStopPips;
        _L (PP+"BB_RI",StringFormat("ATR stop  ≈ %.1f p  ATR×%.1f",stp,UseGoldMode(_Symbol)?Gold_StopATRMult:InitialStopATRMult), ix, cy+118, C_MT2, 7, 0);
        _LR(PP+"SL_AT$",StringFormat("$%.2f",stp*GetPipValue(_Symbol)*gPanelLot), ir, cy+118, C_RED2, 7, 0);
      }
   }
   // ── TAB 4: AI ───────────────────────────────────────────────────────
   else if(gPanelTab==4){
      int gap=12; cy=cTop+gap;
      int bwai=(CW-9)/2;
      _B(PP+"ANA","⟳ ANALYZE",   x+PAD,         cy, bwai, 34, C_BTN, C_ACC, 0, 8);
      _B(PP+"ARV","✦ AI REVIEW", x+PAD+bwai+9,  cy, bwai, 34, (color)C'27,24,16', C_YLW, 0, 8);
      cy += 34+gap;
      // AI CONTROL toggle (full width) — ON grn/white, OFF dark-red/red2.
      bool ctlOn = (AICouncilCanRun() && gAICtl);
      string ctlTxt = AICouncilCanRun()
                        ? (ctlOn ? "■  AI CONTROL: ON — council gates entries"
                                 : "□  AI CONTROL: OFF — advisory only")
                        : "□  AI CONTROL — set keys/proxy + AICouncil_On";
      _B(PP+"AICTL", ctlTxt, x+PAD, cy, CW, 34,
         ctlOn?C_GRN:(color)C'42,20,22', ctlOn?clrWhite:C_RED2, 0, 8);
      cy += 34+8;
      // SPEED toggle (added after the design) — FAST-ONLY polls FAST class only.
      int fastN=0; for(int _i=0;_i<gAIPn;_i++) if(gAIP[_i].fast) fastN++;
      string spdTxt = gAIFastOnly
         ? StringFormat("■  SPEED: FAST-ONLY — %d of %d",fastN,gAIPn)
         : StringFormat("□  SPEED: ALL — %d providers",gAIPn);
      _B(PP+"AISPD", spdTxt, x+PAD, cy, CW, 30,
         gAIFastOnly?(color)C'18,30,26':C_BTN, gAIFastOnly?C_GRN2:C_MT, 0, 8);
      cy += 30+gap;
      // ── Council card (hdr bg) ──────────────────────────────────────────
      int cardH = cBot-cy-gap;
      _R(PP+"AI_BG", x+PAD, cy, CW, cardH, C_HDR, 0);
      int ix    = x+PAD+13;
      int cardR = x+PAD+CW-13;
      int mkX   = ix+100;         // ✓/✗ mark column (wide enough for "Groq-OSS120")
      int mdX   = ix+116;         // model column
      _L(PP+"AISUM", (gAICR.ran?gAICR.summary:"tap ANALYZE / AI REVIEW"),
         ix, cy+12, gAICR.ran?C_ACC:C_DIM, 8, 0);
      int rowTop = cy+34;
      int rowH   = 16;
      int rowsFit = (cardH - 34 - 22) / rowH;   // rows that fit above the footer
      if(rowsFit > AI_MAX_PROVIDERS) rowsFit = AI_MAX_PROVIDERS;
      for(int _r=0; _r<rowsFit; _r++){
         int ry = rowTop + _r*rowH;
         _L (PP+"AIR"+IntegerToString(_r), "", ix,  ry, C_MT2, 8, 0);   // name
         _L (PP+"AIK"+IntegerToString(_r), "", mkX, ry, C_GRN2,8, 0);   // ✓/✗ mark
         _L (PP+"AIM"+IntegerToString(_r), "", mdX, ry, C_DIM, 8, 0);   // model
         _LR(PP+"AIC"+IntegerToString(_r), "", cardR,ry, C_MT,  8, 0);  // conf% right
      }
      gAIRowsFit = rowsFit;       // remember how many rows exist for AI_PanelRun
      if(gAICR.ran) AI_FillRows(rowsFit);   // repopulate on tab switch (not just on click)
      _R(PP+"AIDV", ix, cy+cardH-24, CW-26, 1, C_DIV, 0);              // footer divider
      _L(PP+"AIF",
         (gAIPn>0 ? StringFormat("● %d providers · min %d%% approve · %s",gAIPn,gAIApprovalPct,(gAIFastOnly?"FAST-ONLY":"ALL"))
                  : (AICouncilProxyConfigured() ? "● proxy ready · providers load on run" : "● no keys/proxy set · local read only")),
         ix, cy+cardH-16, C_DIM2, 7, 0);
      _L(PP+"AIT","", 3000, 2000, C_DIM, 7, 0);    // hidden compat
   }
   // ── TAB 5: BIAS ─────────────────────────────────────────────────────
   else if(gPanelTab==5){
      int lcnt=0, scnt=0;
      for(int i=0;i<6;i++){if(gBias[i]==1)lcnt++;if(gBias[i]==-1)scnt++;}
      int entry=gBias[1];
      color hdrC=(lcnt>scnt)?C_GRN2:(scnt>lcnt)?C_RED:C_YLW;
      string hdrW=(lcnt>scnt)?"LONG":(scnt>lcnt)?"SHORT":"MIXED";
      int secA=104, secB=196, secC=46, ssum=secA+secB+secC;
      int gap=MathMax(6,MathMin(14,(cBot-cTop-ssum)/4));
      cy=cTop+gap;
      // ── A) confluence summary card ─────────────────────────────────
      { int sA=cy, ix=x+PAD+12, ir=x+W-PAD-12;
        _R(PP+"BI_SUM", x+PAD, cy, CW, secA, C_CARD, 0);
        _L (PP+"BI_BS",hdrW, ix, cy+11, hdrC, 18, 0);
        _L (PP+"BI_CF","confluence", ix+cvTW(hdrW,18)+9, cy+19, C_DIM, 8, 0);
        _LR(PP+"BI_TF",StringFormat("%d / 6 TF",MathMax(lcnt,scnt)), ir, cy+17, C_MT, 9, 0);
        int segGap=5, segW=(ir-ix-5*segGap)/6, sgy=cy+50;   // below the tall 18pt headline
        for(int i=0;i<6;i++){
           color sgC=(gBias[i]==1)?C_GRN:(gBias[i]==-1)?C_RED:C_DIV;
           _R(PP+"BI_SEG"+IntegerToString(i), ix+i*(segW+segGap), sgy, segW, 6, sgC, 0);
        }
        _L(PP+"BI_N0",StringFormat("Entry TF M5 leans %s — %d bull · %d bear.",
           (entry==1?"long":entry==-1?"short":"flat"),lcnt,scnt), ix, cy+66, C_DIM, 7, 0);
        _L(PP+"BI_N1",StringFormat("Net %s across 6 timeframes.",
           (lcnt>scnt?"long":scnt>lcnt?"short":"mixed")), ix, cy+80, C_DIM, 7, 0);
        cy=sA+secA+gap;
      }
      // ── B) per-timeframe ladder card ───────────────────────────────
      { int sB=cy, ix=x+PAD+11, ir=x+W-PAD-11;
        _R(PP+"BI_TBL", x+PAD, cy, CW, secB, C_CARD, 0);
        int rh=(secB-24)/6, hy=cy+8;
        int dpW=44, emW=24, barL=ix+40, barR=ir-dpW-emW-14;
        _L (PP+"BI_HT","TF",  ix, hy, C_DIM, 7, 0);
        _L (PP+"BI_HB","SELL \x25C4 BIAS \x25BA BUY", barL+6, hy, C_DIM, 7, 0);
        _LR(PP+"BI_HD","DIR", ir-emW-6, hy, C_DIM, 7, 0);
        _LR(PP+"BI_HE","EMA", ir, hy, C_DIM, 7, 0);
        string tfN[6]={"M1","M5","M15","H1","H4","D1"};
        int bw=barR-barL, cx=barL+bw/2, ry=cy+24;
        for(int i=0;i<6;i++){
           int bc=gBias[i]; bool isEntry=(i==1);
           int yy=ry+i*rh, mid=yy+rh/2;
           string bD=(bc==1)?"BUY":(bc==-1)?"SELL":"NEUT";
           _L(PP+"BT_N"+IntegerToString(i),tfN[i], ix, mid-6, isEntry?C_TXT:C_MT, isEntry?8:7, 0);
           _R(PP+"BT_BB"+IntegerToString(i), barL, mid-3, bw, 6, C_SEC, 0);
           _R(PP+"BT_CT"+IntegerToString(i), cx-1, mid-6, 1, 12, C_BRD2, 0);
           if(bc==1)      _R(PP+"BT_BF"+IntegerToString(i), cx, mid-3, bw/4, 6, C_GRN, 0);
           else if(bc==-1)_R(PP+"BT_BF"+IntegerToString(i), cx-bw/4, mid-3, bw/4, 6, C_RED, 0);
           else           _R(PP+"BT_BF"+IntegerToString(i), cx-1, mid-3, 2, 6, C_DIM, 0);
           color pC=(bc==1)?C_GRN:(bc==-1)?C_RED:C_BTN;
           _R (PP+"BT_DP"+IntegerToString(i), ir-emW-8-dpW, mid-8, dpW, 16, pC, 0);
           _L (PP+"BT_DB"+IntegerToString(i),bD, ir-emW-8-dpW+7, mid-6, clrWhite, 7, 0);
           _LR(PP+"BT_EM"+IntegerToString(i), gBiasEMA[i]>0?"\x25B2":"\x25BC",
               ir, mid-6, gBiasEMA[i]>0?C_GRN2:C_RED2, 8, 0);
           if(i<5) _R(PP+"BT_RD"+IntegerToString(i), ix, yy+rh, CW-22, 1, C_HDR, 0);
        }
        cy=sB+secB+gap;
      }
      // ── C) footer explanation card ─────────────────────────────────
      { _R(PP+"BI_FC", x+PAD, cy, CW, secC, C_HDR, 0);
        int ix=x+PAD+11;
        _L(PP+"BI_F0","Bias bar = EMA20 slope per timeframe.",              ix, cy+8,  C_DIM, 7, 0);
        _L(PP+"BI_F1","EMA col = price above \x25B2 / below \x25BC EMA20.",  ix, cy+21, C_DIM, 7, 0);
        _L(PP+"BI_F2","Higher-TF disagreement lowers conviction.",          ix, cy+34, C_DIM, 7, 0);
      }
   }
   // ── TAB 6: POSITIONS ────────────────────────────────────────────────
   else if(gPanelTab==6){ PanelBuildPositions(cTop,cBot,x,W,PAD,CW); }
   else if(gPanelTab==7){ PanelBuildPatterns(cTop+8,cBot,x,W,PAD,CW); }
   else if(gPanelTab==8){ PanelBuildVisuals(cTop+8,cBot,x,W,PAD,CW); }
   else if(gPanelTab==9){ PanelBuildParams(cTop+8,cBot,x,W,PAD,CW); }

   // ── STATUS BAR (pinned to the panel bottom) ─────────────────────────
   int sby = gPanelY + totH - SBH2;
   _R(PP+"SBR",  x, sby, W, SBH2, C_HDR, 0);
   _L(PP+"BB_SP","Sp:--p",  x+8,    sby+11, C_GRN2, 7, 0);
   _L(PP+"BB_BD","Bid:--",  x+66,   sby+11, C_MT,   7, 0);
   _L(PP+"BB_TD","Day:--",  x+150,  sby+11, C_MT,   7, 0);
   _L(PP+"BB_PC","Pos:--",  x+224,  sby+11, C_MT,   7, 0);
   _B(PP+"BB_EX","CSV",     x+W-52, sby+6, 34, SBH2-12, C_BTN, C_MT, 0, 7);

   // ── RESIZE GRIP (drag bottom-right corner) ─────────────────────────
   _LR(PP+"RZG","\x25E2", x+W-3, sby+SBH2-12, C_DIM, 8, 0);

   // ── HIDDEN COMPAT LABELS (keep for legacy PanelExportCSV) ───────────
   int hx=3000, hy=2000;
   _L(PP+"BB_EC","",    hx,hy,C_DIM,7,0);
   _L(PP+"SV"+"TW","0", hx,hy,C_GRN,7,0);
   _L(PP+"SV"+"TL","0", hx,hy,C_RED,7,0);
   _L(PP+"SV"+"PF","--",hx,hy,C_TXT,7,0);
   _L(PP+"SV"+"DL","--",hx,hy,C_DIM,7,0);

   PanelPaint();
}

// ── PanelDestroy ─────────────────────────────────────────────────────
void PanelDestroy(){
   if(gCvReady){ gCv.Destroy(); gCvReady=false; }
   gWgN=0;
   for(int i=ObjectsTotal(0)-1; i>=0; i--){
      if(StringFind(ObjectName(0,i),PP)==0)
         ObjectDelete(0,ObjectName(0,i));
   }
   ChartRedraw();
}

// Light refresh for tab switches / toggles: drop only the real overlay
// objects (edit fields etc.) and reset the widget list, but KEEP the canvas
// bitmap so PanelCreate can reuse it — fast, no flicker, responsive clicks.
void PanelRefresh(){
   gWgN=0;
   for(int i=ObjectsTotal(0)-1; i>=0; i--){
      string nm=ObjectName(0,i);
      if(nm==CV_NAME) continue;                 // keep the bitmap
      if(StringFind(nm,PP)==0) ObjectDelete(0,nm);
   }
   PanelCreate();
}

// ── Manual order from panel ──────────────────────────────────────────
void PanelDoOrder(int dir){
   string sym = _Symbol;
   double pip = GetPipSize(sym);
   if(pip <= 0) { Print("Panel order failed: unknown pip size"); return; }
   double ask = SymbolInfoDouble(sym,SYMBOL_ASK);
   double bid = SymbolInfoDouble(sym,SYMBOL_BID);
   int    digs= (int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   double spPips = (ask-bid)/pip;
   string tradeWhy = "";
   if(!TradingAllowedForDirection(sym, dir, tradeWhy)) {
      Print("Panel order blocked: ", tradeWhy);
      return;
   }
   bool   goldMode = UseGoldMode(sym);
   double stopMult = goldMode ? Gold_StopATRMult : InitialStopATRMult;
   double stopPips = MathMax((gCATR>0.5 ? gCATR*stopMult : 20.0), StopFloorPips(sym,pip,spPips));
   if(goldMode && stopPips < 12.0) stopPips = 12.0;
   if(MaxStopPips > 0 && stopPips > MaxStopPips) {
      PrintFormat("Panel order blocked: stop %.1fp > MaxStopPips %.1f", stopPips, MaxStopPips);
      return;
   }

   double lot = NormalizeVolumeDown(sym, gPanelLot, true);
   if(gPanelRisk){
      lot = SizeLot(sym, stopPips, AccountInfoDouble(ACCOUNT_BALANCE), 1.0);
   }
   if(lot <= 0) { Print("Panel order failed: volume/risk constraints vetoed the trade"); return; }
   double tpPipsM = ComputeTPPips(gCATR, stopPips);   // same rule as auto-entry
   double slPrice, tpPrice=0;
   if(dir==1){
      slPrice = NormalizeDouble(ask - stopPips*pip, digs);
      if(tpPipsM > 0) tpPrice = NormalizeDouble(ask + tpPipsM*pip, digs);
   } else {
      slPrice = NormalizeDouble(bid + stopPips*pip, digs);
      if(tpPipsM > 0) tpPrice = NormalizeDouble(bid - tpPipsM*pip, digs);
   }
   double requested = (dir==1) ? ask : bid;
   if(!ValidateStopDistance(sym, requested, slPrice, dir, digs)) {
      Print("Panel order blocked: broker stop level rejection risk");
      return;
   }
   gTrade.SetTypeFilling(PickFilling(sym));
   double sentSL = slPrice, sentTP = tpPrice;
   bool ok = SendOrderWithRetry(sym, dir, lot, requested, stopPips,
                                tpPipsM, pip, digs, sentSL, sentTP,
                                "MAARS Panel", 3);
   if(!ok){ Print("Panel order failed: ",gTrade.ResultRetcodeDescription()); return; }
   double fill = gTrade.ResultPrice();
   if(fill <= 0.0) fill = requested;
   RecordEntrySlippage(sym, dir, requested, fill, pip);
   ulong tk = ResolveFilledPositionTicket(sym, dir);
   if(tk==0) {
      Print("Panel order warning: filled but position ticket could not be resolved; trailing not attached.");
      return;
   }
   double initPeak = fill;
   AddTrail(tk,sym,dir,(dir==1?fill:ask),(dir==1?bid:fill),spPips,initPeak,sentSL,pip);
   Print("Panel MANUAL ",(dir==1?"BUY":"SELL")," lot=",lot," sl=",sentSL);
}

void PanelCloseAll(){
   for(int i=PositionsTotal()-1;i>=0;i--){
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Symbol()==_Symbol && gPos.Magic()==MagicNumber)
         gTrade.PositionClose(gPos.Ticket());
   }
}
void PanelClosePositive(){
   for(int i=PositionsTotal()-1;i>=0;i--){
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Symbol()==_Symbol && gPos.Magic()==MagicNumber && gPos.Profit()>0)
         gTrade.PositionClose(gPos.Ticket());
   }
}
void PanelCloseNegative(){
   for(int i=PositionsTotal()-1;i>=0;i--){
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Symbol()==_Symbol && gPos.Magic()==MagicNumber && gPos.Profit()<0)
         gTrade.PositionClose(gPos.Ticket());
   }
}

void CloseAllMagicPositions(){
   for(int i=PositionsTotal()-1;i>=0;i--){
      if(!gPos.SelectByIndex(i)) continue;
      if(gPos.Magic()!=MagicNumber) continue;
      gTrade.PositionClose(gPos.Ticket());
   }
}

void TriggerRiskHalt(const string why, const bool closePositions=true){
   if(gEngineHalt != why)
      Print("RISK HALT | ", why);
   gRiskHaltActive = true;
   gRiskHaltReason = why;
   gEngineHalt = why;
   gArmed = false;
   if(closePositions && CloseOnRiskHalt)
      CloseAllMagicPositions();
}

void PanelExportCSV(){
   string path="MAARS_V4_trades_"+IntegerToString((int)TimeLocal())+".csv";
   int fh=FileOpen(path,FILE_WRITE|FILE_CSV|FILE_COMMON,',');
   if(fh==INVALID_HANDLE){ Print("Export: cannot open ",path); return; }
   FileWrite(fh,"PosID","Symbol","Type","Exit","Volume","PnL","Swap","Comm");
   if(HistorySelect(0,TimeCurrent())){
      for(int i=0;i<HistoryDealsTotal();i++){
         ulong tk=HistoryDealGetTicket(i);
         if(!HistoryDealSelect(tk)) continue;
         if(HistoryDealGetInteger(tk,DEAL_MAGIC)!=(long)MagicNumber) continue;
         if(HistoryDealGetInteger(tk,DEAL_ENTRY)!=DEAL_ENTRY_OUT) continue;
         FileWrite(fh,
            IntegerToString(HistoryDealGetInteger(tk,DEAL_POSITION_ID)),
            HistoryDealGetString(tk,DEAL_SYMBOL),
            (HistoryDealGetInteger(tk,DEAL_TYPE)==DEAL_TYPE_BUY?"BUY":"SELL"),
            DoubleToString(HistoryDealGetDouble(tk,DEAL_PRICE),5),
            DoubleToString(HistoryDealGetDouble(tk,DEAL_VOLUME),2),
            DoubleToString(HistoryDealGetDouble(tk,DEAL_PROFIT),2),
            DoubleToString(HistoryDealGetDouble(tk,DEAL_SWAP),2),
            DoubleToString(HistoryDealGetDouble(tk,DEAL_COMMISSION),2));
      }
   }
   FileClose(fh);
   _LT(PP+"BB_EC","Saved: "+path);
   Print("Export saved: ",path);
}

// ── PanelUpdate (called from OnTimer every 500ms) ───────────────────
void PanelUpdate(){
   if(!ShowPanel) return;

   if(gDashMode){
      int PAD=16, gap=16, colW=(DASH_W-2*PAD-2*gap)/3, iw=colW-26;
      double _ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK), _bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      double _pip=GetPipSize(_Symbol), _sp=(_pip>0)?(_ask-_bid)/_pip:0;
      double bal=AccountInfoDouble(ACCOUNT_BALANCE), eq=AccountInfoDouble(ACCOUNT_EQUITY);
      double flt=eq-bal, freeM=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      // header
      _BC(PP+"APL", gArmed?C_GRN:C_RED);  _LT(PP+"APL", gArmed?"ARMED":"DISARMED");
      // SIGNAL
      _LT(PP+"D_SC", StringFormat("%.1f",gCSc));
      _LC(PP+"D_SC", (gCSc>=ScoreThreshold)?C_GRN2:(gCSc>=ScoreThreshold-10)?C_YLW:C_RED);
      _RW(PP+"D_SC_BF", (int)(iw*MathMin(gCSc/100.0,1.0)));
      _LT(PP+"D_DC", gCDirS);  _BC(PP+"D_DC", (gCDirS=="BUY")?C_GRN:(gCDirS=="SELL")?C_RED:C_BTN);
      _LT(PP+"DwSE", StringFormat("%.2f",gCEMA)); _LT(PP+"DwSA", StringFormat("%.0fp",gCATR)); _LT(PP+"DwSM", gCAMD);
      { double bvv[5]={gScoreATR,gScoreRegime,gScoreSpread,gScoreSession,gScoreMomentum};
        double bmx[5]={25,25,20,15,15}; int bw2=iw-64-46;
        for(int i=0;i<5;i++){ _RW(PP+"D_Bf"+IntegerToString(i),(int)(bw2*MathMin(bvv[i]/bmx[i],1.0)));
           _LT(PP+"D_BV"+IntegerToString(i),StringFormat("%.0f/%.0f",bvv[i],bmx[i])); } }
      _LT(PP+"D_SSn", gCSesDN);
      // TRADE
      _LT(PP+"BB_BY", StringFormat("BUY\n%.2f",_ask));
      _LT(PP+"BB_SL", StringFormat("SELL\n%.2f",_bid));
      _BC(PP+"BB_TG", gArmed?C_GRN:(color)C'42,20,22');  _LC(PP+"BB_TG", gArmed?clrWhite:C_RED2);
      _LT(PP+"BB_TG", gArmed?"\x25A0 ARMED \x2014 AUTO-ENTRY LIVE":"\x25A1 DISARMED \x2014 TAP TO ARM");
      // ACCOUNT
      _LT(PP+"DwAB", StringFormat("$%.2f",bal)); _LT(PP+"DwAE", StringFormat("$%.2f",eq));
      _LT(PP+"DwAF", StringFormat("%+.2f",flt)); _LC(PP+"DwAF", flt>=0?C_GRN2:C_RED2);
      _LT(PP+"DwAM", StringFormat("$%.0f",freeM));
      { double dd=(gDayStartBalance>0)?((eq-gDayStartBalance)/gDayStartBalance*100):0;
        _LT(PP+"D_DDv",StringFormat("%+.2f%%",dd)); _LC(PP+"D_DDv",(dd<-1.5)?C_RED2:(dd<0)?C_YLW:C_GRN2);
        _RW(PP+"D_DDf",(int)((iw-22)*MathMin(MathAbs(dd)/3.0,1.0)));
        _LT(PP+"D_RV1", gCooldownReady?"READY":IntegerToString(gCooldownBarsLeft)); }
      // GATES
      for(int i=0;i<10;i++){ _LT(PP+"D_GK"+IntegerToString(i),gGate[i]?"\x2713":"\x2717");
         _LC(PP+"D_GK"+IntegerToString(i),gGate[i]?C_GRN2:C_RED);
         _LT(PP+"D_GS"+IntegerToString(i),gGateVal[i]); }
      { bool allP=(gGatesPass>=10);
        _LT(PP+"D_GBl",allP?"All gates pass":StringFormat("%d/10 - entry blocked",gGatesPass)); _LC(PP+"D_GBl",allP?C_GRN2:C_YLW);
        _LC(PP+"D_GBd",allP?C_GRN2:C_RED2); _BC(PP+"D_GBb",allP?C_CARD:(color)C'26,20,22'); }
      // BIAS
      { int lc=0,sc2=0; for(int i=0;i<6;i++){ if(gBias[i]==1)lc++; if(gBias[i]==-1)sc2++; }
        _LT(PP+"D_BIh",(lc>sc2)?"LONG":(sc2>lc)?"SHORT":"MIXED"); _LC(PP+"D_BIh",(lc>sc2)?C_GRN2:(sc2>lc)?C_RED:C_YLW);
        for(int i=0;i<6;i++){ _LC(PP+"D_BIs"+IntegerToString(i),(gBias[i]==1)?C_GRN:(gBias[i]==-1)?C_RED:C_DIV);
           _LT(PP+"D_Td"+IntegerToString(i),(gBias[i]==1)?"BUY":(gBias[i]==-1)?"SELL":"NEUT");
           _BC(PP+"D_Tp"+IntegerToString(i),(gBias[i]==1)?C_GRN:(gBias[i]==-1)?C_RED:C_BTN);
           _LT(PP+"D_Te"+IntegerToString(i),gBiasEMA[i]>0?"\x25B2":"\x25BC"); _LC(PP+"D_Te"+IntegerToString(i),gBiasEMA[i]>0?C_GRN2:C_RED2); } }
      // STATUS BAR
      _LT(PP+"BB_SP", StringFormat("Sp:%.1fp",_sp)); _LC(PP+"BB_SP",(_sp>15)?C_RED:C_GRN2);
      _LT(PP+"BB_BD", StringFormat("Bid:%.2f",_bid));
      _LT(PP+"BB_TD", StringFormat("Day:%+.2f",gSTodPL)); _LC(PP+"BB_TD",gSTodPL>=0?C_GRN:C_RED);
      _LT(PP+"BB_PC", StringFormat("Pos:%d",CountPositionsBySymbol(_Symbol)));
      PanelPaint();
      return;   // skip the tabbed-panel refresh
   }

   double bal  = AccountInfoDouble(ACCOUNT_BALANCE);
   double equ  = AccountInfoDouble(ACCOUNT_EQUITY);
   double flt  = equ - bal;
   double free = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double ask  = SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid  = SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double pip  = GetPipSize(_Symbol);
   double sprd = (pip>0)?(ask-bid)/pip:0;
   double pv   = GetPipValue(_Symbol);

   // ── ALWAYS: armed pill + status bar ──────────────────────────────
   _BC(PP+"APL", gArmed?C_GRN:C_RED);
   _LT(PP+"APL", gArmed?"ARMED":"DISARMED");
   _LT(PP+"BB_SP", StringFormat("Sp:%.1fp",sprd));
   _LC(PP+"BB_SP", (sprd>15)?C_RED:C_GRN2);
   _LT(PP+"BB_BD", StringFormat("Bid:%.2f",bid));
   _LT(PP+"BB_TD", StringFormat("Day:%+.2f",gSTodPL));
   _LC(PP+"BB_TD", gSTodPL>=0?C_GRN:C_RED);
   _LT(PP+"BB_PC", StringFormat("Pos:%d",CountPositionsBySymbol(_Symbol)));

   // ── TAB 0: SIGNAL ────────────────────────────────────────────────
   if(gPanelTab==0){
      color sc = (gCSc>=ScoreThreshold)?C_GRN2:(gCSc>=(ScoreThreshold-10))?C_YLW:C_RED;
      _LT(PP+"SC_VL", StringFormat("%.1f",gCSc));
      _LC(PP+"SC_VL", sc);
      _BC(PP+"SC_DC", (gCDirS=="BUY")?C_GRN:(gCDirS=="SELL")?C_RED:C_BTN);
      _LT(PP+"SC_DC", gCDirS);
      // ── live score fill bar ──
      int _scTW = _wW(PP+"SC_BB");
      if(_scTW > 0){
         int _scFW = (int)(_scTW * MathMin(gCSc / 100.0, 1.0));
         if(_scFW > 0) _RW(PP+"SC_BF", _scFW);
         else          _RW(PP+"SC_BF", 0);
      }
      // mini grid: EMA / ATR / AMD
      _LT(PP+"SC_V0", StringFormat("%.2f",gCEMA));
      _LT(PP+"SC_V1", StringFormat("%.1fp",gCATR));
      _LT(PP+"SC_V2", gCAMD);
      // score breakdown value labels + live bar fills
      double sbVl[5]={gScoreATR,gScoreRegime,gScoreSpread,gScoreSession,gScoreMomentum};
      double sbMx[5]={25,25,20,15,15};
      int _sbTW = _wW(PP+"SB_B0");
      for(int i=0;i<5;i++){
         _LT(PP+"SB_V"+IntegerToString(i),
             StringFormat("%.1f/%.0f",sbVl[i],sbMx[i]));
         if(_sbTW > 0){
            int _sbFW = (int)(_sbTW * MathMin(sbVl[i] / sbMx[i], 1.0));
            if(_sbFW > 0) _RW(PP+"SB_F"+IntegerToString(i), _sbFW);
            else          _RW(PP+"SB_F"+IntegerToString(i), 0);
         }
      }
      // ── indicator grid (10 live fields) ──
      string rsiArrow=(gCRSI>=55)?" \x25B2":(gCRSI<45)?" \x25BC":"";
      bool trUp=(gCRegime=="trending_up"), trDn=(gCRegime=="trending_down");
      // column A: Regime / Strength / RSI14 / BB break / Vol spike
      _LT(PP+"IN_VA0", gCRegime);
      _LC(PP+"IN_VA0", trUp?C_GRN2:trDn?C_RED:C_TXT);
      _LT(PP+"IN_VA1", StringFormat("%.2f",gCStrength));
      _LT(PP+"IN_VA2", StringFormat("%.1f%s",gCRSI,rsiArrow));
      _LC(PP+"IN_VA2", (gCRSI>=55)?C_GRN2:(gCRSI<45)?C_RED:C_TXT);
      _LT(PP+"IN_VA3", gCBBBreak);
      _LC(PP+"IN_VA3", (gCBBBreak=="up")?C_GRN2:(gCBBBreak=="down")?C_RED:C_DIM);
      _LT(PP+"IN_VA4", gCVolSpike?"yes":"no");
      _LC(PP+"IN_VA4", gCVolSpike?C_GRN2:C_DIM);
      // column B: Momentum / Vol ratio / Zone / EMA slope / ---
      _LT(PP+"IN_VB0", gCMomentum);
      _LC(PP+"IN_VB0", (gCMomentum=="strong")?C_GRN2:(gCMomentum=="weak")?C_YLW:C_TXT);
      _LT(PP+"IN_VB1", StringFormat("x%.2f",gCVolRatio));
      _LT(PP+"IN_VB2", gCZone);
      _LC(PP+"IN_VB2", (gCZone=="momentum_up"||gCZone=="overbought")?C_GRN2:(gCZone=="momentum_down"||gCZone=="oversold")?C_RED:C_TXT);
      _LT(PP+"IN_VB3", gCEMASlope);
      _LC(PP+"IN_VB3", (gCEMASlope=="up")?C_GRN2:(gCEMASlope=="down")?C_RED:C_YLW);
      _LT(PP+"IN_VB4", "---");
      _LC(PP+"IN_VB4", C_DIM);
      // session strip
      color ssC=(GetSessionQuality(gCSes)>=0.70)?C_GRN2:C_DIM;
      _LC(PP+"SS_DT", ssC);
      _LT(PP+"SS_NM", gCSesDN);
      _LT(PP+"SS_QL", StringFormat("quality %.2f · lot x%.1f",gCSessQual,1.0));
   }
   // ── TAB 1: ACCT ──────────────────────────────────────────────────
   else if(gPanelTab==1){
      _LT(PP+"AC_V0", StringFormat("$%.2f",bal));
      _LT(PP+"AC_V1", StringFormat("$%.2f",equ));
      _LT(PP+"AC_V2", StringFormat("%+.2f",flt));
      _LC(PP+"AC_V2", flt>=0?C_GRN:C_RED);
      _LT(PP+"AC_V3", StringFormat("$%.0f",free));
      double dd  = (gDayStartBalance>0)?((equ-gDayStartBalance)/gDayStartBalance*100):0;
      double wr  = (gSTot>0)?((double)gSWin/gSTot*100):0;
      double pf  = (gSLPips>0)?(gSWPips/gSLPips):0;
      double avgW= (gSWin>0)?(gSWPips/gSWin):0;
      // drawdown header value
      _LT(PP+"DR_PV", StringFormat("%+.2f%%",dd));
      _LC(PP+"DR_PV", (dd<-1.5)?C_RED2:(dd<0)?C_YLW:C_GRN2);
      // risk params: Daily limit / Cooldown / Base risk / Max risk
      _LT(PP+"RK_V0", StringFormat("%.1f%%",DailyLossLimit*100));
      _LT(PP+"RK_V1", gCooldownReady?"READY":StringFormat("%d",gCooldownBarsLeft));
      _LC(PP+"RK_V1", gCooldownReady?C_GRN2:C_YLW);
      _LT(PP+"RK_V2", StringFormat("%.1f%%",BaseRiskPct*100));
      _LT(PP+"RK_V3", StringFormat("%.1f%%",MaxRiskPct*100));
      // trade stats
      _LT(PP+"TG_V0", IntegerToString(gSTot));
      _LT(PP+"TG_V1", StringFormat("%.0f%%",wr));
      _LC(PP+"TG_V1", (wr>=60)?C_GRN:(wr>=40)?C_YLW:C_RED);
      _LT(PP+"TG_V2", (gSLos>0)?StringFormat("%.2f",pf):"--");
      _LC(PP+"TG_V2", (pf>=1.5)?C_GRN:(pf>=1.0)?C_YLW:C_RED);
      _LT(PP+"TG_V3", StringFormat("%+.2f",gSTodPL));
      _LC(PP+"TG_V3", gSTodPL>=0?C_GRN:C_RED);
      _LT(PP+"TG_V4", (gSWin>0)?StringFormat("%.0fp",avgW):"--");
      _LT(PP+"TG_V5", (gSLos>0)?StringFormat("%.1f",((double)gSWin/gSLos)):"--");
   }
   // ── TAB 2: GATES ─────────────────────────────────────────────────
   else if(gPanelTab==2){
      color gpC=(gGatesPass>=10)?C_GRN2:(gGatesPass>=6)?C_YLW:C_RED;
      _LT(PP+"GT_P", StringFormat("%d/10",gGatesPass));
      _LC(PP+"GT_P", gpC);
      for(int g=0;g<10;g++){
         color gC=gGate[g]?C_GRN2:C_RED;
         _LT(PP+"GR_K"+IntegerToString(g), gGate[g]?"\x2713":"\x2717");
         _LC(PP+"GR_K"+IntegerToString(g), gC);
         _LC(PP+"GR_N"+IntegerToString(g), gGate[g]?C_MT:C_DIM);
         _LT(PP+"GR_S"+IntegerToString(g), gGateVal[g]);
         _LC(PP+"GR_S"+IntegerToString(g), gGate[g]?C_MT:C_RED);
      }
      // live banner
      bool allPass=(gGatesPass>=10);
      _LC(PP+"GT_AD", allPass?C_GRN2:C_RED);
      _LT(PP+"GT_AL", allPass
            ? (gLastBlock=="" ? "10/10 — awaiting entry candidate" : "10/10 — blocked: "+gLastBlock)
            : StringFormat("%d/10 gates — auto entry blocked",gGatesPass));
      _LC(PP+"GT_AL", allPass?C_GRN2:C_YLW);
      _LT(PP+"GT_AR", gCooldownReady?"cd READY":StringFormat("cd %d",gCooldownBarsLeft));
      _LC(PP+"GT_AR", gCooldownReady?C_GRN2:C_YLW);
      // AMD pills are sized to their value at build time (see PanelCreate);
      // they refresh on tab re-entry — no live text update (would break pill fit).
   }
   // ── TAB 3: TRADE ─────────────────────────────────────────────────
   else if(gPanelTab==3){
      _BC(PP+"BB_TG", gArmed?C_GRN:C_RED);
      _LT(PP+"BB_TG", gArmed?"■  ARMED — AUTO-ENTRY LIVE":"□  DISARMED — TAP TO ARM");
      _LT(PP+"BB_BY", StringFormat("BUY\n%.2f",ask));
      _LT(PP+"BB_SL", StringFormat("SELL\n%.2f",bid));
      _ET(PP+"BB_LE", StringFormat("%.2f",gPanelLot));
      _LT(PP+"BB_RM", gPanelRisk?"RISK%":"FIXED");
      _BC(PP+"BB_TP", gTPEnabled?C_GRN:C_DIM);
      _LT(PP+"BB_TP", gTPEnabled?"ON":"OFF");
      // Live edit-field sync — only pushes when value changed, avoids
      // overwriting text the user is currently typing mid-edit.
      static double _lastTP=-1, _lastSL=-1, _lastTR=-1, _lastBE=-1, _lastBK=-1;
      if(gTPPips        != _lastTP) { _ET(PP+"EP_TP", StringFormat("%.0f",gTPPips));          _lastTP = gTPPips; }
      if(gInitialStopPips != _lastSL){ _ET(PP+"EP_SL", StringFormat("%.0f",gInitialStopPips)); _lastSL = gInitialStopPips; }
      if(gTrailPips     != _lastTR) { _ET(PP+"EP_TR", StringFormat("%.0f",gTrailPips));       _lastTR = gTrailPips; }
      if(gBETriggerPips != _lastBE) { _ET(PP+"EP_BE", StringFormat("%.0f",gBETriggerPips));   _lastBE = gBETriggerPips; }
      if(gBELockMargin  != _lastBK) { _ET(PP+"EP_BK", StringFormat("%.1f",gBELockMargin));    _lastBK = gBELockMargin; }
      double stopMult = UseGoldMode(_Symbol)?Gold_StopATRMult:InitialStopATRMult;
      double stpP = MathMax((gCATR>0.5?gCATR*stopMult:20.0),5.0);
      if(MaxStopPips>0 && stpP>MaxStopPips) stpP=MaxStopPips;
      { double _tpShow = ComputeTPPips(gCATR, stpP);
        _LT(PP+"SL_T$",  StringFormat("$%.2f", _tpShow*pv*gPanelLot)); }
      _LT(PP+"SL_TRU", StringFormat("$%.2f",gTrailPips*pv*gPanelLot));
      _LT(PP+"SL_BE$", StringFormat("$%.2f",gBELockMargin*pv*gPanelLot));
      _LT(PP+"SL_AT$", StringFormat("$%.2f",stpP*pv*gPanelLot));
      _LT(PP+"BB_RI",  StringFormat("ATR stop  = %.1f p  ATRx%.1f",stpP,UseGoldMode(_Symbol)?Gold_StopATRMult:InitialStopATRMult));
   }
   // ── TAB 4: AI ────────────────────────────────────────────────────
   else if(gPanelTab==4){
      // live accent header; narrative body is set on ANALYZE/AI REVIEW click
      _LT(PP+"AIH", StringFormat("Score %.1f · Dir %s · AMD %s · ATR %.0fp",gCSc,gCDirS,gCAMD,gCATR));
   }
   // ── TAB 6: POSITIONS (rebuild for live P/L; no edit fields) ──────────
   else if(gPanelTab==7){
      string smc = (gCSMCPatterns == "") ? "NONE" : gCSMCPatterns;
      string candle = (gCCandlePattern == "") ? "NONE" : gCCandlePattern;
      string chart = (gCChartPattern == "") ? "NONE" : gCChartPattern;
      _LT(PP+"PT_TF", EnumToString(SignalTF));
      _LT(PP+"PT_DIR", gCDirS);
      _LC(PP+"PT_DIR", (gCDirS=="BUY")?C_GRN2:(gCDirS=="SELL")?C_RED2:C_YLW);
      _LT(PP+"PT_BAR", gCPatternBar);
      _LT(PP+"PT_SCORE", StringFormat("score %.1f / thr %.0f",gCSc,ScoreThreshold));
      _LT(PP+"PT_CDV", PanelClipText(candle, 22));
      _LC(PP+"PT_CDV", (candle=="NONE")?C_DIM:C_TXT);
      _LT(PP+"PT_CHV", PanelClipText(chart, 22));
      _LC(PP+"PT_CHV", (chart=="NONE")?C_DIM:C_TXT);
      _LT(PP+"PT_EMV", PanelClipText(gEMAScalpSetup, 22));
      _LC(PP+"PT_EMV", (gEMAScalpSetup=="none")?C_DIM:C_ACC);
      _LT(PP+"PT_SMV", StringFormat("+%.1f",gCSMCBonus));
      _LC(PP+"PT_SMV", (gCSMCBonus>0.0)?C_GRN2:C_DIM);
      _LT(PP+"PT_P1", PanelClipText(smc, 42));
      _LC(PP+"PT_P1", (smc=="NONE")?C_DIM:C_ACC);
      _LT(PP+"PT_P2", PanelClipText(gCSetupReason, 42));
      _LT(PP+"PT_P3", StringFormat("adaptive threshold %.1f",gCAdaptiveThreshold));
      _LT(PP+"PT_X1", StringFormat("Regime %s / %s",gCRegime,gCMomentum));
      _LT(PP+"PT_X2", StringFormat("ATR %.1fp  Vol x%.2f  RSI %.1f",gCATR,gCVolRatio,gCRSI));
      string crt = (UseCRTLogic && gCRT_Valid)
         ? StringFormat("CRT H %.2f  L %.2f  50 %.2f",gCRT_High,gCRT_Low,gCRT_Mid)
         : "CRT off / no key candle";
      _LT(PP+"PT_X3", PanelClipText(crt, 42));
      _LC(PP+"PT_X3", (UseCRTLogic && gCRT_Valid)?C_ACC:C_DIM);
   }
   else if(gPanelTab==6){
      // Incremental position-tab update: only rebuild when position count changes.
      static int _lastPosCount = -1;
      int _curPosCount = gTrailCount;
      if(_curPosCount != _lastPosCount) {
         _lastPosCount = _curPosCount;
         PanelRefresh();   // rebuild on position open/close
         _BC(PP+"APL", gArmed?C_GRN:C_RED); _LT(PP+"APL", gArmed?"ARMED":"DISARMED");
      }
      // Always refresh the live P&L and status texts in-place.
      _LT(PP+"BB_SP", StringFormat("Sp:%.1fp",sprd)); _LC(PP+"BB_SP",(sprd>15)?C_RED:C_GRN2);
      _LT(PP+"BB_BD", StringFormat("Bid:%.2f",bid));
      _LT(PP+"BB_TD", StringFormat("Day:%+.2f",gSTodPL)); _LC(PP+"BB_TD",gSTodPL>=0?C_GRN:C_RED);
      _LT(PP+"BB_PC", StringFormat("Pos:%d",CountPositionsBySymbol(_Symbol)));
      PanelPaint();
      return;
   }
   // TAB 5 BIAS: bars sized at PanelCreate time, no live update needed

   PanelPaint();
}

//+------------------------------------------------------------------+
//| AI COUNCIL — prompt builders + panel driver                      |
//+------------------------------------------------------------------+
// Compact market-state string handed to the council on ANALYZE/REVIEW.
string AI_BuildContext(bool review){
   string s = StringFormat("Symbol %s. Composite score %.1f/100, signal direction %s. ",
                            _Symbol, gCSc, gCDirS);
   s += StringFormat("Regime %s, momentum %s, strength %.2f, volatility ratio %.2f. ",
                     gCRegime, gCMomentum, gCStrength, gCVolRatio);
   s += StringFormat("ATR %.0f pips, RSI %.0f (%s), EMA20 slope %s, price %s EMA20 (%.2f). ",
                     gCATR, gCRSI, gCZone, gCEMASlope, (gCDirS=="BUY"?"above":"below"), gCEMA);
   s += StringFormat("AMD structure %s, session %s, gates passing %d of 10. ",
                     gCAMD, gCSes, gGatesPass);
   if(gCSMCBonus > 0.0)
      s += StringFormat("SMC bonus %.1f from %s; adaptive threshold %.1f. ",
                        gCSMCBonus, gCSMCPatterns, gCAdaptiveThreshold);
   s += StringFormat("Session so far: %d trades, %d win / %d loss, today P/L %+.2f. ",
                     gSTot, gSWin, gSLos, gSTodPL);
   s += review ? "Give an overall review verdict on current posture. "
               : "Should this scalping entry be taken right now? ";
   return s;
}

// Context for a concrete entry candidate that already cleared all entry gates.
string AI_BuildGateContext(string sym,string dir,double score,string regime,
                           double atrP,double spP,double stopP,double lot){
   string s = StringFormat("Symbol %s. A %s scalp entry just passed all 10 mechanical gates. "
                           "Score %.1f/100, regime %s. ATR %.0f pips, spread %.1f pips, "
                           "stop %.0f pips, base lot %.2f. ",
                           sym, dir, score, regime, atrP, spP, stopP, lot);
   if(gCSMCBonus > 0.0)
      s += StringFormat("SMC confluence added %.1f points from %s; adaptive threshold %.1f. ",
                        gCSMCBonus, gCSMCPatterns, gCAdaptiveThreshold);
   s += "Approve or reject this entry, pick a position-size multiplier 0.5-1.5, and confirm direction.";
   return s;
}

// Shorten a model id so it fits the model column.
string AI_ModelShort(string m){
   if(StringLen(m) > 15) m = StringSubstr(m,0,14) + "…";
   return m;
}

// Blank one provider row (all four columns).
void AI_BlankRow(int i){
   string s=IntegerToString(i);
   _LT(PP+"AIR"+s,""); _LT(PP+"AIK"+s,""); _LT(PP+"AIM"+s,""); _LT(PP+"AIC"+s,"");
}

// Fill up to `nrows` provider rows from gAIP[] (shared by the click handler and
// the tab renderer, so switching to the AI tab keeps the last council result).
void AI_FillRows(int nrows){
   for(int i=0;i<nrows;i++){
      string s=IntegerToString(i);
      if(i>=gAIPn){ AI_BlankRow(i); continue; }
      _LT(PP+"AIR"+s, gAIP[i].name); _LC(PP+"AIR"+s, gAIP[i].fast?C_MT2:C_DIM);
      if(gAIP[i].ok){
         _LT(PP+"AIK"+s, gAIP[i].approve?"\x2713":"\x2717"); _LC(PP+"AIK"+s, gAIP[i].approve?C_GRN2:C_RED2);
         _LT(PP+"AIM"+s, AI_ModelShort(gAIP[i].model)); _LC(PP+"AIM"+s, C_DIM);
         _LT(PP+"AIC"+s, StringFormat("%d%%",gAIP[i].conf)); _LC(PP+"AIC"+s, C_MT);
      } else {
         bool skipped = (StringFind(gAIP[i].err,"skipped")>=0);
         _LT(PP+"AIK"+s, "\x2014"); _LC(PP+"AIK"+s, skipped?C_DIM2:C_YLW);
         _LT(PP+"AIM"+s, skipped ? "skipped" : gAIP[i].err); _LC(PP+"AIM"+s, C_DIM2);
         _LT(PP+"AIC"+s, "");
      }
   }
}

// Runs the council (or a local fallback) and repaints the AI card.
void AI_PanelRun(bool review){
   int nrows = (gAIRowsFit>0) ? gAIRowsFit : AI_MAX_PROVIDERS;

   if(!AICouncilCanRun()){
      if(!review)
         _LT(PP+"AISUM", StringFormat("Local read · %s / %s on %s",gCRegime,gCMomentum,gCSes));
      else
         _LT(PP+"AISUM", StringFormat("Local review · %d trades · %.0f%% win",gSTot,(gSTot>0?((double)gSWin/gSTot*100):0)));
      _LC(PP+"AISUM",C_MT);
      for(int i=0;i<nrows;i++) AI_BlankRow(i);
      _LT(PP+"AIF","● local read · set API keys/proxy to enable the council");
      PanelPaint();
      return;
   }

   // Live council poll (blocks briefly — proxy fans out, direct is sequential).
   int pollN=0; for(int i=0;i<gAIPn;i++) if(!gAIFastOnly || gAIP[i].fast) pollN++;
   _LT(PP+"AISUM", AICouncilProxyConfigured() ? "Polling proxy council..." : StringFormat("Polling %d providers…", pollN));
   _LC(PP+"AISUM",C_YLW); PanelPaint();
   AICouncilRun(AI_SystemPrompt(), AI_BuildContext(review), false);

   _LT(PP+"AISUM", gAICR.summary);
   _LC(PP+"AISUM", (gAICR.responded>0 && gAICR.approvalPct>=gAIApprovalPct)?C_ACC:C_YLW);

   AI_FillRows(nrows);
   _LT(PP+"AIF", StringFormat("● %d providers · min %d%% approve · %s",
        gAIPn, gAIApprovalPct, (gAICtl?"CONTROL ON":"advisory")));
   PanelPaint();
}

//+------------------------------------------------------------------+
//| Panel click dispatch (shared by real-object + canvas hit-test)   |
//+------------------------------------------------------------------+
void PanelOnClick(const string sp){
   // Panel meta controls
   if(sp == PP+"BCL") {
      gPanelCollapsed = !gPanelCollapsed;
      PanelRefresh();
   } else if(sp == PP+"BHS") {
      gPanelHidden = true;
      PanelDestroy(); PanelCreate();
   } else if(sp == PP+"SHW") {
      gPanelHidden = false;
      PanelDestroy(); PanelCreate();
   } else if(sp == PP+"DASH") {
      gDashMode = !gDashMode;
      if(gDashMode){ gTabPW=gPW; gTabPH=gPH; gPW=DASH_W; gPH=DASH_H; }
      else         { gPW=gTabPW; gPH=gTabPH; }
      PanelRefresh();
   // Tab strip clicks
   } else if(sp == PP+"TB_0") { gPanelTab=0; PanelRefresh();
   } else if(sp == PP+"TB_1") { gPanelTab=1; PanelRefresh();
   } else if(sp == PP+"TB_2") { gPanelTab=2; PanelRefresh();
   } else if(sp == PP+"TB_3") { gPanelTab=3; PanelRefresh();
   } else if(sp == PP+"TB_4") { gPanelTab=4; PanelRefresh();
   } else if(sp == PP+"TB_5") { gPanelTab=5; PanelRefresh();
   } else if(sp == PP+"TB_6") { gPanelTab=6; PanelRefresh();
   } else if(sp == PP+"TB_7") { gPanelTab=7; PanelRefresh();
   } else if(sp == PP+"TB_8") { gPanelTab=8; PanelRefresh();
   } else if(sp == PP+"TB_9") { gPanelTab=9; PanelRefresh();
   // Visual module controls
   } else if(sp == PP+"VM_PREV") {
      gChartMapSelected = (gChartMapSelected<=0) ? CHARTMAP_MODULE_COUNT-1 : gChartMapSelected-1;
      PanelRefresh();
   } else if(sp == PP+"VM_NEXT") {
      gChartMapSelected = (gChartMapSelected+1) % CHARTMAP_MODULE_COUNT;
      PanelRefresh();
   } else if(StringFind(sp, PP+"VM_S") == 0) {
      int mi = (int)StringToInteger(StringSubstr(sp, StringLen(PP+"VM_S")));
      if(mi >= 0 && mi < CHARTMAP_MODULE_COUNT) gChartMapSelected = mi;
      PanelRefresh();
   } else if(sp == PP+"VM_TOG") {
      int idx = MathMax(0, MathMin(CHARTMAP_MODULE_COUNT-1, gChartMapSelected));
      gChartMapEnabled[idx] = !ChartMapIsAttachedIndex(idx);
      if(gChartMapEnabled[idx]) ChartMapAttachModule(idx);
      else                      ChartMapDetachModule(idx);
      PanelRefresh();
   } else if(sp == PP+"VM_RELOAD") {
      int idx = MathMax(0, MathMin(CHARTMAP_MODULE_COUNT-1, gChartMapSelected));
      gChartMapEnabled[idx] = true;
      ChartMapReloadModule(idx);
      PanelRefresh();
   } else if(sp == PP+"VM_ALLON") {
      for(int i=0;i<CHARTMAP_MODULE_COUNT;i++) gChartMapEnabled[i]=true;
      ChartMapApplyAll();
      PanelRefresh();
   } else if(sp == PP+"VM_ALLOFF") {
      for(int i=0;i<CHARTMAP_MODULE_COUNT;i++) gChartMapEnabled[i]=false;
      ChartMapApplyAll();
      PanelRefresh();
   } else if(sp == PP+"VM_EXTRA") {
      int idx = MathMax(0, MathMin(CHARTMAP_MODULE_COUNT-1, gChartMapSelected));
      gChartMapExtra[idx] = !gChartMapExtra[idx];
      if(ChartMapIsAttachedIndex(idx)) ChartMapReloadModule(idx);
      PanelRefresh();
   // AI council buttons
   } else if(sp == PP+"ANA") {
      AI_PanelRun(false);
   } else if(sp == PP+"ARV") {
      AI_PanelRun(true);
   } else if(sp == PP+"AICTL") {
      if(!AICouncilCanRun()){
         _LT(PP+"AIH", gAICouncilOn ? "No API keys/proxy set — configure one to enable control."
                                    : "AICouncil_On is false in PARAM / inputs.");
         PanelPaint();
      } else {
         gAICtl = !gAICtl;
         gAIControlStart = gAICtl;
         ParamSave();
         PrintFormat("AI CONTROL %s", gAICtl ? "ENABLED — council now gates auto-entries"
                                             : "DISABLED — council is advisory only");
         PanelRefresh();
      }
   } else if(sp == PP+"AISPD") {
      gAIFastOnly = !gAIFastOnly;
      ParamSave();
      PrintFormat("AI SPEED MODE: %s", gAIFastOnly ? "FAST-ONLY (SLOW-class providers skipped)"
                                                   : "ALL (every active provider polled)");
      PanelRefresh();
   // Trading controls
   } else if(sp == PP+"BB_TP") { gTPEnabled = !gTPEnabled; ParamSave(); PanelUpdate();
   } else if(sp == PP+"BB_TG") { gArmed = !gArmed; PanelUpdate();
   } else if(sp == PP+"BB_BY") { PanelDoOrder(1);
   } else if(sp == PP+"BB_SL") { PanelDoOrder(-1);
   } else if(sp == PP+"BB_CA") { PanelCloseAll();
   } else if(sp == PP+"BB_CP") { PanelClosePositive();
   } else if(sp == PP+"BB_CN") { PanelCloseNegative();
   } else if(sp == PP+"BB_LM") {
      double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      if(step <= 0) step = 0.01;
      double nl = NormalizeVolumeDown(_Symbol, MathMax(MinLot, gPanelLot - step), true);
      if(nl > 0) gPanelLot = nl;
      PanelUpdate();
   } else if(sp == PP+"BB_LP") {
      double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      if(step <= 0) step = 0.01;
      double nl = NormalizeVolumeDown(_Symbol, gPanelLot + step, true);
      if(nl > 0) gPanelLot = nl;
      PanelUpdate();
   } else if(sp == PP+"BB_L1") { double nl=NormalizeVolumeDown(_Symbol,0.01,true); if(nl>0) gPanelLot=nl; PanelUpdate();
   } else if(sp == PP+"BB_L5") { double nl=NormalizeVolumeDown(_Symbol,0.05,true); if(nl>0) gPanelLot=nl; PanelUpdate();
   } else if(sp == PP+"BB_L0") { double nl=NormalizeVolumeDown(_Symbol,0.10,true); if(nl>0) gPanelLot=nl; PanelUpdate();
   } else if(sp == PP+"BB_L2") { double nl=NormalizeVolumeDown(_Symbol,0.50,true); if(nl>0) gPanelLot=nl; PanelUpdate();
   } else if(sp == PP+"BB_RM") { gPanelRisk = !gPanelRisk; PanelUpdate();
   } else if(sp == PP+"BB_EX") { PanelExportCSV();
   } else if(sp == PP+"PM_PREV") {
      gParamPage = (gParamPage<=0) ? PARAM_PAGES-1 : gParamPage-1;
      PanelRefresh();
   } else if(sp == PP+"PM_NEXT") {
      gParamPage = (gParamPage+1) % PARAM_PAGES;
      PanelRefresh();
   } else if(sp == PP+"PM_RST") {
      bool keepMagic = (gTrailCount>0 || CountTotalPositions()>0);
      int oldMagic = MagicNumber;
      RuntimeParamsInit();
      AICouncilRuntimeInit();
      if(keepMagic) {
         MagicNumber = oldMagic;
         Print("PARAM RESET: MagicNumber kept because EA positions are open.");
      }
      AICouncilInit();
      gTrade.SetExpertMagicNumber(MagicNumber);
      ParamSave();
      PanelRefresh();
   }
}

//+------------------------------------------------------------------+
//| OnChartEvent -- panel button clicks and lot edit                 |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lp, const double &dp, const string &sp) {

   // ── DRAG: title-bar drag moves the unified panel ─────────────────
   if(id == CHARTEVENT_MOUSE_MOVE && ShowPanel && !gPanelHidden) {
      int mx=(int)lp, my=(int)dp;  // lparam=X, dparam=Y
      bool leftDown = ((long)StringToInteger(sp) & 1L) != 0;
      // Freeze chart scroll/drag whenever the cursor is over the panel so
      // clicking a control never pans the chart underneath.
     bool overPanel = (mx>=gPanelX && mx<gPanelX+gPW && my>=gPanelY && my<gPanelY+gPanelH);
     if(overPanel)                            ChartSetInteger(0, CHART_MOUSE_SCROLL, false);
     else if(!gDragging && !gResizing)        ChartSetInteger(0, CHART_MOUSE_SCROLL, true);
     if(gResizing) {
         if(leftDown) {
            int newW = MathMax(296, MathMin(560, gRzStartW + (mx - gRzStartX)));
            int newH = MathMax(200, MathMin(720, gRzStartH + (my - gRzStartY)));
            if(newW != gPW || newH != gPH){ gPW=newW; gPH=newH; PanelDestroy(); PanelCreate(); }
         } else {
            gResizing = false;
            ChartSetInteger(0, CHART_MOUSE_SCROLL, true);
         }
      } else if(gDragging) {
         if(leftDown) {
            int newX = MathMax(0, mx - gDragOffX);
            int newY = MathMax(0, my - gDragOffY);
            int dx = newX - gPanelX;
            int dy = newY - gPanelY;
            if(dx != 0 || dy != 0) PanelMoveBy(dx, dy);
         } else {
            gDragging = false;
            ChartSetInteger(0, CHART_MOUSE_SCROLL, true);   // restore scroll on release
         }
      } else if(leftDown) {
         // Resize grip: bottom-right 22×22 corner (both axes)
         if(mx >= gPanelX+gPW-22 && mx < gPanelX+gPW &&
            my >= gPanelY+gPanelH-22 && my < gPanelY+gPanelH) {
            gResizing = true;
            gRzStartX = mx;  gRzStartY = my;
            gRzStartW = gPW; gRzStartH = gPH;
            ChartSetInteger(0, CHART_MOUSE_SCROLL, false);
         }
         // Otherwise start drag when on the title bar (not on the collapse/hide buttons)
         else if(mx >= gPanelX && mx < gPanelX+gPW &&
            my >= gPanelY && my < gPanelY+PANELTB &&
            mx < gPanelX+gPW-52) {
            gDragging    = true;
            gDragOffX    = mx - gPanelX;
            gDragOffY    = my - gPanelY;
            ChartSetInteger(0, CHART_MOUSE_SCROLL, false);  // block chart scroll while dragging
         }
      }
   }

   // ── BUTTON CLICKS ────────────────────────────────────────────────
   // Real objects (e.g. the restore "M" button while hidden, OBJ_EDIT fields).
   if(id == CHARTEVENT_OBJECT_CLICK) {
      // ── DIAGNOSTIC: log every click once per second ──────────────
      static datetime _lastDiag = 0;
      if(TimeCurrent() != _lastDiag) {
         _lastDiag = TimeCurrent();
         PrintFormat("PANEL CLICK DIAG | evt=OBJECT_CLICK sp=%s lp=%d dp=%d "
                     "cv=%s hidden=%d collapsed=%d widgets=%d panelXY=(%d,%d) panelWH=(%d,%d)",
                     sp, (int)lp, (int)dp, CV_NAME,
                     gPanelHidden, gPanelCollapsed, gWgN,
                     gPanelX, gPanelY, gPW, gPanelH);
         // List first 10 button widgets for coordinate comparison
         int _shown = 0;
         for(int _di=0; _di<gWgN && _shown<10; _di++){
            if(gWg[_di].type==WT_BTN){
               PrintFormat("  BTN[%d] %s rect=(%d,%d %dx%d)",
                          _di, gWg[_di].name, gWg[_di].x, gWg[_di].y, gWg[_di].w, gWg[_di].h);
               _shown++;
            }
         }
      }

      // Reset OBJ_BUTTON state so the button doesn't stay visually pressed.
      if(ObjectFind(0,sp)>=0 &&
         (ENUM_OBJECT)ObjectGetInteger(0,sp,OBJPROP_TYPE)==OBJ_BUTTON)
           ObjectSetInteger(0,sp,OBJPROP_STATE,false);

      // ── Canvas hit-test ──────────────────────────────────────────
      // The entire panel is a single CCanvas bitmap label (CV_NAME).
      // Clicks on it arrive here as OBJECT_CLICK, NOT CHARTEVENT_CLICK,
      // because the bitmap is a chart object.  We must hit-test the
      // click coordinates against the recorded widget rects to find
      // which button the user actually pressed.
     if(sp == CV_NAME && ShowPanel && !gPanelHidden) {
        ObjectSetInteger(0, CV_NAME, OBJPROP_SELECTED, false);  // deselect immediately to avoid highlight
        // OBJ_BITMAP_LABEL coords: try chart-absolute (pass 0), then bitmap-local (pass 1).
        for(int pass=0; pass<2; pass++) {
           int mx = (int)lp + (pass==0 ? 0 : gPanelX);
           int my = (int)dp + (pass==0 ? 0 : gPanelY);
           for(int i=0;i<gWgN;i++){
               if(gWg[i].type!=WT_BTN) continue;
               if(mx>=gWg[i].x && mx<gWg[i].x+gWg[i].w &&
                  my>=gWg[i].y && my<gWg[i].y+gWg[i].h){
                  string bn=gWg[i].name; color obg=gWg[i].bg;
                  gWg[i].bg=cvDim(obg,1.6); PanelPaint();
                  Print("PANEL CLICK | hit button: ", bn,
                        " pass=", pass, " coords=(", mx, ",", my, ")");
                  PanelOnClick(bn);
                  return;
               }
           }
        }
        PrintFormat("PANEL CLICK | no button hit at lp=%d dp=%d (tried abs+offset) widgets=%d panel=(%d,%d)",
                   (int)lp, (int)dp, gWgN, gPanelX, gPanelY);
        return;
     }

      // Non-canvas object click (real OBJ_BUTTON restore-btn, etc.)
      Print("PANEL CLICK | non-canvas object: ", sp);
      PanelOnClick(sp);
      return;                  // OBJECT_CLICK fully handled
   }

   if(id == CHARTEVENT_OBJECT_ENDEDIT && (sp == PP+"VM_SCAN" || sp == PP+"VM_EXT" || sp == PP+"VM_MAX")) {
      int idx = MathMax(0, MathMin(CHARTMAP_MODULE_COUNT-1, gChartMapSelected));
      int v = (int)StringToInteger(ObjectGetString(0, sp, OBJPROP_TEXT));
      if(sp == PP+"VM_SCAN") gChartMapScan[idx] = MathMax(0, v);
      if(sp == PP+"VM_EXT")  gChartMapExtend[idx] = MathMax(0, v);
      if(sp == PP+"VM_MAX")  gChartMapMax[idx] = MathMax(0, v);
      if(ChartMapIsAttachedIndex(idx)) ChartMapReloadModule(idx);
      PanelRefresh();
      return;
   }

   if(id == CHARTEVENT_OBJECT_ENDEDIT && StringFind(sp, PP+"PM_E") == 0) {
      int row = (int)StringToInteger(StringSubstr(sp, StringLen(PP+"PM_E")));
      if(row >= 0 && row < PARAM_ROWS) {
         ParamSet(gParamPage*PARAM_ROWS + row, ObjectGetString(0, sp, OBJPROP_TEXT));
         PanelRefresh();
      }
      return;
   }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sp == PP+"BB_LE") {
      string v = ObjectGetString(0, PP+"BB_LE", OBJPROP_TEXT);
      double newLot = NormalizeVolumeDown(_Symbol, StringToDouble(v), true);
      if(newLot > 0) gPanelLot = newLot;
      PanelUpdate();
   }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sp == PP+"EP_TP") {
      gTPPips = MathMax(1.0, StringToDouble(ObjectGetString(0,sp,OBJPROP_TEXT)));
      ParamSave();
      PanelUpdate();
   }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sp == PP+"EP_SL") {
      gInitialStopPips = MathMax(1.0, StringToDouble(ObjectGetString(0,sp,OBJPROP_TEXT)));
      ParamSave();
      PanelUpdate();
   }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sp == PP+"EP_BE") {
      gBETriggerPips = MathMax(1.0, StringToDouble(ObjectGetString(0,sp,OBJPROP_TEXT)));
      for(int i=0;i<gTrailCount;i++) if(!gTrails[i].beTriggered) gTrails[i].beTrigPips = gBETriggerPips;
      ParamSave();
      PanelUpdate();
   }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sp == PP+"EP_BK") {
      gBELockMargin = MathMax(0.1, StringToDouble(ObjectGetString(0,sp,OBJPROP_TEXT)));
      ParamSave();
      PanelUpdate();
   }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sp == PP+"EP_TR") {
      gTrailPips = MathMax(0.5, StringToDouble(ObjectGetString(0,sp,OBJPROP_TEXT)));
      for(int i=0;i<gTrailCount;i++) { gTrails[i].trailPips = gTrailPips; gTrails[i].trailManual = true; }
      ParamSave();
      PanelUpdate();
   }
}
