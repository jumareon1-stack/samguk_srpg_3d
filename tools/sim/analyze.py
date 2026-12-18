"""배치 결과 분석: tools/sim/batch.py 의 출력 폴더(index.csv + logs/*.jsonl)를 읽어 한 장짜리 HTML 보고서(외부 라이브러리
없이 인라인 SVG/CSS)와 summary.json 을 만든다 (docs/시뮬레이션_로그.md).

    python tools/sim/analyze.py <dir> [--out report.html] [--min_n 3]

내용: 맵별 승률·턴(평균/중앙)·생존 (난이도·육성 프리셋별) · 목표 곡선(docs/유비전_시나리오.md 난이도 1~10 → 목표 승률)과의
차이 · 장수/병종/계책/보물별 준·받은 피해, 킬·데스·어시스트, MVP, 사용 횟수 → 너무 강함/쓸모없음 표시 · 맵별 전사 위치
히트맵 · AI 명령(매복·우회·수비·고수·총공격 …) 성과 · 패배 원인 분류 · 포획·와해 통계 · (8장) 성장·특성·스킬·장비 밸런스
(tools/sim/balance.py — batch.py --loadouts/--skills/--ablate/--glvs 판).
"""
import csv, html, json, math, re, statistics, sys
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import balance  # noqa: E402  (8장: 성장·특성·스킬·장비)

ROOT = Path(__file__).resolve().parents[2]
ORDER_KO = {"advance": "전진", "guard": "수비", "ambush": "매복", "flank": "우회", "reinforce": "지원", "pursue": "추격", "hold": "고수",
            "retreat": "후퇴", "siege": "공성", "delay": "지연", "block": "봉쇄", "army": "군단 태세", "fallback": "물러남", "bodyguard": "호위",
            "all_in": "총공격", "sally": "출격"}
TAC_KO = {}
SIDE_KO = {"player": "아군", "enemy": "적군"}


def load_names():
    try:
        for t in json.loads((ROOT / "data/tactics.json").read_text(encoding="utf-8")).get("tactics", []):
            TAC_KO[t["id"]] = t.get("name", t["id"])
    except (OSError, ValueError, KeyError, TypeError):
        pass
    items = {}
    try:
        for i in json.loads((ROOT / "data/items.json").read_text(encoding="utf-8"))["items"]:
            items[i["id"]] = i.get("name", i["id"])
    except (OSError, ValueError, KeyError):
        pass
    troops = {}
    try:
        d = json.loads((ROOT / "data/troop_types.json").read_text(encoding="utf-8"))
        for k, v in d.items():
            if not k.startswith("_") and isinstance(v, dict):
                troops[k] = v.get("name", k)
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return items, troops


def target_curve():
    """docs/유비전_시나리오.md 장 표: map -> {ch, title, diff, target, glv, tier}. 목표 승률 = 1 − (난이도−1)×0.05
    (자동 전투 AI 기준: 쉬운 장 ~100%, 어려운 장 50~60% — run_sims.py 의 안내와 같은 가정)."""
    p = ROOT / "docs/유비전_시나리오.md"
    out = {}
    try:
        txt = p.read_text(encoding="utf-8")
    except OSError:
        return out
    for m in re.finditer(r"^\|\s*(\d+)\s*\|\s*([^|]+)\|\s*\d+\s*\|\s*(\w+)\s*\|[^\n]*\|\s*(\d+)\s*\|\s*$", txt, re.M):
        ch, title, mp, d = int(m[1]), m[2].strip(), m[3].strip(), int(m[4])
        out[mp] = {"ch": ch, "title": title, "diff": d, "target": round(1 - (d - 1) * 0.05, 2)}
    lv = re.search(r"\|\s*예상 Lv\s*\|([^\n]+)", txt)
    tr = re.search(r"\|\s*예상 단계\s*\|([^\n]+)", txt)
    if lv and tr:
        lvs = [x.strip() for x in lv[1].split("|") if x.strip()]
        trs = [x.strip() for x in tr[1].split("|") if x.strip()]
        for v in out.values():
            i = v["ch"] - 1
            if i < len(lvs) and i < len(trs):
                v["glv"], v["tier"] = int(lvs[i]), int(trs[i])
    return out


def read_log(p):
    evs = []
    try:
        with open(p, encoding="utf-8") as f:
            for ln in f:
                ln = ln.strip()
                if ln:
                    try:
                        evs.append(json.loads(ln))
                    except ValueError:
                        pass
    except OSError:
        pass
    return evs


def classify(end):
    t = end.get("text", "") if end else ""
    if not end:
        return "기록 없음"
    if end["result"] == "win":
        if "버텨" in t or "버텼" in t:
            return "승리: 버티기"
        if "도달" in t or "탈출" in t or "건넜" in t:
            return "승리: 목적지 도달"
        return "승리: 적장 격파/섬멸"
    if "40턴" in t:
        return "패배: 시뮬레이션 40턴 초과"
    if "초과" in t or "시간" in t:
        return "패배: 턴 제한 초과"
    if "쓰러졌" in t or "전사" in t:
        return "패배: 지휘관 전사"
    if "돌파" in t:
        return "패배: 방어선 돌파"
    return "패배: 기타 (" + t[:30] + ")"


