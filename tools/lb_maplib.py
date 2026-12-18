# -*- coding: utf-8 -*-
"""Shared helpers for the 유비전 battle-map generators (gen_luocheng / gen_xuchang_siege / gen_ye_final /
gen_jianye_final): a terrain+height grid, structure placement with footprints from data/structure_kinds.json,
city wall rings with gates / towers / stairs, unit records and sanity checks (units on passable cells, every
unit can walk to the objective with closed gates counted as breakable).

Unit stats: battle_unit.gd setup() reads data["hp"], ["atk"], ["move"] directly, so a map unit must carry them.
`unit()` fills them the way TroopRules.apply_unit would (general's 통솔/무력/지력 + troop base stats + aptitude,
move traits) so the numbers match the roster; level and treasures are still applied by the runtime on top.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
KINDS = json.load(open(os.path.join(ROOT, "data", "structure_kinds.json"), encoding="utf-8"))
TERR = json.load(open(os.path.join(ROOT, "data", "terrain_types.json"), encoding="utf-8"))
TROOPS = json.load(open(os.path.join(ROOT, "data", "troop_types.json"), encoding="utf-8"))
GENS = {g["name"]: g for g in json.load(open(os.path.join(ROOT, "data", "generals.json"), encoding="utf-8"))}
GTR = {g["id"]: g for g in json.load(open(os.path.join(ROOT, "data", "general_traits.json"), encoding="utf-8"))}
CLIMB = 0.65
APT = {"S": 1.15, "A": 1.05, "B": 1.0, "C": 0.9, "D": 0.8}
APT_KEY = {"heavy": "infantry", "militia": "infantry", "beast": "cavalry"}
RANGED = ("archer", "crossbow", "horse_archer")
DIRS = ((1, 0), (-1, 0), (0, 1), (0, -1))
EXIT = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}


def kind(k):
    return KINDS[k]


def stats_for(name, troop):
    """hp / atk / move as TroopRules.apply_unit computes them at level 1 (no treasures)."""
    T = TROOPS[troop]
    S = T["stats"]
    cls = T.get("class", "infantry")
    g = GENS.get(name.split("(")[0].strip())
    L, W, I = (g["lead"], g["war"], g["int"]) if g else (50, 50, 50)
    stat = 0.6 + W / 250.0 + L / 500.0
    if cls in RANGED:
        stat = 0.6 + L / 250.0 + W / 500.0
    elif cls == "strategist":
        stat = 0.6 + I / 250.0 + L / 500.0
    elif cls in ("support", "vip"):
        stat = 0.6 + L / 500.0
    apt = "B"
    traits = []
    if g:
        gt = GTR.get(g["id"], {})
        apt = gt.get("aptitude", {}).get(APT_KEY.get(cls, cls), "B")
        traits = gt.get("traits", [])
    hp = int(round(S["hp"] * ((1.0 + L / 100.0) if g else 1.0)))
    atk = int(round(3.0 * S["atk"] * stat * APT.get(apt, 1.0)))
    move = S["move"] + ("sinsok" in traits) + ("susen" in traits and cls == "naval") + \
        ("baekma" in traits and cls in ("cavalry", "horse_archer"))
    return hp, atk, move


class Map:
    def __init__(self, C, R, base="grass", h=0.0):
        self.C, self.R = C, R
        self.T = [[base] * C for _ in range(R)]
        self.H = [[h] * C for _ in range(R)]
        self.S = []
        self.occ = {}
        self.units = []
        self.taken = set()

    # ------------------------------------------------------------ terrain
    def inb(self, c, r):
        return 0 <= c < self.C and 0 <= r < self.R

    def set(self, c, r, t, h=None):
        if self.inb(c, r):
            self.T[r][c] = t
            if h is not None:
                self.H[r][c] = h

    def fill(self, c0, r0, c1, r1, t, h=None):
        for r in range(max(r0, 0), min(r1, self.R - 1) + 1):
            for c in range(max(c0, 0), min(c1, self.C - 1) + 1):
                self.set(c, r, t, h)

    # ------------------------------------------------------------ structures
    def fp(self, k, rot=0):
        w, h = KINDS[k].get("size", [1, 1])
        return (h, w) if int(round(rot / 90)) % 2 else (w, h)

    def can_add(self, k, c, r, rot=0):
        w, h = self.fp(k, rot)
        return all(self.inb(c + i, r + j) and (c + i, r + j) not in self.occ for i in range(w) for j in range(h))

    def add(self, k, c, r, strict=True, **kw):
        rot = kw.get("rot", 0)
        if not self.can_add(k, c, r, rot):
            if strict:
                raise SystemExit("cannot place %s at %d,%d (occupied by %s)" % (k, c, r, self.occ.get((c, r))))
            return False
        w, h = self.fp(k, rot)
        for i in range(w):
            for j in range(h):
                self.occ[(c + i, r + j)] = k
        d = {"kind": k, "cell": [c, r]}
        d.update(kw)
        self.S.append(d)
        return True

    def try_add(self, k, c, r, **kw):
        return self.add(k, c, r, strict=False, **kw)

    def ring(self, c0, r0, c1, r1, special=None):
        """Wall rectangle. special: {(c, r): (kind, kw)} for gates / towers / posterns / breaches.
        A 2-tile gate on a north/south wall covers (c, r) and (c + 1, r); on a west/east wall it is placed
        rot=90 and covers (c, r) and (c, r + 1)."""
        special = special or {}
        skip = set()
        for (c, r), (k, kw) in special.items():
            if KINDS[k].get("size", [1, 1])[0] == 2:
                skip.add((c, r + 1) if c in (c0, c1) and r not in (r0, r1) else (c + 1, r))
        for c in range(c0, c1 + 1):
            for r in (r0, r1):
                if (c, r) in skip:
                    continue
                if (c, r) in ((c0, r0), (c1, r0), (c0, r1), (c1, r1)):
                    self.add("wall_corner", c, r)
                elif (c, r) in special:
                    k, kw = special[(c, r)]
                    self.add(k, c, r, **kw)
                else:
                    self.add("wall", c, r)
        for r in range(r0 + 1, r1):
            for c in (c0, c1):
                if (c, r) in skip:
                    continue
                if (c, r) in special:
                    k, kw = special[(c, r)]
                    kw = dict(kw)
                    kw.setdefault("rot", 90)
                    self.add(k, c, r, **kw)
                else:
                    self.add("wall", c, r, rot=90)

    # ------------------------------------------------------------ rules of the grid (mirror of BattleGrid)
    def tile_pass(self, c, r, gates_open=False, swim=False):
        if not self.inb(c, r):
            return False
        k = self.occ.get((c, r))
        kd = KINDS.get(k, {}) if k else {}
        if kd.get("bridge") or kd.get("passage"):
            return True
        if kd.get("gate_hp"):
            return gates_open
        if kd.get("blocks"):
            return False
        t = self.T[r][c]
        if swim and t in ("river", "sea", "moat") and k is None:
            return True
        return TERR[t]["pass"]

    def h_at(self, c, r, gates_open=False):
        k = self.occ.get((c, r))
        kd = KINDS.get(k, {}) if k else {}
        if kd.get("gate_hp") and gates_open:
            return self.H[r][c]
        if "stand_h" in kd:
            return kd["stand_h"]
        return self.H[r][c]

    def can_step(self, a, b, gates_open=False):
        if abs(self.h_at(*a, gates_open) - self.h_at(*b, gates_open)) > CLIMB:
            return False
        for cell, other in ((b, a), (a, b)):
            k = self.occ.get(cell)
            if k and KINDS[k].get("oneway"):
                ex = self._exit.get(cell, "S")
                d = (b[0] - a[0], b[1] - a[1])
                if d != EXIT[ex]:
                    return False
        return True

    @property
    def _exit(self):
        return {tuple(s["cell"]): s.get("exit", "S") for s in self.S if KINDS[s["kind"]].get("oneway")}

    def reach(self, start, gates_open=True, swim=False):
        seen, q = {tuple(start)}, [tuple(start)]
        while q:
            c, r = q.pop()
            for dc, dr in DIRS:
                n = (c + dc, r + dr)
                if n in seen or not self.tile_pass(*n, gates_open, swim) or not self.can_step((c, r), n, gates_open):
                    continue
                seen.add(n)
                q.append(n)
        return seen

    # ------------------------------------------------------------ units
    def free(self, c, r, swim=False):
        k = self.occ.get((c, r))
        return self.tile_pass(c, r, swim=swim) and (c, r) not in self.taken and not (k and KINDS[k].get("gate_hp"))

    def snap(self, c, r, ok=None, swim=False):
        for d in range(0, 8):
            for dc in range(-d, d + 1):
                for dr in range(-d, d + 1):
                    if max(abs(dc), abs(dr)) != d:
                        continue
                    n = (c + dc, r + dr)
                    if self.free(*n, swim=swim) and (ok is None or ok(*n)):
                        return n
        raise SystemExit("no room near %d,%d" % (c, r))

    def unit(self, uid, name, side, c, r, troop, level=1, exact=False, **kw):
        swim = troop == "naval"
        if not exact:
            c, r = self.snap(c, r, kw.pop("ok", None), swim)
        elif not self.free(c, r, swim):
            raise SystemExit("unit %s: cell %d,%d not free (%s/%s)" % (name, c, r, self.T[r][c], self.occ.get((c, r))))
        self.taken.add((c, r))
        hp, atk, move = stats_for(name, troop)
        d = {"id": uid, "name": name, "side": side, "glb": "", "tile": [c, r],
             "yaw": 3.1416 if side == "player" else 0.0, "troop": troop, "level": level,
             "hp": hp, "atk": atk, "move": move}
        for k in ("hp", "atk", "move"):           # explicit overrides
            if k in kw:
                d[k] = kw.pop(k)
        d.update(kw)
        self.units.append(d)
        return d

    # ------------------------------------------------------------ checks + output
    def check(self, goal, extra_ok=()):
        """Every unit stands on a passable cell, and can walk to `goal` (gates broken; naval units swim)."""
        tiles = set()
        for u in self.units:
            c, r = u["tile"]
            if (c, r) in tiles:
                raise SystemExit("two units on %s" % u["tile"])
            tiles.add((c, r))
            swim = u["troop"] == "naval"
            if not self.tile_pass(c, r, swim=swim):
                raise SystemExit("unit %s on %s/%s" % (u["name"], self.T[r][c], self.occ.get((c, r))))
        for u in self.units:
            swim = u["troop"] == "naval"
            if tuple(goal) not in self.reach(u["tile"], True, swim) and u["id"] not in extra_ok:
                self.preview()
                raise SystemExit("unit %s at %s cannot reach the objective %s" % (u["name"], u["tile"], goal))

    def legend_rows(self):
        CH = iter("abcdefghijklmnopqrstuvxyzABCDEFGHIJKLNOPQRSTUVXYZ0123456789!#$%&()*+,-.:;<>?@[]^_{|}"
                  + "".join(chr(i) for i in range(0xC0, 0x180)))
        legend, code = {}, {}
        for r in range(self.R):
            for c in range(self.C):
                k = (self.T[r][c], round(self.H[r][c], 2))
                if k not in code:
                    ch = next(CH)
                    code[k] = ch
                    legend[ch] = [k[0], k[1]]
        rows = ["".join(code[(self.T[r][c], round(self.H[r][c], 2))] for c in range(self.C)) for r in range(self.R)]
        return legend, rows

    def write(self, name, meta):
        legend, rows = self.legend_rows()
        m = {"_doc": meta.pop("_doc", ""), "name": meta.pop("name"), "cols": self.C, "rows": self.R,
             "tile_size": 1.0, "origin": [0, 0, 0]}
        m.update(meta)
        m["field"] = {"legend": legend, "rows": rows}
        m["structures"] = self.S
        m["units"] = self.units
        out = os.path.join(ROOT, "data", "maps", name + ".json")
        json.dump(m, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        print("wrote", out, "structures", len(self.S), "units", len(self.units), "legend", len(legend))

    def preview(self):
        sym = {"river": "~", "moat": "~", "sea": "~", "mountain": "M", "forest": "f", "road": "=", "plaza": "=",
               "paddy": ",", "field": ",", "hill": "h", "hill_high": "H", "knoll": "h", "knoll_top": "H",
               "thicket": "T", "tidal_flat": "_", "reed_bank": "r", "marsh": "_", "village": "v", "camp": "c",
               "sand": ".", "shingle": ".", "plateau": "P", "ramp": "/"}
        um = {tuple(u["tile"]): ("@" if u["side"] == "player" else ("E" if u.get("boss") else
                                                                     ("x" if u.get("hidden") else "e")))
              for u in self.units}
        for r in range(self.R):
            line = ""
            for c in range(self.C):
                k = self.occ.get((c, r))
                if (c, r) in um:
                    ch = um[(c, r)]
                elif k:
                    kd = KINDS[k]
                    ch = ("G" if kd.get("gate_hp") else "#" if k in ("wall", "wall_corner") else
                          "t" if k == "archer_tower" else "s" if k in ("stairs", "ladder_assault") else
                          "b" if kd.get("bridge") else "o" if kd.get("blocks") else "'")
                else:
                    ch = sym.get(self.T[r][c], " ")
                line += ch
            print("%2d %s" % (r, line))
