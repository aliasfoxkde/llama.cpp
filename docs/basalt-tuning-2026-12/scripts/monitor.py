#!/usr/bin/env python3
"""Basalt/T5500 monitor: polls health, slots, queue, GPU/RAM and Basalt
done-lines; writes JSONL snapshots + a self-refreshing HTML dashboard.

Modes:
  basalt  Fedora: Basalt :8080 /props /slots /metrics + llama-proxy :8082/status
          + journal done-line loop detection (tg>=3000 and dl<=2.5).
  t5500   T5500: frontdoor :8082 /v1/models + :8180/:8181 /health + GPU/mem.
Loop-suspect events are appended to the same JSONL stream with type=event.
Read-only: only GETs and journal reads. Serves dashboard on 127.0.0.1:8099.
"""
import argparse, json, os, re, subprocess, threading, time, urllib.request
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ARGS = None
HISTORY = []          # last N snapshots (dicts)
EVENTS = []           # recent loop-suspect events
LOCK = threading.Lock()
OUTDIR = None


def get_json(url, headers=None, timeout=5):
    try:
        req = urllib.request.Request(url, headers=headers or {})
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.load(r)
    except Exception as e:
        return {"_error": str(e)[:120]}


def gpu_info():
    try:
        out = subprocess.run(
            ["nvidia-smi", "--query-gpu=name,memory.used,memory.total,utilization.gpu,power.draw,temperature.gpu",
             "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=10).stdout.strip()
        rows = []
        for line in out.splitlines():
            p = [x.strip() for x in line.split(",")]
            if len(p) == 6:
                rows.append({"name": p[0], "mem_used_mib": p[1], "mem_total_mib": p[2],
                             "util_pct": p[3], "power_w": p[4], "temp_c": p[5]})
        return rows
    except Exception:
        return []


def mem_info():
    info = {}
    try:
        for line in open("/proc/meminfo"):
            k, v = line.split(":", 1)
            info[k] = int(v.split()[0]) // 1024
    except Exception:
        pass
    try:
        load = os.getloadavg()
    except Exception:
        load = (0, 0, 0)
    return {"mem_used_mib": info.get("MemTotal", 0) - info.get("MemAvailable", 0),
            "mem_available_mib": info.get("MemAvailable", 0),
            "swap_used_mib": info.get("SwapTotal", 0) - info.get("SwapFree", 0),
            "load1": round(load[0], 1) if load else 0}


DONE_RE = re.compile(r"tg=(\d+).*?acc=(\d+)%.*?dl=([\d.]+).*?end=(\w+)")


def journal_loop_events():
    """Parse Basalt done-lines from the last ~70s; flag loop suspects."""
    events = []
    try:
        out = subprocess.run(
            ["journalctl", "--user", "-u", "basalt-qwen4.service", "--since", "-70 seconds",
             "--no-pager", "-o", "cat"], capture_output=True, text=True, timeout=30).stdout
    except Exception:
        return events
    for line in out.splitlines():
        if " done " not in line or "tg=" not in line:
            continue
        m = DONE_RE.search(line)
        if not m:
            continue
        tg, acc, dl, end = int(m.group(1)), int(m.group(2)), float(m.group(3)), m.group(4)
        suspect = (tg >= 3000 and dl <= 2.5) or (end == "length" and tg >= 4000)
        if suspect:
            events.append({"type": "loop_suspect", "tg": tg, "acc": acc, "dl": dl, "end": end,
                           "line": line.strip()[-300:]})
    return events


def snapshot():
    snap = {"ts": datetime.now(timezone.utc).isoformat(), "mode": ARGS.mode,
            "gpu": gpu_info(), "mem": mem_info()}
    if ARGS.mode == "basalt":
        snap["props"] = get_json("http://127.0.0.1:8080/props")
        slots = get_json("http://127.0.0.1:8080/slots")
        if isinstance(slots, list):
            snap["slots"] = [{"id": s.get("id"), "state": s.get("state"),
                              "generated": s.get("generated"), "tok_s": s.get("tok_s"),
                              "accept_pos": s.get("accept_pos")} for s in slots]
        metrics = get_json("http://127.0.0.1:8080/metrics")
        if isinstance(metrics, dict):
            snap["conversation"] = metrics.get("conversation")
            snap["totals_requests"] = (metrics.get("totals") or {}).get("requests")
        snap["proxy"] = get_json("http://127.0.0.1:8082/status")
        snap["events"] = journal_loop_events()
    else:  # t5500
        key = ""
        try:
            key = open("/etc/t5500/llama-api-key").read().strip()
        except Exception:
            pass
        hdr = {"Authorization": "Bearer " + key} if key else {}
        snap["frontdoor_models"] = get_json("http://192.168.0.203:8082/v1/models", headers=hdr)
        snap["gpu0_health"] = get_json("http://192.168.0.203:8180/health")
        snap["gpu1_health"] = get_json("http://192.168.0.203:8181/health")
        snap["events"] = []
    return snap


def append_jsonl(rec):
    day = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    path = os.path.join(OUTDIR, "data", f"{day}.jsonl")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "a") as f:
        f.write(json.dumps(rec) + "\n")


def esc(s):
    return str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def render_dashboard():
    with LOCK:
        hist = list(HISTORY); evts = list(EVENTS)
    cur = hist[-1] if hist else {}
    rows = []
    rows.append("<h1>Basalt monitor — %s</h1>" % esc(ARGS.mode))
    rows.append("<p>updated %s · refresh 10s · <a href='/data.json'>data.json</a></p>" % esc(cur.get("ts", "")))
    # health cards
    cards = []
    if ARGS.mode == "basalt":
        p = cur.get("props") if isinstance(cur.get("props"), dict) else {}
        cards.append(("Basalt", p.get("basalt", {}).get("version") if isinstance(p.get("basalt"), dict) else p.get("_error", "?")))
        cards.append(("Slots", str(len(cur.get("slots") or []))))
        cards.append(("Conv parked", str((cur.get("conversation") or {}).get("parked", "?")) +
                      " restored=" + str((cur.get("conversation") or {}).get("restored", "?"))))
        proxy = cur.get("proxy") if isinstance(cur.get("proxy"), dict) else {}
        pp = proxy.get("proxy") or {}
        cards.append(("Proxy active/waiting", f"{pp.get('active')}/{pp.get('waiting')}"))
        adm = proxy.get("admission") or {}
        wm = adm.get("wait_ms") or {}
        cards.append(("Queue wait p50/p95", f"{wm.get('p50', '?')}ms / {wm.get('p95', '?')}ms"))
        cards.append(("Loop suspects (recent)", str(sum(1 for e in evts if e.get("type") == "loop_suspect"))))
    else:
        models = (cur.get("frontdoor_models") or {}).get("data") or []
        loaded = [m.get("id") for m in models if (m.get("status") or {}).get("value") == "loaded"]
        cards.append(("Frontdoor loaded", ", ".join(loaded) or str(cur.get("frontdoor_models", {}).get("_error", "?"))))
        cards.append(("gpu0 :8180", str(cur.get("gpu0_health", {}).get("status", cur.get("gpu0_health", {}).get("_error", "?")))))
        cards.append(("gpu1 :8181", str(cur.get("gpu1_health", {}).get("status", cur.get("gpu1_health", {}).get("_error", "?")))))
    cards.append(("RAM avail", f"{(cur.get('mem') or {}).get('mem_available_mib', '?')} MiB"))
    cards.append(("Swap used", f"{(cur.get('mem') or {}).get('swap_used_mib', '?')} MiB"))
    cards.append(("Load1", str((cur.get("mem") or {}).get("load1", "?"))))
    rows.append("<div class='cards'>" + "".join(
        f"<div class='card'><div class='k'>{esc(k)}</div><div class='v'>{esc(v)}</div></div>" for k, v in cards) + "</div>")
    # slots table
    if cur.get("slots"):
        rows.append("<h2>Slots</h2><table><tr><th>id</th><th>state</th><th>generated</th><th>tok/s</th><th>accept[0]</th></tr>")
        for s in cur["slots"]:
            ap = s.get("accept_pos") or []
            rows.append(f"<tr><td>{esc(s.get('id'))}</td><td>{esc(s.get('state'))}</td><td>{esc(s.get('generated'))}</td><td>{esc(s.get('tok_s'))}</td><td>{esc(ap[0] if ap else '')}</td></tr>")
        rows.append("</table>")
    # GPU table
    if cur.get("gpu"):
        rows.append("<h2>GPU</h2><table><tr><th>name</th><th>mem</th><th>util</th><th>power</th><th>temp</th></tr>")
        for g in cur["gpu"]:
            rows.append(f"<tr><td>{esc(g['name'])}</td><td>{esc(g['mem_used_mib'])}/{esc(g['mem_total_mib'])} MiB</td><td>{esc(g['util_pct'])}%</td><td>{esc(g['power_w'])}W</td><td>{esc(g['temp_c'])}C</td></tr>")
        rows.append("</table>")
    # queue sparkline (svg polyline from history proxy waiting)
    pts = []
    for i, h in enumerate(hist):
        w = ((h.get("proxy") or {}).get("proxy") or {}).get("waiting")
        if isinstance(w, (int, float)):
            pts.append(f"{i * 4},{60 - min(56, w * 4)}")
    if pts:
        rows.append("<h2>Proxy waiting (last %d polls)</h2><svg width='800' height='70'><polyline fill='none' stroke='#4da3ff' stroke-width='2' points='%s'/></svg>" % (len(hist), " ".join(pts)))
    # loop events
    rows.append("<h2>Loop-suspect events (recent)</h2>")
    if evts:
        rows.append("<table><tr><th>tg</th><th>acc</th><th>dl</th><th>end</th></tr>")
        for e in evts[-15:]:
            rows.append(f"<tr><td>{esc(e.get('tg'))}</td><td>{esc(e.get('acc'))}%</td><td>{esc(e.get('dl'))}</td><td>{esc(e.get('end'))}</td></tr>")
        rows.append("</table>")
    else:
        rows.append("<p>None detected in latest polls.</p>")
    html = ("<!doctype html><meta charset='utf-8'><meta http-equiv='refresh' content='10'>"
            "<title>Basalt monitor</title><style>body{font-family:system-ui;background:#0d1117;color:#e6edf3;margin:20px}"
            ".cards{display:flex;flex-wrap:wrap;gap:10px}.card{background:#161b22;border:1px solid #30363d;border-radius:8px;padding:10px 14px}"
            ".k{font-size:12px;color:#8b949e}.v{font-size:18px}table{border-collapse:collapse}td,th{border:1px solid #30363d;padding:4px 10px}"
            "h2{margin-top:22px}</style>" + "\n".join(rows))
    return html


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path in ("/", "/index.html"):
            body = render_dashboard().encode()
            self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
        elif self.path == "/data.json":
            with LOCK:
                payload = {"current": HISTORY[-1] if HISTORY else {}, "events_recent": EVENTS[-50:]}
            body = json.dumps(payload).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
        else:
            self.send_response(404); self.end_headers()

    def log_message(self, *a):
        pass


def main():
    global ARGS, OUTDIR
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["basalt", "t5500"], required=True)
    ap.add_argument("--port", type=int, default=8099)
    ap.add_argument("--interval", type=int, default=10)
    ARGS = ap.parse_args()
    OUTDIR = os.path.dirname(os.path.abspath(__file__))
    threading.Thread(target=lambda: ThreadingHTTPServer(("127.0.0.1", ARGS.port), Handler).serve_forever(), daemon=True).start()
    print(f"[{ARGS.mode}-monitor] dashboard on 127.0.0.1:{ARGS.port}", flush=True)
    while True:
        try:
            snap = snapshot()
            with LOCK:
                HISTORY.append(snap); del HISTORY[:-360]
                for e in snap.get("events") or []:
                    EVENTS.append(e)
                del EVENTS[:-200]
            append_jsonl(snap)
            for e in snap.get("events") or []:
                append_jsonl({**e, "ts": snap["ts"], "mode": ARGS.mode})
                print(f"[{ARGS.mode}-monitor] LOOP-SUSPECT tg={e.get('tg')} acc={e.get('acc')}% dl={e.get('dl')} end={e.get('end')}", flush=True)
        except Exception as ex:
            print(f"[{ARGS.mode}-monitor] poll error: {ex}", flush=True)
        time.sleep(ARGS.interval)


if __name__ == "__main__":
    main()
