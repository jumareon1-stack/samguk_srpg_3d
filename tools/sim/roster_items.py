"""명부 장비 (Python 쪽 시뮬 도구용, scripts/growth.gd 와 같은 규칙): 장수마다 equip{weapon, armor, accessory} 한 칸씩.
예전 명부(items 목록)도 읽는다. 이름 있는 명품(grade 없음)은 하나뿐, 범용 장비(grade 있음)는 여럿일 수 있다."""

SLOTS = ("weapon", "armor", "accessory")


def slot_of(items, iid):
    e = items.get(iid, {})
    return e.get("slot") or {"weapon": "weapon", "armor": "armor"}.get(e.get("kind", ""), "accessory")


def items_of(r):
    if isinstance(r.get("equip"), dict):
        return [i for i in r["equip"].values() if i]
    return list(r.get("items", []))


def held(roster, store):
    return {i for r in roster.values() for i in items_of(r)} | set(store)


def new_entry(items, gid, lv, taken, reserved, exp_for_level):
    """Join: the general's own named treasures (best rarity per slot), extras to the returned spill list."""
    rank = {"common": 0, "rare": 1, "epic": 2, "legendary": 3}
    own = [i for i, e in items.items() if e.get("owner") == gid and i not in taken and i not in reserved]
    own.sort(key=lambda i: -rank.get(items[i].get("rarity", "common"), 0))
    eq, spill = {s: "" for s in SLOTS}, []
    for i in own:
        s = slot_of(items, i)
        if not eq[s]:
            eq[s] = i
        else:
            spill.append(i)
    return {"tier": 1, "exp": 0, "total": exp_for_level(lv), "glv": lv, "equip": eq, "mastery": {},
            "skills_learned": [], "skills_equipped": []}, spill


def give(roster, store, items, iid, to):
    """Reward: into `to`'s slot (old one to the store) or the store."""
    r = roster.get(to)
    if r is None:
        store.append(iid)
        return
    if not isinstance(r.get("equip"), dict):
        r.setdefault("items", []).append(iid)
        return
    s = slot_of(items, iid)
    if r["equip"].get(s):
        store.append(r["equip"][s])
    r["equip"][s] = iid
