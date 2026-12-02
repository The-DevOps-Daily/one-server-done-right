#!/usr/bin/env python3
"""Read everything in results/ and write results/summary.json and results/summary.md.
Refuses to mix runs from different code revisions unless --allow-mixed is given."""
import csv
import glob
import json
import math
import os
import statistics
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "results")
MB = 1024 * 1024


srv_seen = set()


def load(path):
    with open(path) as f:
        d = json.load(f)
    if isinstance(d, dict) and d.get("server_rev"):
        srv_seen.add(d["server_rev"])
    return d


def sampler(path):
    with open(path) as f:
        return [{k: int(v) for k, v in row.items()} for row in csv.DictReader(f)]


def window(rows, a, b):
    return [r for r in rows if a <= r["ts_ms"] <= b]


def mem_stats(rows):
    if not rows:
        return {}
    first, last = rows[0], rows[-1]
    cpu = (last["cpu_busy_jiffies"] - first["cpu_busy_jiffies"]) / max(1, last["cpu_total_jiffies"] - first["cpu_total_jiffies"])
    return {
        "min_available_mb": round(min(r["mem_available_kb"] for r in rows) / 1024),
        "max_swap_used_mb": round(max(r["swap_total_kb"] - r["swap_free_kb"] for r in rows) / 1024, 1),
        "swap_in_pages": last["pswpin"] - first["pswpin"],
        "swap_out_pages": last["pswpout"] - first["pswpout"],
        "major_faults": last["pgmajfault"] - first["pgmajfault"],
        "oom_kills": last["oom_kill"] - first["oom_kill"],
        "max_app_mb": round(max(r["app_b"] for r in rows) / MB),
        "max_postgres_mb": round(max(r["pg_b"] for r in rows) / MB),
        "max_caddy_mb": round(max(r["caddy_b"] for r in rows) / MB),
        "cpu_busy_pct": round(cpu * 100),
    }


def k6_stats(path):
    m = load(path)["metrics"]
    d = m["http_req_duration"]
    return {
        "req_per_s": round(m["http_reqs"]["rate"], 1),
        "requests": m["http_reqs"]["count"],
        "p50_ms": round(d["med"], 1),
        "p95_ms": round(d["p(95)"], 1),
        "p99_ms": round(d.get("p(99)", float("nan")), 1),
        "max_ms": round(d["max"], 1),
        "failed_pct": round(m["http_req_failed"]["value"] * 100, 2),
        "ok_req_per_s": round(m["http_reqs"]["rate"] * (1 - m["http_req_failed"]["value"]), 2),
        "ok_requests": round(m["http_reqs"]["count"] * (1 - m["http_req_failed"]["value"])),
        "data_received_mib_per_s": round(m["data_received"]["rate"] / MB, 2),
        "dropped_iterations": m.get("dropped_iterations", {}).get("count", 0),
    }


def pct(values, p):
    if not values:
        return None
    values = sorted(values)
    k = max(0, min(len(values) - 1, math.ceil(p / 100 * len(values)) - 1))  # nearest rank
    return round(values[k], 1)


