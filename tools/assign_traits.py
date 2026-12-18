"""장수 특성·병과 적성·선호 병종을 정한다 → data/general_traits.json (1000명 + 맵 전용 extra).

입력: data/generals.json, data/troop_types.json, data/traits.json, tools/traits_hand.json(손으로 정한 값; 절대 덮어쓰지 않음).
손 입력이 없는 장수는 능력치·역할(role)·세력·시대·열전 키워드로 결정론적으로 정한다(난수 없음).
손 입력의 aptitude는 일부만 적어도 되고, 빠진 병과는 같은 계산으로 채운다.

    python tools/assign_traits.py            # 쓰고 검증
    python tools/assign_traits.py --check    # 검증만
"""
import json, os, re, sys, glob

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
P = lambda *a: os.path.join(ROOT, *a)
APT = ["infantry", "polearm", "archer", "crossbow", "cavalry", "horse_archer", "naval", "strategist"]
RANKS = "SABCD"
NEVER_AUTO = {"supply", "muniu", "emperor"}          # 비전투 병종은 손 입력으로만


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def era(years):
    """'155~220' -> (155, 220); 모르면 넓게."""
    a, _, b = (years or "").partition("~")
    na = re.findall(r"\d+", a)
    nb = re.findall(r"\d+", b)
    lo = int(na[0]) + 15 if na else None            # 출생 + 15 = 활동 시작
    hi = int(nb[0]) if nb else None
    if lo is None and hi is None:
        return 184, 280
    if lo is None:
        lo = hi - 40
    if hi is None:
        hi = lo + 45
    return lo, hi


def text(g):
    return " ".join(str(g.get(k, "")) for k in ("career", "traits", "legacy", "note"))


# keyword -> (aptitude bonuses, trait candidates with weight)
KEYWORDS = [
    (r"수군|수전|수로|누선|해전|강하|장강|배를", {"naval": 14}, {"susen": 3}),
    (r"기병|기마|돌격|철기|말을 달|騎", {"cavalry": 10, "horse_archer": 6}, {"dolgyeok": 2}),
    (r"궁술|활을|활솜씨|명궁|射|궁수", {"archer": 12, "horse_archer": 6}, {"gungsin": 2}),
    (r"쇠뇌|노병|연노|弩", {"crossbow": 14}, {"gangno": 2}),
    (r"매복|복병", {}, {"bokbyeong": 3}),
    (r"기습|급습|야습", {}, {"geupseup": 2, "yaseup": 1}),
    (r"밤에|야간|어둠", {}, {"yaseup": 2}),
    (r"수비|지켜|지키|방어|수성|농성", {"infantry": 4}, {"suseong": 2, "cheolbyeok": 1}),
    (r"둔전|개간|농사", {}, {"dunjeon": 3}),
    (r"군량|보급|수송|치중", {}, {"bogeup": 3}),
    (r"화공|불태|불을 질|불을 놓", {"strategist": 4}, {"hwagong": 3}),
    (r"수공|물을 끌|둑", {}, {"sugong": 3}),
    (r"산길|산악|험로|험한 길|잔도|산월", {}, {"sanak": 3}),
    (r"의술|의원|치료|병을 고", {}, {"myeongui": 4}),
    (r"천문|점성|점을|점술|별을|관상", {"strategist": 4}, {"cheonmun": 4}),
    (r"요술|도술|부적|주술|선술|방술", {"strategist": 4}, {"yosul": 4}),
    (r"외교|사신|설득|동맹", {}, {"oegyo": 3}),
    (r"호위|친위|경호", {"infantry": 4}, {"howi": 3}),
    (r"용맹|맹장|용력|장사", {"infantry": 4, "polearm": 4}, {"maengho": 2}),
    (r"선봉|앞장", {}, {"seonbong": 2}),
    (r"이간|유언비어|교란", {}, {"gyoran": 3}),
    (r"진법|진을 치|포진", {}, {"jinbeop": 3}),
    (r"군율|군기|엄격", {}, {"dokjeon": 3}),
    (r"오환|선비|흉노|강족|저족", {"horse_archer": 10, "cavalry": 6}, {"gisa": 2}),
    (r"남만|남중|만족|교지", {}, {"nambang": 3}),
    (r"인덕|덕망|백성이 따", {}, {"indeok": 2}),
    (r"명망|명문|명성", {}, {"myeongseong": 2}),
    (r"내정|치세|선정|행정|법령", {}, {"chise": 2}),
]
ROLE_APT = {"W": {"infantry": 8, "polearm": 8, "cavalry": 4}, "C": {"cavalry": 14, "horse_archer": 10},
            "A": {"archer": 14, "crossbow": 10, "horse_archer": 8}, "N": {"naval": 18}, "S": {"strategist": 14},
            "P": {"strategist": 6}, "T": {"strategist": 8}, "B": {"infantry": 10, "polearm": 6}, "L": {"infantry": 4, "cavalry": 4},
            "F": {"archer": 4}, "E": {"strategist": 2}}
