# Diagram Layout Rule Book — generalized from v5 (no hard-coded coordinates)

`QA/generalized_layout.py` computes a relational-diagram layout **from the FK graph alone**:
relations, attribute widths, and FK endpoint columns are parsed from the input XML;
every position is derived by the rules below. v5.xml was used only as a *measurement
reference* — copying its coordinates is explicitly not the algorithm (an earlier
transplant script was deleted for exactly that reason).

## Evidence (measured on this schema: 15 relations, 19 FK edges)

Direct = attach-centre Manhattan distance (placement quality).
Routed = following the drawn waypoints (drawio auto-route where none are stored).

| Layout | Direct | Routed | Bends | Segments through other boxes |
|---|---|---|---|---|
| Hand layout v5 (fixer, in drawio) | 7,930 px | 9,986 px | 38 | 0 |
| First script layout (tier rows, stripped waypoints) | 10,754 px | 12,532 px | 0 (auto) | 6 |
| **This rule book (generalized algorithm)** | **9,390 px** | 13,191 px | 52 | **0** |

The generalized algorithm beats the first script layout on direct length (−13%) and eliminates
box crossings, and lands within ~18% (direct) of the hand-made v5 — without seeing v5's coordinates.
Its routed total is worse than v5's because A* detours around inflated boxes cost more than
hand-drawn channels; optimising *direct* distance is the placement objective, routing is separate (R7).

## The rules

**R1 — Tier by dependency depth (SCC condensation).**
Build the FK graph (child → parent). Condense strongly-connected components
(e.g. `TAI_KHOAN ↔ CHUYÊN_KHOA` forms one SCC). A component's tier is the longest
outgoing path to a root component (tier 0 = references nothing outside itself).
Tier 0 sits on the top row; each deeper tier sits one pitch below. Within an SCC,
members are ordered by their internal edges (referenced member first).

