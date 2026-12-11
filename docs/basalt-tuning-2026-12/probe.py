#!/usr/bin/env python3
import concurrent.futures, json, sys, time, urllib.request
BASE="http://127.0.0.1:8080"
def post(prompt, maxtok, seedoff=0):
    body=json.dumps({"model":"Turbo","max_tokens":maxtok,"seed":42+seedoff,
      "messages":[{"role":"user","content":prompt}]}).encode()
    req=urllib.request.Request(BASE+"/v1/chat/completions",data=body,headers={"Content-Type":"application/json"})
    t0=time.time()
    with urllib.request.urlopen(req,timeout=900) as r: d=json.load(r)
    dt=time.time()-t0
    return dt,d
def show(label,dt,d):
    u=d.get("usage",{}); t=d.get("timings",{})
    ct=u.get("completion_tokens",0)
    print(f"{label}: wall={dt:.2f}s completion_tokens={ct} tps={ct/dt if dt else 0:.1f} finish={d[chr(99)+chr(104)+chr(111)+chr(105)+chr(99)+chr(101)+chr(115)][0].get(chr(102)+chr(105)+chr(110)+chr(105)+chr(115)+chr(104)+chr(95)+chr(114)+chr(101)+chr(97)+chr(115)+chr(111)+chr(110))}")
    print(f"  usage={json.dumps(u)}")
    print(f"  timings={json.dumps(t)}")
count="Count upward from 42000 by 1, one number per line as 'item <n>', continuing until you reach 42999. No other text."
prose=("Write a detailed explanation of how KV caches work in transformer inference, "
       "why they matter for long contexts, how they interact with sliding-window attention "
       "and paging, and what trade-offs arise when memory is limited. Use flowing prose, about 900 words.")
dt,d=post(count,1024); show("COUNT-c1",dt,d)
dt,d=post(prose,1024,1000); show("PROSE-c1",dt,d)
def one(i):
    return post(f"Count upward from {43000+i*10000} by 1, one number per line as 'item <n>', continuing. No other text.",1024,i)
snaps=[]
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
    futs=[ex.submit(one,i) for i in range(4)]
    while any(not f.done() for f in futs):
        try:
            with urllib.request.urlopen(BASE+"/slots",timeout=5) as r: s=json.load(r)
            snaps.append(s)
        except Exception as e:
            print("slots poll err",e)
        time.sleep(0.5)
    res=[f.result() for f in futs]
wall=sum(r[0] for r in res)/4
print(f"BURST-c4 done walls={[round(r[0],1) for r in res]}")
def summarize(snap,label):
    print(f"SLOTS-{label} type={type(snap).__name__} n={len(snap) if isinstance(snap,list) else -1}")
    rows=snap if isinstance(snap,list) else snap.get("slots",[])
    for i,row in enumerate(rows):
        if not isinstance(row,dict): print(f"  slot{i}={row!r:.200}"); continue
        keep={k:row[k] for k in row if k in ("started","path","prompt_ms","accept_pos","accept_hist","hit","state","tokens","generated","prompt_tokens","ctx","context","drafting","busy","running")}
        print(f"  slot{i} keys={sorted(row.keys())}")
        print(f"  slot{i} {json.dumps(keep)[:1200]}")
if snaps: summarize(snaps[len(snaps)//2],"mid-burst")
time.sleep(1)
try:
    with urllib.request.urlopen(BASE+"/slots",timeout=5) as r: summarize(json.load(r),"idle-after")
except Exception as e: print("slots idle err",e)
