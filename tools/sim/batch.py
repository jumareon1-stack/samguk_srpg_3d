"""대량 자동 전투 배치: 맵 × 시드 × 난이도 × 육성 프리셋을 헤드리스로 병렬 실행하고, 판마다 행동 로그(JSONL,
scripts/battle_log.gd)와 index.csv 를 남긴다. 이어 돌리기(이미 index 에 있는 판은 건너뜀)·시간 초과·충돌 기록.
분석은 tools/sim/analyze.py <out> (docs/시뮬레이션_로그.md).

    python tools/sim/batch.py --maps zhuo_yt,changsha --seeds 1-6 --difficulties normal --growth glv5:tier2 --out D:/simlog
    python tools/sim/batch.py --maps zhuo_yt,hulao_liubei,changsha --seeds 1-6 \\
        --per_map "zhuo_yt=glv1;hulao_liubei=glv2:tier1;changsha=glv5:tier2" --out D:/simlog
    python tools/sim/batch.py --config batch.json          # 아래 형식
    python tools/sim/batch.py --campaign liubei --seeds 1-3 --from 1 --to 4 --out D:/simlog_cpn   # 육성 이어 가기

육성 프리셋: base(가정 없음) · glvN[:tierM] (아군 모두 Lv N·단계 M, run_sims --glv/--tier 와 같음) · roster=<path.json>.
config json:
    {"out": "D:/simlog", "jobs": 6, "timeout": 900, "args": ["--player_ai=planner"],
     "runs": [{"maps": ["zhuo_yt"], "seeds": "1-6", "difficulties": ["normal", "hard"], "growth": ["glv1"]},
              {"maps": ["changsha"], "seeds": [1, 2, 3], "growth": ["glv5:tier2", "roster=D:/r.json"]}],
     "campaign": {"id": "liubei", "seeds": "1-2", "from": 1, "to": 3, "difficulty": "normal", "retries": 1}}
성장·특성·스킬·장비 밸런스 (docs/성장_특성_스킬_장비.md 5장) — 판마다 차원을 더한다:
    --loadouts none,generic,named,auto   아군 장비 묶음 (Loadout.sim_entry: 없음 / 레벨에 맞는 범용 3칸 / 고유 명품 / 평소)
    --skills preset,random,off           아군 스킬 (자동 장착 / 시드별 무작위 3종 / 없음 — 적은 늘 난이도 자동 편성)
    --ablate none,p_yeongyeok,u_lvbu+it_tengjia   한 판에서 뺄 특성·스킬·장비 id ('+' 로 여럿) — 기여도(빼면 승률이 얼마나 떨어지나)
    --glvs 1,5,10,15,20                  레벨 스윕 (--growth glvN 여럿과 같다, 단계는 --tier)
  판마다 [LOADOUT]·[SKILLS]·[PROCS] 줄을 logs/<run_id>.loadout.json 으로 남긴다 (analyze.py 가 스킬·특성·장비 표를 만든다).
옵션: --jobs N (기본 CPU−1) --timeout 초 (기본 900) --retry_failed (index 의 실패·시간 초과 판을 다시) --args "--x=1 --y=2"
"""
import csv, json, os, re, subprocess, sys, tempfile, threading, time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import roster_items as RI  # noqa: E402
from run_sims import GODOT, ROOT, PAT  # noqa: E402

FIELDS = ["run_id", "mode", "map", "seed", "difficulty", "growth", "glv", "tier", "roster", "loadout", "skills", "ablate", "chapter", "try", "status", "result",
          "turns", "p_alive", "p_total", "e_alive", "e_total", "reason", "mvp", "captures", "routs", "fled", "duration", "log", "error"]
_lock = threading.Lock()


def seeds_of(v):
    if isinstance(v, list):
        return [int(x) for x in v]
    out = []
    for part in str(v).split(","):
        part = part.strip()
        if "-" in part:
            a, b = part.split("-")
            out += list(range(int(a), int(b) + 1))
        elif part:
            out.append(int(part))
    return out


def growth_args(g):
    """'base' | 'glv5:tier2' | 'roster=path' -> (battle args, glv, tier, roster)."""
    g = (g or "base").strip()
    if g in ("", "base", "none"):
        return [], "", "", ""
    if g.startswith("roster="):
        p = g.split("=", 1)[1]
        return [f"--roster={p}"], "", "", p
    m = re.match(r"glv(\d+)(?::tier(\d+))?$", g)
    if not m:
        raise SystemExit(f"bad growth preset: {g}")
    glv, tier = m[1], m[2] or "1"
    return [f"--glv={glv}", f"--tier={tier}"], glv, tier, ""


