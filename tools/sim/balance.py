"""성장·특성·스킬·장비 밸런스 분석 (docs/성장_특성_스킬_장비.md 5장): batch.py 가 남긴 logs/<run_id>.loadout.json
([LOADOUT]·[SKILLS]·[PROCS])과 index.csv 를 읽어 표를 만든다. analyze.py 가 보고서 8장으로 붙이고, 혼자 돌려도 된다.

    python tools/sim/balance.py <batch out dir>          # 글 요약 + balance.json

목표 (문서 5장):
  - 고유 특성 장수 / 범용 장수 기여 배율 1.3~1.6 (같은 진영·같은 레벨, 판당 점수 중앙값)
  - 명품 장비 하나 ≈ 레벨 2~3 (loadout named 의 점수 = loadout none 을 몇 레벨 올린 것과 같나)
  - 스킬 상위 10% vs 하위 10% 승률 차이 ≤ 15%p (--skills random 판, 아군이 장착한 스킬별 승률)
"""
import csv, json, statistics, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _names():
    tr = {t["id"]: t for t in json.loads((ROOT / "data/traits.json").read_text(encoding="utf-8"))["traits"]}
    sk = {s["id"]: s for s in json.loads((ROOT / "data/skills.json").read_text(encoding="utf-8"))["skills"]}
    it = {i["id"]: i for i in json.loads((ROOT / "data/items.json").read_text(encoding="utf-8"))["items"]}
    return tr, sk, it


def med(xs):
    return statistics.median(xs) if xs else 0.0


def mean(xs):
    return sum(xs) / len(xs) if xs else 0.0


def load(d):
    d = Path(d)
    idx = {}
    p = d / "index.csv"
    if p.exists():
        with p.open(encoding="utf-8-sig", newline="") as f:
            idx = {r["run_id"]: r for r in csv.DictReader(f)}
    runs = []
    for f in sorted((d / "logs").glob("*.loadout.json")):
        try:
            r = json.loads(f.read_text(encoding="utf-8"))
        except ValueError:
            continue
        row = idx.get(r.get("run_id", ""), {})
        r["result"] = r.get("result") or row.get("result", "")
        r["glv"] = int(r.get("glv") or row.get("glv") or 1)
        runs.append(r)
    return runs


