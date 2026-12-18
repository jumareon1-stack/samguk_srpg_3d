"""캠페인 연속 시뮬레이션: 장 순서대로 자동 전투를 돌리며 육성(명부)을 이어 간다 — 난이도 곡선 확인용.

    python tools/sim/campaign_sim.py liubei [--seed 1] [--retries 2] [--from 1] [--to 13] [--out result.json] [--difficulty normal]

장마다: 명부로 전투(--roster) → 성장 기록(--roster_out) → 지면 같은 명부(경험치는 쌓임)로 다시 → 이기면 rewards 적용.
보상·합류 규칙은 scripts/campaign.gd (join: 명부 평균 레벨 −1, 뒤 장 보상 보물은 미리 갖지 않음) 와 같다.
"""
import json, math, re, subprocess, sys, tempfile, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import roster_items as RI  # noqa: E402
from run_sims import GODOT, ROOT, PAT

def exp_for_level(n): return 30 * n * (n - 1)

def main():
    a = sys.argv[1:]
    def opt(k, d):
        if k in a:
            i = a.index(k); v = a[i + 1]; del a[i:i + 2]; return v
        return d
    seed = int(opt("--seed", "1")); retries = int(opt("--retries", "2"))
    c_from = int(opt("--from", "1")); c_to = int(opt("--to", "99")); out = opt("--out", "")
    diff = opt("--difficulty", ""); extra = [f"--difficulty={diff}"] if diff else []
    cid = a[0] if a else "liubei"
    camp = json.loads((ROOT / f"data/campaign/{cid}.json").read_text(encoding="utf-8"))
    items = {i["id"]: i for i in json.loads((ROOT / "data/items.json").read_text(encoding="utf-8"))["items"]}
    gens = {g["id"]: g["name"] for g in json.loads((ROOT / "data/generals.json").read_text(encoding="utf-8"))}
    reward_items = {it["id"] for ch in camp["chapters"]
                    for rw in [ch.get("rewards") or {}, *[s for s in ch.get("intro", []) if "join" in s]] for it in rw.get("items", [])}
    roster, store = {}, []
    def held(): return RI.held(roster, store)
    def join(g):
        if g in roster: return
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
    for g in camp.get("roster_start", []): join(g)
    tmp = Path(tempfile.mkdtemp())
    rows = []
    for n, ch in enumerate(camp["chapters"], 1):
        if n < c_from or n > c_to: 
            continue
        story_gifts(ch)
        m = ch.get("battle")
        res = None
        tries = 0
        while m and tries <= retries:
            tries += 1
            rin, rout = tmp / f"in_{n}_{tries}.json", tmp / f"out_{n}_{tries}.json"
            rin.write_text(json.dumps({"roster": roster}, ensure_ascii=False), encoding="utf-8")
            t0 = time.time()
            try:
                p = subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--", f"--map={m}", "--autoplay", "--speed=12",
                                    f"--seed={seed + tries * 100}", f"--roster={rin}", f"--roster_out={rout}"] + extra,
                                   capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=1500)
                o = p.stdout + p.stderr
            except subprocess.TimeoutExpired:
                o = ""
            mm = PAT.search(o)
            if rout.exists():
                roster = json.loads(rout.read_text(encoding="utf-8"))["roster"]
                for r in roster.values():
                    for k in ("tier", "exp", "total", "glv"): r[k] = int(r[k])
            res = {"ch": n, "title": ch.get("title"), "map": m, "try": tries, "secs": round(time.time() - t0)}
            if mm:
                res.update(win=mm[1] == "승리", turn=int(mm[2]), p=f"{mm[3]}/{mm[4]}", e=f"{mm[5]}/{mm[6]}", why=mm[7].strip())
            else:
                res.update(win=False, why="error/timeout", err=[l for l in o.splitlines() if "SCRIPT ERROR" in l][:2])
            mc = re.search(r"\[CAPTURE\] (\d+) ?(.*)", o)       # 포획한 적장 이름(gid)
            res["captured"] = re.findall(r"\((\w+)\)", mc[2]) if mc else []
            print(json.dumps(res, ensure_ascii=False), flush=True)
            if res["win"]: break
        rw = ch.get("rewards", {})
        for g in rw.get("join", []): join(g)
        if res and res.get("win"):                          # Campaign.resolve_captures: recruit 에 든 장수는 등용
            for g in res.get("captured", []):
                if g in ch.get("recruit", []) and g not in roster:
                    join(g); res.setdefault("recruited", []).append(g)
        for it in rw.get("items", []):
            if it["id"] in items and (it["id"] not in held() or "grade" in items[it["id"]]):
                RI.give(roster, store, items, it["id"], it.get("to", ""))
        lv = sorted(r["glv"] for r in roster.values())
        row = dict(res or {"ch": n, "title": ch.get("title"), "map": None}, levels=f"Lv{lv[0]}~{lv[-1]} avg {sum(lv)/len(lv):.1f}",
                   tiers=sum(r["tier"] for r in roster.values()) / len(roster), party=len(roster))
        rows.append(row)
    print()
    print(f"{'장':>2} {'제목':14} {'맵':18} {'결과':4} {'시도':>3} {'턴':>3} {'아군':>6} {'적':>6}  육성")
    for r in rows:
        print(f"{r['ch']:>2} {str(r['title'])[:14]:14} {str(r['map'])[:18]:18} {('승' if r.get('win') else '패') if r.get('map') else '-':4} "
              f"{r.get('try', 0):>3} {r.get('turn', 0):>3} {r.get('p', '-'):>6} {r.get('e', '-'):>6}  {r['levels']} 단계 {r['tiers']:.1f} 인원 {r['party']}"
              + (f"  포획 {','.join(r['captured'])}" if r.get('captured') else ""))
    if out:
        Path(out).write_text(json.dumps({"rows": rows, "roster": roster, "store": store}, ensure_ascii=False, indent=1), encoding="utf-8")

if __name__ == "__main__":
    main()