def gname(g):
    g = (g or "base").strip()
    if g.startswith("roster="):
        return "roster-" + Path(g.split("=", 1)[1]).stem
    return g.replace(":", "")


def read_index(out):
    p = out / "index.csv"
    if not p.exists():
        return {}
    with p.open(encoding="utf-8-sig", newline="") as f:
        return {r["run_id"]: r for r in csv.DictReader(f)}


def write_row(out, row):
    p = out / "index.csv"
    with _lock:
        new = not p.exists()
        with p.open("a", encoding="utf-8-sig" if new else "utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=FIELDS, extrasaction="ignore")
            if new:
                w.writeheader()
            w.writerow({k: row.get(k, "") for k in FIELDS})


def rewrite_index(out, rows):
    p = out / "index.csv"
    with _lock:
        with p.open("w", encoding="utf-8-sig", newline="") as f:
            w = csv.DictWriter(f, fieldnames=FIELDS, extrasaction="ignore")
            w.writeheader()
            for r in rows:
                w.writerow({k: r.get(k, "") for k in FIELDS})


def last_end(log):
    """The log's end event (or None)."""
    try:
        with open(log, "rb") as f:
            f.seek(0, 2)
            n = f.tell()
            f.seek(max(0, n - 200000))
            lines = f.read().decode("utf-8", "replace").splitlines()
        for ln in reversed(lines):
            if '"ev":"end"' in ln:
                return json.loads(ln)
    except (OSError, ValueError):
        pass
    return None


def run_battle(spec, out, timeout, extra):
    """One headless battle. spec: run_id, map, seed, difficulty, growth(+args). Returns an index row."""
    log = out / "logs" / f"{spec['run_id']}.jsonl"
    log.parent.mkdir(parents=True, exist_ok=True)
    if log.exists():
        log.unlink()
    cmd = [GODOT, "--headless", "--path", str(ROOT), "--", f"--map={spec['map']}", "--autoplay", "--speed=12",
           f"--seed={spec['seed']}", f"--difficulty={spec['difficulty']}", f"--log={log}",
           f"--wshot={tempfile.gettempdir()}/simshot_{spec['run_id']}.png"] + spec.get("gargs", []) + spec.get("args", []) + extra
    row = {k: spec.get(k, "") for k in FIELDS}
    row["log"] = str(log.relative_to(out)).replace("\\", "/")
    t0 = time.time()
    outp = ""
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
        outp = (p.stdout or "") + (p.stderr or "")
        status = "ok"
    except subprocess.TimeoutExpired as e:
        outp = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
        status = "timeout"
    row["duration"] = round(time.time() - t0, 1)
    end = last_end(log) if log.exists() else None
    if end:
        row.update(result=end["result"], turns=end["turn"], p_alive=end["alive"]["player"], p_total=end["total"]["player"],
                   e_alive=end["alive"]["enemy"], e_total=end["total"]["enemy"], reason=end.get("text", "")[:120],
                   mvp=(end.get("score") or {}).get("mvp", ""), captures=len(end.get("captured", [])),
                   routs=end.get("routs", 0), fled=len(end.get("fled", [])))
    else:
        m = PAT.search(outp)
        if m:
            row.update(result="win" if m[1] == "승리" else "lose", turns=int(m[2]), p_alive=m[3], p_total=m[4], e_alive=m[5],
                       e_total=m[6], reason=m[7].strip()[:120])
        if status == "ok":
            status = "crash" if not m else "nolog"
    lo = {}
    for tag, key in (("[LOADOUT] ", "units"), ("[SKILLS] ", "skillfx"), ("[PROCS] ", "procs")):
        for ln in outp.splitlines():
            if ln.startswith(tag):
                try:
                    lo[key] = json.loads(ln[len(tag):])
                except ValueError:
                    pass
    if lo:
        lo.update({k: spec.get(k, "") for k in ("run_id", "map", "seed", "difficulty", "growth", "glv", "loadout", "skills", "ablate")})
        lo["result"] = row.get("result", "")
        (out / "logs" / f"{spec['run_id']}.loadout.json").write_text(json.dumps(lo, ensure_ascii=False), encoding="utf-8")
    errs = [ln.strip() for ln in outp.splitlines() if "SCRIPT ERROR" in ln or "ERROR:" in ln]
    if errs:
        row["error"] = " | ".join(errs[:2])[:300]
    row["status"] = status
    row["_roster_out"] = spec.get("roster_out", "")
    return row


def build_specs(cfg):
    specs = []
    for grp in cfg.get("runs", []):
        per_map = grp.get("per_map", {})
        for m in grp["maps"]:
            for diff in grp.get("difficulties", ["normal"]):
                for g in (per_map.get(m) and [per_map[m]]) or grp.get("growth", ["base"]):
                    ga, glv, tier, ros = growth_args(g)
                    for lo in grp.get("loadouts", [""]):
                        for sk in grp.get("skills", [""]):
                            for ab in grp.get("ablate", [""]):
                                ab = "" if ab in ("none", "-") else ab
                                xa = ([f"--loadout={lo}"] if lo else []) + ([f"--skills={sk}"] if sk else []) + \
                                     ([f"--ablate={ab.replace('+', ',')}"] if ab else [])
                                tag = "".join(f"_{p}{v}" for p, v in (("lo", lo), ("sk", sk), ("ab-", ab)) if v)
                                for s in seeds_of(grp.get("seeds", "1-3")):
                                    rid = f"{m}_s{s}_{diff}_{gname(g)}{tag}"
                                    specs.append({"run_id": rid, "mode": "battle", "map": m, "seed": s, "difficulty": diff, "growth": gname(g),
                                                  "glv": glv, "tier": tier, "roster": ros, "loadout": lo, "skills": sk, "ablate": ab,
                                                  "gargs": ga + xa, "args": grp.get("args", [])})
    return specs


# ------------------------------------------------------------------ campaign mode (육성 이어 가기, campaign_sim.py 와 같은 규칙)

def exp_for_level(n):
    return 30 * n * (n - 1)


def run_campaign_chain(cc, seed, out, timeout, extra, done):
    cid = cc.get("id", "liubei")
    camp = json.loads((ROOT / f"data/campaign/{cid}.json").read_text(encoding="utf-8"))
    items = {i["id"]: i for i in json.loads((ROOT / "data/items.json").read_text(encoding="utf-8"))["items"]}
    reward_items = {it["id"] for ch in camp["chapters"]
                    for rw in [ch.get("rewards") or {}, *[s for s in ch.get("intro", []) if "join" in s]] for it in rw.get("items", [])}
    roster, store = {}, []
    held = lambda: RI.held(roster, store)

    def join(g):
        if g in roster:
            return
        lv = max(1, round(sum(r["glv"] for r in roster.values()) / len(roster))) if roster else 1
        roster[g], spill = RI.new_entry(items, g, lv, held(), reward_items, exp_for_level)
        store.extend(spill)

    def story_gifts(ch):                                              # 전투 앞 이야기에서 합류 ({"join": …} 단계)
        for s in ch.get("intro", []):
            for g in s.get("join", []):
                join(g)
            for it in s.get("items", []):
                if it["id"] in items and it["id"] not in held():
                    RI.give(roster, store, items, it["id"], it.get("to", ""))
    for g in camp.get("roster_start", []):
        join(g)
    diff = cc.get("difficulty", "normal")
    rdir = out / "rosters"
    rdir.mkdir(parents=True, exist_ok=True)
    rows = []
    for n, ch in enumerate(camp["chapters"], 1):
        if n < int(cc.get("from", 1)) or n > int(cc.get("to", 99)) or not ch.get("battle"):
            continue
        story_gifts(ch)
        win = False
        captured = []
        for tries in range(1, int(cc.get("retries", 1)) + 2):
            rid = f"cpn-{cid}_s{seed}_ch{n:02d}_t{tries}_{diff}"
            rin, rout = rdir / f"{rid}_in.json", rdir / f"{rid}_out.json"
            if rid in done and done[rid].get("status") == "ok" and rout.exists():
                r = done[rid]                                         # 이어 돌리기: 그 판의 결과 명부로
            else:
                rin.write_text(json.dumps({"roster": roster}, ensure_ascii=False), encoding="utf-8")
                spec = {"run_id": rid, "mode": "campaign", "map": ch["battle"], "seed": seed + tries * 100, "difficulty": diff,
                        "growth": "campaign", "roster": str(rin), "chapter": n, "try": tries,
                        "gargs": [f"--roster={rin}", f"--roster_out={rout}"], "args": cc.get("args", [])}
                r = run_battle(spec, out, timeout, extra)
                write_row(out, r)
                print(f"  {rid}: {r['status']} {r.get('result', '')} t{r.get('turns', '')} ({r['duration']}s)", flush=True)
            rows.append(r)
            if rout.exists():
                roster = json.loads(rout.read_text(encoding="utf-8"))["roster"]
                for x in roster.values():
                    for k in ("tier", "exp", "total", "glv"):
                        x[k] = int(x[k])
            end = last_end(out / r["log"]) if r.get("log") else None
            captured = [c.get("gid", "") for c in (end or {}).get("captured", [])]
            if r.get("result") == "win":
                win = True
                break
        rw = ch.get("rewards", {})
        for g in rw.get("join", []):
            join(g)
        if win:
            for g in captured:
                if g in ch.get("recruit", []) and g not in roster:
                    join(g)
        for it in rw.get("items", []):
            if it["id"] in items and (it["id"] not in held() or "grade" in items[it["id"]]):
                RI.give(roster, store, items, it["id"], it.get("to", ""))
    return rows


# ------------------------------------------------------------------ main

def main():
    a = sys.argv[1:]

    def opt(k, d=None):
        if k in a:
            i = a.index(k)
            v = a[i + 1]
            del a[i:i + 2]
            return v
        return d

    def flag(k):
        if k in a:
            a.remove(k)
            return True
        return False

    cfg = {}
    cp = opt("--config")
    if cp:
        cfg = json.loads(Path(cp).read_text(encoding="utf-8"))
    maps = opt("--maps")
    seeds = opt("--seeds", "1-3")
    if maps:
        per_map = {}
        pm = opt("--per_map", "")
        for part in pm.split(";"):
            if "=" in part:
                k, v = part.split("=", 1)
                per_map[k.strip()] = v.strip()
        growth = opt("--growth", "base").split(",")
        glvs = opt("--glvs", "")
        if glvs:
            tier = opt("--tier", "1")
            growth = [f"glv{v}:tier{tier}" for v in glvs.split(",")]
        run = {"maps": maps.split(","), "seeds": seeds, "difficulties": opt("--difficulties", "normal").split(","),
               "growth": growth, "per_map": per_map}
        for k in ("loadouts", "skills", "ablate"):
            v = opt("--" + k, "")
            if v:
                run[k] = v.split(",")
        cfg.setdefault("runs", []).append(run)
    cid = opt("--campaign")
    if cid:
        cfg["campaign"] = {"id": cid, "seeds": seeds, "from": int(opt("--from", "1")), "to": int(opt("--to", "99")),
                           "difficulty": opt("--difficulty", "normal"), "retries": int(opt("--retries", "1"))}
    out = Path(opt("--out", cfg.get("out", "simlog"))).resolve()
    jobs = int(opt("--jobs", cfg.get("jobs", max(1, (os.cpu_count() or 2) - 1))))
    timeout = int(opt("--timeout", cfg.get("timeout", 900)))
    extra = cfg.get("args", []) + (opt("--args", "") or "").split()
    retry = flag("--retry_failed")
    if a:
        raise SystemExit(f"unknown args: {a}")
    out.mkdir(parents=True, exist_ok=True)
    (out / "batch_config.json").write_text(json.dumps(cfg, ensure_ascii=False, indent=1), encoding="utf-8")
    done = read_index(out)
    if retry and done:                                    # 실패 판은 index 에서 지우고 다시
        keep = [r for r in done.values() if r.get("status") == "ok"]
        rewrite_index(out, keep)
        done = {r["run_id"]: r for r in keep}
    specs = [s for s in build_specs(cfg) if s["run_id"] not in done]
    cc = cfg.get("campaign")
    chains = seeds_of(cc.get("seeds", "1")) if cc else []
    total = len(specs)
    print(f"batch: {total} battles to run ({len(done)} already in index), {len(chains)} campaign chains, jobs={jobs}, out={out}", flush=True)
    t0 = time.time()
    n = 0
    with ThreadPoolExecutor(jobs) as ex:
        futs = [ex.submit(run_battle, s, out, timeout, extra) for s in specs]
        futs += [ex.submit(run_campaign_chain, cc, s, out, timeout, extra, done) for s in chains]
        for f in as_completed(futs):
            r = f.result()
            if isinstance(r, list):
                print(f"campaign chain done: {len(r)} battles", flush=True)
                continue
            write_row(out, r)
            n += 1
            print(f"[{n}/{total}] {r['run_id']}: {r['status']} {r.get('result', '')} t{r.get('turns', '')} "
                  f"아군 {r.get('p_alive', '')}/{r.get('p_total', '')} ({r['duration']}s){'  ERR ' + r['error'][:80] if r.get('error') else ''}", flush=True)
    print(f"done in {time.time() - t0:.0f}s → {out / 'index.csv'}")


if __name__ == "__main__":
    main()