def mean(xs):
    xs = [x for x in xs if x is not None]
    return sum(xs) / len(xs) if xs else 0.0


def median(xs):
    xs = [x for x in xs if x is not None]
    return statistics.median(xs) if xs else 0.0


# ------------------------------------------------------------------ analysis

def analyze(d, min_n=3):
    items_ko, troops_ko = load_names()
    idx = []
    with (d / "index.csv").open(encoding="utf-8-sig", newline="") as f:
        idx = list(csv.DictReader(f))
    curve = target_curve()
    runs = []
    ent = {k: defaultdict(lambda: defaultdict(float)) for k in ("general", "troop", "tactic", "item")}
    heat = defaultdict(lambda: {"cols": 0, "rows": 0, "player": Counter(), "enemy": Counter(), "kill_from": Counter()})
    orders = defaultdict(lambda: Counter())
    order_dmg = defaultdict(lambda: [0.0, 0.0])
    reasons = defaultdict(Counter)
    caps = defaultdict(lambda: {"runs": 0, "captures": 0, "routs": 0, "fled": 0, "names": Counter(), "rout_units": Counter()})
    errors = []
    for r in idx:
        st = r.get("status", "")
        row = {"id": r["run_id"], "map": r["map"], "seed": r["seed"], "difficulty": r["difficulty"], "growth": r["growth"], "status": st,
               "mode": r.get("mode", "battle"), "chapter": r.get("chapter", "")}
        if st != "ok":
            errors.append({"id": r["run_id"], "status": st, "error": r.get("error", "")})
        evs = read_log(d / r["log"]) if r.get("log") else []
        hd = evs[0] if evs and evs[0].get("ev") == "header" else {}
        end = evs[-1] if evs and evs[-1].get("ev") == "end" else None
        row["result"] = end["result"] if end else (r.get("result") or "none")
        row["turns"] = end["turn"] if end else (int(r["turns"]) if r.get("turns") else None)
        row["p_alive"] = end["alive"]["player"] if end else None
        row["p_total"] = end["total"]["player"] if end else None
        row["e_alive"] = end["alive"]["enemy"] if end else None
        row["e_total"] = end["total"]["enemy"] if end else None
        row["reason"] = classify(end)
        row["duration"] = float(r.get("duration") or 0)
        row["mvp"] = (end or {}).get("score", {}).get("mvp", "")
        row["mvp_side"] = (end or {}).get("score", {}).get("mvp_side", "")
        runs.append(row)
        reasons[r["map"]][row["reason"]] += 1
        if not hd:
            continue
        # ---- units
        units = {}
        for u in hd.get("units", []):
            units[u["id"]] = u
        h = heat[r["map"]]
        h["cols"], h["rows"] = hd.get("cols", 0), hd.get("rows", 0)
        h["name"] = hd.get("map_name", r["map"])
        stats = defaultdict(lambda: defaultdict(float))     # unit id -> per-battle stats
        tac_casts = []
        group_of = {}                                       # (side, unit id) -> group id
        cur_order = {}                                      # (side, group) -> order
        plan_rows = {}                                      # (side, group, turn) -> [order, dealt, taken, lost]
        all_in_turns = set()
        for e in evs:
            k = e.get("ev")
            if k == "spawn":
                for u in e.get("units", []):
                    units[u["id"]] = u
            elif k == "hurt":
                amt = float(e.get("amt", 0))
                stats[e["u"]]["taken"] += amt
                by = e.get("by", "")
                if by and by in units and units[by]["side"] != units.get(e["u"], {}).get("side"):
                    stats[by]["dealt"] += amt
                    kind = e.get("kind", "")
                    if kind in ("tactic", "fire"):
                        stats[by]["tac_dmg"] += amt
                    if kind == "fire":                      # 화계·화룡 뒤에 남은 불이 태운 몫
                        ent["tactic"]["fire"]["burn"] += amt
                # AI 그룹 성과: 그 라운드의 명령에 피해를 붙인다
                for side in ("enemy", "player"):
                    gv = group_of.get((side, e["u"]))
                    if gv is not None:
                        key = (side, gv, e["t"])
                        if key in plan_rows:
                            plan_rows[key][2] += amt
                    gb = group_of.get((side, by))
                    if gb is not None:
                        key = (side, gb, e["t"])
                        if key in plan_rows:
                            plan_rows[key][1] += amt
            elif k == "death":
                stats[e["u"]]["deaths"] += 1
                by = e.get("by", "")
                if by:
                    stats[by]["kills"] += 1
                for a in e.get("assists", []):
                    stats[a]["assists"] += 1
                if e.get("cell"):
                    h[e["side"]][tuple(e["cell"])] += 1
                if e.get("kcell"):
                    h["kill_from"][tuple(e["kcell"])] += 1
                for side in ("enemy", "player"):
                    gv = group_of.get((side, e["u"]))
                    if gv is not None and (side, gv, e["t"]) in plan_rows:
                        plan_rows[(side, gv, e["t"])][3] += 1
            elif k in ("capture", "fled"):
                if e.get("cell"):
                    h[e.get("side", "enemy")][tuple(e["cell"])] += 1
            elif k == "attack":
                stats[e["a"]]["attacks"] += 1
                if e.get("crit"):
                    stats[e["a"]]["crits"] += 1
            elif k == "tactic":
                tac_casts.append(e)
                ent["tactic"][e["id"]]["casts"] += 1
                ent["tactic"][e["id"]]["casts_" + e.get("side", "")] += 1
                if e.get("by"):
                    stats[e["by"]]["casts"] += 1
            elif k == "tactic_end":
                t = ent["tactic"][e["id"]]
                dmg_f = sum(x["dmg"] for x in e.get("targets", []) if x.get("side") and x["side"] != units.get(e.get("by"), {}).get("side"))
                dmg_a = sum(x["dmg"] for x in e.get("targets", []) if x.get("side") and x["side"] == units.get(e.get("by"), {}).get("side"))
                t["dmg"] += dmg_f
                t["self_dmg"] += dmg_a
                t["hits"] += sum(1 for x in e.get("targets", []) if x.get("side") and x["side"] != units.get(e.get("by"), {}).get("side"))
                if dmg_f == 0:
                    t["whiffs"] += 1
                for z, n in (e.get("zones") or {}).items():
                    t["zone_" + z] += n
            elif k == "ai_plan":
                side = e.get("side", "enemy")
                if e.get("all_in"):
                    all_in_turns.add((side, e["t"]))
                for g in e.get("groups", []):
                    for uid in g.get("units", []):
                        group_of[(side, uid)] = g["id"]
                    o = g.get("order", "")
                    if not o:
                        continue
                    prev = cur_order.get((side, g["id"]))
                    why = g.get("why", "")
                    tag = o
                    if prev == "ambush" and o != "ambush":
                        tag = "ambush_sprung"
                    if e.get("all_in") and o == "advance":
                        tag = "all_in"
                    cur_order[(side, g["id"])] = o
                    plan_rows[(side, g["id"], e["t"])] = [tag, 0.0, 0.0, 0, why, g.get("alive", 0)]
        for (side, gid, t), (tag, dealt, taken, lost, why, alive) in plan_rows.items():
            if alive == 0 and tag != "ambush":
                continue
            c = orders[(side, tag)]
            c["n"] += 1
            order_dmg[(side, tag)][0] += dealt
            order_dmg[(side, tag)][1] += taken
            if dealt == 0 and taken == 0:
                c["idle"] += 1
            elif dealt > taken:
                c["win"] += 1
            else:
                c["loss"] += 1
            if lost:
                c["lost_units"] += lost
        mvp = row["mvp"]
        for uid, u in units.items():
            s = stats.get(uid, {})
            side = u["side"]
            gname = u.get("name", uid)
            keys = {"general": f"{gname}|{side}" if u.get("general") else None, "troop": f"{u.get('troop', '?')}|{side}"}
            for kind, key in keys.items():
                if not key:
                    continue
                E = ent[kind][key]
                E["n"] += 1
                for f in ("dealt", "taken", "kills", "deaths", "assists", "attacks", "crits", "casts", "tac_dmg"):
                    E[f] += s.get(f, 0.0)
                if gname == mvp and side == row["mvp_side"]:
                    E["mvp"] += 1
                if row["result"] == ("win" if side == "player" else "lose"):
                    E["side_won"] += 1
            for it in u.get("items", []) or []:
                E = ent["item"][f"{it}|{side}"]
                E["n"] += 1
                for f in ("dealt", "taken", "kills", "deaths", "assists"):
                    E[f] += s.get(f, 0.0)
                if gname == mvp:
                    E["mvp"] += 1
        c = caps[r["map"]]
        c["runs"] += 1
        if end:
            c["captures"] += len(end.get("captured", []))
            c["fled"] += len(end.get("fled", []))
            c["routs"] += end.get("routs", 0)
            for x in end.get("captured", []):
                c["names"][x.get("name", "?")] += 1
        for e in evs:
            if e.get("ev") == "rout":
                c["rout_units"][units.get(e["u"], {}).get("name", e["u"])] += 1

    # ---- per map / difficulty / growth
    groups = defaultdict(list)
    for r in runs:
        groups[(r["map"], r["difficulty"], r["growth"])].append(r)
    table = []
    for (m, df, g), rs in sorted(groups.items()):
        done = [r for r in rs if r["result"] in ("win", "lose")]
        wins = sum(r["result"] == "win" for r in done)
        tc = curve.get(m, {})
        wr = wins / len(done) if done else None
        row = {"map": m, "map_name": heat.get(m, {}).get("name", m) if m in heat else m, "difficulty": df, "growth": g, "n": len(rs),
               "done": len(done), "wins": wins, "win_rate": round(wr, 3) if wr is not None else None,
               "turns_avg": round(mean([r["turns"] for r in done]), 2), "turns_med": median([r["turns"] for r in done]),
               "turns_win_avg": round(mean([r["turns"] for r in done if r["result"] == "win"]), 2),
               "p_alive": round(mean([r["p_alive"] / r["p_total"] for r in done if r["p_total"]]), 3),
               "e_alive": round(mean([r["e_alive"] / r["e_total"] for r in done if r["e_total"]]), 3),
               "failed": len(rs) - len(done), "duration_avg": round(mean([r["duration"] for r in rs]), 1)}
        if tc:
            row.update(ch=tc["ch"], title=tc["title"], target_diff=tc["diff"], target=tc["target"], exp_glv=tc.get("glv"), exp_tier=tc.get("tier"))
            if wr is not None:
                row["deviation"] = round(wr - tc["target"], 3)
        table.append(row)

    # ---- entities + outliers
    def finish(kind):
        rows = []
        for key, E in ent[kind].items():
            name, side = key.split("|") if "|" in key else (key, "")
            n = max(E["n"], 1)
            if kind == "tactic":
                c = max(E["casts"], 1)
                rows.append({"key": key, "name": TAC_KO.get(key, key), "id": key, "side": "", "casts": int(E["casts"]),
                             "burn": int(E["burn"]), "eff_per_cast": round((E["dmg"] + E["burn"]) / c, 1),
                             "casts_player": int(E["casts_player"]), "casts_enemy": int(E["casts_enemy"]),
                             "dmg": int(E["dmg"]), "dmg_per_cast": round(E["dmg"] / c, 1), "hits_per_cast": round(E["hits"] / c, 2),
                             "whiff_rate": round(E["whiffs"] / c, 2), "self_dmg": int(E["self_dmg"]),
                             "zones": {k[5:]: int(v) for k, v in E.items() if k.startswith("zone_")}})
                continue
            disp = name
            if kind == "troop":
                disp = troops_ko.get(name, name)
            if kind == "item":
                disp = items_ko.get(name, name)
            rows.append({"key": key, "name": disp, "id": name, "side": side, "n": int(E["n"]), "dealt_pb": round(E["dealt"] / n, 1),
                         "taken_pb": round(E["taken"] / n, 1), "kills": int(E["kills"]), "deaths": int(E["deaths"]),
                         "assists": int(E["assists"]), "kpb": round(E["kills"] / n, 2), "death_rate": round(E["deaths"] / n, 2),
                         "mvp": int(E["mvp"]), "attacks": int(E["attacks"]), "casts": int(E["casts"]),
                         "crit_rate": round(E["crits"] / E["attacks"], 3) if E["attacks"] else 0.0})
        # 이상치: 같은 진영의 (표본 min_n 이상) 판당 준 피해 중앙값과 견준다
        if kind == "tactic":
            ok = [r for r in rows if r["casts"] >= min_n and r["id"] != "rally"]
            med = median([r["eff_per_cast"] for r in ok]) or 1
            for r in rows:
                r["flag"] = ""
                if r["id"] == "rally":                      # 고무: 피해가 아니라 아군 강화 — 판정 밖
                    continue
                if r["casts"] >= min_n:
                    if r["eff_per_cast"] >= 2 * med:
                        r["flag"] = "너무 강함?"
                    elif r["eff_per_cast"] <= 0.33 * med or (r["whiff_rate"] >= 0.6 and r["burn"] == 0):
                        r["flag"] = "쓸모없음?"
                elif r["casts"] == 0:
                    r["flag"] = "안 쓰임"
        else:
            for side in ("player", "enemy"):
                ok = [r for r in rows if r["side"] == side and r["n"] >= min_n]
                med = median([r["dealt_pb"] for r in ok]) or 1
                sd = statistics.pstdev([r["dealt_pb"] for r in ok]) if len(ok) > 1 else 0
                for r in rows:
                    if r["side"] != side:
                        continue
                    r["flag"] = ""
                    r["z"] = round((r["dealt_pb"] - mean([x["dealt_pb"] for x in ok])) / sd, 2) if sd and r["n"] >= min_n else None
                    if r["n"] < min_n:
                        continue
                    if r["dealt_pb"] >= 2 * med or (r["z"] is not None and r["z"] >= 2):
                        r["flag"] = "너무 강함?"
                    elif r["dealt_pb"] <= 0.33 * med and r["kills"] == 0 and r["casts"] == 0:
                        r["flag"] = "쓸모없음?"
        key = "casts" if kind == "tactic" else "dealt_pb"
        rows.sort(key=lambda x: -x[key])
        return rows

    ents = {k: finish(k) for k in ent}
    ai_rows = []
    for (side, tag), c in sorted(orders.items()):
        dec = c["win"] + c["loss"]
        ai_rows.append({"side": side, "order": tag, "name": ORDER_KO.get(tag, "매복 발동" if tag == "ambush_sprung" else tag), "group_turns": c["n"],
                        "win": c["win"], "loss": c["loss"], "idle": c["idle"], "success": round(c["win"] / dec, 3) if dec else None,
                        "dealt": int(order_dmg[(side, tag)][0]), "taken": int(order_dmg[(side, tag)][1]), "lost_units": c["lost_units"]})
    cap_rows = []
    for m, c in sorted(caps.items()):
        n = max(c["runs"], 1)
        cap_rows.append({"map": m, "runs": c["runs"], "captures_pb": round(c["captures"] / n, 2), "routs_pb": round(c["routs"] / n, 2),
                         "fled_pb": round(c["fled"] / n, 2), "captured": dict(c["names"].most_common(8)),
                         "routed": dict(c["rout_units"].most_common(8))})
    heat_out = {m: {"name": h.get("name", m), "cols": h["cols"], "rows": h["rows"],
                    "player": [[k[0], k[1], v] for k, v in h["player"].items()], "enemy": [[k[0], k[1], v] for k, v in h["enemy"].items()],
                    "kill_from": [[k[0], k[1], v] for k, v in h["kill_from"].items()]} for m, h in heat.items()}
    return {"dir": str(d), "runs": len(runs), "ok": sum(r["status"] == "ok" for r in runs), "errors": errors, "table": table,
            "curve": curve, "entities": ents, "ai": ai_rows, "reasons": {m: dict(c) for m, c in reasons.items()}, "capture": cap_rows,
            "heat": heat_out, "run_rows": runs}


