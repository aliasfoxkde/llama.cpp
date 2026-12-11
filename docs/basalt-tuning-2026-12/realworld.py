#!/usr/bin/env python3
import concurrent.futures, json, os, sys, time, urllib.request, uuid
BASE="http://127.0.0.1:8080"
LABEL=sys.argv[1] if len(sys.argv)>1 else "run"
DEFAULT_HIGH = os.environ.get("DEFAULT_HIGH")=="1"
def post(name, prompt, maxtok, seed=42):
    body={"model":"Turbo","max_tokens":maxtok,"seed":seed,"messages":[{"role":"user","content":prompt}]}
    if not DEFAULT_HIGH: body["reasoning_effort"]="none"
    data=json.dumps(body).encode()
    req=urllib.request.Request(BASE+"/v1/chat/completions",data=data,headers={"Content-Type":"application/json"})
    t0=time.time()
    try:
        with urllib.request.urlopen(req,timeout=1200) as r: d=json.load(r)
    except Exception as e:
        print(f"RESULT label={LABEL} workload={name} FAILED {e}",flush=True); return None
    dt=time.time()-t0
    u=d.get("usage",{}); t=d.get("timings",{})
    ct=u.get("completion_tokens",0)
    dn=t.get("draft_n",0); da=t.get("draft_n_accepted",0)
    print(f"RESULT label={LABEL} workload={name} wall={dt:.1f}s prompt_tok={u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} cached={u.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115)+chr(95)+chr(100)+chr(101)+chr(116)+chr(97)+chr(105)+chr(108)+chr(115),{}).get(chr(99)+chr(97)+chr(99)+chr(104)+chr(101)+chr(100)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} completion={ct} reasoning_tok={u.get(chr(99)+chr(111)+chr(109)+chr(112)+chr(108)+chr(101)+chr(116)+chr(105)+chr(111)+chr(110)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115)+chr(95)+chr(100)+chr(101)+chr(116)+chr(97)+chr(105)+chr(108)+chr(115),{}).get(chr(114)+chr(101)+chr(97)+chr(115)+chr(111)+chr(110)+chr(105)+chr(110)+chr(103)+chr(95)+chr(116)+chr(111)+chr(107)+chr(101)+chr(110)+chr(115))} agg_tps={ct/dt:.1f} prompt_ms={t.get(chr(112)+chr(114)+chr(111)+chr(109)+chr(112)+chr(116)+chr(95)+chr(109)+chr(115))} pred_tps={t.get(chr(112)+chr(114)+chr(101)+chr(100)+chr(105)+chr(99)+chr(116)+chr(101)+chr(100)+chr(95)+chr(112)+chr(101)+chr(114)+chr(95)+chr(115)+chr(101)+chr(99)+chr(111)+chr(110)+chr(100))} windows={t.get(chr(100)+chr(101)+chr(99)+chr(111)+chr(100)+chr(101)+chr(95)+chr(119)+chr(105)+chr(110)+chr(100)+chr(111)+chr(119)+chr(115))} draft_acc={(da/dn*100 if dn else 0):.0f}% finish={d[chr(99)+chr(104)+chr(111)+chr(105)+chr(99)+chr(101)+chr(115)][0].get(chr(102)+chr(105)+chr(110)+chr(105)+chr(115)+chr(104)+chr(95)+chr(114)+chr(101)+chr(97)+chr(115)+chr(111)+chr(110))}",flush=True)
    return dt,ct
WORK={
 "count_struct":"Count upward from 42000 by 1, one number per line as 'item <n>', continuing until you reach 42999. No other text.",
 "prose_essay":"Write a detailed explanation of how KV caches work in transformer inference, why they matter for long contexts, how they interact with sliding-window attention and paging, and what trade-offs arise when memory is limited. Use flowing prose, about 900 words.",
 "story_unstruct":"Write a short story about a lighthouse keeper on a remote island who finds a mysterious message in a bottle that seems to describe tomorrow. Keep it vivid and conversational.",
 "code_unstruct":"I need a small Python utility that watches a folder for new CSV files, validates that each file has the columns date, amount and category, and moves invalid files into a quarantine subfolder with a log line explaining why. Sketch the script with brief comments and then walk through the design choices in plain language.",
 "advice_unstruct":"I am planning a vegetable garden for the first time on a shaded balcony in a cool climate. I have about six pots and a limited budget. Talk me through what to grow, when to start seeds indoors, how often to water, and what mistakes to avoid, in a friendly practical tone.",
}
ARTICLE=("The history of the bicycle spans more than two centuries, beginning with wooden "
 "machines that riders pushed along with their feet. " )
