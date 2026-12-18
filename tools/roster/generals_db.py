"""Generals database (SQLite) — the single source for the roster, biographies, portrait/icon data
and map appearances.  The game reads data/generals.json, which `export` writes from the DB
(Godot has no built-in SQLite).

  python generals_db.py <project> build [bio_chunk_dir]   # (re)create data/generals.db from the current files
  python generals_db.py <project> export                  # DB -> data/generals.json (+ bio fields)
  python generals_db.py <project> stats

Tables
  factions(code PK, name)
  generals(id PK, name UNIQUE, hanja, zi, years, faction→factions, role, age, fictional, source,
           career, traits, legacy)
  roles(code PK, name)
  portraits(general_id PK→generals, file, take, prompt, seed, face_cx, face_cy, face_side)
  appearances(map, unit_id, general_id→generals, side, tile_c, tile_r, troop, move, hp, atk, range, boss)
  stats(general_id PK→generals, lead 통솔, war 무력, int 지력, pol 정치, cha 매력 (1~100), note, basis)
     real figures: judged from 정사/연의 (stats_real_*.json, basis 'history');
     fictional: generated from role/age, capped at 88 (basis 'generated')
"""
import json, sqlite3, sys
from pathlib import Path

ROOT = Path(sys.argv[1])
DB = ROOT / "data/generals.db"
FACTIONS = {"wei": "위", "shu": "촉", "wu": "오", "han": "한 황실", "dong": "동탁군", "lvbu": "여포군", "yuanshao": "원소군",
    "yuanshu": "원술군", "liubiao": "유표군", "liuzhang": "유장군", "xiliang": "서량", "zhanglu": "한중 장로", "gongsun": "공손찬군",
    "liaodong": "요동", "lords": "군웅", "nanman": "남만", "yellow": "황건적", "jin": "진", "hermit": "재야"}
ROLES = {"W": "무장", "C": "기병장", "A": "궁장", "N": "수군", "S": "책사", "P": "문관", "L": "군주", "F": "여성", "T": "도사·은자", "B": "남만 무장", "E": "환관"}
SCHEMA = """
CREATE TABLE factions(code TEXT PRIMARY KEY, name TEXT NOT NULL);
CREATE TABLE roles(code TEXT PRIMARY KEY, name TEXT NOT NULL);
CREATE TABLE generals(
  id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE, hanja TEXT, zi TEXT, years TEXT,
  faction TEXT NOT NULL REFERENCES factions(code), role TEXT NOT NULL REFERENCES roles(code),
  age TEXT CHECK(age IN ('Y','M','O')), fictional INTEGER NOT NULL DEFAULT 0, source TEXT,
  career TEXT, traits TEXT, legacy TEXT);
CREATE TABLE portraits(
  general_id TEXT PRIMARY KEY REFERENCES generals(id), file TEXT, take INTEGER, prompt TEXT, seed INTEGER,
  face_cx REAL, face_cy REAL, face_side REAL);
CREATE TABLE appearances(
  map TEXT NOT NULL, unit_id TEXT NOT NULL, general_id TEXT NOT NULL REFERENCES generals(id), side TEXT,
  tile_c INTEGER, tile_r INTEGER, troop TEXT, move INTEGER, hp INTEGER, atk INTEGER, range INTEGER, boss INTEGER,
  PRIMARY KEY(map, unit_id));
CREATE TABLE stats(
  general_id TEXT PRIMARY KEY REFERENCES generals(id),
  lead INTEGER CHECK(lead BETWEEN 1 AND 100), war INTEGER CHECK(war BETWEEN 1 AND 100), int INTEGER CHECK(int BETWEEN 1 AND 100),
  pol INTEGER CHECK(pol BETWEEN 1 AND 100), cha INTEGER CHECK(cha BETWEEN 1 AND 100), note TEXT, basis TEXT);
CREATE INDEX generals_faction ON generals(faction);
CREATE INDEX appearances_general ON appearances(general_id);
"""