# ------------------------------------------------------------------ HTML

CSS = """
:root{--bg:#f7f4ee;--card:#fff;--ink:#1d1a16;--ink2:#6b645a;--line:#e4ddd0;--grid:#eee8dc;--blue:#257de0;--orange:#f47230;
--good:#008a17;--bad:#c62f30;--warn:#b07800}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.55 "Malgun Gothic","Apple SD Gothic Neo",sans-serif}
main{max-width:1180px;margin:0 auto;padding:28px 22px 60px}h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:34px 0 10px;
padding-bottom:6px;border-bottom:2px solid var(--line)}h3{font-size:15px;margin:18px 0 6px}.sub{color:var(--ink2)}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:14px 16px;margin:10px 0}
.tiles{display:flex;gap:12px;flex-wrap:wrap}.tile{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:12px 16px;min-width:150px}
.tile b{display:block;font-size:26px}.tile span{color:var(--ink2);font-size:12px}
table{border-collapse:collapse;width:100%;font-size:13px}th,td{padding:5px 8px;border-bottom:1px solid var(--grid);text-align:right;white-space:nowrap}
th{color:var(--ink2);font-weight:600;background:#faf8f3;position:sticky;top:0}td:first-child,th:first-child,td.l,th.l{text-align:left}
tr:hover td{background:#fbf7ee}.flag{font-weight:700}.strong{color:var(--bad)}.weak{color:var(--warn)}.ok{color:var(--good)}
.scroll{max-height:430px;overflow:auto;border:1px solid var(--line);border-radius:8px}
.grid2{display:grid;grid-template-columns:repeat(auto-fill,minmax(340px,1fr));gap:12px}
.legend{display:flex;gap:14px;color:var(--ink2);font-size:12px;margin:4px 0}.sw{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:4px;vertical-align:-1px}
.note{color:var(--ink2);font-size:12px}details summary{cursor:pointer;color:var(--ink2)}
svg text{font-family:inherit}
"""


