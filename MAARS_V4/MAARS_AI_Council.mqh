//+------------------------------------------------------------------+
//| MAARS_AI_Council.mqh                                             |
//| Multi-provider "AI council" layer for the MAARS EA.             |
//|                                                                  |
//| Ten OpenAI-compatible chat-completion providers + Anthropic.    |
//| A provider is ACTIVE only when its API key input is non-empty   |
//| AND AICouncil_On is true.                                       |
//|                                                                  |
//| Two modes (per the toggle on the AI tab / AICouncil_Control):   |
//|   • advisory  — council runs only on ANALYZE / AI REVIEW clicks |
//|   • control   — council also vetoes live auto-entries and may   |
//|                 scale the lot within [MinSizeMult, MaxSizeMult] |
//|                 (always re-clamped to the EA's MaxRiskPct).     |
//|                                                                  |
//| NOTE: WebRequest() is SYNCHRONOUS — it blocks the EA thread for |
//| the length of the call, so the council is only ever polled on a |
//| button click or once per fresh M5-bar entry candidate, never on |
//| every tick. Each provider host must be whitelisted in           |
//| Tools > Options > Expert Advisors > "Allow WebRequest for URL". |
//+------------------------------------------------------------------+
#ifndef MAARS_AI_COUNCIL_MQH
#define MAARS_AI_COUNCIL_MQH

#define AI_MAX_PROVIDERS 16   // 11 direct + up to 5 Groq-turbo members via proxy

//--- Council behaviour -------------------------------------------------
input group "=== AI COUNCIL ==="
input bool     AICouncil_On          = false;   // Master enable for the AI council (needs at least one key)
input bool     AICouncil_Control     = false;   // Start with council CONTROLLING auto-entries (else advisory-only)
input bool     AICouncil_FastOnly    = true;    // Start in FAST-ONLY mode (poll only FAST-class providers)
input int      AICouncil_ApprovalPct = 60;      // % of responding providers that must APPROVE to allow a trade
input double   AICouncil_MinSizeMult = 0.5;     // Floor on the AI position-size multiplier
input double   AICouncil_MaxSizeMult = 1.5;     // Ceiling on the AI position-size multiplier
input int      AICouncil_TimeoutMs   = 8000;    // Per-provider WebRequest timeout (ms)
input double   AICouncil_Temp        = 0.2;     // Sampling temperature sent to each model
input string   AICouncil_ExtraCtx    = "";      // Optional extra instruction appended to every prompt
input bool     AICouncil_UseProxy    = true;    // Route through the local parallel proxy (fast: all providers at once)
input string   AICouncil_ProxyURL    = "http://127.0.0.1:8787/council";  // Local proxy endpoint (whitelist the host!)

//--- Keys & models (blank key = that provider is disabled) -------------
input group "=== AI KEYS (blank = provider off) ==="
input string   Key_Groq       = "";                       input string Mdl_Groq       = "llama-3.3-70b-versatile";
input string   Key_DeepSeek   = "";                       input string Mdl_DeepSeek   = "deepseek-chat";
input string   Key_OpenAI     = "";                       input string Mdl_OpenAI     = "gpt-4o-mini";
input string   Key_Anthropic  = "";                       input string Mdl_Anthropic  = "claude-haiku-4-5-20251001";
input string   Key_OpenRouter = "";                       input string Mdl_OpenRouter = "openai/gpt-4o-mini";
input string   Key_Moonshot   = "";                       input string Mdl_Moonshot   = "moonshot-v1-8k";
input string   Key_MiniMax    = "";                       input string Mdl_MiniMax    = "MiniMax-Text-01";
input string   Key_Together   = "";                       input string Mdl_Together   = "meta-llama/Llama-3.3-70B-Instruct-Turbo";
input string   Key_Reka       = "";                       input string Mdl_Reka       = "reka-flash";
input string   Key_Arcee      = "";                       input string Mdl_Arcee      = "trinity-mini";
input string   Key_Mistral    = "";                       input string Mdl_Mistral    = "mistral-small-latest";