FACTION_APT = {"wu": {"naval": 12}, "liubiao": {"naval": 8}, "xiliang": {"cavalry": 10, "horse_archer": 10},
               "dong": {"cavalry": 8, "horse_archer": 6}, "gongsun": {"horse_archer": 10, "cavalry": 6}, "liaodong": {"horse_archer": 6, "cavalry": 6},
               "nanman": {"infantry": 6, "cavalry": -15, "horse_archer": -15, "naval": -6}, "yellow": {"cavalry": -8, "horse_archer": -8},
               "shu": {"crossbow": 4}, "yuanshao": {"crossbow": 4, "polearm": 4}, "liuzhang": {"crossbow": 4}}


def apt_scores(g, kwapt):
    l, w, i = g["lead"], g["war"], g["int"]
    s = {"infantry": 0.6 * w + 0.4 * l, "polearm": 0.7 * w + 0.3 * l, "archer": 0.6 * l + 0.4 * w,
         "crossbow": 0.65 * l + 0.2 * w + 0.15 * i, "cavalry": 0.5 * w + 0.5 * l, "horse_archer": 0.45 * w + 0.45 * l - 6,
         "naval": 0.55 * l + 0.25 * w + 0.2 * i - 8, "strategist": 0.8 * i + 0.2 * l}
    for k in ("archer", "crossbow", "horse_archer", "naval"):     # 전문 기술: 역할·세력·키워드 보정이 없으면 낮게
        s[k] -= 6
    for d in (ROLE_APT.get(g["role"], {}), FACTION_APT.get(g["faction"], {}), kwapt):
        for k, v in d.items():
            s[k] += v
    return s


def rank(v):
    return "S" if v >= 95 else "A" if v >= 82 else "B" if v >= 68 else "C" if v >= 54 else "D"


def derive_aptitude(g, kwapt):
    s = apt_scores(g, kwapt)
    a = {k: rank(s[k]) for k in APT}
    return a, s


def kw_scan(g):
    t = text(g)
    apt, tc = {}, {}
    for pat, ab, tb in KEYWORDS:
        if re.search(pat, t):
            for k, v in ab.items():
                apt[k] = apt.get(k, 0) + v
            for k, v in tb.items():
                tc[k] = tc.get(k, 0) + v
    return apt, tc


TRAIT_GATE = {  # 키워드로 후보가 되어도 능력치가 모자라면 주지 않는다
    "maengho": lambda g: g["war"] >= 75, "gungsin": lambda g: g["war"] >= 72 and g["lead"] >= 65, "dolgyeok": lambda g: g["war"] >= 70,
    "susen": lambda g: g["lead"] >= 55, "hwagong": lambda g: g["int"] >= 70, "sugong": lambda g: g["int"] >= 70,
    "gyoran": lambda g: g["int"] >= 72, "jinbeop": lambda g: g["lead"] >= 65 and g["int"] >= 65, "howi": lambda g: g["war"] >= 65,
    "seonbong": lambda g: g["war"] >= 65, "dokjeon": lambda g: g["lead"] >= 60, "suseong": lambda g: g["lead"] >= 55,
    "cheolbyeok": lambda g: g["lead"] >= 70, "sanak": lambda g: g["lead"] >= 55, "gangno": lambda g: g["lead"] >= 65,
    "geupseup": lambda g: g["lead"] >= 60, "gisa": lambda g: g["war"] >= 60, "yaseup": lambda g: g["war"] >= 60, "bokbyeong": lambda g: g["lead"] >= 55 or g["int"] >= 65,
}


