#!/usr/bin/env python3
"""
MAARS AI Council — local parallel proxy.

The MQL5 EA can only call WebRequest() synchronously, one provider at a time,
so an 11-provider council costs the SUM of every round-trip (~7-20s). This
proxy solves that: the EA makes ONE call to 127.0.0.1, and the proxy fans out
to every provider CONCURRENTLY (asyncio + aiohttp). Total wall-clock collapses
to roughly the single slowest provider (~2s).

Run it alongside MetaTrader:
    python maars_ai_proxy.py
Then in the EA inputs set:  AICouncil_UseProxy = true
and whitelist  http://127.0.0.1:8787  in Tools > Options > Expert Advisors.

Response is a compact delimited text (easy to parse in MQL5), NOT JSON:
    SUMMARY|responded|approvals|pct|dir|conf|size|ms_total
    P|name|ok|approve|dir|conf|size|ms|err        (one per provider, EA order)

No API keys are stored in this file. Set provider keys in environment
variables such as MAARS_GROQ_KEY, MAARS_OPENAI_KEY, and MAARS_ANTHROPIC_KEY.
"""

import asyncio
import json as _json
import os
import re
import socket
import sys
import time
import aiohttp
from aiohttp import web, ClientSession, ClientTimeout, TCPConnector
from aiohttp.abc import AbstractResolver

HOST = "127.0.0.1"
PORT = 8787

# --- Provider table — SAME ORDER as AICouncilInit() in the EA -------------
# style: "openai" (Bearer + choices[].message.content) or "anthropic".
# fast:  membership of the FAST class used when the EA asks for fast_only.
GROQ_URL = "https://api.groq.com/openai/v1/chat/completions"


def provider_key(name):
    return os.getenv(f"MAARS_{name.upper()}_KEY", "").strip()


GROQ_KEY = provider_key("GROQ")

PROVIDERS = [
    # --- Groq turbo council: all sub-second on Groq LPU, marked FAST ---
    {"name": "Groq-L70",   "style": "openai", "fast": True,
     "url": GROQ_URL, "key": GROQ_KEY, "model": "llama-3.3-70b-versatile"},
    {"name": "Groq-OSS120","style": "openai", "fast": True,
     "url": GROQ_URL, "key": GROQ_KEY, "model": "openai/gpt-oss-120b"},
    {"name": "Groq-OSS20", "style": "openai", "fast": True,
     "url": GROQ_URL, "key": GROQ_KEY, "model": "openai/gpt-oss-20b"},
    {"name": "Groq-Qwen3", "style": "openai", "fast": True,
     "url": GROQ_URL, "key": GROQ_KEY, "model": "qwen/qwen3-32b"},
    {"name": "Groq-L8B",   "style": "openai", "fast": True,
     "url": GROQ_URL, "key": GROQ_KEY, "model": "llama-3.1-8b-instant"},
    # --- Cross-vendor providers: slower, marked SLOW (full-council only) ---
    {"name": "DeepSeek",   "style": "openai",    "fast": False,
     "url": "https://api.deepseek.com/chat/completions",
     "key": provider_key("DEEPSEEK"),
     "model": "deepseek-chat"},
    {"name": "OpenAI",     "style": "openai",    "fast": False,
     "url": "https://api.openai.com/v1/chat/completions",
     "key": provider_key("OPENAI"),
     "model": "gpt-4o-mini"},
    {"name": "Anthropic",  "style": "anthropic", "fast": False,
     "url": "https://api.anthropic.com/v1/messages",
     "key": provider_key("ANTHROPIC"),
     "model": "claude-haiku-4-5-20251001"},
    {"name": "OpenRouter", "style": "openai",    "fast": False,
     "url": "https://openrouter.ai/api/v1/chat/completions",
     "key": provider_key("OPENROUTER"),
     "model": "openai/gpt-4o-mini"},
    {"name": "Moonshot",   "style": "openai",    "fast": False,
     "url": "https://api.moonshot.ai/v1/chat/completions",
     "key": provider_key("MOONSHOT"),
     "model": "moonshot-v1-8k"},
    {"name": "MiniMax",    "style": "openai",    "fast": False,
     "url": "https://api.minimax.io/v1/text/chatcompletion_v2",
     "key": provider_key("MINIMAX"),
     "model": "MiniMax-Text-01"},
    {"name": "Together",   "style": "openai",    "fast": False,
     "url": "https://api.together.xyz/v1/chat/completions",
     "key": provider_key("TOGETHER"),
     "model": "meta-llama/Llama-3.3-70B-Instruct-Turbo"},
    {"name": "Reka",       "style": "openai",    "fast": False,
     "url": "https://api.reka.ai/v1/chat/completions",
     "key": provider_key("REKA"),
     "model": "reka-flash"},
    {"name": "Arcee",      "style": "openai",    "fast": False,
     "url": "https://api.arcee.ai/v1/chat/completions",
     "key": provider_key("ARCEE"),
     "model": "trinity-mini"},
    {"name": "Mistral",    "style": "openai",    "fast": True,
     "url": "https://api.mistral.ai/v1/chat/completions",
     "key": provider_key("MISTRAL"),
     "model": "mistral-small-latest"},
]


