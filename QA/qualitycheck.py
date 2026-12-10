import re
import sys
import unicodedata
import xml.etree.ElementTree as ET
from collections import defaultdict, deque


def _clean_name(val: str) -> str:
    """Strip drawio HTML annotations (e.g. embedded '(UNIQUE)') from a cell label."""
    val = re.sub(r"<[^>]*>", "", val or "")
    val = re.sub(r"\(UNIQUE[^)]*\)", "", val, flags=re.I)
    return val.strip()


def _norm(s: str) -> str:
    s = _clean_name(s).replace("Đ", "D").replace("đ", "d")
    s = unicodedata.normalize("NFD", s)
    s = "".join(c for c in s if unicodedata.category(c) != "Mn")
    return re.sub(r"[^A-Z0-9]", "", s.upper())


def _sql_candidate_keys(sql_path: str) -> dict:
    """Parse CREATE TABLE bodies in a .sql file -> {norm_table: {'pk': [...], 'candidates': [set, ...]}}.

    Candidate keys = PRIMARY KEY columns and every UNIQUE constraint (inline or named).
    This lets FK edges targeting a composite candidate key (e.g. TAI_KHOAN's
    (MA_TAI_KHOAN, LOAI_TAI_KHOAN) UNIQUE) validate, per design principle 5:
    pair the diagram with the DDL that implements it.
    """
    text = open(sql_path, encoding="utf-8").read()
    out = {}
    for m in re.finditer(r"CREATE TABLE (?:dbo\.)?([A-Z_]+) \((.*?)\n\);", text, re.S):
        body = m.group(2)
        pk, cands = [], []
        for line in body.splitlines():
            cm = re.match(r"\s{4}([A-Z][A-Z_]+)\s+(INT|VARCHAR|NVARCHAR|BIT|DECIMAL|DATETIME|DATE|TIME|TINYINT)\b", line)
            if cm and "CONSTRAINT" not in line:
                if "PRIMARY KEY" in line:
                    pk = [_norm(cm.group(1))]
                elif re.search(r"\bUNIQUE\b", line):
                    cands.append({_norm(cm.group(1))})
        pm = re.search(r"PRIMARY KEY\s*\(([^)]+)\)", body)
        if pm:
            pk = [_norm(c.strip()) for c in pm.group(1).split(",")]
        for um in re.finditer(r"UNIQUE\s*\(([^)]+)\)", body):
            cands.append({_norm(c.strip()) for c in um.group(1).split(",")})
        if pk:
            cands.append(set(pk))
        out[_norm(m.group(1))] = {"pk": pk, "candidates": cands}
    return out