def derive_traits(g, tc, valid):
    c = dict(tc)
    l, w, i, p, ch = g["lead"], g["war"], g["int"], g["pol"], g["cha"]
    add = lambda k, v: c.__setitem__(k, c.get(k, 0) + v)
    if w >= 85: add("maengho", 2)
    if w >= 80 and g["role"] == "C": add("dolgyeok", 2)
    if w >= 78 and g["role"] == "A": add("gungsin", 2)
    if l >= 82: add("tongryeong", 2)
    if l >= 75 and w < 70: add("cheolbyeok", 1)
    if i >= 90: add("sinsan", 2)
    if 82 <= i < 90 and g["role"] in "ST": add("gwimo", 2)
    if i >= 80 and g["role"] in "SP": add("gangpa", 1)
    if p >= 85: add("chise", 2)
    if ch >= 85: add("myeongseong", 1)
    if ch >= 80 and p >= 70: add("indeok", 1)
    if g["role"] == "N": add("susen", 3)
    if g["faction"] == "nanman":
        add("nambang", 3)
        if w >= 68: add("manyong", 2)
    if g["faction"] == "yellow" and g["role"] == "T": add("yosul", 3)
    if g["faction"] == "hermit" and g["role"] == "T": add("cheonmun", 2)
    if g["faction"] in ("gongsun", "liaodong") and l >= 60: add("naehan", 1)
    if g["faction"] == "xiliang" and w >= 70: add("dolgyeok", 1)
    c = {k: v for k, v in c.items() if k in valid and TRAIT_GATE.get(k, lambda g: True)(g)}
    best = max(l, w, i, p, ch)
    n = 1 + (best >= 72) + (best >= 88 and len(c) >= 3)
    order = sorted(c, key=lambda k: (-c[k], k))[:n]
    if not order:   # 최소 하나: 가장 높은 능력치에 맞춘 무난한 특성
        stat = max(("lead", l), ("war", w), ("int", i), ("pol", p), ("cha", ch), key=lambda x: x[1])[0]
        order = [{"lead": "dokjeon", "war": "seonbong", "int": "gangpa", "pol": "chise", "cha": "indeok"}[stat]]
    return order


def pick_troop(g, a, s, kwtxt, troops):
    lo, hi = era(g["years"])
    fac = g["faction"]

    def ok(tid, need="B"):
        t = troops[tid]
        if tid in NEVER_AUTO or t["tier"] == 3:
            return False
        if t["factions"] and fac not in t["factions"]:
            return False
        e0, e1 = t["era"]
        if hi < e0 or lo > e1:
            return False
        for k, r in t["requires"].get("aptitude", {}).items():
            if RANKS.index(a[k]) > RANKS.index(r):
                return False
        return True

    if g["role"] in "SPTE" or (g["int"] >= max(g["war"], g["lead"]) + 5 and g["int"] >= 70):
        return "strategist"
    if fac == "nanman":
        return "heavy" if g["war"] >= 70 else "spear"
    if fac == "yellow" and g["war"] < 60:
        return "peasant"
    if max(g["lead"], g["war"]) < 50:
        return "spear"
    cls = max(["infantry", "polearm", "archer", "crossbow", "cavalry", "horse_archer", "naval"], key=lambda k: (s[k], -APT.index(k)))
    if cls == "naval":
        return "naval" if ok("naval") else "spear"
    if cls == "horse_archer":
        if re.search(r"오환|선비", kwtxt) and ok("wuhuan_cav"):
            return "wuhuan_cav"
        return "horse_bow"
    if cls == "cavalry":
        return "cavalry"
    if cls == "crossbow":
        return "crossbow"
    if cls == "archer":
        return "bow"
    if cls == "polearm":
        if ok("daji"):
            return "daji"
        return "halberd"
    # infantry family
    if re.search(r"단양|산월", kwtxt) and ok("danyang"):
        return "danyang"
    if re.search(r"청주|황건", kwtxt) and fac == "wei" and ok("qingzhou"):
        return "qingzhou"
    if g["lead"] >= 70 and g["war"] < g["lead"] - 8:
        return "heavy"
    return "spear"


def full_aptitude(g, override):
    kwapt, _ = kw_scan(g)
    a, s = derive_aptitude(g, kwapt)
    a.update(override or {})
    return a, s


