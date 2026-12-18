# -*- coding: utf-8 -*-
"""Shared helpers for the 유비전 map generators (gen_zhuo_yt.py, gen_hulao_liubei.py, gen_xiapi_defense.py,
gen_bowang_fire.py, gen_changsha.py).

  Field       a terrain grid (type + height per cell) with structures; add() checks footprints and overlaps.
  stats()     a unit's hp/atk/move/range from its general (data/generals.json), troop (data/troop_types.json) and
              aptitude (data/general_traits.json) — the same formula as TroopRules.apply_unit. BattleUnit.setup
              reads "hp"/"atk"/"move" straight from the map, so every unit must carry them; we fill them here.
  check()     mirrors BattleGrid (terrain pass, blocking structures, bridges/passages, stand heights, CLIMB 0.65)
              and verifies units stand on free passable cells, ids are unique, rule ids exist and every unit can
              walk (gates counted as breakable) to the objective.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CLIMB = 0.65


def _j(p):
    return json.load(open(os.path.join(ROOT, p), encoding="utf-8"))


TT = _j("data/terrain_types.json")
KINDS = _j("data/structure_kinds.json")
TROOPS = _j("data/troop_types.json")
GENS = {g["name"]: g for g in _j("data/generals.json")}
GTR = {g["id"]: g for g in _j("data/general_traits.json")}
APT = {"S": 1.15, "A": 1.05, "B": 1.0, "C": 0.9, "D": 0.8}
APT_KEY = {"heavy": "infantry", "militia": "infantry", "beast": "cavalry"}
RANGED = ("archer", "crossbow", "horse_archer")
GV, GC, GX, YT = "unit_guanyu.glb", "unit_caocao.glb", "unit_xiahoudun.glb", "unit_yellowturban.glb"
SOUTH, NORTH, EAST, WEST = 0.0, 3.1416, 1.5708, -1.5708


def stats(name, troop):
    """(hp, atk, move, range) for a level-1 unit — TroopRules.apply_unit's formula (levels scale it at runtime)."""
    T = TROOPS.get(troop, TROOPS["spear"])
    S, cls = T["stats"], T.get("class", "infantry")
    g = GENS.get(name)
    L = g["lead"] if g else 50
    W = g["war"] if g else 50
    I = g["int"] if g else 50
    st = 0.6 + W / 250 + L / 500
    if cls in RANGED:
        st = 0.6 + L / 250 + W / 500
    elif cls == "strategist":
        st = 0.6 + I / 250 + L / 500
    elif cls in ("support", "vip"):
        st = 0.6 + L / 500
    apt = "B"
    if g and cls not in ("support", "vip"):
        apt = GTR.get(g["id"], {}).get("aptitude", {}).get(APT_KEY.get(cls, cls), "B")
    hp = round(S["hp"] * ((1 + L / 100) if g else 1.0))
    atk = round(3.0 * S["atk"] * st * APT[apt])
    return hp, atk, S.get("move", 4), S["range"][1]


def unit(i, name, side, c, r, troop, level=1, glb=None, yaw=None, **kw):
    hp, atk, mv, rg = stats(name, troop)
    d = {"id": i, "name": name, "side": side,
         "glb": glb if glb is not None else ("" if troop == "strategist" else
                                             {"bow": GV, "crossbow": GV, "cavalry": GC, "peasant": YT}.get(troop, GX)),
         "tile": [c, r], "yaw": yaw if yaw is not None else (NORTH if side == "player" else SOUTH),
         "move": mv, "hp": hp, "atk": atk, "troop": troop}
    if rg > 1:
        d["range"] = rg
    if level > 1:
        d["level"] = level
    d.update(kw)
    return d