def active_providers():
    return [p for p in PROVIDERS if p.get("key")]

SYSTEM_DEFAULT = (
    "You are a disciplined trading risk officer reviewing a short-term scalping setup. "
    "Reply ONLY in this exact format, nothing else:\n"
    "VERDICT: APPROVE or REJECT\n"
    "DIR: BUY or SELL or HOLD\n"
    "CONF: <integer 0-100>\n"
    "SIZE: <number between 0.5 and 1.5>\n"
    "WHY: <one short sentence>"
)


def _tag(text, tag):
    m = re.search(tag + r"\s*:?\s*([^\n\r]*)", text, re.IGNORECASE)
    return m.group(1).strip() if m else ""


def parse_verdict(text):
    v = _tag(text, "VERDICT").upper()
    d = _tag(text, "DIR").upper()
    conf_m = re.search(r"\d+", _tag(text, "CONF"))
    size_m = re.search(r"\d+(\.\d+)?", _tag(text, "SIZE"))
    return {
        "approve": "APPROVE" in v,
        "dir": 1 if "BUY" in d else (-1 if "SELL" in d else 0),
        "conf": max(0, min(100, int(conf_m.group()))) if conf_m else 0,
        "size": float(size_m.group()) if size_m else 1.0,
        "why": _tag(text, "WHY") or text.strip()[:80],
    }


def extract_content(data, style):
    try:
        if style == "anthropic":
            parts = [b.get("text", "") for b in data.get("content", []) if b.get("type") == "text"]
            return " ".join(p for p in parts if p)
        msg = data["choices"][0]["message"]
        # Some reasoning models (e.g. Arcee trinity) leave content null and put
        # the text in reasoning_content — fall back to it.
        return msg.get("content") or msg.get("reasoning_content") or ""
    except Exception:
        return ""