//--- Speed class per provider (checked = FAST). In FAST-ONLY mode only ---
//--- FAST-class providers are polled; edit these once you see real ms. ---
input group "=== AI SPEED CLASS (checked = FAST) ==="
input bool     Fast_Groq       = true;    // Groq LPU — typically sub-second
input bool     Fast_DeepSeek   = true;
input bool     Fast_OpenAI     = true;    // gpt-4o-mini
input bool     Fast_Anthropic  = true;    // haiku
input bool     Fast_OpenRouter = false;   // extra routing hop
input bool     Fast_Moonshot   = false;   // rate-limit prone / slower
input bool     Fast_MiniMax    = false;
input bool     Fast_Together   = true;    // Turbo
input bool     Fast_Reka       = false;
input bool     Fast_Arcee      = false;
input bool     Fast_Mistral    = true;    // mistral-small

//--- Auth styles -------------------------------------------------------
#define AI_STYLE_OPENAI    0    // Authorization: Bearer <key>, choices[].message.content
#define AI_STYLE_ANTHROPIC 1    // x-api-key + anthropic-version, content[].text

//--- Provider record ---------------------------------------------------
struct AIProvider {
   string   name;
   string   host;       // scheme+host only, for the whitelist reminder
   string   url;        // full endpoint
   string   key;
   string   model;
   int      style;
   // last-call result
   bool     ok;         // returned a parseable verdict
   bool     approve;    // VERDICT: APPROVE
   int      dir;        // +1 BUY / -1 SELL / 0 HOLD
   int      conf;       // 0-100
   double   sizeMult;   // 0.5-1.5
   string   reason;     // WHY line
   string   err;        // error text when !ok
   int      ms;         // round-trip time of the last call (ms)
   bool     fast;       // FAST speed class (polled in FAST-ONLY mode)
};

AIProvider gAIP[AI_MAX_PROVIDERS];
int        gAIPn      = 0;      // number of ACTIVE providers
bool       gAICtl     = false;  // runtime: does the council gate live entries?
bool       gAIFastOnly= false;  // runtime: poll only FAST-class providers?
int        gAIRowsFit = 0;      // provider rows the AI card currently has room for
bool       gAICouncilOn = false;
bool       gAIControlStart = false;
int        gAIApprovalPct = 60;
double     gAIMinSizeMult = 0.5;
double     gAIMaxSizeMult = 1.5;
int        gAITimeoutMs = 8000;
double     gAITemp = 0.2;
string     gAIExtraCtx = "";
bool       gAIUseProxy = true;
string     gAIProxyURL = "http://127.0.0.1:8787/council";

void AICouncilRuntimeInit(){
   gAICouncilOn    = AICouncil_On;
   gAIControlStart = AICouncil_Control;
   gAIFastOnly     = AICouncil_FastOnly;
   gAIApprovalPct  = AICouncil_ApprovalPct;
   gAIMinSizeMult  = AICouncil_MinSizeMult;
   gAIMaxSizeMult  = AICouncil_MaxSizeMult;
   gAITimeoutMs    = AICouncil_TimeoutMs;
   gAITemp         = AICouncil_Temp;
   gAIExtraCtx     = AICouncil_ExtraCtx;
   gAIUseProxy     = AICouncil_UseProxy;
   gAIProxyURL     = AICouncil_ProxyURL;
}

bool AICouncilProxyConfigured(){
   return (gAIUseProxy && StringLen(gAIProxyURL) > 0);
}

bool AICouncilCanRun(){
   return (gAICouncilOn && (gAIPn > 0 || AICouncilProxyConfigured()));
}

//--- Aggregated council verdict ---------------------------------------
struct AICouncilResult {
   bool     ran;
   int      responded;
   int      approvals;
   int      rejects;
   int      approvalPct;
   int      buyVotes, sellVotes, holdVotes;
   int      dir;
   int      avgConf;
   double   avgSizeMult;
   string   summary;
   datetime ts;
};
AICouncilResult gAICR;

//+------------------------------------------------------------------+
//| JSON helpers                                                     |
//+------------------------------------------------------------------+
string AI_JsonEsc(string s){
   StringReplace(s,"\\","\\\\");
   StringReplace(s,"\"","\\\"");
   StringReplace(s,"\r","");
   StringReplace(s,"\n","\\n");
   StringReplace(s,"\t"," ");
   return s;
}