article_body=(ARTICLE*3 + " ".join(f"Paragraph {i}: Urban planners in the early twentieth century "
 "debated whether bicycles belonged on roads shared with horse-drawn carriages, and later with motor "
 "vehicles, a debate that shaped traffic law in many countries. Cycling clubs lobbied for smoother "
 "surfaces, better lighting, and legal recognition of the bicycle as a legitimate road vehicle. "
 "Manufacturers responded with pneumatic tires, chain drives, and gearing that made hill climbing "
 "accessible to ordinary riders rather than only athletes. The safety bicycle of the 1880s, with two "
 "wheels of similar size and a chain driving the rear wheel, became the dominant design and remains "
 "recognizable today. By the 1890s cycling had become a mass pastime and a symbol of personal freedom, "
 "particularly for women, whose clothing and mobility changed with the machine. Wars interrupted "
 "production, but military use kept skills and supply chains alive. After the Second World War, "
 "cheap motorcycles and automobiles displaced bicycles for transport in wealthy countries, although "
 "the Netherlands and Denmark retained strong cycling cultures through deliberate policy. The 1970s "
 "saw a revival driven by fuel prices, environmental concern, and fitness trends. Mountain bikes "
 "expanded the machine off-road in the following decade, and suspension systems matured through the "
 "1990s. Electric motors added in the 2000s flattened steep routes and lengthened commutes. Modern "
 "sharing schemes place connected bicycles at docks and parking racks in hundreds of cities, and "
 "cargo variants replace short car trips for deliveries and school runs. Historians continue to "
 "study how a simple machine influenced road engineering, clothing, sport, and the organization of "
 "daily travel across continents." for i in range(6)))
WORK["summarize_unstruct"]="Summarize the following article for a busy reader in about 400 words, keeping the main timeline and the reasons cycling declined and revived:\n\n"+article_body
def long_prompt(target_tok, nonce):
    para=("The committee reviewed the harbour pilings, noting that salt water had darkened the "
          "lower timbers and that gulls nested along the unused railings above the fish market. ")
    reps=max(1,int(target_tok*4/len(para)))
    return (f"Reference document {nonce}. Read the following long report carefully, then answer the "
            f"question after it.\n\n"+para*reps+
            "\n\nQuestion: According to the report above, what had darkened the lower timbers of the harbour pilings? Answer in one sentence, then continue with a one-paragraph summary of the report.")
if DEFAULT_HIGH:
    post("prose_essay_HIGHDEFAULT", WORK["prose_essay"], 1024)
    post("story_unstruct_HIGHDEFAULT", WORK["story_unstruct"], 1024)
    sys.exit(0)
for name,prompt in WORK.items():
    if name=="count_struct": post(name,prompt,1024)
    elif name=="summarize_unstruct": post(name,prompt,768,777)
    else: post(name,prompt,1024,1000+len(name))
# multi-thread subset: 4 concurrent distinct workloads
subset=["count_struct","prose_essay","story_unstruct","code_unstruct"]
t0=time.time()
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
    res=list(ex.map(lambda kla: post("c4_"+kla[0], kla[1], 1024, 5000+kla[2]), [(n,WORK[n],i) for i,n in enumerate(subset)]))
wall=time.time()-t0
toks=sum(r[1] for r in res if r)
print(f"RESULT label={LABEL} workload=c4_agg wall={wall:.1f}s completion={toks} agg_tps={toks/wall:.1f}",flush=True)
# long prompts fresh, unique nonce each
for target in (16000,32000,64000):
    nonce=uuid.uuid4().hex[:8]
    post(f"long{target//1000}k", long_prompt(target,nonce), 512, 9000+target)