async def call_provider(session, p, system, user, timeout_ms):
    """Return a dict of dynamic result fields for one provider.
    Retries once on a connection/DNS error (transient under concurrency)."""
    res = {"name": p["name"], "ok": False, "approve": False, "dir": 0,
           "conf": 0, "size": 1.0, "why": "", "ms": 0, "err": ""}
    if p["style"] == "anthropic":
        headers = {"Content-Type": "application/json",
                   "x-api-key": p["key"], "anthropic-version": "2023-06-01"}
        body = {"model": p["model"], "max_tokens": 400, "temperature": 0.2,
                "system": system,
                "messages": [{"role": "user", "content": user}]}
    else:
        headers = {"Content-Type": "application/json",
                   "Authorization": "Bearer " + p["key"]}
        # Roomy cap so reasoning models still emit a final answer.
        body = {"model": p["model"], "temperature": 0.2, "max_tokens": 800,
                "messages": [{"role": "system", "content": system},
                             {"role": "user", "content": user}]}
    to = ClientTimeout(total=timeout_ms / 1000.0)

    MAX_RETRIES = 3
    for attempt in range(MAX_RETRIES):
        t0 = time.monotonic()
        try:
            async with session.post(p["url"], json=body, headers=headers, timeout=to) as r:
                text = await r.text()
                res["ms"] = int((time.monotonic() - t0) * 1000)
                if r.status < 200 or r.status >= 300:
                    msg = ""
                    try:
                        j = _json.loads(text)
                        err = j.get("error")
                        msg = err.get("message", "") if isinstance(err, dict) else str(err or "")
                    except Exception:
                        pass
                    # 429 / 503 are transient; retry with backoff.
                    if r.status in (429, 503) and attempt < MAX_RETRIES - 1:
                        await asyncio.sleep(0.15 * (2 ** attempt))
                        continue
                    res["err"] = f"HTTP {r.status}" + (f": {msg}" if msg else "")
                    return res            # other HTTP errors are definitive
                content = extract_content(_json.loads(text), p["style"])
                if not content:
                    res["err"] = "parse/empty"
                    return res
                res.update(parse_verdict(content))
                res["ok"] = True
                return res
        except (aiohttp.ClientError, socket.gaierror, OSError) as e:
            res["ms"] = int((time.monotonic() - t0) * 1000)
            res["err"] = f"conn {type(e).__name__}"
            if attempt < MAX_RETRIES - 1:
                await asyncio.sleep(0.15 * (2 ** attempt))  # 0.15s → 0.30s → 0.60s
                continue
            return res
        except asyncio.TimeoutError:
            res["ms"] = int((time.monotonic() - t0) * 1000)
            res["err"] = f"timeout {timeout_ms}ms"
            return res
        except Exception as e:
            res["ms"] = int((time.monotonic() - t0) * 1000)
            res["err"] = f"err {type(e).__name__}"
            return res
    return res


def _san(s):
    return str(s).replace("|", "/").replace("\n", " ").replace("\r", " ")[:120]


async def handle_council(request):
    t0 = time.monotonic()
    try:
        q = await request.json()
    except Exception:
        q = {}
    system = q.get("system") or SYSTEM_DEFAULT
    user = q.get("context") or "Evaluate the current scalping setup."
    fast_only = bool(q.get("fast_only", False))
    timeout_ms = int(q.get("timeout_ms", 8000))

    min_quorum = int(q.get("min_quorum", 3))
    session = request.app["session"]     # persistent session (cached DNS, IPv4)

    async def poll(subset):
        return await asyncio.gather(
            *[call_provider(session, p, system, user, timeout_ms) for p in subset])

    providers = active_providers()
    polled = [p for p in providers if (not fast_only or p["fast"])]
    by_name = {r["name"]: r for r in await poll(polled)}

    # Rate-limit resilience: if the FAST (Groq) set comes back thin — e.g. Groq
    # is throttling the shared key — transparently widen to the cross-vendor
    # providers so a live gate is never left with too few independent votes.
    widened = False
    if fast_only and sum(1 for r in by_name.values() if r["ok"]) < min_quorum:
        rest = [p for p in providers if p["name"] not in by_name]
        if rest:
            widened = True
            for r in await poll(rest):
                by_name[r["name"]] = r

    # Assemble results in provider order; mark still-unpolled ones as skipped.
    rows, responded, approvals = [], 0, 0
    buy = sell = hold = 0
    conf_sum, size_sum, size_cnt = 0, 0.0, 0
    for p in providers:
        r = by_name.get(p["name"])
        if r is None:
            r = {"name": p["name"], "ok": False, "approve": False, "dir": 0,
                 "conf": 0, "size": 1.0, "why": "", "ms": 0, "err": "skipped (SLOW)"}
        r["fast"] = p["fast"]
        r["model"] = p["model"]
        rows.append(r)
        if r["ok"]:
            responded += 1
            if r["approve"]:
                approvals += 1
                size_sum += r["size"]; size_cnt += 1
            buy += r["dir"] == 1
            sell += r["dir"] == -1
            hold += r["dir"] == 0
            conf_sum += r["conf"]

    pct = round(100 * approvals / responded) if responded else 0
    avg_conf = round(conf_sum / responded) if responded else 0
    avg_size = (size_sum / size_cnt) if size_cnt else 1.0
    net_dir = "BUY" if buy > sell else ("SELL" if sell > buy else "HOLD")
    ms_total = int((time.monotonic() - t0) * 1000)

    lines = [f"SUMMARY|{responded}|{approvals}|{pct}|{net_dir}|{avg_conf}|{avg_size:.2f}|{ms_total}"]
    for r in rows:
        d = "BUY" if r["dir"] == 1 else ("SELL" if r["dir"] == -1 else "HOLD")
        lines.append("P|%s|%d|%d|%s|%d|%.2f|%d|%d|%s|%s" % (
            _san(r["name"]), 1 if r["ok"] else 0, 1 if r["approve"] else 0,
            d, r["conf"], r["size"], r["ms"], 1 if r.get("fast") else 0,
            _san(r.get("model", "")), _san(r["err"])))
    print(f"[council] fast_only={fast_only} widened={widened} responded={responded} "
          f"pct={pct}% dir={net_dir} size=x{avg_size:.2f} in {ms_total}ms")
    return web.Response(text="\n".join(lines), content_type="text/plain")


