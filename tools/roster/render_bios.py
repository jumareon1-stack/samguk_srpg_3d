"""Write docs/장수_열전.md from data/generals.json (exported from data/generals.db by generals_db.py export).
Usage: render_bios.py <project>"""
import json, sys
from pathlib import Path
from collections import Counter, defaultdict

root = Path(sys.argv[1])
roster = json.loads((root / "data/generals.json").read_text(encoding="utf-8"))
bio = {g["id"]: g for g in roster}
FAC = [("wei", "위"), ("shu", "촉"), ("wu", "오"), ("han", "한 황실"), ("dong", "동탁군"), ("lvbu", "여포군"), ("yuanshao", "원소군"),
       ("yuanshu", "원술군"), ("liubiao", "유표군"), ("liuzhang", "유장군"), ("xiliang", "서량"), ("zhanglu", "한중 장로"),
       ("gongsun", "공손찬군"), ("liaodong", "요동"), ("lords", "군웅"), ("yellow", "황건적"), ("nanman", "남만"), ("jin", "진"), ("hermit", "재야")]
ROLE = {"W": "무장", "C": "기병장", "A": "궁장", "N": "수군", "S": "책사", "P": "문관", "L": "군주", "F": "여성", "T": "도사·은자", "B": "남만 무장", "E": "환관"}
AGE = {"Y": "청년", "M": "중년", "O": "노년"}
missing = [g["name"] for g in roster if g["id"] not in bio]
merged = []
for g in roster:
    b = bio.get(g["id"], {})
    merged.append({**g, **{k: b.get(k) or "" for k in ("hanja", "zi", "years", "career", "traits", "legacy", "source")}})

by = defaultdict(list)
for g in merged:
    by[g["faction"]].append(g)
L = ["# 장수 열전 — %d명" % len(merged), "",
     "게임에 등장하는 장수 목록. 실존·연의 인물은 정사(진수 『삼국지』)와 연의(『삼국지연의』)를 구분해 적었고, "
     "**가상** 표시는 이 게임의 창작 장수다. 능력치(통솔·무력·지력·정치·매력, 1~100)는 실존 인물은 정사 중심·연의 보정으로 판단, "
     "가상 장수는 역할·나이로 생성(최대 88). 원본: `data/generals.db`(SQLite) → `generals_db.py export` → `data/generals.json`.", "",
     "| 세력 | 실존·연의 | 가상 | 합 |", "|---|---:|---:|---:|"]
for code, nm in FAC:
    lst = by.get(code, [])
    if lst:
        r = sum(1 for g in lst if not g["fictional"])
        L.append(f"| {nm} | {r} | {len(lst) - r} | {len(lst)} |")
c = Counter(g["fictional"] for g in merged)
L += [f"| **합계** | {c[False]} | {c[True]} | {len(merged)} |", ""]
for code, nm in FAC:
    lst = by.get(code, [])
    if not lst:
        continue
    L += [f"## {nm}", ""]
    for part, fic in (("실존·연의 인물", False), ("가상 장수", True)):
        sub = [g for g in lst if g["fictional"] == fic]
        if not sub:
            continue
        L += [f"### {nm} — {part} ({len(sub)})", ""]
        for g in sub:
            head = f"#### {g['name']}"
            meta = [x for x in (g["hanja"], ("자 " + g["zi"]) if g["zi"] else "", g["years"]) if x]
            if meta:
                head += " " + " · ".join(meta)
            L.append(head)
            L.append(f"*{ROLE.get(g['role'], g['role'])} · {AGE.get(g['age'], '')} · 출전: {g['source'] or ('가상' if fic else '?')}*  `{g['id']}`")
            if g.get("lead") is not None:
                L.append(f"\n통솔 **{g['lead']}** · 무력 **{g['war']}** · 지력 **{g['int']}** · 정치 **{g['pol']}** · 매력 **{g['cha']}**" + (f" — {g['note']}" if g.get("note") else ""))
            L.append("")
            if g["career"]:
                L.append(f"- **연혁** {g['career']}")
            if g["traits"]:
                L.append(f"- **특징** {g['traits']}")
            if g["legacy"]:
                L.append(f"- **{'평가·업적' if not fic else '평'}** {g['legacy']}")
            L.append("")
(root / "docs/장수_열전.md").write_text("\n".join(L), encoding="utf-8")
print("entries", len(merged), "with bio", len(bio), "missing", len(missing), missing[:10])