def main():
    allow_mixed = "--allow-mixed" in sys.argv
    out = {"provision": [], "idle": [], "checks": [], "load": [], "spike": [], "reboot": [], "kill": [], "backup": [], "restore": [], "uptime": []}
    revs = set()

    for p in sorted(glob.glob(f"{RES}/provision-*.json")):
        d = load(p); revs.add(d["code_rev"]); out["provision"].append(d)
    for p in sorted(glob.glob(f"{RES}/idle-*.json")):
        d = load(p); revs.add(d["code_rev"]); out["idle"].append(d)
    for p in sorted(glob.glob(f"{RES}/checks-*.json")):
        d = load(p); revs.add(d["code_rev"])
        out["checks"].append({"name": d["name"], "passed": d["passed"], "total": d["total"],
                              "failed": [c["check"] for c in d["checks"] if not c["pass"]]})
    sizes = {d["name"]: d["size"] for d in out["provision"]}
    for p in sorted(glob.glob(f"{RES}/load-*/run.json")):
        d = load(p); revs.add(d["code_rev"]); rows = sampler(os.path.join(os.path.dirname(p), "sampler.csv"))
        if not d.get("size") or d["size"] == "<nil>":
            d["size"] = sizes.get(d["name"], d["name"])
        for s in d["steps"]:
            k = os.path.join(os.path.dirname(p), f"k6-{s['rate']}.json")
            out["load"].append({"name": d["name"], "size": d["size"], "label": d["label"], "swap": d["swap"],
                                "rate": s["rate"], **k6_stats(k), **mem_stats(window(rows, s["start_ms"], s["end_ms"]))})
    for p in sorted(glob.glob(f"{RES}/spike-*/run.json")):
        d = load(p); revs.add(d["code_rev"]); base = os.path.dirname(p)
        rows = sampler(os.path.join(base, "sampler.csv"))
        reqs = []  # (start_ms, duration_ms, status); k6 stamps completion in whole seconds
        with open(os.path.join(base, "requests.csv")) as f:
            for line in f:
                ts, ms, status = line.strip().split(",")
                reqs.append((int(ts) * 1000 - float(ms), float(ms), status))
        a, b = d["spike_start_ms"], d["spike_end_ms"]
        # Group requests by when they STARTED, so a request that began during the spike
        # and finished (or timed out) after it still counts as "during".
        during = [r for r in reqs if a <= r[0] <= b]
        before = [r for r in reqs if r[0] < a - 1000]
        after = [r for r in reqs if r[0] > b + 1000]
        bad = lambda rs: sum(1 for r in rs if not r[2].startswith(("2", "3")))
        per5 = {}
        t0 = min(r[0] for r in reqs)
        for st, ms, _ in reqs:
            per5.setdefault(int((st - t0) // 5000 * 5), []).append(ms)
        c1 = [int(x) for x in d["counters_before"].split(",")]
        c2 = [int(x) for x in d["counters_after"].split(",")]
        k6s = load(os.path.join(base, "k6-summary.json"))["metrics"]
        out["spike"].append({
            "name": d["name"], "size": d["size"], "label": d["label"], "swap": d["swap"], "spike_mb": d["spike_mb"],
            "spike_exit": d["spike_exit"], "spike_output": d["spike_output"],
            "oom_kills_whole_run": c2[0] - c1[0], "app_restarts": c2[1] - c1[1], "caddy_restarts": c2[2] - c1[2],
            "postgres_restarts": c2[3] - c1[3],
            "spike_s": round((b - a) / 1000, 1),
            "p95_before_ms": pct([r[1] for r in before], 95), "p95_during_ms": pct([r[1] for r in during], 95),
            "p95_after_ms": pct([r[1] for r in after], 95),
            "max_during_ms": round(max((r[1] for r in during), default=0), 1),
            "errors_before": bad(before), "errors_during": bad(during), "requests_during": len(during),
            "dropped_iterations": k6s.get("dropped_iterations", {}).get("count", 0),
            "p95_per_5s_by_start": {str(k): pct(v, 95) for k, v in sorted(per5.items())},
            # Same-length window for every run, so short (killed) and long (finished) jobs compare fairly.
            "p95_90s_after_spike_start_ms": pct([r[1] for r in reqs if a <= r[0] <= a + 90000], 95),
            "max_90s_after_spike_start_ms": round(max((r[1] for r in reqs if a <= r[0] <= a + 90000), default=0), 1),
            "job_seconds": (float(__import__("re").search(r"done in ([0-9.]+) s", d["spike_output"]).group(1))
                            if "done in" in d["spike_output"] else None),
            **{("window_" + k): v for k, v in mem_stats(window(rows, a - 1000, b + 1000)).items()},
        })
    for p in sorted(glob.glob(f"{RES}/reboot-*.json")):
        d = load(p); revs.add(d["code_rev"]); runs = d["runs"]
        out["reboot"].append({"name": d["name"], "size": d["size"], "runs": len(runs),
                              "s_reboot_to_serving": [r["s_reboot_to_serving"] for r in runs],
                              "median_s": statistics.median(r["s_reboot_to_serving"] for r in runs),
                              "app_listening_s_after_kernel": [r["app_listening_s_after_kernel"] for r in runs],
                              "all_back": all(r["failed_units"] == ""
                                              and all(kv.endswith("=active") for kv in r["active"].split())
                                              and all(kv.endswith("=active") for kv in r["timers"].split())
                                              and r["swap"] == "/swapfile" and r["ufw"] == "active" and r["previous_boot_journal"] == "yes"
                                              for r in runs)})
    for p in sorted(glob.glob(f"{RES}/kill-*.jsonl")):
        name = os.path.basename(p)[5:-6]
        with open(p) as f:
            rows = [json.loads(l) for l in f if l.startswith("{")]
        if rows and "code_rev" in rows[0]:
            revs.add(rows[0]["code_rev"])
            if rows[0].get("server_rev"): srv_seen.add(rows[0]["server_rev"])
            rows = rows[1:]
        by = {}
        for r in rows:
            key = r["unit"] + (" (" + r["variant"] + ")" if "variant" in r else "")
            by.setdefault(key, []).append(r)
        out["kill"].append({"name": name, "units": {
            k: {"ms_to_healthy": [r["ms_to_healthy"] for r in v],
                **({k2: v[0][k2] for k2 in v[0] if k2 not in ("unit", "run", "variant", "ms_to_healthy", "old_pid", "new_pid")}
                   if "variant" in v[0] else {})}
            for k, v in by.items()}})
    for p in sorted(glob.glob(f"{RES}/backup-*.json")):
        out["backup"].append({"name": os.path.basename(p)[7:-5], **load(p)})
    for p in sorted(glob.glob(f"{RES}/restore-*.json")):
        d = load(p); revs.add(d["code_rev"]); d.pop("restore_output", None); out["restore"].append(d)
    for p in sorted(glob.glob(f"{RES}/uptime-*.json")):
        d = load(p); revs.add(d["code_rev"]); d.pop("final_state", None); out["uptime"].append(d)

    # What ran on the servers is app/ and deploy/. Commits that only touch the operator
    # scripts or docs do not change it, so compare the last server-side commit of each run.
    def server_rev(rev):
        r = subprocess.run(["git", "-C", ROOT, "log", "-1", "--format=%h", rev, "--", "app", "deploy", ":!deploy/*.example", ":!app/test.mjs", ":!app/break-quota-lock.sh"],
                           capture_output=True, text=True)
        return r.stdout.strip() or f"unknown({rev})"
    server_revs = {server_rev(r) for r in revs} | srv_seen
    if len(server_revs) > 1 and not allow_mixed:
        sys.exit(f"results come from more than one server-side revision: {sorted(server_revs)} (use --allow-mixed to override)")
    out["code_revs"] = sorted(revs)
    out["server_revs"] = sorted(server_revs)
    with open(f"{RES}/summary.json", "w") as f:
        json.dump(out, f, indent=2)

    md = ["# Results", "", f"Server-side revision: {', '.join(sorted(server_revs))} (scripts: {', '.join(sorted(revs))})", ""]
    if out["load"]:
        md += ["## Step load", "", "| size | swap | target req/s | got req/s | p50 ms | p95 ms | p99 ms | failed % | min MemAvailable MB | max swap used MB | OOM kills | CPU % |",
               "|---|---|---|---|---|---|---|---|---|---|---|---|"]
        for r in out["load"]:
            md.append(f"| {r['size']} | {r['swap']} | {r['rate']} | {r['req_per_s']} | {r['p50_ms']} | {r['p95_ms']} | {r['p99_ms']} | {r['failed_pct']} | {r.get('min_available_mb')} | {r.get('max_swap_used_mb')} | {r.get('oom_kills')} | {r.get('cpu_busy_pct')} |")
        md.append("")
    if out["spike"]:
        md += ["## Memory spike under steady load", "", "| size | swap | spike MB | spike job exit | OOM kills | p95 before ms | p95 during ms | errors during | min MemAvailable MB | max swap used MB |",
               "|---|---|---|---|---|---|---|---|---|---|"]
        for r in out["spike"]:
            md.append(f"| {r['size']} | {r['swap']} | {r['spike_mb']} | {r['spike_exit']} | {r['oom_kills_whole_run']} | {r['p95_before_ms']} | {r['p95_during_ms']} | {r['errors_during']}/{r['requests_during']} | {r.get('window_min_available_mb')} | {r.get('window_max_swap_used_mb')} |")
        md.append("")
    for k in ("provision", "idle", "reboot", "kill", "backup", "restore", "uptime", "checks"):
        if out[k]:
            md += [f"## {k}", "", "```json", json.dumps(out[k], indent=2), "```", ""]
    with open(f"{RES}/summary.md", "w") as f:
        f.write("\n".join(md))
    print("\n".join(md[:60]))


if __name__ == "__main__":
    main()