class Field:
    def __init__(self, C, R, t="grass", h=0.0):
        self.C, self.R = C, R
        self.T = [[t] * C for _ in range(R)]
        self.H = [[h] * C for _ in range(R)]
        self.S, self.occ = [], {}

    def inb(self, c, r):
        return 0 <= c < self.C and 0 <= r < self.R

    def set(self, c, r, t, h=None):
        if self.inb(c, r):
            self.T[r][c] = t
            if h is not None:
                self.H[r][c] = h

    def fill(self, c0, r0, c1, r1, t, h=None):
        for r in range(r0, r1 + 1):
            for c in range(c0, c1 + 1):
                self.set(c, r, t, h)

    def cells_of(self, kind, c, r, rot=0):
        w, h = KINDS[kind].get("size", [1, 1])
        if int(round(rot / 90)) % 2:
            w, h = h, w
        return [(c + i, r + j) for i in range(w) for j in range(h)]

    def add(self, kind, c, r, must=True, **kw):
        k = KINDS[kind]
        cells = self.cells_of(kind, c, r, kw.get("rot", 0))
        bad = None
        for x in cells:
            if not self.inb(*x):
                bad = "out of bounds"
            elif x in self.occ:
                bad = "overlaps %s" % self.occ[x]
            elif not TT[self.T[x[1]][x[0]]]["pass"] and not k.get("bridge"):
                bad = "on %s" % self.T[x[1]][x[0]]
        if bad:
            if must:
                raise SystemExit("%s at %d,%d %s" % (kind, c, r, bad))
            return False
        for x in cells:
            self.occ[x] = kind
        d = {"kind": kind, "cell": [c, r]}
        d.update(kw)
        self.S.append(d)
        return True

    def map_dict(self, **meta):
        legend, code = {}, {}
        chars = iter("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLNOPQRSTUVXYZ0123456789!#$%&()*+,-.:;<>?@[]^_{|}"
                     + "".join(chr(i) for i in range(0xC0, 0x180)))
        for r in range(self.R):
            for c in range(self.C):
                k = (self.T[r][c], round(self.H[r][c], 2))
                if k not in code:
                    ch = next(chars)
                    code[k] = ch
                    legend[ch] = [k[0], k[1]]
        rows = ["".join(code[(self.T[r][c], round(self.H[r][c], 2))] for c in range(self.C)) for r in range(self.R)]
        m = {"cols": self.C, "rows": self.R, "tile_size": 1.0, "origin": [0, 0, 0]}
        m.update(meta)
        m["field"] = {"legend": legend, "rows": rows}
        m["structures"] = self.S
        return m


# ------------------------------------------------------------------ checks (mirror BattleGrid)

class Grid:
    def __init__(self, m):
        self.C, self.R = m["cols"], m["rows"]
        lg, rows = m["field"]["legend"], m["field"]["rows"]
        self.type = [[lg[rows[r][c]][0] for c in range(self.C)] for r in range(self.R)]
        self.h = [[float(lg[rows[r][c]][1]) for c in range(self.C)] for r in range(self.R)]
        self.pas = [[TT[self.type[r][c]]["pass"] for c in range(self.C)] for r in range(self.R)]
        self.cost = [[TT[self.type[r][c]]["cost"] for c in range(self.C)] for r in range(self.R)]
        self.struct = {}
        self.gates = set()
        for s in m.get("structures", []):
            k = KINDS[s["kind"]]
            w, hh = k.get("size", [1, 1])
            if int(round(s.get("rot", 0) / 90)) % 2:
                w, hh = hh, w
            for i in range(w):
                for j in range(hh):
                    c, r = s["cell"][0] + i, s["cell"][1] + j
                    self.struct.setdefault((c, r), []).append(s["kind"])
                    if k.get("blocks"):
                        self.pas[r][c] = False
                    if k.get("bridge") or k.get("passage"):
                        self.pas[r][c] = True
                        self.cost[r][c] = k.get("cost", 1)
                    if "stand_h" in k:
                        self.h[r][c] = k["stand_h"]
                    if "gate_hp" in k:
                        self.gates.add((c, r))

    def passable(self, c, r, gates=False):
        if not (0 <= c < self.C and 0 <= r < self.R):
            return False
        return self.pas[r][c] or (gates and (c, r) in self.gates)

    def step(self, a, b, gates=False):
        if not self.passable(*b, gates=gates):
            return False
        ha = 0.0 if a in self.gates else self.h[a[1]][a[0]]
        hb = 0.0 if b in self.gates else self.h[b[1]][b[0]]
        return abs(ha - hb) <= CLIMB

    def dist(self, start, gates=True):
        d, q = {start: 0}, [start]
        for x in q:
            for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (x[0] + dc, x[1] + dr)
                if n not in d and self.step(x, n, gates):
                    d[n] = d[x] + 1
                    q.append(n)
        return d


