"""Watches Strata: waits for a task to start, then for IDLE_S seconds of inactivity, then stops the model.

Usage: python -I -u tools\\watch-and-stop.py [idle seconds, 300 by default]
Console messages are in French.
"""
import json, os, subprocess, sys, time, urllib.request

URL = "http://127.0.0.1:8090/metrics"
IDLE_S = int(sys.argv[1]) if len(sys.argv) > 1 else 300
CTL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "qwen4.cmd")


def metrics():
    req = urllib.request.Request(URL, headers={"Authorization": "Bearer strata-local"})
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.load(r)


def log(msg):
    print(time.strftime("%H:%M:%S"), msg, flush=True)


m = metrics()
base = m["totals"]["requests"]
log(f"surveillance lancee, {base} requetes deja faites ; j'attends la tache")
started, last_count, last_active, t0 = False, base, time.time(), None
while True:
    try:
        m = metrics()
    except Exception as e:
        log(f"serveur injoignable ({e}) ; arret de la surveillance")
        sys.exit(1)
    live, tot = m["live"], m["totals"]
    busy = live["state"] != "idle" or (live.get("queued") or 0) > 0
    if tot["requests"] != last_count or busy:
        if not started:
            started, t0 = True, time.time()
            log("tache commencee")
        if tot["requests"] != last_count:
            r = (m.get("requests") or [{}])[-1]
            log(f"requete {tot['requests'] - base} finie : {r.get('output_tokens')} tokens, decode {r.get('decode_tok_s')} t/s")
        last_count, last_active = tot["requests"], time.time()
    if started and not busy and time.time() - last_active >= IDLE_S:
        break
    time.sleep(5)

n = tot["requests"] - base
dec = [r.get("decode_tok_s") for r in (m.get("requests") or [])[-n:] if r.get("decode_tok_s")]
log(f"inactif depuis {IDLE_S} s : tache finie. {n} requetes en {(last_active - t0) / 60:.1f} min, "
    f"decode moyen {sum(dec) / len(dec):.1f} t/s" if dec else "aucune mesure de decode")
subprocess.run(["cmd", "/c", CTL, "stop"], check=False)
subprocess.run(["cmd", "/c", CTL, "status"], check=False)
