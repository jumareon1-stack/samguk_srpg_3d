"""Build data/generals.json (1000 generals: name, id, faction, role, age, fictional) and the NovelAI job
list tools/nai/jobs_roster.json for the ones without a portrait yet.
Real figures come from roster_real.txt; the rest are original fictional officers (fictional: true),
named from common surnames + one-syllable given names, never colliding with a real name.
Prompts are built from role / age / faction colours plus seeded variety (build, beard, headgear, weapon...)."""
import json, random, sys
from pathlib import Path

ROOT = Path(sys.argv[1])
TOTAL = 1000
HERE = ROOT / "tools/roster"

# the 52 drawn earlier (ids kept)
EXISTING = {
 "조조": ("caocao","wei","L","M"), "관우": ("guanyu","shu","W","M"), "하후돈": ("xiahoudun","wei","W","M"), "하후연": ("xiahouyuan","wei","A","M"),
 "조인": ("caoren","wei","W","M"), "허저": ("xuchu","wei","W","M"), "전위": ("dianwei","wei","W","M"), "장료": ("zhangliao","wei","C","M"),
 "곽가": ("guojia","wei","S","Y"), "장각": ("zhangjiao","yellow","T","O"), "장보": ("zhangbao","yellow","T","M"), "장량": ("zhangliang","yellow","W","M"),
 "화웅": ("huaxiong","dong","W","M"), "이각": ("lijue","dong","W","M"), "곽사": ("guosi","dong","W","M"), "주유": ("zhouyu","wu","S","Y"),
 "제갈량": ("zhugeliang","shu","S","M"), "황개": ("huanggai","wu","W","O"), "태사자": ("taishici","wu","A","M"), "감녕": ("ganning","wu","N","M"),
 "노숙": ("lusu","wu","P","M"), "능통": ("lingtong","wu","W","Y"), "채모": ("caimao","liubiao","N","M"), "장윤": ("zhangyun","liubiao","N","M"),
 "유비": ("liubei","shu","L","M"), "장비": ("zhangfei","shu","W","M"), "조운": ("zhaoyun","shu","W","Y"), "마초": ("machao","xiliang","C","Y"),
 "황충": ("huangzhong","shu","A","O"), "위연": ("weiyan","shu","W","M"), "방통": ("pangtong","shu","S","M"), "강유": ("jiangwei","shu","W","Y"),
 "손견": ("sunjian","wu","L","M"), "손책": ("sunce","wu","L","Y"), "손권": ("sunquan","wu","L","Y"), "여몽": ("lvmeng","wu","W","M"),
 "육손": ("luxun","wu","S","Y"), "주태": ("zhoutai","wu","W","M"), "사마의": ("simayi","wei","S","M"), "서황": ("xuhuang","wei","W","M"),
 "장합": ("zhanghe","wei","W","M"), "순욱": ("xunyu","wei","P","M"), "여포": ("lvbu","lvbu","W","M"), "동탁": ("dongzhuo","dong","L","O"),
 "원소": ("yuanshao","yuanshao","L","M"), "원술": ("yuanshu","yuanshu","L","M"), "공손찬": ("gongsunzan","gongsun","C","M"),
 "안량": ("yanliang","yuanshao","W","M"), "문추": ("wenchou","yuanshao","W","M"), "맹획": ("menghuo","nanman","B","M"),
 "초선": ("diaochan","dong","F","Y"), "손상향": ("sunshangxiang","wu","F","Y"),
}

COLORS = {
 "wei": "dark blue and black", "shu": "green and white", "wu": "crimson red", "han": "purple and gold",
 "dong": "dark crimson and black with fur trim", "lvbu": "black and gold", "yuanshao": "gold and brown",
 "yuanshu": "yellow and gold", "liubiao": "teal and grey", "liuzhang": "ochre and brown", "xiliang": "white and silver with fur trim",
 "zhanglu": "white", "gongsun": "white and grey", "liaodong": "dark grey and fur", "lords": "earth brown and dark red",
 "nanman": "tribal", "yellow": "yellow", "jin": "dark purple", "hermit": "plain hemp",
}