def balance(d):
    TR, SK, IT = _names()
    runs = load(d)
    B = {"runs": len(runs)}
    if not runs:
        return B
    key = lambda r: (r["map"], r["glv"], r.get("loadout") or "auto", r.get("skills") or "preset", r.get("difficulty", ""))

    # 1. 조건별 승률·아군 점수
    grp = defaultdict(list)
    for r in runs:
        grp[key(r) + (r.get("ablate") or "",)].append(r)
    table = []
    for k, rs in sorted(grp.items()):
        pu = [u for r in rs for u in r.get("units", []) if u["side"] == "player"]
        table.append({"map": k[0], "glv": k[1], "loadout": k[2], "skills": k[3], "difficulty": k[4], "ablate": k[5], "n": len(rs),
                      "win": mean([r["result"] == "win" for r in rs]), "p_score": round(mean([u["score"] for u in pu]), 1),
                      "p_hp": round(mean([u["max_hp"] for u in pu])), "p_atk": round(mean([u["atk"] for u in pu]), 1),
                      "p_alive": round(mean([u["hp"] > 0 for u in pu]), 2)})
    B["table"] = table

    # 2. 제거 실험: 같은 조건의 ablate 없음과 비교
    base = {(t["map"], t["glv"], t["loadout"], t["skills"], t["difficulty"]): t for t in table if not t["ablate"]}
    abl = defaultdict(lambda: {"dwin": [], "dscore": [], "n": 0})
    for t in table:
        b = base.get((t["map"], t["glv"], t["loadout"], t["skills"], t["difficulty"]))
        if t["ablate"] and b:
            a = abl[t["ablate"]]
            a["dwin"].append(t["win"] - b["win"])
            a["dscore"].append(t["p_score"] - b["p_score"])
            a["n"] += t["n"]
    B["ablation"] = sorted(({"id": k, "n": v["n"], "dwin": round(mean(v["dwin"]), 3), "dscore": round(mean(v["dscore"]), 1)}
                            for k, v in abl.items()), key=lambda x: x["dwin"])

    # 3. 고유 vs 범용 장수 (같은 진영·레벨·장비 묶음): 판당 점수
    uq, gen = defaultdict(list), defaultdict(list)
    per_unique = defaultdict(lambda: {"score": [], "dealt": [], "kills": [], "alive": [], "side": set()})
    for r in runs:
        if r.get("ablate"):
            continue
        for u in r.get("units", []):
            if not u.get("gid"):
                continue
            k = (u["side"], r["glv"], r.get("loadout") or "auto")
            (uq if u.get("unique") else gen)[k].append(u["score"])
            if u.get("unique"):
                pu = per_unique[u["unique"]]
                pu["score"].append(u["score"]); pu["dealt"].append(u["dealt"]); pu["kills"].append(u["kills"])
                pu["alive"].append(u["hp"] > 0); pu["side"].add(u["side"])
    ratio = []
    for k in sorted(set(uq) & set(gen)):
        if len(uq[k]) >= 2 and len(gen[k]) >= 2 and med(gen[k]) > 0:
            ratio.append({"side": k[0], "glv": k[1], "loadout": k[2], "unique_med": med(uq[k]), "generic_med": med(gen[k]),
                          "ratio": round(med(uq[k]) / med(gen[k]), 2), "n": len(uq[k]) + len(gen[k])})
    for side in ("player", "enemy"):                    # 진영 전체 (레벨·장비 묶음 합침)
        u_all = [x for k, v in uq.items() if k[0] == side for x in v]
        g_all = [x for k, v in gen.items() if k[0] == side for x in v]
        if len(u_all) >= 3 and len(g_all) >= 3 and med(g_all) > 0:
            ratio.append({"side": side, "glv": "전체", "loadout": "전체", "unique_med": med(u_all), "generic_med": med(g_all),
                          "ratio": round(med(u_all) / med(g_all), 2), "n": len(u_all) + len(g_all)})
    # 같은 장수·같은 판 조건: 고유 있음(기본) / 없음(--ablate=@unique) 판당 점수 → 고유 특성 기여 배율 (목표 1.3~1.6)
    pair = defaultdict(lambda: {"with": [], "without": []})
    for r in runs:
        if r.get("ablate") not in ("", None, "@unique"):
            continue
        for u in r.get("units", []):
            if u.get("unique") or (r.get("ablate") == "@unique" and u.get("gid")):
                k = (r["map"], r["glv"], r.get("loadout") or "auto", r.get("skills") or "preset", u["side"], u["id"])
                pair[k]["without" if r.get("ablate") == "@unique" else "with"].append(u["score"])
    pw = [(mean(v["with"]), mean(v["without"]), k) for k, v in pair.items() if v["with"] and v["without"]]
    if pw:
        for side in ("player", "enemy"):
            xs = [(w, wo) for w, wo, k in pw if k[4] == side]
            if xs and sum(wo for _, wo in xs) > 0:
                ratio.append({"side": side, "glv": "제거비교", "loadout": "@unique", "unique_med": sum(w for w, _ in xs) / len(xs),
                              "generic_med": sum(wo for _, wo in xs) / len(xs), "ratio": round(sum(w for w, _ in xs) / sum(wo for _, wo in xs), 2), "n": len(xs)})
    B["unique_ratio"] = ratio
    B["uniques"] = sorted(({"id": k, "name": TR.get(k, {}).get("name", k), "n": len(v["score"]), "score": round(mean(v["score"]), 1),
                            "dealt": round(mean(v["dealt"])), "kills": round(mean(v["kills"]), 2), "alive": round(mean(v["alive"]), 2),
                            "side": "/".join(sorted(v["side"]))} for k, v in per_unique.items()), key=lambda x: -x["score"])

    # 4. 스킬 사용·기여 ([SKILLS] 합계)
    sk = defaultdict(lambda: defaultdict(float))
    for r in runs:
        if r.get("ablate"):
            continue
        stats = r.get("skillfx") or {}
        for sid, st in stats.items():
            for k, v in st.items():
                sk[sid][k] += float(v)
            sk[sid]["runs"] += 1
    B["skills"] = sorted(({"id": k, "name": SK.get(k, {}).get("name", k), "type": "고유" if SK.get(k, {}).get("owner") else "범용",
                           "runs": int(v["runs"]), "uses": int(v["uses"]), "uses_pb": round(v["uses"] / max(1, len(runs)), 2),
                           "dmg_per_use": round(v["dmg"] / max(1, v["uses"]), 1), "kills": int(v["kills"]), "status": int(v.get("status", 0)),
                           "heal": int(v.get("heal", 0))} for k, v in sk.items()), key=lambda x: -x["uses"])
    pr = defaultdict(lambda: [0, 0.0])
    for r in runs:
        if r.get("ablate"):
            continue
        for k, v in (r.get("procs") or {}).items():
            pr[k][0] += int(v.get("n", 0))
            pr[k][1] += float(v.get("dmg", 0))
    B["procs"] = sorted(({"id": k, "n": v[0], "n_pb": round(v[0] / max(1, len(runs)), 2), "dmg": round(v[1])} for k, v in pr.items()), key=lambda x: -x["n"])
    # 장착한 패시브·액티브: 아군 장착 스킬별 승률 — 같은 조건(맵·레벨·장비) 평균과의 차 (--skills random 판만)
    eq = defaultdict(list)
    sc = defaultdict(list)
    rnd = [r for r in runs if not r.get("ablate") and r.get("skills") == "random"]
    gmean = defaultdict(list)
    for r in rnd:
        gmean[key(r)].append(r["result"] == "win")
    for r in rnd:
        base_w = mean(gmean[key(r)])
        seen = set()
        for u in r.get("units", []):
            if u["side"] == "player":
                for s in u.get("skills", []):
                    sc[s].append(u["score"])
                    if s not in seen:
                        seen.add(s)
                        eq[s].append((r["result"] == "win") - base_w)
    rows = sorted(({"id": k, "name": SK.get(k, {}).get("name", k), "n": len(v), "win": round(mean(v), 3), "unit_score": round(mean(sc[k]), 1)}
                   for k, v in eq.items() if len(v) >= 3), key=lambda x: -x["win"])
    B["skill_win"] = rows
    if len(rows) >= 10:
        n10 = max(1, len(rows) // 10)
        B["skill_gap"] = round(mean([x["win"] for x in rows[:n10]]) - mean([x["win"] for x in rows[-n10:]]), 3)

    # 5. 장비: 장착 판 vs 아닌 판 (같은 장수)
    itm = defaultdict(lambda: {"with": [], "without": []})
    by_gid = defaultdict(list)
    for r in runs:
        if r.get("ablate"):
            continue
        for u in r.get("units", []):
            if u.get("gid") and u["side"] == "player":
                by_gid[(u["gid"], r["glv"])].append(u)
    for (gid, glv), us in by_gid.items():
        for i in {i for u in us for i in u.get("items", [])}:
            if "grade" in IT.get(i, {}):
                continue
            itm[i]["with"] += [u["score"] for u in us if i in u.get("items", [])]
            itm[i]["without"] += [u["score"] for u in us if i not in u.get("items", [])]
    B["items"] = sorted(({"id": k, "name": IT.get(k, {}).get("name", k), "n": len(v["with"]), "with": round(mean(v["with"]), 1),
                          "without": round(mean(v["without"]), 1) if v["without"] else None} for k, v in itm.items()), key=lambda x: -x["with"])

    # 6. 성장 곡선 + 명품 하나 ≈ 몇 레벨 (loadout 별 레벨→아군 점수·HP·공격·승률)
    curve = defaultdict(lambda: defaultdict(list))
    for t in table:
        if not t["ablate"]:
            curve[t["loadout"]][t["glv"]].append(t)
    B["growth"] = {lo: [{"glv": g, "win": round(mean([t["win"] for t in ts]), 3), "p_score": round(mean([t["p_score"] for t in ts]), 1),
                         "p_hp": round(mean([t["p_hp"] for t in ts])), "p_atk": round(mean([t["p_atk"] for t in ts]), 1)}
                        for g, ts in sorted(lv.items())] for lo, lv in curve.items()}
    B["level_equiv"] = level_equiv(B["growth"])
    return B


def level_equiv(G):
    """For each glv: the level at which loadout none reaches the same atk (and score) as loadout named/generic."""
    out = []
    none = G.get("none")
    if not none or len(none) < 2:
        return out
    def at(curve, val, key):
        for a, b in zip(curve, curve[1:]):
            if a[key] <= val <= b[key] and b[key] != a[key]:
                return a["glv"] + (val - a[key]) / (b[key] - a[key]) * (b["glv"] - a["glv"])
        if val > curve[-1][key] and len(curve) >= 2:       # 바깥: 마지막 기울기로
            a, b = curve[-2], curve[-1]
            if b[key] != a[key]:
                return b["glv"] + (val - b[key]) / (b[key] - a[key]) * (b["glv"] - a["glv"])
        return None
    for lo in ("generic", "named"):
        for p in G.get(lo, []):
            row = {"loadout": lo, "glv": p["glv"]}
            for k in ("p_atk", "p_hp", "p_score"):
                e = at(none, p[k], k)
                row[k] = None if e is None else round(e - p["glv"], 1)
            out.append(row)
    return out


def text(B):
    L = [f"밸런스 ({B['runs']}판)"]
    for r in B.get("unique_ratio", []):
        flag = "" if 1.3 <= r["ratio"] <= 1.6 else (" ↑강함" if r["ratio"] > 1.6 else " ↓약함")
        L.append(f"  고유/범용 {r['side']:6} Lv{r['glv']:<2} {r['loadout']:7} ×{r['ratio']} (중앙 {r['unique_med']:.0f}/{r['generic_med']:.0f}){flag}")
    for r in B.get("level_equiv", []):
        L.append(f"  장비 {r['loadout']:7} Lv{r['glv']:<2} ≈ 레벨 +{r['p_atk']} (공격) +{r['p_hp']} (HP) +{r['p_score']} (점수)")
    if "skill_gap" in B:
        L.append(f"  스킬 승률 상위10% − 하위10% = {B['skill_gap'] * 100:.0f}%p (목표 ≤15)")
    for a in B.get("ablation", [])[:12]:
        L.append(f"  제거 {a['id']:20} 승률 {a['dwin'] * 100:+.0f}%p 점수 {a['dscore']:+.0f} ({a['n']}판)")
    for s in B.get("skills", [])[:12]:
        L.append(f"  스킬 {s['name']:8} {s['type']} 사용 {s['uses']} (판당 {s['uses_pb']}) 회당 피해 {s['dmg_per_use']} 격파 {s['kills']}")
    return "\n".join(L)


def esc(x):
    import html
    return html.escape(str(x))


def render(B):
    if not B.get("runs"):
        return ""
    p = ['<h2>8. 성장 · 특성 · 스킬 · 장비 밸런스</h2><p class="note">batch.py --loadouts/--skills/--ablate/--glvs 판의 [LOADOUT]·[SKILLS]·[PROCS] '
         '(tools/sim/balance.py). 목표: 고유/범용 기여 ×1.3~1.6 · 명품 장비 ≈ 레벨 2~3 · 스킬 상위/하위 10% 승률 차 ≤15%p.</p>']
    p.append('<h3>조건별 결과</h3><div class="scroll"><table><thead><tr><th class="l">맵</th><th>Lv</th><th class="l">장비</th><th class="l">스킬</th>'
             '<th class="l">제거</th><th>판</th><th>승률</th><th>아군 점수</th><th>HP</th><th>공격</th><th>생존</th></tr></thead><tbody>')
    for t in B["table"]:
        p.append(f'<tr><td class="l">{esc(t["map"])}</td><td>{t["glv"]}</td><td class="l">{esc(t["loadout"])}</td><td class="l">{esc(t["skills"])}</td>'
                 f'<td class="l">{esc(t["ablate"] or "-")}</td><td>{t["n"]}</td><td>{t["win"] * 100:.0f}%</td><td>{t["p_score"]}</td><td>{t["p_hp"]}</td>'
                 f'<td>{t["p_atk"]}</td><td>{t["p_alive"] * 100:.0f}%</td></tr>')
    p.append('</tbody></table></div>')
    p.append('<h3>고유 / 범용 기여 배율</h3><table><thead><tr><th class="l">진영</th><th>Lv</th><th class="l">장비</th><th>고유 중앙</th><th>범용 중앙</th><th>배율</th></tr></thead><tbody>')
    for r in B["unique_ratio"]:
        c = "ok" if 1.3 <= r["ratio"] <= 1.6 else ("strong" if r["ratio"] > 1.6 else "weak")
        p.append(f'<tr><td class="l">{r["side"]}</td><td>{r["glv"]}</td><td class="l">{r["loadout"]}</td><td>{r["unique_med"]:.0f}</td><td>{r["generic_med"]:.0f}</td><td class="flag {c}">×{r["ratio"]}</td></tr>')
    p.append('</tbody></table>')
    p.append('<h3>장비 ≈ 레벨</h3><table><thead><tr><th class="l">장비</th><th>Lv</th><th>공격 기준</th><th>HP 기준</th><th>점수 기준</th></tr></thead><tbody>')
    for r in B["level_equiv"]:
        p.append(f'<tr><td class="l">{r["loadout"]}</td><td>{r["glv"]}</td><td>{r["p_atk"]}</td><td>{r["p_hp"]}</td><td>{r["p_score"]}</td></tr>')
    p.append('</tbody></table>')
    p.append('<h3>성장 곡선</h3><table><thead><tr><th class="l">장비</th><th>Lv</th><th>승률</th><th>점수</th><th>HP</th><th>공격</th></tr></thead><tbody>')
    for lo, cs in B["growth"].items():
        for c in cs:
            p.append(f'<tr><td class="l">{lo}</td><td>{c["glv"]}</td><td>{c["win"] * 100:.0f}%</td><td>{c["p_score"]}</td><td>{c["p_hp"]}</td><td>{c["p_atk"]}</td></tr>')
    p.append('</tbody></table>')
    p.append('<h3>제거 실험 (빼면 승률이 얼마나 변하나)</h3><table><thead><tr><th class="l">id</th><th>판</th><th>승률 변화</th><th>점수 변화</th></tr></thead><tbody>')
    for a in B["ablation"]:
        p.append(f'<tr><td class="l">{esc(a["id"])}</td><td>{a["n"]}</td><td>{a["dwin"] * 100:+.0f}%p</td><td>{a["dscore"]:+.0f}</td></tr>')
    p.append('</tbody></table>')
    p.append('<h3>액티브 스킬 사용</h3><div class="scroll"><table><thead><tr><th class="l">스킬</th><th class="l">종류</th><th>사용</th><th>판당</th><th>회당 피해</th><th>격파</th>'
             '<th>상태</th><th>회복</th></tr></thead><tbody>')
    for s in B["skills"]:
        p.append(f'<tr><td class="l">{esc(s["name"])} <span class="note">{s["id"]}</span></td><td class="l">{s["type"]}</td><td>{s["uses"]}</td><td>{s["uses_pb"]}</td>'
                 f'<td>{s["dmg_per_use"]}</td><td>{s["kills"]}</td><td>{s["status"]}</td><td>{s["heal"]}</td></tr>')
    p.append('</tbody></table></div><h3>패시브·고유 발동 · 상태</h3><div class="scroll"><table><thead><tr><th class="l">발동</th><th>횟수</th><th>판당</th><th>피해</th></tr></thead><tbody>')
    for s in B["procs"][:60]:
        p.append(f'<tr><td class="l">{esc(s["id"])}</td><td>{s["n"]}</td><td>{s["n_pb"]}</td><td>{s["dmg"]}</td></tr>')
    p.append('</tbody></table></div>')
    gap = B.get("skill_gap")
    p.append(f'<h3>장착 스킬별 승률 편차 (--skills random, 같은 조건 평균 대비){"" if gap is None else f" — 상위/하위 10% 차 {gap * 100:.0f}%p"}</h3><div class="scroll"><table><thead><tr><th class="l">스킬</th><th>판</th><th>승률 편차</th><th>장착 장수 점수</th></tr></thead><tbody>')
    for s in B["skill_win"]:
        p.append(f'<tr><td class="l">{esc(s["name"])}</td><td>{s["n"]}</td><td>{s["win"] * 100:+.0f}%p</td><td>{s["unit_score"]}</td></tr>')
    p.append('</tbody></table></div><h3>고유 특성 성과</h3><div class="scroll"><table><thead><tr><th class="l">고유</th><th class="l">진영</th><th>판</th><th>점수</th><th>준 피해</th><th>격파</th><th>생존</th></tr></thead><tbody>')
    for u in B["uniques"]:
        p.append(f'<tr><td class="l">{esc(u["name"])}</td><td class="l">{u["side"]}</td><td>{u["n"]}</td><td>{u["score"]}</td><td>{u["dealt"]}</td><td>{u["kills"]}</td><td>{u["alive"] * 100:.0f}%</td></tr>')
    p.append('</tbody></table></div><h3>명품 장비 (지닌 장수의 판당 점수)</h3><table><thead><tr><th class="l">장비</th><th>판</th><th>지녔을 때</th><th>없을 때</th></tr></thead><tbody>')
    for i in B["items"]:
        p.append(f'<tr><td class="l">{esc(i["name"])}</td><td>{i["n"]}</td><td>{i["with"]}</td><td>{"-" if i["without"] is None else i["without"]}</td></tr>')
    p.append('</tbody></table>')
    return "\n".join(p)


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    d = Path(sys.argv[1])
    B = balance(d)
    (d / "balance.json").write_text(json.dumps(B, ensure_ascii=False, indent=1), encoding="utf-8")
    print(text(B))


if __name__ == "__main__":
    main()