def esc(x):
    return html.escape(str(x))


def pct(x):
    return "-" if x is None else f"{x * 100:.0f}%"


def winrate_svg(table):
    rows = [r for r in table if r["win_rate"] is not None]
    if not rows:
        return ""
    W, rh, left = 760, 30, 250
    H = rh * len(rows) + 40
    sx = lambda v: left + v * (W - left - 60)
    out = [f'<svg viewBox="0 0 {W} {H}" width="100%" role="img" aria-label="맵별 승률과 목표">']
    for v in (0, .25, .5, .75, 1):
        x = sx(v)
        out.append(f'<line x1="{x}" y1="20" x2="{x}" y2="{H - 16}" stroke="#eee8dc"/><text x="{x}" y="14" font-size="11" fill="#6b645a" text-anchor="middle">{int(v * 100)}%</text>')
    for i, r in enumerate(rows):
        y = 24 + i * rh
        lab = f'{r.get("map_name", r["map"])} · {r["difficulty"]} · {r["growth"]}'
        out.append(f'<text x="{left - 8}" y="{y + 15}" font-size="12" text-anchor="end" fill="#1d1a16">{esc(lab[:34])}</text>')
        w = max(sx(r["win_rate"]) - left, 2)
        out.append(f'<rect x="{left}" y="{y + 4}" width="{w}" height="16" rx="4" fill="#257de0"><title>{esc(lab)}: 승률 {pct(r["win_rate"])} ({r["wins"]}/{r["done"]})</title></rect>')
        out.append(f'<text x="{left + w + 6}" y="{y + 16}" font-size="11" fill="#1d1a16">{pct(r["win_rate"])}</text>')
        if r.get("target") is not None:
            tx = sx(r["target"])
            out.append(f'<line x1="{tx}" y1="{y + 1}" x2="{tx}" y2="{y + 23}" stroke="#1d1a16" stroke-width="2"><title>목표 {pct(r["target"])} (난이도 {r["target_diff"]})</title></line>')
    out.append("</svg>")
    return "".join(out)