async def handle_ping(request):
    return web.Response(text="MAARS AI proxy OK\n", content_type="text/plain")


class CachedResolver(AbstractResolver):
    """Resolve via a prebuilt host->IP map (OS gethostbyname), bypassing
    aiohttp's threaded resolver which is flaky for some CDN hosts under
    concurrency on Windows. Falls back to gethostbyname on a miss."""
    def __init__(self, cache):
        self._cache = cache

    async def resolve(self, host, port=0, family=socket.AF_INET):
        ip = self._cache.get(host)
        if ip is None:
            ip = await asyncio.get_event_loop().run_in_executor(
                None, socket.gethostbyname, host)
            self._cache[host] = ip
        return [{"hostname": host, "host": ip, "port": port,
                 "family": socket.AF_INET, "proto": 0, "flags": 0}]

    async def close(self):
        pass


def prewarm_dns():
    """Resolve every provider host once, up front, with the OS resolver."""
    cache = {}
    for h in {p["url"].split("/")[2] for p in active_providers()}:
        try:
            cache[h] = socket.gethostbyname(h)
        except Exception as e:
            print(f"  DNS warn: {h} -> {type(e).__name__}")
    return cache


async def _on_startup(app):
    connector = TCPConnector(family=socket.AF_INET, limit=32,
                             use_dns_cache=False,
                             resolver=CachedResolver(app["dns"]))
    app["session"] = ClientSession(connector=connector)


async def _on_cleanup(app):
    await app["session"].close()


def main():
    # Headless (auto-start) mode: no console — log to a file next to this script.
    if "--headless" in sys.argv:
        base_dir = os.path.dirname(os.path.abspath(__file__))
        log_dir = os.path.join(base_dir, "MAARS_Logs")
        os.makedirs(log_dir, exist_ok=True)
        logp = os.path.join(log_dir, "maars_proxy.log")
        sys.stdout = sys.stderr = open(logp, "a", buffering=1, encoding="utf-8")

    # Refuse to start a second copy (e.g. auto-start + a manual run).
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        probe.bind((HOST, PORT))
        probe.close()
    except OSError:
        print(f"MAARS proxy already running on {HOST}:{PORT} — exiting.")
        return

    app = web.Application()
    app["dns"] = prewarm_dns()
    app.router.add_post("/council", handle_council)
    app.router.add_get("/ping", handle_ping)
    app.on_startup.append(_on_startup)
    app.on_cleanup.append(_on_cleanup)
    providers = active_providers()
    print(f"MAARS AI Council proxy on http://{HOST}:{PORT}  "
          f"({len(providers)} configured providers, "
          f"{sum(1 for p in providers if p['fast'])} fast)")
    if not providers:
        print("  No provider keys found. Set MAARS_GROQ_KEY, MAARS_OPENAI_KEY, etc.")
    print("  EA: set AICouncil_UseProxy=true and whitelist "
          f"http://{HOST}:{PORT}")
    try:
        web.run_app(app, host=HOST, port=PORT, print=None)
    except OSError as e:
        print(f"Cannot start (port {PORT} busy?): {e}")


if __name__ == "__main__":
    main()