// Read the first JSON string value that follows `anchor` (e.g. "\"message\"").
string AI_ReadStrAfter(string js,string anchor){
   int key = StringFind(js,anchor);
   if(key<0) return "";
   int L = StringLen(js);
   int colon = StringFind(js,":",key);
   if(colon<0) return "";
   int i = colon+1;
   while(i<L && StringGetCharacter(js,i)<=' ') i++;      // skip whitespace
   if(i>=L || StringGetCharacter(js,i)!='"') return "";
   i++;                                                  // past opening quote
   int start = i;
   while(i<L){
      ushort c = StringGetCharacter(js,i);
      if(c=='\\'){ i+=2; continue; }                     // skip escaped pair
      if(c=='"') break;
      i++;
   }
   string raw = StringSubstr(js,start,i-start);
   StringReplace(raw,"\\n","\n");
   StringReplace(raw,"\\r","");
   StringReplace(raw,"\\t"," ");
   StringReplace(raw,"\\\"","\"");
   StringReplace(raw,"\\/","/");
   StringReplace(raw,"\\\\","\\");
   return raw;
}

// Pull the assistant reply out of a successful response.
// style AI_STYLE_ANTHROPIC looks for "text", otherwise "content".
string AI_ExtractContent(string js,int style){
   string r = AI_ReadStrAfter(js, (style==AI_STYLE_ANTHROPIC) ? "\"text\"" : "\"content\"");
   if(StringLen(r)>0) return r;
   return AI_ReadStrAfter(js, (style==AI_STYLE_ANTHROPIC) ? "\"content\"" : "\"text\"");  // fallback shape
}

//+------------------------------------------------------------------+
//| Structured-verdict parsing                                       |
//+------------------------------------------------------------------+
// Read the text after "TAG" (up to end of line).
string AI_Tag(string t,string tag){
   int p = StringFind(t,tag);
   if(p<0) return "";
   p += StringLen(tag);
   int L = StringLen(t);
   while(p<L){ ushort c=StringGetCharacter(t,p); if(c==':'||c==' '||c=='\t') p++; else break; }
   int start = p;
   while(p<L){ ushort c=StringGetCharacter(t,p); if(c=='\n'||c=='\r') break; p++; }
   string v = StringSubstr(t,start,p-start);
   StringTrimLeft(v); StringTrimRight(v);
   return v;
}

void AI_ParseVerdict(int idx,string text){
   gAIP[idx].reason = text;

   string v = AI_Tag(text,"VERDICT"); StringToUpper(v);
   gAIP[idx].approve = (StringFind(v,"APPROVE")>=0);

   string d = AI_Tag(text,"DIR"); StringToUpper(d);
   gAIP[idx].dir = (StringFind(d,"BUY")>=0)?1:(StringFind(d,"SELL")>=0)?-1:0;

   int c = (int)StringToInteger(AI_Tag(text,"CONF"));
   if(c<0) c=0; if(c>100) c=100;
   gAIP[idx].conf = c;

   double sm = StringToDouble(AI_Tag(text,"SIZE"));
   if(sm<=0.0) sm=1.0;
   gAIP[idx].sizeMult = sm;

   string w = AI_Tag(text,"WHY");
   if(StringLen(w)>0) gAIP[idx].reason = w;
}

//+------------------------------------------------------------------+
//| Fixed system prompt                                              |
//+------------------------------------------------------------------+
string AI_SystemPrompt(){
   string s =
      "You are a disciplined trading risk officer reviewing a short-term scalping setup on "+_Symbol+". "
      "Reply ONLY in this exact format, nothing else:\n"
      "VERDICT: APPROVE or REJECT\n"
      "DIR: BUY or SELL or HOLD\n"
      "CONF: <integer 0-100>\n"
      "SIZE: <number between 0.5 and 1.5>\n"
      "WHY: <one short sentence>\n"
      "Rules: APPROVE only when the evidence genuinely supports the entry. "
      "SIZE is a position-size multiplier — below 1.0 reduces risk, above 1.0 (max 1.5) increases it.";
   if(StringLen(gAIExtraCtx)>0) s += " " + gAIExtraCtx;
   return s;
}