def check(m, objective_cells=None, quiet=False):
    """Validate a finished map dict. objective_cells: cells some player must be able to walk to (the win target)."""
    g = Grid(m)
    units = m["units"]
    ids = [u["id"] for u in units]
    assert len(ids) == len(set(ids)), "duplicate ids"
    tiles = [tuple(u["tile"]) for u in units]
    assert len(tiles) == len(set(tiles)), "units overlap: %s" % [t for t in tiles if tiles.count(t) > 1]
    for u in units:
        c, r = u["tile"]
        if not g.passable(c, r):
            raise SystemExit("unit %s on blocked %s/%s" % (u["name"], g.type[r][c], g.struct.get((c, r))))
        if u["name"] in GENS or u.get("boss"):
            pass
    rules = m.get("rules", {})
    for c in rules.get("win", []) + rules.get("lose", []):
        for i in c.get("ids", []):
            assert i in ids, "rule id %s not on the map" % i
    players = [u for u in units if u["side"] == "player"]
    d0 = g.dist(tuple(players[0]["tile"]))
    for u in units:
        if tuple(u["tile"]) not in d0:
            raise SystemExit("unit %s at %s not connected to %s" % (u["name"], u["tile"], players[0]["name"]))
    if objective_cells:
        best = min((d0[x], x) for x in objective_cells if x in d0) if any(x in d0 for x in objective_cells) else None
        assert best, "objective unreachable"
        if not quiet:
            print("objective: %d steps from %s to %s" % (best[0], players[0]["name"], best[1]))
    for u in units:
        if u["name"] not in GENS and not quiet and u.get("boss"):
            print("note: boss %s has no generals.json entry" % u["name"])
    return g


def write(m, name):
    out = os.path.join(ROOT, "data", "maps", name + ".json")
    json.dump(m, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return out


SYM = {"wall": "#", "wall_corner": "O", "gate": "G", "gate2": "G", "gate_closed": "X", "gate2_closed": "X",
       "archer_tower": "T", "wall_breach": "%", "wall_half": "%", "stairs": "s", "ladder_assault": "L",
       "bridge": "=", "stone_bridge": "=", "reeds": ";", "barricade": "x"}
TSYM = {"grass": ".", "meadow": ".", "road": "-", "river": "~", "moat": "~", "forest": "f", "hill": "h",
        "hill_high": "H", "mountain": "M", "reed_bank": ";", "field": "\"", "village": " ", "plaza": "+",
        "camp": ",", "marsh": "_", "thicket": "&", "knoll": "k", "knoll_top": "K", "plateau": "P", "ramp": "/"}


def preview(m):
    g = Grid(m)
    pos = {tuple(u["tile"]): ("B" if u.get("boss") else "P" if u["side"] == "player" else "e") for u in m["units"]}
    for r in range(g.R):
        row = ""
        for c in range(g.C):
            if (c, r) in pos:
                row += pos[(c, r)]
            elif (c, r) in g.struct:
                k = g.struct[(c, r)][-1]
                row += SYM.get(k, "@" if KINDS[k].get("blocks") else "'")
            else:
                row += TSYM.get(g.type[r][c], "?")
        print(row)
