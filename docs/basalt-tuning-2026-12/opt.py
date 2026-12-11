#!/usr/bin/env python3
import concurrent.futures,json,os,sys,time,urllib.request
BASE="http://127.0.0.1:8080"; LABEL=sys.argv[1]
def post(name,prompt,maxtok,seed):
    body={"model":"Turbo","max_tokens":maxtok,"seed":seed,"reasoning_effort":"none","messages":[{"role":"user","content":prompt}]}
    req=urllib.request.Request(BASE+"/v1/chat/completions",data=json.dumps(body).encode(),headers={"Content-Type":"application/json"})
    t0=time.time()
    try:
        with urllib.request.urlopen(req,timeout=1200) as r: d=json.load(r)
    except Exception as e:
        print(f"OPT label={LABEL} w={name} FAILED {e}",flush=True); return None
    dt=time.time()-t0; u=d.get("usage",{}); t=d.get("timings",{}); ct=u.get("completion_tokens",0)
    dn=t.get("draft_n",0); da=t.get("draft_n_accepted",0)
    print(f"OPT label={LABEL} w={name} wall={dt:.1f} prompt_tok={u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} completion={ct} pred_tps={t.get(chr(112)+chr(114)+chr(101)+chr(100)+chr(105)+chr(99)+chr(116)+chr(101)+chr(100)+chr(95)+chr(112)+chr(101)+chr(114)+chr(95)+chr(115)+chr(101)+chr(99)+chr(111)+chr(110)+chr(100))} prompt_ms={t.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(109)+chr(115))} windows={t.get(chr(100)+chr(101)+chr(99)+chr(111)+chr(100)+chr(101)+chr(95)+chr(119)+chr(105)+chr(110)+chr(100)+chr(111)+chr(119)+chr(115))} acc={(da/dn*100 if dn else 0):.0f}%",flush=True)
    return dt,ct
WORK={
 "count":"Count upward from 42000 by 1, one number per line as 'item <n>', continuing until you reach 42999. No other text.",
 "prose":"Write a detailed explanation of how KV caches work in transformer inference, why they matter for long contexts, how they interact with sliding-window attention and paging, and what trade-offs arise when memory is limited. Use flowing prose, about 900 words.",
 "story":"Write a short story about a lighthouse keeper on a remote island who finds a mysterious message in a bottle that seems to describe tomorrow. Keep it vivid and conversational.",
 "code":"I need a small Python utility that watches a folder for new CSV files, validates that each file has the columns date, amount and category, and moves invalid files into a quarantine subfolder with a log line explaining why. Sketch the script with brief comments and then walk through the design choices in plain language.",
}
for i,(n,p) in enumerate(WORK.items()): post("c1_"+n,p,1024,42000+i*1000)
if os.environ.get("C1ONLY")!="1":
    names=list(WORK.keys()); t0=time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        res=list(ex.map(lambda kla: post("c4_"+kla[0],kla[1],1024,77000+kla[2]), [(n,WORK[n],i) for i,n in enumerate(names)]))
    wall=time.time()-t0; toks=sum(r[1] for r in res if r)
    print(f"OPT label={LABEL} w=c4_agg wall={wall:.1f} completion={toks} agg_tps={toks/wall:.1f}",flush=True)