//+------------------------------------------------------------------+
//| Single provider call                                             |
//+------------------------------------------------------------------+
bool AI_Call(int idx,string sysPrompt,string userPrompt){
   gAIP[idx].ok      = false;
   gAIP[idx].err     = "";
   gAIP[idx].approve = false;
   gAIP[idx].dir     = 0;
   gAIP[idx].conf    = 0;
   gAIP[idx].sizeMult= 1.0;

   string model = gAIP[idx].model;
   string temp  = DoubleToString(gAITemp,2);
   string body, headers;

   if(gAIP[idx].style==AI_STYLE_ANTHROPIC){
      body = "{\"model\":\""+model+"\",\"max_tokens\":400,\"temperature\":"+temp+
             ",\"system\":\""+AI_JsonEsc(sysPrompt)+
             "\",\"messages\":[{\"role\":\"user\",\"content\":\""+AI_JsonEsc(userPrompt)+"\"}]}";
      headers = "Content-Type: application/json\r\n"
                "x-api-key: "+gAIP[idx].key+"\r\n"
                "anthropic-version: 2023-06-01\r\n";
   } else {
      body = "{\"model\":\""+model+"\",\"temperature\":"+temp+
             ",\"messages\":[{\"role\":\"system\",\"content\":\""+AI_JsonEsc(sysPrompt)+
             "\"},{\"role\":\"user\",\"content\":\""+AI_JsonEsc(userPrompt)+"\"}]}";
      headers = "Content-Type: application/json\r\n"
                "Authorization: Bearer "+gAIP[idx].key+"\r\n";
   }

   char post[]; char result[]; string rh;
   int n = StringToCharArray(body,post,0,WHOLE_ARRAY,CP_UTF8);
   if(n>0 && post[n-1]==0) ArrayResize(post,n-1);     // drop trailing NUL

   ResetLastError();
   int code = WebRequest("POST",gAIP[idx].url,headers,gAITimeoutMs,post,result,rh);

   if(code==-1){
      int e = GetLastError();
      gAIP[idx].err = (e==4014) ? "URL not whitelisted" : ("WebRequest err "+IntegerToString(e));
      return false;
   }
   string resp = CharArrayToString(result,0,WHOLE_ARRAY,CP_UTF8);
   if(code<200 || code>=300){
      string msg = AI_ReadStrAfter(resp,"\"message\"");   // provider's own error text
      gAIP[idx].err = "HTTP "+IntegerToString(code)+(StringLen(msg)>0 ? (": "+msg) : "");
      return false;
   }
   string content = AI_ExtractContent(resp,gAIP[idx].style);
   if(StringLen(content)==0){ gAIP[idx].err = "parse/empty"; return false; }

   AI_ParseVerdict(idx,content);
   gAIP[idx].ok = true;
   return true;
}

//+------------------------------------------------------------------+
//| Registry build                                                   |
//+------------------------------------------------------------------+
void AI_Add(string name,string host,string url,string key,string model,int style,bool fast){
   if(StringLen(key)==0)             return;    // no key → disabled
   if(gAIPn>=AI_MAX_PROVIDERS)       return;
   int i = gAIPn++;
   gAIP[i].name=name; gAIP[i].host=host; gAIP[i].url=url;
   gAIP[i].key=key;   gAIP[i].model=model; gAIP[i].style=style;
   gAIP[i].ok=false;  gAIP[i].sizeMult=1.0;  gAIP[i].fast=fast;
}

