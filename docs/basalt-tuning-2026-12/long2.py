#!/usr/bin/env python3
import json,sys,time,urllib.request,uuid
target=int(sys.argv[1]); label=sys.argv[2]
SENT=[
 "The harbour board noted that winter storms had loosened several pilings near the fish market.",
 "A survey crew photographed the north wall and recorded measurements of cracked timbers.",
 "Merchants complained that deliveries were delayed whenever the tide gates were closed.",
 "The ferry operator requested additional lighting along the quay for evening departures.",
 "Engineers proposed replacing the oldest ropes with synthetic lines rated for heavier loads.",
 "Volunteers cleaned algae from the stone steps and repaired a broken handrail.",
 "The customs office published revised procedures for small cargo vessels arriving after dark.",
 "Local bakers supplied rolls for the crew boats during the regatta weekend.",
 "A night watchman reported lanterns drifting beyond the breakwater during the blow.",
 "The chandlery stocked fresh canvas, tar, and copper fittings for the spring refit.",
 "Fisherfolk debated quotas while mending nets beside the ice house.",
 "The council allocated funds to repaint the signal tower and renew its glazing bars.",
]
parts=[]; total=0; i=0
while total < target*4:
    s=f"Entry {i}: {SENT[i%len(SENT)]} The entry number {i} also records barometric readings and remarks from dock workers.\n"
    parts.append(s); total+=len(s); i+=1
prompt=(f"Reference report {uuid.uuid4().hex[:8]} follows. Read it, answer the question, then write a detailed analysis.\n\n"
        +"".join(parts)+
        "\n\nQuestion: what had winter storms loosened near the fish market? Answer in one sentence, then write about 600 words analysing the harbour board's likely priorities based on the report.")
body={"model":"Turbo","max_tokens":1024,"reasoning_effort":"none","seed":4242,"messages":[{"role":"user","content":prompt}]}
req=urllib.request.Request("http://127.0.0.1:8080/v1/chat/completions",data=json.dumps(body).encode(),headers={"Content-Type":"application/json"})
t0=time.time()
with urllib.request.urlopen(req,timeout=1200) as r: d=json.load(r)
dt=time.time()-t0
u=d.get("usage",{}); t=d.get("timings",{})
ct=u.get("completion_tokens",0)
print(f"LONG2 label={label} target={target} wall={dt:.1f}s prompt_tok={u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} cached={u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115)+chr(95)+chr(100)+chr(101)+chr(116)+chr(97)+chr(105)+chr(108)+chr(115),{}).get(chr(99)+chr(97)+chr(99)+chr(104)+chr(101)+chr(100)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} completion={ct} prompt_ms={t.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(109)+chr(115))} pp_tps={(u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115),0)/(t.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(109)+chr(115),1)/1000)):.0f} pred_tps={t.get(chr(112)+chr(114)+chr(101)+chr(100)+chr(105)+chr(99)+chr(116)+chr(101)+chr(100)+chr(95)+chr(112)+chr(101)+chr(114)+chr(95)+chr(115)+chr(101)+chr(99)+chr(111)+chr(110)+chr(100))} windows={t.get(chr(100)+chr(101)+chr(99)+chr(111)+chr(100)+chr(101)+chr(95)+chr(119)+chr(105)+chr(110)+chr(100)+chr(111)+chr(119)+chr(115))} draft_acc={(t.get(chr(100)+chr(114)+chr(97)+chr(102)+chr(116)+chr(95)+chr(110)+chr(95)+chr(97)+chr(99)+chr(99)+chr(101)+chr(112)+chr(116)+chr(101)+chr(100),0)/max(1,t.get(chr(100)+chr(114)+chr(97)+chr(102)+chr(116)+chr(95)+chr(110),1))*100):.0f}% finish={d[chr(99)+chr(104)+chr(111)+chr(105)+chr(99)+chr(101)+chr(115)][0].get(chr(102)+chr(105)+chr(110)+chr(105)+chr(115)+chr(104)+chr(95)+chr(114)+chr(101)+chr(97)+chr(115)+chr(111)+chr(110))}",flush=True)