def heat_svg(h, kind, color):
    cols, rows = h["cols"], h["rows"]
    if not cols or not rows:
        return ""
    cs = max(8, min(22, int(330 / max(cols, rows))))
    W, H = cols * cs, rows * cs
    pts = h[kind]
    mx = max([p[2] for p in pts] or [1])
    out = [f'<svg viewBox="0 0 {W + 2} {H + 2}" width="{W + 2}" height="{H + 2}" role="img">',
           f'<rect x="1" y="1" width="{W}" height="{H}" fill="#faf8f3" stroke="#e4ddd0"/>']
    for x in range(0, cols, 5):
        out.append(f'<line x1="{1 + x * cs}" y1="1" x2="{1 + x * cs}" y2="{H + 1}" stroke="#eee8dc"/>')
    for y in range(0, rows, 5):
        out.append(f'<line x1="1" y1="{1 + y * cs}" x2="{W + 1}" y2="{1 + y * cs}" stroke="#eee8dc"/>')
    for x, y, v in pts:
        a = 0.25 + 0.75 * v / mx
        out.append(f'<rect x="{1 + x * cs + 1}" y="{1 + y * cs + 1}" width="{cs - 2}" height="{cs - 2}" rx="2" fill="{color}" fill-opacity="{a:.2f}">'
                   f'<title>({x},{y}) {v}회</title></rect>')
    out.append("</svg>")
    return "".join(out)