void AICouncilInit(){
   gAIPn  = 0;
   gAICtl = false;
   gAICR.ran = false;

   if(gAICouncilOn){
      AI_Add("Groq",      "https://api.groq.com",      "https://api.groq.com/openai/v1/chat/completions", Key_Groq,       Mdl_Groq,       AI_STYLE_OPENAI,   Fast_Groq);
      AI_Add("DeepSeek",  "https://api.deepseek.com",  "https://api.deepseek.com/chat/completions",       Key_DeepSeek,   Mdl_DeepSeek,   AI_STYLE_OPENAI,   Fast_DeepSeek);
      AI_Add("OpenAI",    "https://api.openai.com",    "https://api.openai.com/v1/chat/completions",      Key_OpenAI,     Mdl_OpenAI,     AI_STYLE_OPENAI,   Fast_OpenAI);
      AI_Add("Anthropic", "https://api.anthropic.com", "https://api.anthropic.com/v1/messages",           Key_Anthropic,  Mdl_Anthropic,  AI_STYLE_ANTHROPIC,Fast_Anthropic);
      AI_Add("OpenRouter","https://openrouter.ai",     "https://openrouter.ai/api/v1/chat/completions",   Key_OpenRouter, Mdl_OpenRouter, AI_STYLE_OPENAI,   Fast_OpenRouter);
      AI_Add("Moonshot",  "https://api.moonshot.ai",   "https://api.moonshot.ai/v1/chat/completions",     Key_Moonshot,   Mdl_Moonshot,   AI_STYLE_OPENAI,   Fast_Moonshot);
      AI_Add("MiniMax",   "https://api.minimax.io",    "https://api.minimax.io/v1/text/chatcompletion_v2",Key_MiniMax,    Mdl_MiniMax,    AI_STYLE_OPENAI,   Fast_MiniMax);
      AI_Add("Together",  "https://api.together.xyz",  "https://api.together.xyz/v1/chat/completions",    Key_Together,   Mdl_Together,   AI_STYLE_OPENAI,   Fast_Together);
      AI_Add("Reka",      "https://api.reka.ai",       "https://api.reka.ai/v1/chat/completions",         Key_Reka,       Mdl_Reka,       AI_STYLE_OPENAI,   Fast_Reka);
      AI_Add("Arcee",     "https://api.arcee.ai",      "https://api.arcee.ai/v1/chat/completions",        Key_Arcee,      Mdl_Arcee,      AI_STYLE_OPENAI,   Fast_Arcee);
      AI_Add("Mistral",   "https://api.mistral.ai",    "https://api.mistral.ai/v1/chat/completions",      Key_Mistral,    Mdl_Mistral,    AI_STYLE_OPENAI,   Fast_Mistral);
   }

   gAICtl      = (AICouncilCanRun() && gAIControlStart);

   if(gAIPn>0){
      string fastList="", slowList="";
      for(int i=0;i<gAIPn;i++){
         if(gAIP[i].fast){ if(StringLen(fastList)>0) fastList+=", "; fastList+=gAIP[i].name; }
         else            { if(StringLen(slowList)>0) slowList+=", "; slowList+=gAIP[i].name; }
      }
      Print("AI Council: ",gAIPn," provider(s) active. Whitelist these hosts in ",
            "Tools > Options > Expert Advisors > Allow WebRequest for listed URL:");
      for(int i=0;i<gAIPn;i++)
         Print("   * ",gAIP[i].host,"   (",gAIP[i].name," / ",gAIP[i].model,"  [",(gAIP[i].fast?"FAST":"SLOW"),"])");
      Print("AI Council FAST class: ", (StringLen(fastList)>0?fastList:"(none)"));
      Print("AI Council SLOW class: ", (StringLen(slowList)>0?slowList:"(none)"));
      Print("AI Council control at start: ",(gAICtl?"ON (gating auto-entries)":"OFF (advisory only)"),
            " | speed mode: ",(gAIFastOnly?"FAST-ONLY":"ALL"));
   } else if(gAICouncilOn){
      if(AICouncilProxyConfigured()){
         Print("AI Council: enabled with proxy path only. Direct MQL providers are disabled.");
         return;
      }
      Print("AI Council: enabled but no API keys set — analyze/review falls back to local read.");
   }
}