def parse_real():
    out = []
    for line in (HERE / "roster_real.txt").read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        f = (line.split("|") + [""] * 5)[:5]
        out.append({"faction": f[0], "name": f[1], "role": f[2], "age": f[3], "trait": f[4].strip()})
    return out

SUR = list("왕이장유진양조황주오서손마호곽하고임정송사한당풍우동소원반두대종전추석위범방육공염설뇌문상모강단엽여경탁부요허나심장채양고우제갈")
SUR = [s for s in dict.fromkeys(SUR) if s not in "갈제"] + ["제갈", "사마", "하후", "공손", "구양", "황보"]
GIV = list("위용무웅호표강충의신효문덕량명수준광휘진승평안영순해운홍경태성원겸창언백숭연범환협립훈은보철건빈기정현규상헌관익협윤익흥석담륭개칙열찬")
GIV_F = list("화련옥란영희아설월향연소혜정완")

def fictional(n, taken, rng):
    facs = ["wei"] * 22 + ["shu"] * 16 + ["wu"] * 18 + ["yuanshao"] * 6 + ["dong"] * 5 + ["lords"] * 10 + ["liubiao"] * 4 + \
           ["liuzhang"] * 4 + ["xiliang"] * 4 + ["yellow"] * 6 + ["nanman"] * 3 + ["hermit"] * 2
    roles = ["W"] * 40 + ["C"] * 12 + ["A"] * 10 + ["S"] * 10 + ["P"] * 10 + ["N"] * 4 + ["F"] * 8 + ["T"] * 2
    out = []
    while len(out) < n:
        role = rng.choice(roles)
        fac = rng.choice(facs)
        if fac == "nanman" and role not in "F":
            role = "B"
        g = GIV_F if role == "F" else GIV
        name = rng.choice(SUR) + rng.choice(g) + (rng.choice(g) if rng.random() < 0.18 else "")
        if name in taken:
            continue
        taken.add(name)
        age = rng.choice("YMMMO") if role != "F" else rng.choice("YYM")
        out.append({"faction": fac, "name": name, "role": role, "age": age, "trait": "", "fictional": True})
    return out

BUILD = ["lean", "stout", "muscular", "tall", "broad-shouldered", "wiry"]
FACE = ["stern expression", "calm expression", "faint smile", "fierce glare", "thoughtful gaze", "cunning eyes", "proud look",
        "scar across the cheek", "weathered face", "bushy eyebrows", "sharp jawline", "round face"]
BEARD_Y = ["clean shaven", "thin mustache", "light stubble", "short goatee"]
BEARD_M = ["full black beard", "short beard", "goatee", "long thin mustache", "braided beard", "thick sideburns and beard", "neat mustache and goatee"]
BEARD_O = ["long white beard", "grey beard", "white goatee and mustache", "sparse grey beard"]
HEAD_W = ["iron helmet with red tassel", "bronze helmet", "plumed helmet", "cloth headband", "topknot with hairpin", "leather cap", "headscarf", "winged helmet", "loose hair tied back"]
WEAP = ["spear", "halberd", "broadsword", "twin swords", "battle axe", "iron mace", "glaive", "long saber", "trident", "straight sword", "war hammer", "ji dagger-axe"]
HAT_S = ["black scholar hat", "lunjin silk cap", "hair in a bun with jade pin", "official guan hat", "loose hair with ribbon"]
HOLD_S = ["feather fan", "bamboo scroll", "book", "folding fan", "brush", "map scroll"]
FEM = ["hair ornaments and flowers", "high hair bun with golden pins", "long flowing hair", "braided hair with ribbons"]