def ent_table(rows, kind, limit=60):
    if not rows:
        return '<div class="card note">기록 없음 (이 배치의 전투에서 쓰이지 않음)</div>'
    side_col = kind != "tactic"
    if kind == "tactic":
        hd = ["계책", "시전(아/적)", "판정", "시전당 피해(불 포함)", "시전당 직접 피해", "시전당 적중", "헛방 비율", "아군 오폭", "직접 피해", "불 피해(이후)", "지형 변화"]
        body = []
        for r in rows[:limit]:
            fl = r.get("flag", "")
            cls = "strong" if "강함" in fl else "weak" if fl else ""
            z = ", ".join(f"{k} {v:+d}" for k, v in r["zones"].items()) or "-"
            body.append(f'<tr><td class="l">{esc(r["name"])} <span class="note">{esc(r["id"])}</span></td><td>{r["casts"]} ({r["casts_player"]}/{r["casts_enemy"]})</td>'
                        f'<td class="flag {cls}">{esc(fl)}</td><td>{r["eff_per_cast"]}</td><td>{r["dmg_per_cast"]}</td><td>{r["hits_per_cast"]}</td><td>{pct(r["whiff_rate"])}</td>'
                        f'<td>{r["self_dmg"]}</td><td>{r["dmg"]}</td><td>{r["burn"]}</td><td class="l">{esc(z)}</td></tr>')
    else:
        hd = ["이름", "진영", "판정", "출전", "판당 준 피해", "판당 받은 피해", "킬", "데스", "어시", "판당 킬", "전사율", "MVP", "공격", "필살률", "계책"]
        body = []
        for r in rows[:limit]:
            fl = r.get("flag", "")
            cls = "strong" if "강함" in fl else "weak" if fl else ""
            body.append(f'<tr><td class="l">{esc(r["name"])}</td><td class="l">{SIDE_KO.get(r["side"], r["side"])}</td><td class="flag {cls}">{esc(fl)}</td>'
                        f'<td>{r["n"]}</td><td>{r["dealt_pb"]}</td><td>{r["taken_pb"]}</td><td>{r["kills"]}</td><td>{r["deaths"]}</td><td>{r["assists"]}</td>'
                        f'<td>{r["kpb"]}</td><td>{pct(r["death_rate"])}</td><td>{r["mvp"]}</td><td>{r["attacks"]}</td><td>{pct(r["crit_rate"])}</td><td>{r["casts"]}</td></tr>')
    return ('<div class="scroll"><table><thead><tr>' + "".join(f"<th{' class=l' if i < (2 if side_col else 1) else ''}>{h}</th>" for i, h in enumerate(hd))
            + "</tr></thead><tbody>" + "".join(body) + "</tbody></table></div>")