//+------------------------------------------------------------------+
//| Proxy mode — one call to the local fan-out server                |
//| Returns true if it populated a result; false → caller falls back.|
//+------------------------------------------------------------------+
bool AICouncilRunProxy(string sysPrompt,string userPrompt,bool tradeGate){
   string body = "{\"system\":\""+AI_JsonEsc(sysPrompt)+
                 "\",\"context\":\""+AI_JsonEsc(userPrompt)+
                 "\",\"fast_only\":"+(gAIFastOnly?"true":"false")+
                 ",\"timeout_ms\":"+IntegerToString(gAITimeoutMs)+"}";
   char post[]; char result[]; string rh;
   int n = StringToCharArray(body,post,0,WHOLE_ARRAY,CP_UTF8);
   if(n>0 && post[n-1]==0) ArrayResize(post,n-1);

   ResetLastError();
   uint t0 = GetTickCount();
   int code = WebRequest("POST",gAIProxyURL,"Content-Type: application/json\r\n",
                         gAITimeoutMs+4000,post,result,rh);
   int totms = (int)(GetTickCount()-t0);

   if(code==-1){
      int e=GetLastError();
      Print("AI COUNCIL proxy: WebRequest err ",e,(e==4014?" — whitelist the proxy URL":" — is the proxy running?"));
      return false;
   }
   string resp = CharArrayToString(result,0,WHOLE_ARRAY,CP_UTF8);
   StringReplace(resp,"\r","");
   if(code<200 || code>=300){
      Print("AI COUNCIL proxy: HTTP ",code," ",StringSubstr(resp,0,120));
      return false;
   }

   gAICR.ran=true; gAICR.ts=TimeCurrent();
   gAICR.responded=0; gAICR.approvals=0; gAICR.rejects=0;
   gAICR.buyVotes=0; gAICR.sellVotes=0; gAICR.holdVotes=0;
   gAICR.avgConf=0; gAICR.avgSizeMult=1.0; gAICR.dir=0; gAICR.approvalPct=0;

   string lines[];
   int nl = StringSplit(resp,(ushort)'\n',lines);
   int pidx = 0;
   for(int li=0; li<nl; li++){
      string f[];
      int nf = StringSplit(lines[li],(ushort)'|',f);
      if(nf<1) continue;
      if(f[0]=="SUMMARY" && nf>=8){
         gAICR.responded   = (int)StringToInteger(f[1]);
         gAICR.approvals   = (int)StringToInteger(f[2]);
         gAICR.approvalPct = (int)StringToInteger(f[3]);
         gAICR.dir         = (f[4]=="BUY")?1:(f[4]=="SELL")?-1:0;
         gAICR.avgConf     = (int)StringToInteger(f[5]);
         gAICR.avgSizeMult = StringToDouble(f[6]);
         gAICR.rejects     = gAICR.responded-gAICR.approvals;
      }
      else if(f[0]=="P" && nf>=11){
         if(pidx>=AI_MAX_PROVIDERS) continue;
         gAIP[pidx].name     = f[1];
         gAIP[pidx].ok       = (f[2]=="1");
         gAIP[pidx].approve  = (f[3]=="1");
         gAIP[pidx].dir      = (f[4]=="BUY")?1:(f[4]=="SELL")?-1:0;
         gAIP[pidx].conf     = (int)StringToInteger(f[5]);
         gAIP[pidx].sizeMult = StringToDouble(f[6]);
         gAIP[pidx].ms       = (int)StringToInteger(f[7]);
         gAIP[pidx].fast     = (f[8]=="1");
         gAIP[pidx].model    = f[9];
         gAIP[pidx].err      = f[10];
         gAIP[pidx].reason   = (StringLen(f[10])>0 ? f[10] : "via proxy");
         if(gAIP[pidx].dir==1)       gAICR.buyVotes++;
         else if(gAIP[pidx].dir==-1) gAICR.sellVotes++;
         else                        gAICR.holdVotes++;
         pidx++;
      }
   }
   if(pidx>0) gAIPn = pidx;

   string dss = (gAICR.dir==1)?"BUY":(gAICR.dir==-1)?"SELL":"HOLD";
   gAICR.summary = StringFormat("%d/%d approve (%d%%) \x00B7 %s \x00B7 conf %d \x00B7 x%.2f",
                     gAICR.approvals,gAICR.responded,gAICR.approvalPct,dss,gAICR.avgConf,gAICR.avgSizeMult);
   PrintFormat("AI COUNCIL [%s via proxy]: %s",(tradeGate?"GATE":"READ"),gAICR.summary);
   for(int i=0;i<gAIPn;i++){
      if(gAIP[i].ok)
         PrintFormat("   %-10s %5dms %s %-4s conf=%3d size=x%.2f", gAIP[i].name, gAIP[i].ms,
            (gAIP[i].approve?"APPROVE":"REJECT "), (gAIP[i].dir==1?"BUY":gAIP[i].dir==-1?"SELL":"HOLD"),
            gAIP[i].conf, gAIP[i].sizeMult);
      else
         PrintFormat("   %-10s %5dms --- (%s)", gAIP[i].name, gAIP[i].ms, gAIP[i].err);
   }
   return true;
}

