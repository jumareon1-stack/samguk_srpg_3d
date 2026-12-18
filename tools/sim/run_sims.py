"""전투 난이도 시뮬레이션: 맵마다 시드 여러 개로 자동 전투(아군도 AI)를 헤드리스로 돌려 승률·턴·생존을 표로 낸다.

    python tools/sim/run_sims.py map1 map2 ... [--seeds 1,2,3] [--jobs 3] [--out sim.json] [--glv 5 --tier 2]
    --glv/--tier: 아군 장수가 캠페인에서 그 장수 레벨·병종 단계까지 자랐다고 가정한다 (Growth, docs/유비전_시나리오.md 성장 곡선).
    --difficulty easy|normal|hard: 난이도 (scripts/difficulty.gd) — 전투에 그대로 넘긴다.
    --loadout none|generic|named|auto, --skills preset|random|off, --ablate <id[,id]|@unique|@generic|@passive|@active|@uactive|@named>:
      성장·특성·스킬·장비 실험 (scripts/loadout.gd). 여러 조합·레벨 스윕은 batch.py --loadouts/--skills/--ablate/--glvs.
    [CAPTURE] N 이름(gid)… 줄(포획한 적장)과 [MORALE] 와해·패주 수도 모아 낸다.

결과 줄 예: [BATTLE] 영천 대평원 끝: 승리 — 턴 4, 아군 3/3 생존, 적 3/8 생존 — 승리!
자동 전투 AI 는 사람보다 서툴다: 목표 승률은 쉬운 장 ~100%, 어려운 장 50~70% 정도로 본다.
"""
import os
import json, re, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

GODOT = os.environ.get("GODOT", "godot")          # Godot 4.7.2 콘솔 실행 파일
ROOT = Path(__file__).resolve().parents[2]
PAT = re.compile(r"\[BATTLE\] .* 끝: (승리|패배) — 턴 (\d+), 아군 (\d+)/(\d+) 생존, 적 (\d+)/(\d+) 생존 — (.*)")


EXTRA = []                     # extra battle args, e.g. --glv=5 --tier=2 (가정한 육성 수준)


def run(m, seed, timeout=900):
    t0 = time.time()
    try:
        p = subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--", f"--map={m}", "--autoplay", "--speed=12", f"--seed={seed}"] + EXTRA,
                           capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
        out = p.stdout + p.stderr
    except subprocess.TimeoutExpired:
        return {"map": m, "seed": seed, "result": "timeout", "secs": timeout}
    r = {"map": m, "seed": seed, "secs": round(time.time() - t0)}
    mm = PAT.search(out)
    if mm:
        r.update(result="win" if mm[1] == "승리" else "lose", turn=int(mm[2]), p_alive=int(mm[3]), p_total=int(mm[4]),
                 e_alive=int(mm[5]), e_total=int(mm[6]), why=mm[7].strip())
    else:
        r["result"] = "error"
    ms = re.search(r"\[SCORE\] (\{.*\})", out)       # 전투 점수 (scripts/battle_score.gd): MVP·양군 합계
    if ms:
        try:
            r["score"] = json.loads(ms[1])
        except ValueError:
            pass
    mc = re.search(r"\[CAPTURE\] (\d+) ?(.*)", out)          # 포획 (scripts/capture.gd)
    if mc:
        r["captures"] = int(mc[1])
        r["captured"] = re.findall(r"(\S+?)\(", mc[2])
    mm2 = re.search(r"\[MORALE\] 와해 (\d+), 패주\(이탈\) (\d+)", out)
    if mm2:
        r["routs"], r["fled"] = int(mm2[1]), int(mm2[2])
    errs = [l for l in out.splitlines() if "SCRIPT ERROR" in l]
    if errs:
        r["errors"] = errs[:3]
    return r


def main():
    a = sys.argv[1:]
    def opt(k, d):
        if k in a:
            i = a.index(k); v = a[i + 1]; del a[i:i + 2]; return v
        return d
    seeds = [int(s) for s in opt("--seeds", "1,2,3").split(",")]
    glv = opt("--glv", "")
    if glv:
        EXTRA.extend([f"--glv={glv}", f"--tier={opt('--tier', '1')}"])
    diff = opt("--difficulty", "")
    if diff:
        EXTRA.append(f"--difficulty={diff}")
    pai = opt("--player_ai", "")                 # 아군 자동 전투: planner(기본, 진영 AI) | legacy(예전 단순 AI)
    if pai:
        EXTRA.append(f"--player_ai={pai}")
    for k in ("--loadout", "--skills", "--ablate"):
        v = opt(k, "")
        if v:
            EXTRA.append(f"{k}={v}")
    jobs = int(opt("--jobs", "3"))
    out = opt("--out", "")
    maps = a
    tasks = [(m, s) for m in maps for s in seeds]
    with ThreadPoolExecutor(jobs) as ex:
        res = list(ex.map(lambda t: run(*t), tasks))
    print(f"{'map':22} {'승률':>5} {'평균턴':>6} {'아군생존':>8} {'적생존':>6}  비고")
    for m in maps:
        rs = [r for r in res if r["map"] == m]
        done = [r for r in rs if r["result"] in ("win", "lose")]
        wins = sum(r["result"] == "win" for r in rs)
        avg = lambda k: sum(r[k] for r in done) / len(done) if done else 0
        pa = f"{avg('p_alive'):.1f}/{done[0]['p_total']}" if done else "-"
        ea = f"{avg('e_alive'):.1f}/{done[0]['e_total']}" if done else "-"
        note = "; ".join(sorted({r.get('why', r['result']) for r in rs}))[:70]
        print(f"{m:22} {wins}/{len(rs):<3} {avg('turn'):6.1f} {pa:>8} {ea:>6}  {note}")
        if any("captures" in r for r in rs):
            print(f"{'':22}  포획 {sum(r.get('captures', 0) for r in rs) / len(rs):.1f}/판 ({', '.join(sorted({n for r in rs for n in r.get('captured', [])}))[:60]})"
                  f"  와해 {sum(r.get('routs', 0) for r in rs) / len(rs):.1f} 이탈 {sum(r.get('fled', 0) for r in rs) / len(rs):.1f}")
        sc = [r["score"] for r in rs if r.get("score")]
        if sc:
            mv = "; ".join("%s(%s %d)" % (x["mvp"], "아" if x["mvp_side"] == "player" else "적", x["mvp_score"]) for x in sc)
            print(f"{'':22}  점수 아군 {sum(x['player'] for x in sc) / len(sc):.0f} : 적 {sum(x['enemy'] for x in sc) / len(sc):.0f}  MVP {mv}"[:140])
        for r in rs:
            if r.get("errors"):
                print("   ERR", m, r["seed"], r["errors"][0][:120])
    if out:
        Path(out).write_text(json.dumps(res, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