def audit_relational_schema_xml(xml_path: str, sql_path: str = None) -> dict:
    root = ET.parse(xml_path).getroot()
    cells = root.findall(".//mxCell")

    errors = []
    warnings = []

    # 1. Registry & Duplicate ID Check
    id_map = {}
    for c in cells:
        cid = c.get("id")
        if not cid:
            continue
        if cid in id_map:
            errors.append(f"[DUPLICATE_ID] Duplicate cell id: '{cid}'")
        id_map[cid] = c

    # 2. Catalog Table Groups, Columns, Primary Keys & Floating Canvas Cells
    groups = {}       # group_id -> metadata
    col_to_group = {} # col_id -> group_id

    for cid, c in id_map.items():
        if cid in ("0", "1"):
            continue
        parent = c.get("parent")
        if parent and parent not in id_map:
            errors.append(f"[DANGLING_PARENT] Cell '{cid}' points to missing parent '{parent}'")

        if c.get("vertex") == "1":
            style = c.get("style", "")
            if "group" in style and parent == "1":
                g = c.find("mxGeometry")
                groups[cid] = {
                    "name": "(UNNAMED)",
                    "cols": [],
                    "pks": [],
                    "width": float(g.get("width", 0)) if g is not None else 0.0,
                }
            elif parent == "1":
                errors.append(
                    f"[FLOATING_VERTEX] Ungrouped cell '{cid}' (value={c.get('value')!r}) on root canvas"
                )

    for cid, c in id_map.items():
        parent = c.get("parent")
        if parent in groups and c.get("vertex") == "1":
            g = c.find("mxGeometry")
            x = float(g.get("x", 0)) if g is not None else 0.0
            y = float(g.get("y", 0)) if g is not None else 0.0
            w = float(g.get("width", 0)) if g is not None else 0.0
            val = c.get("value", "")
            style = c.get("style", "")

            if y == 0:
                groups[parent]["name"] = val
            else:
                is_pk = ("fontStyle=4" in style) or ("<u>" in val.lower())
                col_info = {"id": cid, "name": _clean_name(val), "raw": val, "x": x, "w": w, "is_pk": is_pk}
                groups[parent]["cols"].append(col_info)
                col_to_group[cid] = parent
                if is_pk:
                    groups[parent]["pks"].append(col_info)

    # 3. Internal Table Consistency (PK existence & contiguous column boxes)
    for gid, info in groups.items():
        if not info["pks"]:
            errors.append(f"[MISSING_PK] Table '{info['name']}' ({gid}) has no Primary Key column")

        expected_x = 0.0
        for col in sorted(info["cols"], key=lambda item: item["x"]):
            if abs(col["x"] - expected_x) > 1.0:
                warnings.append(
                    f"[LAYOUT_GAP] '{info['name']}.{col['name']}' at x={col['x']}, expected x={expected_x}"
                )
            expected_x += col["w"]

        if abs(expected_x - info["width"]) > 1.0:
            warnings.append(
                f"[GROUP_WIDTH_MISMATCH] Table '{info['name']}' width={info['width']}, sum(cols)={expected_x}"
            )

    # 4a. Candidate-key map from SQL DDL (optional): diagram PK shorthand ("MÃ") maps
    #     to the SQL PK column(s) by order; other columns map by normalized name.
    sql_keys = _sql_candidate_keys(sql_path) if sql_path else {}
    col_sql_norm = {}
    table_valid_norms = {}
    for gid, info in groups.items():
        entry = sql_keys.get(_norm(info["name"]), {}) if sql_keys else {}
        sql_pk = entry.get("pk", [])
        pk_cols = [c for c in sorted(info["cols"], key=lambda i: i["x"]) if c["is_pk"]]
        for c in info["cols"]:
            if c["is_pk"] and sql_pk and pk_cols.index(c) < len(sql_pk):
                col_sql_norm[c["id"]] = sql_pk[pk_cols.index(c)]
            else:
                col_sql_norm[c["id"]] = _norm(c["name"])
        valid = set()
        for cand in entry.get("candidates", []):
            valid |= cand
        table_valid_norms[gid] = valid

    # 4. Foreign Key Edge Validation (Dangling Pointers & Semantic Targets)
    adj = defaultdict(set)
    edge_pairs = set()

    for cid, c in id_map.items():
        if c.get("edge") == "1":
            src = c.get("source")
            tgt = c.get("target")

            if not src or src not in id_map:
                errors.append(f"[DANGLING_SOURCE] Edge '{cid}' has missing/invalid source '{src}'")
                continue
            if not tgt or tgt not in id_map:
                errors.append(f"[DANGLING_TARGET] Edge '{cid}' has missing/invalid target '{tgt}'")
                continue

            if (src, tgt) in edge_pairs:
                warnings.append(f"[DUPLICATE_EDGE] Duplicate edge '{cid}' for ({src} -> {tgt})")
            edge_pairs.add((src, tgt))

            src_gid = col_to_group.get(src)
            tgt_gid = col_to_group.get(tgt)

            if not src_gid:
                errors.append(f"[INVALID_FK_SOURCE] Edge '{cid}' starts at '{src}', not a table column")
            if not tgt_gid:
                errors.append(f"[INVALID_FK_TARGET] Edge '{cid}' terminates at '{tgt}', not a table column")
            else:
                tgt_table = groups[tgt_gid]
                tgt_col = next(col for col in tgt_table["cols"] if col["id"] == tgt)
                # Valid FK target: PK, an embedded-(UNIQUE) candidate column, or a
                # component of a PK/UNIQUE candidate key declared in the SQL (--sql).
                tgt_valid = (
                    tgt_col["is_pk"]
                    or "(UNIQUE" in (tgt_col.get("raw") or "").upper()
                    or col_sql_norm.get(tgt) in table_valid_norms.get(tgt_gid, set())
                )
                if not tgt_valid:
                    errors.append(
                        f"[NON_PK_TARGET] Edge '{cid}' points to non-PK/non-candidate-key column "
                        f"'{tgt_table['name']}.{tgt_col['name']}' ({tgt})"
                    )

            if src_gid and tgt_gid:
                adj[src_gid].add(tgt_gid)
                adj[tgt_gid].add(src_gid)

    # 5. Orphan Table & Disconnected Island Detection
    for gid, info in groups.items():
        if len(adj[gid]) == 0:
            errors.append(f"[ORPHAN_TABLE] Table '{info['name']}' ({gid}) has zero relationships")

    if groups:
        visited = set()
        components = []
        for gid in groups:
            if gid not in visited:
                comp = []
                q = deque([gid])
                visited.add(gid)
                while q:
                    curr = q.popleft()
                    comp.append(groups[curr]["name"])
                    for nxt in adj[curr]:
                        if nxt not in visited:
                            visited.add(nxt)
                            q.append(nxt)
                components.append(comp)
        if len(components) > 1:
            warnings.append(
                f"[DISCONNECTED_SUBGRAPHS] Found {len(components)} isolated table clusters: {components}"
            )

    return {
        "tables": len(groups),
        "fk_edges": len(edge_pairs),
        "errors": errors,
        "warnings": warnings,
    }


if __name__ == "__main__":
    # Usage: qualitycheck.py <diagram.xml> [BTL.sql]
    # Giving the .sql enables candidate-key (PK/UNIQUE) FK-target validation.
    path = sys.argv[1] if len(sys.argv) > 1 else "LuocDo_CSDL_QuanHe-v3.xml"
    sql_path = sys.argv[2] if len(sys.argv) > 2 else None
    report = audit_relational_schema_xml(path, sql_path)
    print(f"Tables: {report['tables']} | FK Edges: {report['fk_edges']}")
    print(f"Errors ({len(report['errors'])}):")
    for e in report["errors"]:
        print("  -", e)
    print(f"Warnings ({len(report['warnings'])}):")
    for w in report["warnings"]:
        print("  -", w)
    sys.exit(1 if report["errors"] else 0)