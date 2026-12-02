"""记录 XML 恢复时未进入语法树的可疑源 ID，供人工校验。"""

import argparse
import csv
import hashlib
import json
import re
import sqlite3
from collections import defaultdict
from pathlib import Path

from build_maintenance_catalog import (
    DEFINITION_STEMS, OUTPUT, PACKAGE, PROBE, definition_file, normalized, resolve_definition, write_csv,
)


TAG = re.compile(r"^\s*<([A-Za-z_][\w.:\-]*)\s+([^>]+)", re.ASCII)
IDENTITY = re.compile(r"\b(id|key|uid|guid|name|alias|index|meshname)\s*=\s*(['\"])(.*?)\2", re.I)


def audit(db, server, cache):
    db.execute("""CREATE TABLE IF NOT EXISTS recovery_candidates(
        key INTEGER PRIMARY KEY, file TEXT, line INTEGER, tag TEXT, source_id TEXT, raw_line TEXT)""")
    db.execute("CREATE INDEX IF NOT EXISTS recovery_id ON recovery_candidates(source_id)")
    db.execute("DELETE FROM recovery_candidates")
    recovered = db.execute("SELECT path,encoding,sha256 FROM files WHERE status='recovered'").fetchall()
    for name, encoding, expected_hash in recovered:
        source = cache / name.removeprefix("Client/") if name.startswith("Client/") else server / name
        raw = source.read_bytes()
        if hashlib.sha256(raw).hexdigest() != expected_hash:
            raise ValueError(f"生成后源文件发生变化：{name}")
        parsed = set(db.execute("SELECT line,tag,source_id FROM nodes WHERE file=?", (name,)))
        parsed_locations = {(line, tag) for line, tag, _ in parsed}
        for line_no, line in enumerate(raw.decode(encoding).splitlines(), 1):
            mark = TAG.match(line)
            if not mark:
                continue
            tag = mark[1].lower()
            if (line_no, tag) in parsed_locations:
                continue
            attrs = {match[1].lower(): match[3] for match in IDENTITY.finditer(mark[2])}
            ident = next((attrs[key] for key in ("id", "key", "uid", "guid", "name", "alias", "index", "meshname") if attrs.get(key)), "")
            if ident:
                db.execute("INSERT INTO recovery_candidates(file,line,tag,source_id,raw_line) VALUES(?,?,?,?,?)",
                           (name, line_no, tag, ident, line.strip()))


def reconcile_definition_links(db, output):
    """让关系只指向定义文件，避免误连到掉落表或刷怪点里的同号引用。"""
    definitions = defaultdict(list)
    names = tuple(DEFINITION_STEMS)
    slots = ",".join("?" for _ in names)
    for key, category, ident, edition, file in db.execute(
        f"SELECT key,category,source_id,edition,file FROM catalog WHERE category IN ({slots})", names
    ):
        if definition_file(category, file):
            definitions[category, normalized(ident)].append((key, edition, file))
    updates = []
    for row, kind, value, current_status, current_keys, file, edition in db.execute(f"""
        SELECT l.rowid,l.target_type,l.value,l.status,l.targets,n.file,f.edition
        FROM links l JOIN nodes n ON n.key=l.node JOIN files f ON f.path=n.file
        WHERE l.target_type IN ({slots})
    """, names):
        status, keys = resolve_definition(definitions.get((kind, normalized(value)), []), file, edition)
        encoded = json.dumps(keys)
        if status != current_status or encoded != current_keys:
            updates.append((status, encoded, len(keys), row))
    if not updates:
        return 0
    db.executemany("UPDATE links SET status=?,targets=?,candidates=? WHERE rowid=?", updates)
    db.execute("DELETE FROM link_targets")
    db.execute("INSERT INTO link_targets SELECT l.rowid,l.target_kind,j.value FROM links l JOIN json_each(l.targets) j")
    write_csv(output / "明细/字段关联与候选.csv", db.execute("SELECT * FROM dependencies"))
    statuses = db.execute("SELECT status,count(*) FROM links GROUP BY status ORDER BY status").fetchall()
    report = output / "目录统计.json"
    metrics = json.loads(report.read_text(encoding="utf-8"))
    metrics["links"] = statuses
    report.write_text(json.dumps(metrics, ensure_ascii=False, indent=2), encoding="utf-8")
    workbook = output / "工作簿数据.json"
    data = json.loads(workbook.read_text(encoding="utf-8"))
    data["summary"] = metrics
    data["examples"] = db.execute("""
        SELECT n.source_id,n.category,d.field,d.target_type,d.value,d.status,d.file,d.line
        FROM dependencies d JOIN nodes n ON n.key=d.owner
        WHERE n.source_id IN ('190540','73000','62134900') AND n.file LIKE 'GameServer/system/%'
          AND n.file NOT LIKE '%/Strings/%'
        ORDER BY n.source_id,n.category,d.line
    """).fetchall()
    workbook.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    return len(updates)


def split_for_excel(path, expected):
    """按行切分明细，让 Excel 打开每卷时能看到全部记录。"""
    limit = 750_000
    if expected <= limit or not path.is_file():
        return
    csv.field_size_limit(8_000_000)
    parts = []
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.reader(stream)
        header = next(reader)
        count = 0
        for offset in range(0, expected, limit):
            target = path.with_name(f"{path.stem}_{offset // limit + 1:02d}.csv")
            stage = target.with_suffix(".csv.part")
            parts.append((stage, target))
            with stage.open("w", encoding="utf-8-sig", newline="") as chunk:
                writer = csv.writer(chunk)
                writer.writerow(header)
                for _ in range(min(limit, expected - offset)):
                    writer.writerow(next(reader))
                    count += 1
        if count != expected or next(reader, None) is not None:
            raise ValueError(f"CSV 行数与统计不一致：{path}")
    for stage, target in parts:
        stage.replace(target)
    path.unlink()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--package", type=Path, default=PACKAGE)
    parser.add_argument("--probe", type=Path, default=PROBE)
    args = parser.parse_args()
    database = args.output / "source_catalog.sqlite"
    with sqlite3.connect(database.resolve().as_uri() + "?mode=rw", uri=True) as db:
        fixed = reconcile_definition_links(db, args.output)
        print(f"定义表和嵌套引用校正：{fixed:,}")
        audit(db, args.package / "服务端/服务端/serverbr", args.probe / "maintenance_xml")
        total = db.execute("SELECT count(*) FROM recovery_candidates").fetchone()[0]
        write_csv(args.output / "明细/恢复待核对行.csv", db.execute("SELECT * FROM recovery_candidates"))
        print(f"XML 恢复待核对行：{total:,}")
    metrics = json.loads((args.output / "目录统计.json").read_text(encoding="utf-8"))
    for name, key in (("源ID与名称", "catalog"), ("字段关联与候选", "links")):
        split_for_excel(args.output / "明细" / (name + ".csv"), metrics["tables"][key])


if __name__ == "__main__":
    main()