def build(bio_dir=None):
    if DB.exists():
        DB.unlink()
    con = sqlite3.connect(DB)
    con.executescript(SCHEMA)
    con.executemany("INSERT INTO factions VALUES(?,?)", FACTIONS.items())
    con.executemany("INSERT INTO roles VALUES(?,?)", ROLES.items())
    roster = json.loads((ROOT / "data/generals.json").read_text(encoding="utf-8"))
    bio = {}
    bp = ROOT / "data/generals_bio.json"
    if bp.exists():
        bio = {e["id"]: e for e in json.loads(bp.read_text(encoding="utf-8"))}
    if bio_dir:
        for f in sorted(Path(bio_dir).glob("out_*.json")):
            for e in json.loads(f.read_text(encoding="utf-8")):
                bio[e["id"]] = e
    for g in roster:
        b = bio.get(g["id"], {})
        con.execute("INSERT INTO generals VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)", (g["id"], g["name"], b.get("hanja") or g.get("hanja", ""),
            b.get("zi") or g.get("zi", ""), b.get("years") or g.get("years", ""), g["faction"], g["role"], g["age"], int(bool(g["fictional"])),
            b.get("source") or g.get("source", ""), b.get("career") or g.get("career", ""), b.get("traits") or g.get("traits", ""),
            b.get("legacy") or g.get("legacy", "")))
    # portraits: prompts/seeds from the job files, chosen take = the file in assets, face crop from faces.json
    jobs = {}
    for jf in ("jobs_portraits.json", "jobs_portraits2.json", "jobs_roster.json"):
        p = ROOT / "tools/nai" / jf
        if p.exists():
            for j in json.loads(p.read_text(encoding="utf-8"))["jobs"]:
                stem = Path(j["out"]).stem
                jobs[stem] = j
    faces = json.loads((ROOT / "tools/fx/faces.json").read_text(encoding="utf-8"))
    takes = json.loads((ROOT / "tools/roster/takes.json").read_text(encoding="utf-8")) if (ROOT / "tools/roster/takes.json").exists() else {}
    for g in roster:
        pid = g["id"]
        take = int(takes.get(pid, 0))
        j = jobs.get(f"{pid}_{take}", {})
        f = faces.get(pid, [None, None, None])
        has = (ROOT / f"assets/portraits/{pid}.png").exists()
        con.execute("INSERT INTO portraits VALUES(?,?,?,?,?,?,?,?)", (pid, f"assets/portraits/{pid}.png" if has else None, take,
                    j.get("prompt"), j.get("seed"), f[0], f[1], f[2]))
    # appearances from the maps
    ids = {g["name"]: g["id"] for g in roster}
    for mp in sorted((ROOT / "data/maps").glob("*.json")):
        d = json.loads(mp.read_text(encoding="utf-8"))
        for u in d.get("units", []):
            nm = u["name"].split("(")[0].strip()
            gid = ids.get(nm) or ids.get(nm.split(" ")[-1])
            if not gid:
                continue
            con.execute("INSERT OR REPLACE INTO appearances VALUES(?,?,?,?,?,?,?,?,?,?,?,?)", (mp.stem, u["id"], gid, u["side"], u["tile"][0], u["tile"][1],
                        u.get("troop"), u.get("move"), u.get("hp"), u.get("atk"), u.get("range", 1), int(bool(u.get("boss")))))
    # stats
    judged = {}
    if bio_dir:
        for f in sorted(Path(bio_dir).glob("stats_real_*.json")):
            for e in json.loads(f.read_text(encoding="utf-8")):
                judged[e["id"]] = e
    sp = ROOT / "data/generals_stats.json"           # keep earlier judgments when rebuilding without the chunks
    if sp.exists() and not judged:
        judged = {e["id"]: e for e in json.loads(sp.read_text(encoding="utf-8")) if e.get("basis") == "history"}
    for g in roster:
        e = judged.get(g["id"])
        if e:
            row = [int(max(1, min(100, e[k]))) for k in ("lead", "war", "int", "pol", "cha")] + [e.get("note", ""), "history"]
        elif g["fictional"]:
            row = gen_stats(g) + ["", "generated"]
        else:
            continue
        con.execute("INSERT INTO stats VALUES(?,?,?,?,?,?,?,?)", [g["id"]] + row)
    con.commit()
    con.close()
    stats()


PROFILE = {  # lead, war, int, pol, cha
    "W": (55, 70, 35, 25, 45), "C": (62, 68, 40, 28, 48), "A": (58, 64, 45, 30, 45), "N": (60, 58, 48, 35, 45),
    "S": (50, 25, 72, 55, 48), "P": (30, 18, 62, 70, 52), "F": (35, 30, 55, 45, 70), "T": (25, 25, 70, 30, 60),
    "B": (50, 72, 25, 15, 40), "L": (65, 50, 55, 60, 65), "E": (15, 10, 55, 50, 30),
}


def gen_stats(g):
    import random
    rng = random.Random("stats:" + g["id"])
    base = list(PROFILE.get(g["role"], PROFILE["W"]))
    if g["age"] == "O":
        base = [base[0] + 3, base[1] - 8, base[2] + 5, base[3] + 5, base[4] + 2]
    elif g["age"] == "Y":
        base = [base[0] - 4, base[1] + 3, base[2] - 3, base[3] - 4, base[4]]
    talent = rng.gauss(0, 6)                      # some officers are simply better all round
    return [int(max(5, min(88, round(b + talent + rng.gauss(0, 10))))) for b in base]


def export():
    con = sqlite3.connect(DB)
    con.row_factory = sqlite3.Row
    rows = [dict(r) for r in con.execute("""SELECT g.id,g.name,g.hanja,g.zi,g.years,g.faction,g.role,g.age,g.fictional,g.source,g.career,g.traits,g.legacy,
        s.lead,s.war,s.int,s.pol,s.cha,s.note,s.basis FROM generals g LEFT JOIN stats s ON s.general_id=g.id ORDER BY g.rowid""")]
    (ROOT / "data/generals_stats.json").write_text(json.dumps([{k: r[k] for k in ("id", "name", "lead", "war", "int", "pol", "cha", "note", "basis")} for r in rows if r["lead"] is not None],
        ensure_ascii=False, indent=0), encoding="utf-8")
    for r in rows:
        r["fictional"] = bool(r["fictional"])
    (ROOT / "data/generals.json").write_text(json.dumps(rows, ensure_ascii=False, indent=0), encoding="utf-8")
    print("exported", len(rows))


def stats():
    con = sqlite3.connect(DB)
    q = lambda s: con.execute(s).fetchall()
    print("generals", q("SELECT count(*), sum(fictional) FROM generals")[0], "with bio", q("SELECT count(*) FROM generals WHERE career<>''")[0][0],
          "portraits", q("SELECT count(*) FROM portraits WHERE file IS NOT NULL")[0][0], "faces", q("SELECT count(*) FROM portraits WHERE face_cx IS NOT NULL")[0][0],
          "appearances", q("SELECT count(*) FROM appearances")[0][0], "stats", q("SELECT basis, count(*) FROM stats GROUP BY basis"))
    for row in q("SELECT f.name, count(*), sum(g.fictional) FROM generals g JOIN factions f ON f.code=g.faction GROUP BY g.faction ORDER BY count(*) DESC"):
        print("  ", row)


cmd = sys.argv[2]
if cmd == "build":
    build(sys.argv[3] if len(sys.argv) > 3 else None)
elif cmd == "export":
    export()
else:
    stats()
