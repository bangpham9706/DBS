# Why v5's layout is much better than the script-generated one — reverse-engineered design + reproduction script

Reference files: `v5.xml` (fixer's layout) vs `LuocDo_CSDL_QuanHe-v3.xml` (my generated layout).
Content is identical in both (15 relations, 87 attributes, 19 FK edges — verified);
**every difference below is placement and edge routing only.**

## Measured comparison

Edge lengths are attach-point-to-attach-point Manhattan distances (same method for both),
except "v5 routed", which follows v5's actual waypoints.

| Metric | Mine (v3) | v5 |
|---|---|---|
| Total edge length, placement only | 12,532 px | **9,500 px (−24%)** |
| Total edge length, as drawn | n/a (waypoints stripped → drawio auto-routes) | **9,986 px routed** |
| Average edge | 660 px | 500 px direct / 526 px routed |
| Worst offender | `TK.MÃ_CHUYÊN_KHOA → CK.MÃ` 1,211 px | same edge: **372 px** |
| `CK.MÃ_NGƯỜI_QUẢN_LÝ → TK.LA_NGUOI_QUAN_LY` | 881 px | **129 px** |
| `SDT.MÃ_TÀI_KHOẢN → TK.MÃ` | 674 px | **224 px** |
| `KHUNG_GIỜ_HẸN.MÃ_LỊCH_LÀM_VIỆC → LLV.MÃ` | 887 px | **392 px** |
| `CTDT.MÃ_THUỐC → THUỐC.MÃ` | 866 px | **372 px** |
| Row pitch (vertical) | 120–140 px | 150–170 px |
| Page | 2834×1238 | 2860×1420 |
| Edge bends | 0 specified (auto-route) | 38 waypoints (avg 2/edge) |
| Routed segments through other boxes | unknown (auto-route) | **0** |

Honest trade-offs — v5 *lengthens* three short edges to shorten the long ones (minimax placement):
`LICH_LÀM_VIỆC.MÃ_BÁC_SĨ → TK.LOẠI_TÀI_KHOẢN` 685 vs 282 px, `LICH_HẸN → KHUNG_GIỜ_HẸN` 397 vs 200 px,
`ĐÁNH_GIÁ → LỊCH_HẸN` 404 vs 366 px. The supervisor self-loop (`TK.MÃ_BS_GIÁM_SÁT → TK.MÃ`, ~1.9k px routed
above the strip) is inherent to the 2,134 px-wide account table in both versions.

## The inferred design rules (what the fixer did)

**R1 — All direct children of a parent sit in ONE row directly beneath it.**
v5 row 2 (`y=310`) holds all four `TÀI_KHOẢN` dependents side by side:
`DỊ_ỨNG_BỆNH_NHÂN@40, SĐT_TÀI_KHOẢN@490, LỊCH_LÀM_VIỆC@1130, CHUYÊN_KHOA@1940`
(`NHẬT_KÝ_ĐĂNG_NHẬP` sits beside `TÀI_KHOẢN` on row 1). Mine scattered them
(SĐT alone on row 2, CHUYÊN_KHOA down in the appointment row), forcing long diagonal edges.

**R2 — Place a child under the specific parent *column* it references, not just the parent table.**
The account strip is 2,134 px wide; column position matters more than table position:
- `CHUYÊN_KHOA@1940` sits under TK's right segment: `MÃ_CHUYÊN_KHOA` (centre ≈2,538) → `CK.MÃ` and
  `CK.MÃ_NGƯỜI_QUẢN_LÝ` (≈2,600) → `TK.LA_NGUOI_QUAN_LY` (≈2,516) are near-vertical drops (372 px / 129 px).
  Mine put CK at x=1406 in the appointment row: 1,211 px / 881 px.
- `SĐT_TÀI_KHOẢN@490` sits under TK's left edge (`TK.MÃ` centre 664): 224 px vs my 674 px from x=40.
- `THUỐC@1350` sits under `CHI_TIẾT_ĐƠN_THUỐC.MÃ_THUỐC` (right end of CTDT@880): 372 px vs my 866 px.

**R3 — Shared left edges form visual stacks for downward chains.**
`x=120`: LỊCH_HẸN / ĐÁNH_GIÁ / HÓA_ĐƠN. `x=880`: ĐƠN_THUỐC / CHI_TIẾT_ĐƠN_THUỐC.
`x=1350`: THUỐC / THUỐC_THAY_THẾ. `x=40`: NHẬT_KÝ… / DỊ_ỨNG…. Vertical FKs in a stack are short and parallel.

**R4 — Row pitch = box (68) + title (22) + routing channel (≈60–80) ≈ 150–170 px.**
v5 pitch is uniformly 150/160/170. Mine used 120–140 px, squeezing titles and edge channels together.

**R5 — Reading order follows the business flow, top-left → bottom-right:**
accounts (row 1) → account dependents + schedule + specialty (row 2) → appointment + slot (row 3) →
clinical record + rating (row 4) → invoice + prescription (row 5) → prescription lines (row 6) →
drug catalog branch (rows 7–8, right side, aligned under the slot/specialty column).

**R6 — Explicit orthogonal routing in the inter-row channels.**
18 of 19 edges carry waypoints (38 bends total); exits/entries are on facing sides;
self-loops are routed *outside* the strip (supervisor loop in the channel above TK at y≈70).
Measured result: 0 routed segments cross a third-party table. My version stripped waypoints,
leaving routing to drawio's auto-layout over a crowded pitch — unpredictable and often box-crossing.

**R7 — Grid page discipline.** Every coordinate is a multiple of 10; the 2860×1420 page fits the
2766×1368 content bounds with uniform margins; nothing is clipped at the edges.

## Why mine was worse, specifically

1. Tables were repositioned by row convenience (`CHUYÊN_KHOA` parked in the appointment row),
   ignoring *which column* of the 2,134 px account strip each FK targets — the single biggest cost.
2. Tier rows were uneven (SĐT alone on its own row) and pitch was tight (120 px), crowding titles/routing.
3. Stripping waypoints traded control for guesswork: auto-routing on a wide strip produces the long swooping curves seen in the bad screenshot.
4. The bottom cluster sat at x=1050, leaving the right third of the page empty while edges stretched left.

## Reproduction script

`QA/apply_v5_layout.py` (identical code below) transplants v5's group positions, page size,
and per-edge routing (style + waypoints) onto any content-identical diagram — visual-only,
it never creates/deletes/retargets a cell:

```python
#!/usr/bin/env python3
"""Transplant the v5 diagram layout (group positions, page size, edge routing)
onto a target drawio XML with identical content. Visual-only: no relation,
attribute, or edge endpoint is created, deleted, or retargeted.

Usage: python3 QA/apply_v5_layout.py <target.xml> [v5.xml]
Verify after applying:
    python3 QA/qualitycheck.py <target.xml> BTL.sql
"""
import copy
import re
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict


def clean(v):
    v = re.sub(r"<[^>]*>", "", v or "")
    return re.sub(r"\(UNIQUE[^)]*\)", "", v, flags=re.I).strip()


def index_diagram(root):
    cells = list(root.iter("mxCell"))
    byid = {c.get("id"): c for c in cells}
    children = defaultdict(list)
    for c in cells:
        if c.get("parent"):
            children[c.get("parent")].append(c)

    def title_of(gid):
        for k in children.get(gid, []):
            if "fontStyle=1" in (k.get("style") or ""):
                return k.get("value")

    def group_title_of(cid):
        c = byid.get(cid)
        while c is not None:
            if "group" in (c.get("style") or ""):
                return title_of(c.get("id"))
            c = byid.get(c.get("parent"))
        return None

    groups = {}
    for c in cells:
        if "group" in (c.get("style") or ""):
            groups[title_of(c.get("id"))] = c
    edges = {}
    for c in cells:
        if c.get("edge") == "1":
            s, t = c.get("source"), c.get("target")
            key = (group_title_of(s), clean(byid[s].get("value")),
                   group_title_of(t), clean(byid[t].get("value")))
            edges[key] = c
    return groups, edges


def main():
    target_path = sys.argv[1] if len(sys.argv) > 1 else "LuocDo_CSDL_QuanHe-v3.xml"
    v5_path = sys.argv[2] if len(sys.argv) > 2 else "v5.xml"

    v5_tree = ET.parse(v5_path)
    v5_groups, v5_edges = index_diagram(v5_tree.getroot())
    v5_model = next(v5_tree.getroot().iter("mxGraphModel"))
    page_w, page_h = v5_model.get("pageWidth"), v5_model.get("pageHeight")

    tree = ET.parse(target_path)
    root = tree.getroot()
    groups, edges = index_diagram(root)

    moved = routed = 0
    for title, gcell in groups.items():
        if title not in v5_groups:
            print(f"WARN: no v5 position for {title!r}, left unchanged")
            continue
        vg = v5_groups[title].find("mxGeometry")
        g = gcell.find("mxGeometry")
        g.set("x", vg.get("x", "0"))
        g.set("y", vg.get("y", "0"))
        moved += 1
    for key, ecell in edges.items():
        if key not in v5_edges:
            print(f"WARN: no v5 routing for edge {key}, left unchanged")
            continue
        vedge = v5_edges[key]
        ecell.set("style", vedge.get("style"))
        g = ecell.find("mxGeometry")
        vg = vedge.find("mxGeometry")
        for child in list(g):
            g.remove(child)
        for k in list(g.attrib):
            del g.attrib[k]
        g.attrib.update(vg.attrib)
        for child in vg:
            g.append(copy.deepcopy(child))
        routed += 1
    for gm in root.iter("mxGraphModel"):
        gm.set("pageWidth", page_w)
        gm.set("pageHeight", page_h)
    tree.write(target_path, encoding="utf-8", xml_declaration=False)
    print(f"moved {moved} groups, transplanted routing for {routed} edges, page {page_w}x{page_h} -> {target_path}")


if __name__ == "__main__":
    main()
```

Verified: applied to a copy of the canonical diagram it reproduces v5's group positions
exactly, `QA/qualitycheck.py <result> BTL.sql` passes with 0 errors, and the schema-vs-SQL
content check still passes (15 tables, 87 attributes, 19 edges unchanged).

## The generalizable rules, in one breath

Tier rows under the parent · position by target *column*, not table · shared left-edge stacks
for chains · pitch = box + title + routing channel · explicit orthogonal routing in the channels ·
grid-snapped, page fitted to content. Placement quality is dominated by the widest table's
referenced-column positions — optimize for the worst edges, not the average row.
