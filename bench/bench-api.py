"""Benchmark of an already running OpenAI-compatible server (llama.cpp or Strata), measured client-side while streaming.
Usage: python bench-api.py NAME PORT [depths...]   e.g. python bench-api.py strata-iq3 8090 1000 32000 100000
Measures: pp = prompt tokens / time to first token; tg = generated tokens / time after the first token.
Also runs a 2-concurrent-request test (8K each) and an 800x500 image test. Results -> bench/results-api.csv
"""
import json, sys, time, random, base64, csv, os, threading, urllib.request, subprocess

name, port = sys.argv[1], int(sys.argv[2])
depths = [int(x) for x in sys.argv[3:]] or [1000, 32000, 100000]
API = f"http://127.0.0.1:{port}/v1/chat/completions"
GEN = 300
WORDS = ("the of and to in is was for on that with as by at from his her it an were are which this be or has had not but "
         "also its they their have first new other one two after into between during more most some city river music history "
         "system people world state school team film company group number village year work government family century model "
         "data network energy market power water light science language island culture").split()
Q = ("Write a Python function that parses a CSV file of transactions (date, amount, category) and returns the total spent "
     "per category per month, with type hints, docstring and error handling.")


def filler(tokens, seed=42):
    r = random.Random(seed)
    out = []
    for i in range(int(tokens / 1.25)):
        out.append(r.choice(WORDS) + (". " if i % 17 == 16 else " "))
    return "".join(out)


def ask(content, max_tokens=GEN, seed=1):
    body = {"messages": [{"role": "user", "content": content}], "max_tokens": max_tokens, "stream": True,
            "stream_options": {"include_usage": True}, "temperature": 1.0, "top_p": 0.95, "top_k": 20, "seed": seed,
            "cache_prompt": False, "ignore_eos": True, "reasoning_effort": "none",
            "chat_template_kwargs": {"enable_thinking": False}}
    req = urllib.request.Request(API, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    t0 = time.time(); t1 = None; n_chunks = 0; usage = None; timings = None; text = []
    with urllib.request.urlopen(req, timeout=3600) as resp:
        for raw in resp:
            line = raw.decode("utf-8", "replace").strip()
            if not line.startswith("data:"):
                continue
            data = line[5:].strip()
            if data == "[DONE]":
                break
            j = json.loads(data)
            if j.get("usage"):
                usage = j["usage"]
            if j.get("timings"):
                timings = j["timings"]
            for c in j.get("choices", []):
                d = c.get("delta", {})
                piece = (d.get("content") or "") + (d.get("reasoning_content") or "")
                if piece:
                    if t1 is None:
                        t1 = time.time()
                    n_chunks += 1
                    text.append(piece)
    t2 = time.time()
    pn = usage.get("prompt_tokens") if usage else None
    gn = usage.get("completion_tokens") if usage else n_chunks
    pp = pn / (t1 - t0) if pn and t1 else None
    tg = (gn - 1) / (t2 - t1) if t1 and t2 > t1 and gn > 1 else None
    return dict(prompt=pn, gen=gn, ttft=(t1 - t0) if t1 else None, pp=pp, tg=tg, timings=timings, text="".join(text))


def vram():
    try:
        return int(subprocess.check_output(["nvidia-smi", "--query-gpu=memory.used", "--format=csv,noheader,nounits"]).split()[0])
    except Exception:
        return None


rows = []
for d in depths:
    content = (f"Here is a long document:\n{filler(d)}\n\nIgnore the document above. " if d > 0 else "") + Q
    try:
        r = ask(content)
        t = r["timings"] or {}
        srv = f"  [server pp={t.get('prompt_per_second', 0):.0f} tg={t.get('predicted_per_second', 0):.1f}]" if t else ""
        print(f"[{name}] depth={r['prompt']:>7}  pp={r['pp']:8.0f} t/s  tg={r['tg']:6.1f} t/s  gen={r['gen']}  ttft={r['ttft']:.1f}s  vram={vram()}{srv}", flush=True)
        rows.append([name, "single", r["prompt"], round(r["pp"] or 0), round(r["tg"] or 0, 1), r["gen"], vram()])
    except Exception as e:
        print(f"[{name}] depth {d}: ERROR {e}", flush=True)
        rows.append([name, "single", d, "ERR", "ERR", "", ""])

if os.environ.get("ONLY_SINGLE"): sys.exit(0)
# 2 concurrent requests, ~8K each
res = [None, None]
def worker(k):
    try:
        res[k] = ask(f"Document {k}:\n{filler(8000, seed=k)}\n\nIgnore the document above. " + Q, seed=k + 1)
    except Exception as e:
        res[k] = e
tp = time.time()
th = [threading.Thread(target=worker, args=(k,)) for k in (0, 1)]
[x.start() for x in th]; [x.join() for x in th]
wall = time.time() - tp
if all(isinstance(r, dict) for r in res):
    tot = sum(r["gen"] for r in res)
    print(f"[{name}] 2 parallel: tg {res[0]['tg']:.1f} + {res[1]['tg']:.1f} t/s ; total {tot} tokens generated in {wall:.1f}s (wall, prompts included)", flush=True)
    rows.append([name, "parallel2", "8000x2", "", round(res[0]["tg"] + res[1]["tg"], 1), tot, vram()])
else:
    print(f"[{name}] 2 parallel: ERROR {res}", flush=True)

# vision: 800x500 image generated by PowerShell (same image as bench.ps1)
img = os.path.join(os.path.dirname(os.path.abspath(__file__)), "vision-test.png")
if os.path.exists(img):
    b64 = base64.b64encode(open(img, "rb").read()).decode()
    body = {"messages": [{"role": "user", "content": [
        {"type": "image_url", "image_url": {"url": "data:image/png;base64," + b64}},
        {"type": "text", "text": "Read the text in the image and list the shapes with their color, from left to right. Answer in one sentence."}]}],
        "max_tokens": 200, "reasoning_effort": "none", "chat_template_kwargs": {"enable_thinking": False}}
    req = urllib.request.Request(API, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    tv = time.time()
    try:
        j = json.loads(urllib.request.urlopen(req, timeout=600).read())
        ans = j["choices"][0]["message"].get("content", "").strip().replace("\n", " ")
        print(f"[{name}] vision 800x500: {time.time() - tv:.1f}s -> {ans[:160]}", flush=True)
        rows.append([name, "vision", "800x500", "", "", round(time.time() - tv, 1), ans[:120]])
    except Exception as e:
        print(f"[{name}] vision: ERROR {e}", flush=True)

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "results-api.csv")
new = not os.path.exists(out)
with open(out, "a", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    if new:
        w.writerow(["config", "test", "depth", "pp_tps", "tg_tps", "gen_or_s", "vram_or_answer"])
    w.writerows(rows)
