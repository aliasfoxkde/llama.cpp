#!/usr/bin/env python3
import json,sys,time,urllib.request
BASE="http://127.0.0.1:8080"; LABEL=sys.argv[1]
def chat(msgs,maxtok,sess,seed):
    body={"model":"Turbo","max_tokens":maxtok,"seed":seed,"reasoning_effort":"none","messages":msgs}
    req=urllib.request.Request(BASE+"/v1/chat/completions",data=json.dumps(body).encode(),headers={"Content-Type":"application/json","x-session-id":sess})
    t0=time.time()
    with urllib.request.urlopen(req,timeout=1200) as r: d=json.load(r)
    dt=time.time()-t0; u=d.get("usage",{}); t=d.get("timings",{})
    content=d["choices"][0]["message"].get("content") or ""
    print(f"CONV label={LABEL} sess={sess} wall={dt:.1f} prompt_tok={u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} cached={u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115)+chr(95)+chr(100)+chr(101)+chr(116)+chr(97)+chr(105)+chr(108)+chr(115),{}).get(chr(99)+chr(97)+chr(99)+chr(104)+chr(101)+chr(100)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} completion={u.get(chr(99)+chr(111)+chr(109)+chr(112)+chr(108)+chr(101)+chr(116)+chr(105)+chr(111)+chr(110)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} prompt_ms={t.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(109)+chr(115))} pred_tps={t.get(chr(112)+chr(114)+chr(101)+chr(100)+chr(105)+chr(99)+chr(116)+chr(101)+chr(100)+chr(95)+chr(112)+chr(101)+chr(114)+chr(95)+chr(115)+chr(101)+chr(99)+chr(111)+chr(110)+chr(100))}",flush=True)
    return content
def filler(i):
    para=("The harbour board noted that winter storms had loosened several pilings near the fish market. "
          "A survey crew photographed the north wall and recorded measurements of cracked timbers. ")
    return para*220 + f"\n\nBriefly summarize filler document {i} in two sentences."
a1="Read this report and summarize it in about 150 words: " + ("The canal committee debated tolls, dredging schedules, and the repair of lock gates through a long wet spring, while merchants petitioned for lower fees and clearer signage at the junction. "*40)
ans=chat([{"role":"user","content":a1}],256,"sessA",111)
for i,sess in enumerate(["sessB","sessC","sessD","sessE"]):
    chat([{"role":"user","content":filler(i)}],64,sess,222+i)
chat([{"role":"user","content":a1},{"role":"assistant","content":ans},{"role":"user","content":"Now give me three bullet takeaways from that summary for a student revising for an exam."}],256,"sessA",333)