def build():
    gens = load(P("data", "generals.json"))
    troops = {k: v for k, v in load(P("data", "troop_types.json")).items() if not k.startswith("_")}
    traits = {t["id"] for t in load(P("data", "traits.json"))["traits"]}
    H = load(P("tools", "traits_hand.json"))
    hand = {h["id"]: h for h in H["hand"]}
    out = []
    for g in gens:
        kwapt, tc = kw_scan(g)
        h = hand.get(g["id"])
        a, s = full_aptitude(g, h["aptitude"] if h else None)
        if h:
            e = {"id": g["id"], "name": g["name"], "traits": h["traits"], "aptitude": a, "troop": h["troop"], "basis": h["basis"], "note": h["note"]}
        else:
            tr = derive_traits(g, tc, traits)
            tp = pick_troop(g, a, s, text(g), troops)
            why = [f"역할 {g['role']}", f"통{g['lead']}·무{g['war']}·지{g['int']}"]
            hits = [k for k, v in tc.items() if v > 0][:3]
            if hits:
                why.append("열전 키워드→" + "/".join(hits))
            e = {"id": g["id"], "name": g["name"], "traits": tr, "aptitude": a, "troop": tp, "basis": "derived", "note": "자동: " + ", ".join(why)}
        out.append(e)
    for x in H.get("extra", []):
        g = {"lead": 60, "war": 65, "int": 50, "pol": 40, "cha": 45, "role": "W", "faction": x["faction"], "years": "", "career": x["note"]}
        a, _ = full_aptitude(g, x["aptitude"])
        out.append({"id": x["id"], "name": x["name"], "traits": x["traits"], "aptitude": a, "troop": x["troop"], "basis": x["basis"],
                    "note": x["note"], "roster": False})
    aliases = {}
    for k, v in H.get("map_aliases", {}).items():
        aliases.setdefault(v, []).append(k)
    for e in out:
        if e["id"] in aliases:
            e["map_ids"] = sorted(aliases[e["id"]])
    return out, gens, troops, traits, H


def validate(out, gens, troops, traits, H):
    errs = []
    ids = {e["id"] for e in out}
    for g in gens:
        if g["id"] not in ids:
            errs.append("장수 누락: " + g["id"])
    for h in H["hand"]:
        if h["id"] not in {g["id"] for g in gens}:
            errs.append("손 입력 id가 로스터에 없음: " + h["id"])
    for e in out:
        if not 1 <= len(e["traits"]) <= 3:
            errs.append(f"{e['id']}: 특성 개수 {len(e['traits'])}")
        for t in e["traits"]:
            if t not in traits:
                errs.append(f"{e['id']}: 없는 특성 {t}")
        if e["troop"] not in troops:
            errs.append(f"{e['id']}: 없는 병종 {e['troop']}")
        if set(e["aptitude"]) != set(APT) or any(v not in RANKS for v in e["aptitude"].values()):
            errs.append(f"{e['id']}: 적성 형식")
        if e["basis"] == "derived" and e["troop"] in NEVER_AUTO:
            errs.append(f"{e['id']}: 자동으로 비전투 병종")
    td = load(P("data", "troop_types.json"))
    for tid, t in troops.items():
        for a in t["abilities"]:
            if a not in td["_abilities"]:
                errs.append(f"병종 {tid}: 없는 능력 {a}")
        if t["class"] not in td["_classes"]:
            errs.append(f"병종 {tid}: 없는 병과 {t['class']}")
        for c in t["vs"]:
            if c not in td["_classes"]:
                errs.append(f"병종 {tid}: vs 병과 {c}")
        for gid in t["requires"].get("generals", []):
            if gid not in ids:
                errs.append(f"병종 {tid}: requires 장수 {gid} 없음")
    for t in load(P("data", "traits.json"))["traits"]:
        for gid in t["examples"]:
            if gid not in ids:
                errs.append(f"특성 {t['id']}: 예시 장수 {gid} 없음")
    # map units -> generals
    names = {}
    for g in gens:
        names.setdefault(g["name"], g["id"])
    for x in H.get("extra", []):
        names.setdefault(x["name"], x["id"])
    alias, nalias = H.get("map_aliases", {}), H.get("name_aliases", {})
    resolved, generic = 0, 0
    for f in sorted(glob.glob(P("data", "maps", "*.json"))):
        for u in load(f).get("units", []):
            uid, nm = u.get("id", ""), u.get("name", "")
            gid = uid if uid in ids else alias.get(uid) or nalias.get(nm) or names.get(nm)
            if gid and gid in ids:
                resolved += 1
            elif uid in ids or nm in names:
                errs.append(f"{os.path.basename(f)}: {uid}/{nm} 해석 실패")
            else:
                generic += 1          # 이름 없는 일반 부대(황건적·성루 궁수 등)
    return errs, resolved, generic


def main():
    out, gens, troops, traits, H = build()
    errs, resolved, generic = validate(out, gens, troops, traits, H)
    if "--check" not in sys.argv:
        with open(P("data", "general_traits.json"), "w", encoding="utf-8") as f:
            json.dump(out, f, ensure_ascii=False, indent=1)
    hand = sum(1 for e in out if e["basis"] != "derived")
    print(f"장수 {len(out)} (손 {hand}, 자동 {len(out) - hand}), 맵 유닛 장수 해석 {resolved}, 일반 부대 {generic}")
    for e in errs:
        print("  ERR", e)
    sys.exit(1 if errs else 0)


if __name__ == "__main__":
    main()