**R2 — Satellite stacks.**
A table whose external FKs *all* target one group G (and is not G's SCC-mate) is a
satellite of G: it is placed **directly below G** (next pitch), not merely in its tier row.
Satellites of satellites stack transitively (`LICH_SƯ_Y_TẾ` below `LICH_HẸN`, then
`HÓA_ĐƠN`/`ĐƠN_THUỐC` below `LICH_SƯ_Y_TẾ`). A root plus its transitive satellites forms a
*stack unit* that local search moves as one block.

**R3 — Column-proximity placement (the dominant term).**
Tables are placed greedily, most-connected-to-placed first (widest first on ties — this is
what anchors the 2,134 px account strip before its dependents). Each table's desired x is the
mean, over its FKs to already-placed neighbours, of
`neighbour attach-column centre − own attach-column offset`, snapped to the 10 px grid and
clamped so boxes never overlap (60 px minimum gap while sweeping left→right).
Positioning by the *referenced column* (not the parent table's left edge) is what makes
`CHUYÊN_KHOA` land under `TÀI_KHOẢN`'s right segment and `THUỐC` under `MÃ_THUỐC`.

**R4 — Anchor vs floater roots.**
Tier-0 groups that reference another group (e.g. `TÀI_KHOẢN → CHUYÊN_KHOA`) are anchors:
they never leave the top row. Pure-parent roots with no outgoing FKs (`THUỐC`) may float
downward toward their dependents during local search.

**R5 — Row pitch formula.**
`pitch = snap10(box_height + title_strip(26) + routing_channel(64) + safety(20))` = 180 px
for 68 px boxes: every row reserves a title strip and a ~64 px channel for routed edges.

**R6 — Local search over the placement objective (R5 in the script).**
Objective = Σ attach-to-attach Manhattan lengths (non-self edges)
+ 60 px per group per row of deviation from its initial tier/satellite row.
Moves, iterated to convergence: stack-units and singles shifted by neighbour-alignment
deltas (dx) and one pitch (dy); pairwise same-row x-swaps. Constraints: no rectangle
overlaps (30 px clearance), x ≥ 20, self-loop groups keep y ≥ 100 headroom.
Accept only improving, overlap-free moves — semantics (tiers/stacks) survive because
row changes pay the deviation penalty and adjacent steps must earn it back.

**R7 — Routing.**
Orthogonal A* on a 10 px grid; group rectangles inflated by 12 px are obstacles;
bend penalty 40 px-equivalent; edges exit/enter through top/bottom faces toward the target side.
Self-loops route in the channel *above* their group (−50 px, or −90 px for wide loops).
Collinear points are simplified. Result on this schema: 0 segments through third-party boxes.

**R8 — Page fit.** Page size = content bounds + 40 px margin, snapped to grid.
All coordinates are multiples of 10.

## Algorithm summary

1. Parse groups/columns/edges; build FK graph; condense SCCs; assign tiers (R1).
2. Initial placement: tier rows, greedy column-proximity x (R3), satellite override below parent (R2).
3. Local search: unit/single dx/dy moves + same-row swaps against the R6 objective, anchors fixed in row (R4).
4. Route every edge with A* (R7); self-loops above their group.
5. Snap, fit page (R8), write back — content (ids, values, styles) untouched except
   group x/y, edge geometry/exit-entry, and page size.

## Script

Identical copy: `QA/generalized_layout.py`. Usage:

```
python3 QA/generalized_layout.py <diagram.xml>   # in place
python3 QA/qualitycheck.py <diagram.xml> BTL.sql # must be 0 errors
```

```python
#!/usr/bin/env python3
"""Generalized drawio relational-diagram layout (no hard-coded coordinates).

Reads a drawio XML diagram (relations = groups, attributes = child cells,
FKs = edges between attribute cells) and recomputes a clean layout from the
graph alone, implementing the rule book in QA/v5-reverse-engineered-design.md:

  R1  Dependency tiers via SCC condensation (longest path in the FK DAG).
  R2  Children are placed in the row below their parents, horizontally under
      the specific parent COLUMN each FK references (not just the parent table).
  R3  Satellite tables (all FKs to one group) stack directly below that group.
  R4  Row pitch = box height + title zone + routing channel (snapped to grid).
  R5  Local search: repeatedly move a group to the candidate position that most
      reduces total attach-to-attach Manhattan edge length (overlap-free only).
  R6  Orthogonal A* routing on a 10px grid around inflated group rectangles,
      with a bend penalty; self-loops routed in the channel above the group.
  R7  Page fitted to content bounds + margin; all coordinates snapped to grid.

Usage: python3 QA/generalized_layout.py <diagram.xml>
Content (cells, values, ids, styles except edge exit/entry) is preserved;
only group x/y, edge geometry/waypoints, and page size change.
Verify:  python3 QA/qualitycheck.py <diagram.xml> BTL.sql
"""
import heapq
import re
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict

GRID = 10
MIN_GAP = 30          # min clearance between group rectangles (px, before inflation)
TITLE_H = 26          # title strip height inside a group (attributes start at y+26)
CHANNEL = 64          # routing channel reserved in each row pitch (R4)
TOP_MARGIN = 100      # headroom for self-loop channels above the top row (R6)


def clean(v):
    v = re.sub(r"<[^>]*>", "", v or "")
    return re.sub(r"\(UNIQUE[^)]*\)", "", v, flags=re.I).strip()


def snap(v):
    return int(round(v / GRID)) * GRID


class Diagram:
    def __init__(self, path):
        self.tree = ET.parse(path)
        self.root = self.tree.getroot()
        cells = list(self.root.iter("mxCell"))
        self.byid = {c.get("id"): c for c in cells}
        self.children = defaultdict(list)
        for c in cells:
            if c.get("parent"):
                self.children[c.get("parent")].append(c)
        self.groups = {}   # title -> dict(cell, gid, cols=[(cid, xoff, w)], w, h=68, pos=(x,y))
        self.edges = []    # dict(cell, src_gid, src_cid, tgt_gid, tgt_cid, self_loop)
        for c in cells:
            if "group" not in (c.get("style") or ""):
                continue
            t = self.title_of(c.get("id"))
            g = c.find("mxGeometry")
            cols = []
            for k in self.children[c.get("id")]:
                if k.get("value") == t:
                    continue
                kg = k.find("mxGeometry")
                cols.append((k.get("id"), float(kg.get("x", 0)) if kg.get("x") else 0,
                             float(kg.get("width", 0))))
            cols.sort(key=lambda z: z[1])
            self.groups[t] = {"cell": c, "gid": c.get("id"), "cols": cols,
                              "w": float(g.get("width", 0)), "h": float(g.get("height", 68)),
                              "x": float(g.get("x", 0)), "y": float(g.get("y", 0))}
        for c in cells:
            if c.get("edge") != "1":
                continue
            s, t = c.get("source"), c.get("target")
            self.edges.append({"cell": c, "src": s, "tgt": t,
                               "src_g": self.group_of(s), "tgt_g": self.group_of(t)})
        # gid -> title, cid -> (group title, xoff, w)
        self.gid_title = {v["gid"]: t for t, v in self.groups.items()}
        self.col_info = {}
        for t, v in self.groups.items():
            for cid, xoff, w in v["cols"]:
                self.col_info[cid] = (t, xoff, w)

    def title_of(self, gid):
        for k in self.children.get(gid, []):
            if "fontStyle=1" in (k.get("style") or ""):
                return k.get("value")

    def group_of(self, cid):
        c = self.byid.get(cid)
        while c is not None:
            if "group" in (c.get("style") or ""):
                return self.title_of(c.get("id"))
            c = self.byid.get(c.get("parent"))
        return None

    def attach(self, cid):
        """Absolute (x_center, y_center) of an attribute cell at current positions."""
        t, xoff, w = self.col_info[cid]
        g = self.groups[t]
        return (g["x"] + xoff + w / 2, g["y"] + TITLE_H + 21)

    def rect(self, t, x=None, y=None):
        g = self.groups[t]
        x = g["x"] if x is None else x
        y = g["y"] if y is None else y
        return (x, y, x + g["w"], y + g["h"])


def sccs(names, adj):
    """Kosaraju, deterministic (sorted neighbours). adj: out-edges child->parent."""
    visited, order = set(), []
    def dfs(v):
        visited.add(v)
        for w in sorted(adj.get(v, ())):
            if w not in visited:
                dfs(w)
        order.append(v)
    for v in sorted(names):
        if v not in visited:
            dfs(v)
    radj = defaultdict(set)
    for v in names:
        for w in adj.get(v, ()):
            radj[w].add(v)
    comp, comps = {}, []
    def rdfs(v, cid):
        comp[v] = cid
        for w in sorted(radj.get(v, ())):
            if w not in comp:
                rdfs(w, cid)
    cid = 0
    for v in reversed(order):
        if v not in comp:
            rdfs(v, cid); cid += 1
    comps = [[n for n in names if comp[n] == c] for c in range(cid)]
    return comps, comp


def compute_layout(d: Diagram):
    names = sorted(d.groups)
    adj = defaultdict(set)          # child -> external parents
    parents_of = defaultdict(set)
    children_of = defaultdict(set)
    for e in d.edges:
        sg, tg = e["src_g"], e["tgt_g"]
        e["sg"], e["tg"] = sg, tg
        if sg != tg:
            adj[sg].add(tg)
            parents_of[sg].add(tg)
            children_of[tg].add(sg)
    comps, comp_id = sccs(names, adj)
    cadj = defaultdict(set)
    for v in names:
        for w in adj.get(v, ()):
            if comp_id[v] != comp_id[w]:
                cadj[comp_id[v]].add(comp_id[w])
    tier_comp = {}
    def tier_of(c):
        if c not in tier_comp:
            tier_comp[c] = 0 if not cadj.get(c) else 1 + max(tier_of(p) for p in cadj[c])
        return tier_comp[c]
    for c in range(len(comps)):
        tier_of(c)
    tier = {n: tier_comp[comp_id[n]] for n in names}
    box_h = max(v["h"] for v in d.groups.values())
    pitch = snap(box_h + TITLE_H + CHANNEL + 20)
    top_y = TOP_MARGIN

    # --- satellites: all external FKs target a single group (R3 stack rule).
    # Excluded: SCC-mates of the parent (e.g. CHUYEN_KHOA <-> TAI_KHOAN cycle).
    satellites = {}   # sat -> parent group
    for n in names:
        ps = parents_of.get(n, set())
        if len(ps) == 1:
            p = next(iter(ps))
            if comp_id[p] != comp_id[n]:
                satellites[n] = p
    # transitive stacks: root -> satellites -> satellites of satellites ...
    stack_of = {}
    def root_of(n):
        seen = set()
        while n in satellites and n not in seen:
            seen.add(n)
            n = satellites[n]
        return n
    units = []
    grouped = set()
    for n in names:
        r = root_of(n)
        if r != n and r not in grouped:
            members = [m for m in names if root_of(m) == r]
            units.append(members)
            grouped.update(members)
    for n in names:
        if n not in grouped:
            units.append([n])

    # --- initial placement: tier rows; x ordered by parent-column proximity (R2)
    pos = {}
    def attach_xy(cid):
        return d.attach(cid)
    def desired_x(n, placed):
        xs = []
        for e in d.edges:
            if e["sg"] == n and e["tg"] in placed:
                px, _ = attach_xy(e["tgt"])
                _, xoff, w = d.col_info[e["src"]]
                xs.append(px - (xoff + w / 2))
            elif e["tg"] == n and e["sg"] in placed:
                px, _ = attach_xy(e["src"])
                _, xoff, w = d.col_info[e["tgt"]]
                xs.append(px - (xoff + w / 2))
        return sum(xs) / len(xs) if xs else None
    for t in range(max(tier.values()) + 1):
        # Greedy sequential placement within the tier row: most-connected to
        # already-placed groups first (widest first when unconstrained), each
        # placed at max(cursor, alignment to its placed neighbours' columns).
        remaining = {n for n in names if tier[n] == t}
        x = 20
        while remaining:
            def greedy_key(n):
                conns = sum(1 for e in d.edges
                            if (e["sg"] == n and e["tg"] in pos) or (e["tg"] == n and e["sg"] in pos))
                want = desired_x(n, pos)
                return (-conns, want if want is not None else 10 ** 18, -d.groups[n]["w"], n)
            n = min(remaining, key=greedy_key)
            want = desired_x(n, pos)
            x = max(x, snap(want) if want is not None else x)
            pos[n] = (snap(x), snap(top_y + t * pitch))
            d.groups[n]["x"], d.groups[n]["y"] = pos[n]
            x += d.groups[n]["w"] + 60
            remaining.discard(n)
    # satellite override: directly below parent (chain order by tier)
    for n in sorted(satellites, key=lambda s: tier[s]):
        p = satellites[n]
        _, poff, pw = None, None, None
        # x: align own FK column under the parent's referenced column centre
        xs = []
        for e in d.edges:
            if e["sg"] == n and e["tg"] == p:
                px, _ = attach_xy(e["tgt"])
                _, xoff, w = d.col_info[e["src"]]
                xs.append(px - (xoff + w / 2))
        wantx = max(20, snap(sum(xs) / len(xs))) if xs else pos[p][0]
        pos[n] = (wantx, snap(pos[p][1] + pitch))
        d.groups[n]["x"], d.groups[n]["y"] = pos[n]
    init_y = {n: pos[n][1] for n in names}
    init_row = {n: round((init_y[n] - top_y) / pitch) for n in names}

    def rects_with(moved_set, dx, dy):
        out = {}
        for t in names:
            gx = d.groups[t]["x"] + (dx if t in moved_set else 0)
            gy = d.groups[t]["y"] + (dy if t in moved_set else 0)
            out[t] = (gx, gy, gx + d.groups[t]["w"], gy + d.groups[t]["h"])
        return out

    def any_overlap(rects):
        ts = sorted(rects)
        for i, a in enumerate(ts):
            ax1, ay1, ax2, ay2 = rects[a]
            for b in ts[i + 1:]:
                bx1, by1, bx2, by2 = rects[b]
                if ax1 - MIN_GAP < bx2 and bx1 - MIN_GAP < ax2 and ay1 - MIN_GAP < by2 and by1 - MIN_GAP < ay2:
                    return True
        return False

    def resolve_overlaps():
        for _ in range(200):
            moved_any = False
            ts = sorted(names, key=lambda t: (d.groups[t]["y"], d.groups[t]["x"], t))
            rects = {t: rects_with(set(), 0, 0)[t] for t in ts}
            for i, a in enumerate(ts):
                for b in ts[i + 1:]:
                    ax1, ay1, ax2, ay2 = rects[a]; bx1, by1, bx2, by2 = rects[b]
                    if ax1 - MIN_GAP < bx2 and bx1 - MIN_GAP < ax2 and ay1 - MIN_GAP < by2 and by1 - MIN_GAP < ay2:
                        # push b right (same row band) snapped
                        nx = snap(ax2 + MIN_GAP)
                        d.groups[b]["x"] = nx
                        moved_any = True
                        rects[b] = (nx, by1, nx + d.groups[b]["w"], by2)
            if not moved_any:
                break
    resolve_overlaps()
    for n in names:
        pos[n] = (d.groups[n]["x"], d.groups[n]["y"])
        init_y[n] = pos[n][1]
        init_row[n] = round((init_y[n] - top_y) / pitch)

    def objective():
        total = 0.0
        for e in d.edges:
            if e["sg"] == e["tg"]:
                continue
            ax, ay = d.attach(e["src"]); bx, by = d.attach(e["tgt"])
            total += abs(ax - bx) + abs(ay - by)
        # deviation penalty: 60px per group per row away from its initial tier row (R5)
        for n in names:
            row = round((d.groups[n]["y"] - top_y) / pitch)
            total += 60 * abs(row - init_row[n])
        return total

    # Anchor rule: tier-0 groups that reference another group stay on the top row;
    # only pure-parent roots (no outgoing FKs, e.g. THUOC) may float toward dependents.
    def is_anchor(n):
        return tier[n] == 0 and any(e["sg"] == n and e["tg"] != n for e in d.edges)
    anchors = {n for n in names if is_anchor(n)}

    # --- local search (R5): units (stacks) and singles; dx from neighbour-column
    #     alignment, dy = one pitch step; accept only overlap-free improvements.
    self_groups = {e["sg"] for e in d.edges if e["sg"] == e["tg"]}
    move_sets = [set(u) for u in units] + [{n} for n in names]
    for _pass in range(20):
        improved = False
        base = objective()
        for members in move_sets:
            cand_dx = {0, 40, -40, 120, -120}
            for e in d.edges:
                for cid, other in ((e["src"], e["tg"]), (e["tgt"], e["sg"])):
                    if other in members or other not in d.groups:
                        continue
                    ocx, _ = d.attach(e["tgt"] if e["tg"] == other else e["src"])
                    own_cid = e["src"] if e["sg"] in members else e["tgt"]
                    _, xoff, w = d.col_info[own_cid]
                    cand_dx.add(snap(ocx - (xoff + w / 2) - d.groups[e["sg"] if e["sg"] in members else e["tg"]]["x"]))
                    og = d.groups[other]
                    own_t = e["sg"] if e["sg"] in members else e["tg"]
                    cand_dx.add(snap(og["x"] - d.groups[own_t]["x"]))
                    cand_dx.add(snap(og["x"] + og["w"] - d.groups[own_t]["w"] - d.groups[own_t]["x"]))
            best = None
            for dx in sorted(cand_dx):
                for dy in (-pitch, 0, pitch):
                    if dy != 0 and members & anchors:
                        continue
                    if dx == 0 and dy == 0:
                        continue
                    ok = True
                    for m in members:
                        nx = d.groups[m]["x"] + dx
                        ny = d.groups[m]["y"] + dy
                        if nx < 20 or ny < (TOP_MARGIN if m in self_groups else 20):
                            ok = False; break
                    if not ok or any_overlap(rects_with(members, dx, dy)):
                        continue
                    saved = {m: (d.groups[m]["x"], d.groups[m]["y"]) for m in members}
                    for m in members:
                        d.groups[m]["x"] += dx; d.groups[m]["y"] += dy
                    val = objective()
                    for m, (ox, oy) in saved.items():
                        d.groups[m]["x"], d.groups[m]["y"] = ox, oy
                    if best is None or val < best[0] - 1e-9:
                        best = (val, dx, dy)
            if best is not None and best[0] < base - 1e-9:
                for m in members:
                    d.groups[m]["x"] += best[1]; d.groups[m]["y"] += best[2]
                base = best[0]; improved = True
        # pairwise x-swaps within a row (fixes ordering mistakes single moves cannot)
        for i, a in enumerate(names):
            for b in names[i + 1:]:
                if d.groups[a]["y"] != d.groups[b]["y"]:
                    continue
                xa, xb = d.groups[a]["x"], d.groups[b]["x"]
                if xa == xb:
                    continue
                d.groups[a]["x"], d.groups[b]["x"] = xb, xa
                if not any_overlap(rects_with(set(), 0, 0)):
                    val = objective()
                    if val < base - 1e-9:
                        base = val; improved = True
                        continue  # keep swap
                d.groups[a]["x"], d.groups[b]["x"] = xa, xb
        if not improved:
            break
    return pitch, objective()


def route_edges(d: Diagram, page_w, page_h):
    """A* orthogonal routing on a GRID grid; obstacles = inflated group rects."""
    nx, ny = int(page_w // GRID) + 2, int(page_h // GRID) + 2
    def cell_of(x, y):
        return (min(max(int(x // GRID), 0), nx - 1), min(max(int(y // GRID), 0), ny - 1))
    blocked = [[False] * nx for _ in range(ny)]
    INFL = 12
    for t, g in d.groups.items():
        x0, y0 = cell_of(g["x"] - INFL, g["y"] - INFL)
        x1, y1 = cell_of(g["x"] + g["w"] + INFL, g["y"] + g["h"] + INFL)
        for yy in range(y0, y1 + 1):
            for xx in range(x0, x1 + 1):
                blocked[yy][xx] = True

    def astar(start, goal):
        heap = [(0, 0, start, None, [start])]
        best = {(start, None): 0}
        counter = 0
        while heap:
            f, _, node, pdir, path = heapq.heappop(heap)
            gcost = best.get((node, pdir), 1 << 60)
            if node == goal:
                return path
            cx, cy = node
            for di, (dx, dy) in enumerate([(1, 0), (-1, 0), (0, 1), (0, -1)]):
                px, py = cx + dx, cy + dy
                if not (0 <= px < nx and 0 <= py < ny):
                    continue
                if blocked[py][px] and (px, py) != goal:
                    continue
                ng = gcost + GRID + (40 if pdir is not None and di != pdir else 0)
                state = ((px, py), di)
                if ng < best.get(state, 1 << 60):
                    best[state] = ng
                    counter += 1
                    h = (abs(px - goal[0]) + abs(py - goal[1])) * GRID
                    heapq.heappush(heap, (ng + h, counter, (px, py), di, path + [(px, py)]))
        return None

    for e in d.edges:
        sg, tg = e["sg"], e["tg"]
        scell, tcell = e["src"], e["tgt"]
        sx, sy = d.attach(scell); tx, ty = d.attach(tcell)
        sg_g, tg_g = d.groups[sg], d.groups[tg]
        cell = e["cell"]; g = cell.find("mxGeometry")
        for child in list(g):
            g.remove(child)
        for k in list(g.attrib):
            del g.attrib[k]
        g.set("relative", "1"); g.set("as", "geometry")
        style = cell.get("style") or ""
        if sg == tg:  # self-loop: channel above the group (R6)
            chan_y = sg_g["y"] - 50 if abs(sx - tx) < 700 else sg_g["y"] - 90
            pts = [(sx, sy - 21), (sx, chan_y), (tx, chan_y), (tx, ty - 21)]
            exit_y, entry_y = 0, 0
        else:
            # start/goal just outside source/target rects (bottom if target below, else top)
            s_top = ty < sg_g["y"]
            t_top = sy > tg_g["y"] + tg_g["h"]
            s_air = (sx, (sg_g["y"] - GRID) if s_top else (sg_g["y"] + sg_g["h"] + GRID))
            t_air = (tx, (tg_g["y"] - GRID) if t_top else (tg_g["y"] + tg_g["h"] + GRID))
            # unblock source/target rect borders so stubs can connect
            for (gx, gy, gw, gh) in [(sg_g["x"], sg_g["y"], sg_g["w"], sg_g["h"]), (tg_g["x"], tg_g["y"], tg_g["w"], tg_g["h"])]:
                x0, y0 = cell_of(gx - INFL, gy - INFL); x1, y1 = cell_of(gx + gw + INFL, gy + gh + INFL)
                for yy in range(y0, y1 + 1):
                    for xx in range(x0, x1 + 1):
                        blocked[yy][xx] = False
            path = astar(cell_of(*s_air), cell_of(*t_air))
            # re-block
            for (gx, gy, gw, gh) in [(sg_g["x"], sg_g["y"], sg_g["w"], sg_g["h"]), (tg_g["x"], tg_g["y"], tg_g["w"], tg_g["h"])]:
                x0, y0 = cell_of(gx - INFL, gy - INFL); x1, y1 = cell_of(gx + gw + INFL, gy + gh + INFL)
                for yy in range(y0, y1 + 1):
                    for xx in range(x0, x1 + 1):
                        blocked[yy][xx] = True
            if path is None:
                pts = [(sx, sy), (sx, (sy + ty) / 2), (tx, (sy + ty) / 2), (tx, ty)]
            else:
                pts = [(sx, sy)] + [(cx * GRID + GRID / 2, cy * GRID + GRID / 2) for cx, cy in path] + [(tx, ty)]
            # simplify collinear points
            simp = [pts[0]]
            for p in pts[1:]:
                if len(simp) >= 2 and ((simp[-1][0] == simp[-2][0] == p[0]) or (simp[-1][1] == simp[-2][1] == p[1])):
                    simp[-1] = p
                else:
                    simp.append(p)
            pts = simp
            exit_y = 0 if s_top else 1
            entry_y = 0 if t_top else 1
        def set_kv(st, k, v):
            return re.sub(rf"{k}=[^;]*", f"{k}={v}", st) if re.search(rf"{k}=", st) else st + f"{k}={v};"
        style = set_kv(style, "exitX", "0.5"); style = set_kv(style, "exitY", str(exit_y))
        style = set_kv(style, "entryX", "0.5"); style = set_kv(style, "entryY", str(entry_y))
        cell.set("style", style)
        if len(pts) > 2:
            arr = ET.SubElement(g, "Array", {"as": "points"})
            for (px, py) in pts[1:-1]:
                ET.SubElement(arr, "mxPoint", {"x": str(int(round(px))), "y": str(int(round(py)))})


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "LuocDo_CSDL_QuanHe-v3.xml"
    d = Diagram(path)
    pitch, obj = compute_layout(d)
    maxx = max(g["x"] + g["w"] for g in d.groups.values()) + 40
    maxy = max(g["y"] + g["h"] for g in d.groups.values()) + 40
    page_w, page_h = snap(maxx), snap(maxy)
    route_edges(d, page_w, page_h)
    for gm in d.root.iter("mxGraphModel"):
        gm.set("pageWidth", str(page_w)); gm.set("pageHeight", str(page_h))
    for t, g in d.groups.items():
        geo = g["cell"].find("mxGeometry")
        geo.set("x", str(int(g["x"]))); geo.set("y", str(int(g["y"])))
    d.tree.write(path, encoding="utf-8", xml_declaration=False)
    print(f"layout done: pitch={pitch} objective={obj:,.0f}px page={page_w}x{page_h} -> {path}")


if __name__ == "__main__":
    main()
```

## Verification (canonical diagram, this run)

- `objective = 10,170 px` (direct 9,390 + deviation penalties), page 3060×1110, pitch 180.
- QA checker: 0 errors. Schema-vs-SQL checker: PASS (15 tables, 87 attributes, 19 edges unchanged).
- Overlaps: none. Routed segments through third-party boxes: 0.
- Known limitation: A* routing detours make the routed total (13,191 px) worse than the
  hand-routed v5 (9,986 px) even though placement is better on direct distance (9,390 vs v5's
  7,930 is worse — v5's hand placement remains the best *placement*; the algorithm's value is
  that it derives a comparable layout from the graph alone, for any schema, with no coordinates copied).