def prompt(g, rng):
    col = COLORS.get(g["faction"], "earth tones")
    age = {"Y": "young man in his twenties", "M": "middle-aged man", "O": "old man with wrinkles"}[g["age"]]
    beard = rng.choice({"Y": BEARD_Y, "M": BEARD_M, "O": BEARD_O}[g["age"]])
    face = rng.choice(FACE)
    r = g["role"]
    if r == "F":
        age = {"Y": "young woman", "M": "mature woman", "O": "elderly woman"}[g["age"]]
        if "warrior" in g["trait"]:
            p = f"{age}, woman warrior, {rng.choice(FEM)}, light {col} armor"
        else:
            p = f"{age}, elegant lady, {rng.choice(FEM)}, flowing {col if col != 'tribal' else 'colorful tribal'} silk dress"
        p += f", {rng.choice(['gentle eyes', 'confident smile', 'melancholy gaze', 'resolute look'])}"
    elif r in "WCAN":
        role = {"W": "warrior general", "C": "cavalry general", "A": "archer general", "N": "naval commander"}[r]
        weap = {"A": "longbow and quiver", "N": rng.choice(["straight sword", "spear", "hook blade"])}.get(r, rng.choice(WEAP))
        p = f"{rng.choice(BUILD)} {role}, {age}, {beard}, {face}, {rng.choice(HEAD_W)}, {col} lamellar armor, holding a {weap}"
        if r == "C":
            p += ", riding cape"
    elif r in "SP":
        role = "strategist" if r == "S" else "civil official"
        p = f"{role}, {age}, {beard}, {face}, {rng.choice(HAT_S)}, {col} scholar robe, holding a {rng.choice(HOLD_S)}"
    elif r == "L":
        p = f"warlord ruler, {age}, {beard}, {face}, crown cap, ornate {col} armor under a royal robe, sword"
    elif r == "T":
        p = f"taoist sage, {age}, {beard}, {face}, topknot, flowing robe, holding a {rng.choice(['wooden staff', 'horsetail whisk', 'paper talismans', 'gourd'])}"
    elif r == "B":
        p = f"tribal barbarian warrior of the southern jungle, {age}, {face}, wild hair, feathers, tribal tattoos, animal skins, holding a {rng.choice(['spear', 'club', 'curved blade', 'shield'])}"
    else:  # E eunuch
        p = f"court eunuch, {age}, beardless pale face, {face}, black eunuch hat, {col} court robe"
    if g["trait"]:
        p = g["trait"] + ", " + p
    return p

def main():
    real = parse_real()
    taken = set(EXISTING) | {g["name"] for g in real}
    rng = random.Random(1000)
    roster = []
    for name, (pid, fac, role, age) in EXISTING.items():
        roster.append({"id": pid, "name": name, "faction": fac, "role": role, "age": age, "fictional": False})
    for i, g in enumerate(real):
        g["id"] = "r%03d" % (i + 1)
        g["fictional"] = False
        roster.append(g)
    fic = fictional(TOTAL - len(roster), taken, rng)
    for i, g in enumerate(fic):
        g["id"] = "f%03d" % (i + 1)
        roster.append(g)
    style = json.loads((ROOT / "tools/nai/jobs_portraits.json").read_text(encoding="utf-8"))
    base = style["jobs"][0]["prompt"].split(", traditional chinese ink wash painting", 1)[1]
    st_m = "traditional chinese ink wash painting" + base
    st_f = st_m.replace("single man", "single woman")
    jobs = []
    for k, g in enumerate(roster):
        if g["name"] in EXISTING:
            continue
        prng = random.Random(g["id"])
        g["prompt"] = prompt(g, prng)
        jobs.append({"out": f"portraits/{g['id']}_0.png", "prompt": g["prompt"] + ", " + (st_f if g["role"] == "F" else st_m), "seed": 20000 + k})
    out = [{k: g[k] for k in ("id", "name", "faction", "role", "age", "fictional")} for g in roster]
    (ROOT / "data/generals.json").write_text(json.dumps(out, ensure_ascii=False, indent=0), encoding="utf-8")
    (ROOT / "tools/nai/jobs_roster.json").write_text(json.dumps({"common": style["common"], "jobs": jobs}, ensure_ascii=False, indent=1), encoding="utf-8")
    (HERE / "prompts.txt").write_text("\n".join(f"{g['id']}\t{g['name']}\t{g.get('prompt','')}" for g in roster), encoding="utf-8")
    print("roster", len(roster), "real", len(real) + len(EXISTING), "fictional", len(fic), "jobs", len(jobs))

main()