def render(S):
    T = S["table"]
    done = [r for r in S["run_rows"] if r["result"] in ("win", "lose")]
    wins = sum(r["result"] == "win" for r in done)
    p = [f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
         f'<title>전투 시뮬레이션 분석</title><style>{CSS}</style></head><body><main>',
         f'<h1>전투 시뮬레이션 분석 보고서</h1><div class="sub">{esc(S["dir"])} · 전투 {S["runs"]}판 (정상 {S["ok"]})</div>',
         '<div class="tiles">',
         f'<div class="tile"><span>전체 승률</span><b>{pct(wins / len(done) if done else None)}</b><span>{wins}/{len(done)} 판</span></div>',
         f'<div class="tile"><span>평균 턴</span><b>{mean([r["turns"] for r in done]):.1f}</b><span>중앙 {median([r["turns"] for r in done])}</span></div>',
         f'<div class="tile"><span>평균 소요</span><b>{mean([r["duration"] for r in S["run_rows"]]):.0f}s</b><span>판당 (헤드리스)</span></div>',
         f'<div class="tile"><span>실패·시간 초과</span><b>{len(S["errors"])}</b><span>index.csv status≠ok</span></div></div>']
    # 1. per map
    p.append('<h2>1. 맵별 결과 (난이도 · 육성 프리셋)</h2>')
    p.append('<div class="legend"><span><i class="sw" style="background:#257de0"></i>실제 승률</span><span><i class="sw" style="background:#1d1a16;width:3px"></i>목표 승률 (시나리오 난이도)</span></div>')
    p.append(f'<div class="card">{winrate_svg(T)}</div>')
    p.append('<div class="scroll"><table><thead><tr><th class="l">맵</th><th class="l">난이도</th><th class="l">육성</th><th>판</th><th>승률</th><th>목표</th><th>차이</th>'
             '<th>평균 턴</th><th>중앙 턴</th><th>승리 평균 턴</th><th>아군 생존</th><th>적 생존</th><th>예상 Lv/단계</th><th>실패</th></tr></thead><tbody>')
    for r in T:
        dev = r.get("deviation")
        dc = "" if dev is None else ("ok" if abs(dev) <= 0.15 else "strong" if dev < 0 else "weak")
        p.append(f'<tr><td class="l">{esc(r.get("map_name", r["map"]))}<br><span class="note">{esc(r["map"])}{" · " + str(r["ch"]) + "장" if r.get("ch") else ""}</span></td>'
                 f'<td class="l">{esc(r["difficulty"])}</td><td class="l">{esc(r["growth"])}</td><td>{r["done"]}/{r["n"]}</td><td>{pct(r["win_rate"])}</td>'
                 f'<td>{pct(r.get("target"))}</td><td class="flag {dc}">{"-" if dev is None else f"{dev * 100:+.0f}%p"}</td><td>{r["turns_avg"]}</td><td>{r["turns_med"]}</td>'
                 f'<td>{r["turns_win_avg"]}</td><td>{pct(r["p_alive"])}</td><td>{pct(r["e_alive"])}</td>'
                 f'<td>{("Lv%s/%s단계" % (r.get("exp_glv"), r.get("exp_tier"))) if r.get("exp_glv") else "-"}</td><td>{r["failed"]}</td></tr>')
    p.append('</tbody></table></div><p class="note">목표 승률 = 1 − (시나리오 난이도 − 1) × 5% (docs/유비전_시나리오.md 장 표의 1~10 난이도; 자동 전투 AI 기준 쉬운 장 ~100%, '
             '어려운 장 55%). 차이 ±15%p 안이면 초록, 목표보다 낮으면(너무 어려움) 빨강, 높으면(너무 쉬움) 주황.</p>')
    # 2. loss reasons
    p.append('<h2>2. 승패 원인</h2><div class="grid2">')
    for m, c in S["reasons"].items():
        tot = sum(c.values())
        bars = "".join(f'<div style="margin:3px 0"><div style="display:flex;justify-content:space-between"><span>{esc(k)}</span><span>{v} ({v * 100 // tot}%)</span></div>'
                       f'<div style="background:#eee8dc;border-radius:4px;height:8px"><div style="width:{v * 100 / tot:.0f}%;height:8px;border-radius:4px;'
                       f'background:{"#257de0" if k.startswith("승리") else "#f47230"}"></div></div></div>' for k, v in sorted(c.items(), key=lambda x: -x[1]))
        p.append(f'<div class="card"><h3>{esc(S["heat"].get(m, {}).get("name", m))}</h3>{bars}</div>')
    p.append('</div>')
    # 3. entities
    p.append('<h2>3. 장수 · 병종 · 계책 · 보물</h2><p class="note">판당 수치는 출전한 판 기준. 판정: 같은 진영 표본(출전 3판 이상) 판당 준 피해 중앙값의 2배 이상 '
             '또는 z≥2 → <b class="strong">너무 강함?</b>, 1/3 이하이면서 킬·계책 없음 → <b class="weak">쓸모없음?</b>. 계책은 시전당 피해 중앙값 기준 (헛방 60% 이상도 쓸모없음?).</p>')
    for kind, title in (("general", "장수"), ("troop", "병종"), ("tactic", "계책"), ("item", "보물 (지닌 장수의 성과)")):
        p.append(f'<h3>{title}</h3>' + ent_table(S["entities"][kind], kind))
    # 4. AI
    p.append('<h2>4. AI 명령 성과 (그룹 × 라운드)</h2><p class="note">각 라운드의 AI 계획(ai_plan)에서 그룹마다 받은 명령으로, 그 라운드(양 진영 차례)에 그룹 부대가 '
             '준 피해와 받은 피해를 견준다. 성공 = 준 피해 &gt; 받은 피해, 실패 = 받은 피해 ≥ 준 피해(교전 있음), 대기 = 교전 없음. '
             '"매복 발동"은 매복이 풀린 라운드, "총공격"은 all_in 라운드의 전진. 아군 자동 전투도 같은 플래너(EnemyAI side=player)라 함께 보인다.</p>')
    p.append('<div class="scroll"><table><thead><tr><th class="l">진영</th><th class="l">명령</th><th>그룹·라운드</th><th>성공</th><th>실패</th><th>대기</th><th>성공률</th>'
             '<th>준 피해</th><th>받은 피해</th><th>잃은 부대</th></tr></thead><tbody>')
    for r in sorted(S["ai"], key=lambda x: (x["side"], -x["group_turns"])):
        sc = r["success"]
        cls = "" if sc is None else ("ok" if sc >= 0.5 else "strong")
        p.append(f'<tr><td class="l">{SIDE_KO.get(r["side"], r["side"])}</td><td class="l">{esc(r["name"])}</td><td>{r["group_turns"]}</td><td>{r["win"]}</td>'
                 f'<td>{r["loss"]}</td><td>{r["idle"]}</td><td class="flag {cls}">{pct(sc)}</td><td>{r["dealt"]}</td><td>{r["taken"]}</td><td>{r["lost_units"]}</td></tr>')
    p.append('</tbody></table></div>')
    # 5. capture / rout
    p.append('<h2>5. 포획 · 와해</h2><div class="scroll"><table><thead><tr><th class="l">맵</th><th>판</th><th>판당 포획</th><th>판당 와해</th><th>판당 이탈</th>'
             '<th class="l">포획된 장수</th><th class="l">와해한 부대</th></tr></thead><tbody>')
    for r in S["capture"]:
        p.append(f'<tr><td class="l">{esc(S["heat"].get(r["map"], {}).get("name", r["map"]))}</td><td>{r["runs"]}</td><td>{r["captures_pb"]}</td><td>{r["routs_pb"]}</td>'
                 f'<td>{r["fled_pb"]}</td><td class="l">{esc(", ".join(f"{k}×{v}" for k, v in r["captured"].items()) or "-")}</td>'
                 f'<td class="l">{esc(", ".join(f"{k}×{v}" for k, v in r["routed"].items()) or "-")}</td></tr>')
    p.append('</tbody></table></div>')
    # 6. heatmaps
    p.append('<h2>6. 전사·포획 위치 히트맵</h2><div class="legend"><span><i class="sw" style="background:#257de0"></i>아군이 쓰러진 칸</span>'
             '<span><i class="sw" style="background:#f47230"></i>적군이 쓰러진·잡힌 칸</span><span><i class="sw" style="background:#6a4ce2"></i>막타를 친 자리</span>'
             '<span>진할수록 많음 · 칸에 마우스를 올리면 횟수</span></div>')
    for m, h in S["heat"].items():
        p.append(f'<div class="card"><h3>{esc(h["name"])} <span class="note">{h["cols"]}×{h["rows"]}</span></h3><div class="grid2">'
                 f'<div><div class="note">아군 전사 {sum(x[2] for x in h["player"])}</div>{heat_svg(h, "player", "#257de0")}</div>'
                 f'<div><div class="note">적군 전사·포획 {sum(x[2] for x in h["enemy"])}</div>{heat_svg(h, "enemy", "#f47230")}</div>'
                 f'<div><div class="note">막타 위치 {sum(x[2] for x in h["kill_from"])}</div>{heat_svg(h, "kill_from", "#6a4ce2")}</div></div></div>')
    # 7. runs
    p.append('<h2>7. 판 목록</h2><details><summary>모든 판 펼치기</summary><div class="scroll"><table><thead><tr><th class="l">판</th><th>결과</th><th>턴</th><th>아군</th><th>적</th>'
             '<th class="l">원인</th><th class="l">MVP</th><th>초</th><th class="l">상태</th></tr></thead><tbody>')
    for r in S["run_rows"]:
        p.append(f'<tr><td class="l">{esc(r["id"])}</td><td>{"승" if r["result"] == "win" else "패" if r["result"] == "lose" else "-"}</td><td>{r["turns"] or "-"}</td>'
                 f'<td>{r["p_alive"] if r["p_alive"] is not None else "-"}/{r["p_total"] or "-"}</td><td>{r["e_alive"] if r["e_alive"] is not None else "-"}/{r["e_total"] or "-"}</td>'
                 f'<td class="l">{esc(r["reason"])}</td><td class="l">{esc(r["mvp"])}</td><td>{r["duration"]:.0f}</td><td class="l">{esc(r["status"])}</td></tr>')
    p.append('</tbody></table></div></details>')
    if S["errors"]:
        p.append('<h3>실패·시간 초과</h3><ul>' + "".join(f'<li>{esc(e["id"])}: {esc(e["status"])} {esc(e["error"][:160])}</li>' for e in S["errors"]) + '</ul>')
    if S.get("balance", {}).get("runs"):
        p.append(balance.render(S["balance"]))           # 8. 성장·특성·스킬·장비 (tools/sim/balance.py)
    p.append('<p class="note">만든 도구: tools/sim/analyze.py · 로그 형식 docs/시뮬레이션_로그.md</p></main></body></html>')
    return "\n".join(p)


