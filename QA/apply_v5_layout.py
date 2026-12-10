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