//+------------------------------------------------------------------+
//| Poll every active provider and aggregate the verdict             |
//+------------------------------------------------------------------+
void AICouncilRun(string sysPrompt,string userPrompt,bool tradeGate){
   // Prefer the local parallel proxy when enabled; fall back to direct.
   if(gAIUseProxy && StringLen(gAIProxyURL)>0){
      if(AICouncilRunProxy(sysPrompt,userPrompt,tradeGate)) return;
      AICouncilInit(); // restore direct provider rows after any previous proxy result display
      Print("AI COUNCIL: proxy unavailable — falling back to direct sequential polling.");
   }

   gAICR.ran        = true;
   gAICR.ts         = TimeCurrent();
   gAICR.responded  = 0;
   gAICR.approvals  = 0;
   gAICR.rejects    = 0;
   gAICR.buyVotes   = 0;
   gAICR.sellVotes  = 0;
   gAICR.holdVotes  = 0;
   gAICR.avgConf    = 0;
   gAICR.avgSizeMult= 1.0;
   gAICR.dir        = 0;
   gAICR.approvalPct= 0;

   int    confSum = 0;
   double sizeSum = 0.0;
   int    sizeCnt = 0;

   for(int i=0;i<gAIPn;i++){
      if(gAIFastOnly && !gAIP[i].fast){          // FAST-ONLY: skip SLOW-class providers
         gAIP[i].ok=false; gAIP[i].ms=0; gAIP[i].err="skipped (SLOW)";
         continue;
      }
      uint _t0 = GetTickCount();
      bool _ok = AI_Call(i,sysPrompt,userPrompt);
      gAIP[i].ms = (int)(GetTickCount()-_t0);
      if(!_ok) continue;
      gAICR.responded++;
      if(gAIP[i].approve){ gAICR.approvals++; sizeSum+=gAIP[i].sizeMult; sizeCnt++; }
      else                 gAICR.rejects++;
      if(gAIP[i].dir==1)       gAICR.buyVotes++;
      else if(gAIP[i].dir==-1) gAICR.sellVotes++;
      else                     gAICR.holdVotes++;
      confSum += gAIP[i].conf;
   }

   if(gAICR.responded>0){
      gAICR.approvalPct = (int)MathRound(100.0*gAICR.approvals/gAICR.responded);
      gAICR.avgConf     = (int)MathRound((double)confSum/gAICR.responded);
   }
   gAICR.avgSizeMult = (sizeCnt>0) ? (sizeSum/sizeCnt) : 1.0;
   gAICR.dir = (gAICR.buyVotes>gAICR.sellVotes) ? 1 :
               (gAICR.sellVotes>gAICR.buyVotes) ? -1 : 0;

   string ds = (gAICR.dir==1)?"BUY":(gAICR.dir==-1)?"SELL":"HOLD";
   gAICR.summary = StringFormat("%d/%d approve (%d%%) \x00B7 %s \x00B7 conf %d \x00B7 x%.2f",
                     gAICR.approvals,gAICR.responded,gAICR.approvalPct,ds,gAICR.avgConf,gAICR.avgSizeMult);

   PrintFormat("AI COUNCIL [%s]: %s", (tradeGate?"GATE":"READ"), gAICR.summary);
   for(int i=0;i<gAIPn;i++){
      if(gAIP[i].ok)
         PrintFormat("   %-10s %5dms %s %-4s conf=%3d size=x%.2f | %s",
            gAIP[i].name, gAIP[i].ms, (gAIP[i].approve?"APPROVE":"REJECT "),
            (gAIP[i].dir==1?"BUY":gAIP[i].dir==-1?"SELL":"HOLD"),
            gAIP[i].conf, gAIP[i].sizeMult, gAIP[i].reason);
      else
         PrintFormat("   %-10s %5dms --- (%s)", gAIP[i].name, gAIP[i].ms, gAIP[i].err);
   }
}

#endif // MAARS_AI_COUNCIL_MQH