def main():
    a = sys.argv[1:]

    def opt(k, dflt=None):
        if k in a:
            i = a.index(k)
            v = a[i + 1]
            del a[i:i + 2]
            return v
        return dflt
    out = opt("--out")
    min_n = int(opt("--min_n", "3"))
    if not a:
        raise SystemExit(__doc__)
    d = Path(a[0]).resolve()
    S = analyze(d, min_n)
    S["balance"] = balance.balance(d)
    rep = Path(out) if out else d / "report.html"
    rep.write_text(render(S), encoding="utf-8")
    summ = {k: v for k, v in S.items() if k != "run_rows"}
    summ["runs_list"] = S["run_rows"]
    (d / "summary.json").write_text(json.dumps(summ, ensure_ascii=False, indent=1, default=str), encoding="utf-8")
    print(f"report: {rep}\nsummary: {d / 'summary.json'}")
    for r in S["table"]:
        print(f"  {r['map']:16} {r['difficulty']:7} {r['growth']:10} 승률 {pct(r['win_rate']):>4} (목표 {pct(r.get('target'))}) "
              f"턴 {r['turns_avg']} 아군생존 {pct(r['p_alive'])}")
    if S["balance"].get("runs"):
        print(balance.text(S["balance"]))


if __name__ == "__main__":
    main()
