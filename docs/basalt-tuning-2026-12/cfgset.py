#!/usr/bin/env python3
import json,os,sys
base=os.path.expanduser(sys.argv[1]); over=json.loads(sys.argv[2]); pops=sys.argv[3].split(",") if len(sys.argv)>3 and sys.argv[3] else []
d=json.load(open(base))
for section,key in [p.split(".") for p in pops if p]:
    d.get(section,{}).pop(key,None)
for k,v in over.items():
    if k.startswith("engine."): d["engine"][k[7:]]=v
    elif k.startswith("model."): d["models"][0][k[6:]]=v
    else: d[k]=v
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
json.dump(d,open(p,"w"),indent=2)
print("cfg:", {k:d["engine"].get(k) for k in ("ple-io","vram-reserve-mib","resident-budget-gib","kv-resident","conversation-cache-mib","spec")}, "mr=",d["models"][0].get("max-running"), "kv=",d["models"][0].get("kv"))
