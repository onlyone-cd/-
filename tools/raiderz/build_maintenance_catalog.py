"""只读生成供维护人员使用的奇兵源目录。依赖 Python 和 lxml。"""

import argparse
import csv
import hashlib
import json
import re
import sqlite3
from collections import defaultdict
from pathlib import Path, PurePosixPath

from lxml import etree


ROOT = Path(__file__).resolve().parents[2]
PACKAGE = Path(r"D:\下载\素材\Mir6_RaiderZ奇兵美服八职业完整版")
PROBE = ROOT / ".local/raiderz_conversion/a0_probe"
OUTPUT = ROOT / "outputs/raiderz-maintenance-20261129"
INDEX_LINE = re.compile(r"(Data/\S+) (.+) (\d+) (-?\d+)$", re.I)
CORE = {
    "talent": ("talent", "id"), "talent2": ("talent", "id"),
    "talent_ext": ("talent_ext", "id"), "talent_hit_info": ("talent_hit", "id"),
    "talent_pos_info": ("talent_position", "id"), "talent_effect_info": ("talent_effect", "id"),
    "xitem": ("item", "id"), "npc": ("npc", "id"), "recipe": ("recipe", "id"),
    "recipenpc": ("recipe_npc", "recipe"), "loot": ("loot", "id"),
    "loot_global": ("loot_global", "id"), "quest": ("quest", "id"),
    "dialog": ("dialog", "id"), "dialog2": ("dialog", "id"),
    "motion": ("motion", "name"), "motion_pc": ("motion", "name"), "motion_npc": ("motion", "name"),
    "effect": ("effect", "name"), "buff": ("buff", "id"), "mesh_info": ("mesh", "meshname"),
    "craft": ("craft", "id"), "item_droper": ("item_drop", "id"),
    "item_questrewarder": ("item_quest", "id"), "bpart_reward": ("part_reward", "id"),
    "conditions": ("condition", "id"), "conditions_item": ("item_condition", "id"),
    "setitem": ("set_item", "id"), "npcshop": ("shop", "id"),
}
COMPANIONS = {
    "talent": ("talent_ext", "talent_hit", "talent_position", "talent_effect"),
    "item": ("item_drop", "item_quest"),
    "recipe": ("recipe_npc",),
}
LOCAL_NAMES = {
    "talent": "TALENT_NAME_", "item": "ITEM_NAME_", "npc": "NPC_NAME_", "quest": "QUEST_TITLE_",
    "buff": "BUFF_NAME_", "field": "FIELD_NAME_", "zone": "ZONE_NAME_",
}
MEDIA = frozenset("dds jpg jpeg png tga bmp wav mp3 ogg elu ani xml zpk spt srt fx efc elx nav cl2 pathengine lua lgt".split())
MEDIA_PATH = re.compile(r"\.(?:" + "|".join(sorted(MEDIA)) + r")$", re.I)
SAFE_DIRS = ("system", "field", "zone", "locale", "strings")
PRIVATE = re.compile(r"password|credential|account|dbconfig|connectionstring|serverconfig", re.I)
ATTR_ID = ("id", "key", "uid", "guid", "name", "alias", "index", "meshname", "filename")
DEFINITION_STEMS = defaultdict(set)
for _stem, (_category, _key_field) in CORE.items():
    DEFINITION_STEMS[_category].add(_stem)
DEFINITION_STEMS.update({"zone": {"zonelist"}, "field": {"fieldlist"}})


def definition_file(category, name):
    stems = DEFINITION_STEMS.get(category)
    return not stems or PurePosixPath(name.removesuffix(".bak")).stem.lower() in stems


def resolve_definition(options, file, edition):
    if not options:
        return "未找到定义", []
    same_edition = [entry for entry in options if entry[1] == edition]
    local = [entry for entry in same_edition if entry[2] == file]
    primary = [entry for entry in same_edition if "/strings/" not in entry[2].lower()]
    keys = [key for key, _, _ in local or primary or same_edition or options]
    status = "跨版本候选" if not same_edition else ("同版本命中" if len(keys) == 1 else "同版本多个候选")
    return status, keys


def normalized(value):
    return value.strip().replace("\\", "/").lower()


def index_rows(path):
    with path.open(encoding="utf-8-sig") as source:
        next(source)
        for line, text in enumerate(source, 2):
            match = INDEX_LINE.fullmatch(text.rstrip("\r\n"))
            if not match:
                raise ValueError(f"归档索引行格式异常：{line}")
            volume, name, size, checksum = match.groups()
            yield line, volume, name, int(size), int(checksum)


def xml_source(path):
    raw = path.read_bytes()
    declared = re.search(rb"<\?xml[^>]*encoding\s*=\s*['\"]([^'\"]+)", raw[:300], re.I)
    preferred = declared.group(1).decode("ascii", "replace") if declared else "utf-8-sig"
    codecs = ("utf-16",) if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else (preferred, "utf-8-sig", "cp949")
    for codec in dict.fromkeys(codecs):
        try:
            content = raw.decode(codec)
            break
        except (UnicodeError, LookupError):
            pass
    else:
        codec = ""
    if not codec:
        return raw, "", None, "encoding_failed", "源文件无法无损解码"
    content = content.lstrip("\ufeff")
    content = re.sub(r"(<\?xml[^>]*encoding\s*=\s*['\"])[^'\"]+", r"\g<1>UTF-8", content, count=1)
    payload = content.encode("utf-8")
    parser = etree.XMLParser(resolve_entities=False, no_network=True, remove_comments=False, huge_tree=True)
    try:
        return raw, codec, etree.fromstring(payload, parser), "parsed", ""
    except etree.XMLSyntaxError:
        parser = etree.XMLParser(resolve_entities=False, no_network=True, recover=True, huge_tree=True)
        try:
            tree = etree.fromstring(payload, parser)
        except etree.XMLSyntaxError:
            tree = None
        errors = " | ".join(f"{x.line}:{x.column} {x.message}" for x in parser.error_log)
        return raw, codec, tree, "recovered" if tree is not None else "parse_failed", errors


def identities(stem, tag, attrs, path, owner):
    # 只有声明位置进入对应定义命名空间。嵌套对象使用自己的局部身份。
    family = CORE.get(stem)
    if family and not owner and attrs.get(family[1]):
        return family[0], attrs[family[1]]
    if (stem, tag) in {("zonelist", "zone"), ("fieldlist", "field")} and attrs.get("id"):
        return tag, attrs["id"]
    if tag == "fieldinfo" and ".field" in path.lower():
        return "field_info", path.rsplit("/", 1)[-1].split(".", 1)[0]
    if tag in {"addanimation", "animation"} and attrs.get("name"):
        return "animation", attrs["name"]
    if tag == "marker" and ".field" in path.lower() and attrs.get("id"):
        return "marker", path.rsplit("/", 1)[-1].split(".", 1)[0] + ":" + attrs["id"]
    for key in ATTR_ID:
        if attrs.get(key):
            return tag, attrs[key]
    return "", ""


def references(stem, tag, owner_kind, key, value, attrs):
    if key in {"meshname", "mesh_name"}:
        mesh_dir = attrs.get("mesh_path", attrs.get("meshpath", ""))
        if mesh_dir:
            yield "model", mesh_dir.rstrip("/\\") + "/" + value + ("" if value.lower().endswith(".elu") else ".elu")
        elif attrs.get("mesh_name_by_sex", "").lower() == "true":
            for sex in ("hm", "hf"):
                yield "model", f"Player/{sex}/{sex}_{value}.elu"
        else:
            yield "model", value
    elif key in {"icon", "filename", "file", "path"}:
        yield "asset", value
    elif MEDIA_PATH.search(value):
        yield "asset", value
    if owner_kind == "talent" and tag == "talent":
        if key.endswith("ani"):
            yield "motion", value
            yield "animation", value
        if key == "talentline" or re.fullmatch(r"(pre|require|next|prev).*talent.*", key):
            yield "talent", value
    if tag == "sequence" and key == "ani":
        yield "animation", value
    if key.endswith("effectname") or key == "effectname":
        yield "effect", value
    if key in {"bonename", "bone_name", "parent_name", "node_name"}:
        yield "attachment", value
    if key in {"skill", "talent", "talentid", "skillid"} or re.fullmatch(r"talent\d+", key):
        yield "talent", value
    if key in {"loot", "lootid", "loot_id", "drop_loot"}:
        yield "loot", value
    if key in {"quest", "questid", "quest_id", "nextquest", "prevquest"}:
        yield "quest", value
    if key in {"condition", "share_condition"} and tag in {"quest", "dialog", "objective", "reward"}:
        yield "condition", value
    if key in {"dialog", "dialogid", "incomplete_dialog", "start_dialog", "end_dialog"}:
        yield "dialog", value
    if key == "item" or key in {"itemid", "item_id", "costumeid", "reward_item", "destroy_item"} or re.fullmatch(r"(mat|item)\d+", key):
        yield "item", value
    if key == "npc" or re.fullmatch(r"npc(?:_?id|\d+)", key):
        yield "npc", value
    if key in {"field", "fieldid", "field_id", "target_field", "dest_field"} or re.fullmatch(r"field\d+", key):
        yield "field", value
    if key == "zone" or key in {"zoneid", "zone_id"}:
        yield "zone", value
    if key == "recipe":
        yield "recipe", value
    if re.fullmatch(r"buff\d+", key) or key in {"buff", "buffid"}:
        yield "buff", value
    if key == "id":
        if (stem in {"loot", "loot_global", "npcshop"} and tag == "item") or (stem == "item_droper" and tag == "item"):
            yield "item", value
        if (stem == "item_droper" or ".field" in stem) and tag == "npc":
            yield "npc", value
        if stem == "bpart_reward" and tag == "npc":
            yield "npc", value
        if stem == "craft" and tag == "recipe":
            yield "recipe", value
    if key in {"bgm", "fieldbgm"} or key.endswith("bgm"):
        yield "sound", value
    if owner_kind == "quest":
        objective = attrs.get("type", "").upper()
        if key == "param1" and tag in {"objective", "reward"}:
            target = {"DESTROY": "npc", "COLLECT": "item", "ITEM": "item"}.get(objective)
            if target:
                for token in value.split(","):
                    yield target, token
        if key == "marker" and attrs.get("field"):
            yield "marker", attrs["field"] + ":" + value
        if key == "rewarder" and tag == "rewards":
            parts = value.split(",")
            if len(parts) == 2:
                yield "field", parts[0]
                yield "npc", parts[1]


class Catalog:
    def __init__(self, db):
        self.db = db
        self.sources = {}
        self.definitions = defaultdict(list)
        self.asset_paths = defaultdict(list)
        self.asset_basenames = defaultdict(list)
        self.asset_stems = defaultdict(list)
        self.db.executescript("""
            CREATE TABLE files(path TEXT PRIMARY KEY, edition TEXT, family TEXT, status TEXT, encoding TEXT,
                sha256 TEXT, bytes INTEGER, xml_nodes INTEGER, diagnostics TEXT);
            CREATE TABLE nodes(key INTEGER PRIMARY KEY, file TEXT REFERENCES files(path), line INTEGER,
                parent INTEGER, owner INTEGER, family TEXT, category TEXT, source_id TEXT, tag TEXT,
                label TEXT, fields TEXT, text TEXT);
            CREATE TABLE assets(key INTEGER PRIMARY KEY, archive TEXT, path TEXT, bytes INTEGER, checksum INTEGER);
            CREATE TABLE links(node INTEGER, owner INTEGER, field TEXT, target_type TEXT, value TEXT,
                status TEXT, target_kind TEXT, targets TEXT, candidates INTEGER);
            CREATE TABLE project_ids(id TEXT PRIMARY KEY, type TEXT, purpose TEXT, source_registration TEXT,
                source_table TEXT, source_id TEXT, source_version TEXT, source_package TEXT, variant TEXT,
                body TEXT, source_match TEXT, source_keys TEXT);
        """)

    def assets(self, rows):
        self.db.executemany("INSERT INTO assets VALUES(?,?,?,?,?)", rows)
        for key, volume, path in self.db.execute("SELECT key,archive,path FROM assets"):
            name = normalized(path)
            self.asset_paths[name].append(key)
            self.asset_paths[normalized(volume) + "/" + name].append(key)
            self.asset_basenames[name.rsplit("/", 1)[-1]].append(key)
            self.asset_stems[PurePosixPath(name).stem].append((key, name))

    def document(self, name, edition, path, expected_size=None):
        stem = PurePosixPath(name.removesuffix(".bak")).stem.lower()
        family = CORE.get(stem, (stem, ""))[0]
        if not path.is_file() or (expected_size is not None and path.stat().st_size != expected_size):
            self.db.execute("INSERT INTO files VALUES(?,?,?,?,?,?,?,?,?)",
                            (name, edition, family, "extract_failed", "", "", 0, 0, "查阅提取日志"))
            return
        raw, encoding, root, state, errors = xml_source(path)
        self.db.execute("INSERT INTO files VALUES(?,?,?,?,?,?,?,?,?)",
                        (name, edition, family, state, encoding, hashlib.sha256(raw).hexdigest(), len(raw), 0, errors))
        if root is None:
            return
        count = 0
        stack = [(None, None, "")]
        for start, element in etree.iterwalk(root, events=("start", "end")):
            if not isinstance(element.tag, str):
                continue
            if start == "end":
                stack.pop()
                continue
            parent, ancestor, ancestor_kind = stack[-1]
            tag = etree.QName(element).localname.lower()
            attrs = {key.lower(): value for key, value in element.attrib.items()}
            kind, ident = identities(stem, tag, attrs, name, ancestor)
            label = attrs.get("name", attrs.get("title", attrs.get("comment", "")))
            content = (element.text or "").strip()
            cursor = self.db.execute("INSERT INTO nodes(file,line,parent,owner,family,category,source_id,tag,label,fields,text)"
                                     " VALUES(?,?,?,?,?,?,?,?,?,?,?)",
                                     (name, element.sourceline, parent, ancestor, family, kind, ident, tag, label,
                                      json.dumps(dict(element.attrib), ensure_ascii=False), content))
            key = cursor.lastrowid
            owner = ancestor or (key if ident else None)
            owner_kind = ancestor_kind or kind
            stack.append((key, owner, owner_kind))
            if ident and definition_file(kind, name):
                self.definitions[(kind, normalized(ident))].append((key, edition, name))
            count += 1
        self.db.execute("UPDATE files SET xml_nodes=? WHERE path=?", (count, name))

    def resolve(self, target, value, file, edition):
        value = normalized(value)
        if target == "attachment":
            return "挂点待骨骼验证", "", []
        if target == "animation":
            names = (value,) if value.startswith("arc_") else (value, "arc_" + value)
            keys = [entry[0] for name in names for entry in self.definitions.get(("animation", name), [])
                    if entry[2].lower().endswith(".elu.animation.xml")]
            if keys:
                return "动画别名候选", "nodes", keys
        if target in {"asset", "model", "sound", "animation"}:
            variants = [value]
            if value.startswith("data/"):
                variants.append(value.removeprefix("data/").split("/", 1)[-1])
            keys = sorted({key for variant in variants for key in self.asset_paths.get(variant, [])})
            if keys:
                return ("路径命中" if len(keys) == 1 else "多个归档候选"), "assets", keys
            keys = self.asset_basenames.get(value.rsplit("/", 1)[-1], [])
            if not keys and target != "asset":
                allowed = {"model": (".elu",), "sound": (".wav", ".ogg", ".mp3"),
                           "animation": (".ani", ".elu.animation.xml")}[target]
                keys = [key for key, name in self.asset_stems.get(value.rsplit("/", 1)[-1], [])
                        if name.endswith(allowed)]
            return ("名称候选" if keys else "待解析"), "assets", keys
        status, keys = resolve_definition(self.definitions.get((target, value), []), file, edition)
        return status, "nodes", keys

    def link(self, definitions):
        batch = []
        for key, file, owner, kind, ident, tag, raw, content, edition, family in definitions:
            stem = PurePosixPath(file.removesuffix(".bak")).stem.lower()
            attrs = json.loads(raw)
            normalized_attrs = {name.lower(): value for name, value in attrs.items()}
            pending = set()
            for field, value in attrs.items():
                for target, token in references(stem, tag, kind, field.lower(), value, normalized_attrs):
                    pending.add((field, target, token))
            if MEDIA_PATH.search(content):
                pending.add(("#text", "asset", content))
            if ident and owner is None:
                for target in COMPANIONS.get(kind, ()):
                    if (target, normalized(ident)) in self.definitions:
                        pending.add(("@同源ID", target, ident))
                prefix = LOCAL_NAMES.get(kind)
                if prefix:
                    localized_key = prefix + ident
                    if ("str", normalized(localized_key)) in self.definitions:
                        pending.add(("@本地化键", "str", localized_key))
            # 配方成品与物品同 ID 仅是候选，权威连接由配方的 item 字段确认。
            for field, target, token in sorted(pending):
                token = token.strip()
                if not token or token.lower() in {"0", "-1", "none", "null", "false"}:
                    continue
                status, target_kind, keys = self.resolve(target, token, file, edition)
                if keys == [key] and target == kind:
                    continue
                batch.append((key, owner or key, field, target, token, status, target_kind,
                              json.dumps(keys), len(keys)))
            if len(batch) >= 5000:
                self.db.executemany("INSERT INTO links VALUES(?,?,?,?,?,?,?,?,?)", batch)
                batch.clear()
        self.db.executemany("INSERT INTO links VALUES(?,?,?,?,?,?,?,?,?)", batch)


def write_csv(path, cursor):
    with path.open("w", newline="", encoding="utf-8-sig") as stream:
        writer = csv.writer(stream)
        writer.writerow([field[0] for field in cursor.description])
        writer.writerows(cursor)


def export(db, output):
    db.executescript("""
        CREATE INDEX node_source_id ON nodes(category,source_id);
        CREATE INDEX node_owner ON nodes(owner);
        CREATE INDEX node_parent ON nodes(parent);
        CREATE INDEX link_owner ON links(owner);
        CREATE INDEX link_node ON links(node);
        CREATE INDEX asset_path ON assets(path);
        CREATE TABLE link_targets AS SELECT l.rowid AS link, l.target_kind AS target_kind, j.value AS target
            FROM links l JOIN json_each(l.targets) j;
        CREATE INDEX reverse_link ON link_targets(target_kind,target);
        CREATE VIEW catalog AS SELECT n.key,n.category,n.source_id,n.label,f.edition,n.file,n.line,n.tag,
            n.owner,n.fields,n.text,f.status AS parse_status FROM nodes n JOIN files f ON n.file=f.path
            WHERE n.source_id<>'';
        CREATE VIEW dependencies AS SELECT l.owner,l.node,n.file,n.line,l.field,l.target_type,l.value,
            l.status,l.target_kind,l.targets,l.candidates FROM links l JOIN nodes n ON n.key=l.node;
    """)
    output.joinpath("明细").mkdir(exist_ok=True)
    for filename, query in {
        "文件与解析状态": "SELECT * FROM files",
        "源ID与名称": "SELECT * FROM catalog",
        "字段关联与候选": "SELECT * FROM dependencies",
        "归档资源": "SELECT * FROM assets",
        "项目ID映射": "SELECT * FROM project_ids",
    }.items():
        write_csv(output / "明细" / (filename + ".csv"), db.execute(query))
    metrics = {
        "files": db.execute("SELECT edition,status,count(*) FROM files GROUP BY edition,status ORDER BY edition,status").fetchall(),
        "types": db.execute("SELECT category,count(*) FROM catalog GROUP BY category ORDER BY count(*) DESC,category").fetchall(),
        "links": db.execute("SELECT status,count(*) FROM links GROUP BY status ORDER BY status").fetchall(),
        "tables": {name: db.execute(f"SELECT count(*) FROM {name}").fetchone()[0]
                   for name in ("files", "nodes", "catalog", "assets", "links", "project_ids")},
    }
    workbook = {"summary": metrics, "sheets": {}}
    base = "SELECT source_id,label,edition,file,line,key,parse_status FROM catalog"
    for label, condition in {
        "技能": "category='talent' AND (file LIKE 'GameServer/system/talent.xml' OR file LIKE 'Client/Data/system.mrf/talent%.xml')",
        "武器防具": "category='item' AND file='GameServer/system/xitem.xml' AND lower(json_extract(fields,'$.type')) IN ('weapon','armor')",
        "其他物品": "category='item' AND file='GameServer/system/xitem.xml' AND coalesce(lower(json_extract(fields,'$.type')),'') NOT IN ('weapon','armor')",
        "NPC与怪物": "category='npc' AND file='GameServer/system/npc.xml'",
        "配方": "category='recipe' AND file='GameServer/system/recipe.xml'",
        "任务": "category='quest' AND file='GameServer/system/quest.xml'",
        "地图": "category IN ('field','zone') AND edition='GameServer'",
    }.items():
        workbook["sheets"][label] = db.execute(base + " WHERE " + condition).fetchall()
    workbook["mapping"] = db.execute("SELECT id,type,purpose,source_registration,source_id,source_table,source_match FROM project_ids").fetchall()
    workbook["examples"] = db.execute("""
        SELECT n.source_id,n.category,d.field,d.target_type,d.value,d.status,d.file,d.line
        FROM dependencies d JOIN nodes n ON n.key=d.owner
        WHERE n.source_id IN ('190540','73000','62134900') AND n.file LIKE 'GameServer/system/%'
          AND n.file NOT LIKE '%/Strings/%'
        ORDER BY n.source_id,n.category,d.line
    """).fetchall()
    (output / "目录统计.json").write_text(json.dumps(metrics, ensure_ascii=False, indent=2), encoding="utf-8")
    (output / "工作簿数据.json").write_text(json.dumps(workbook, ensure_ascii=False), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", type=Path, default=PACKAGE)
    parser.add_argument("--probe", type=Path, default=PROBE)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    stage = args.output / "source_catalog.build.sqlite"
    stage.unlink(missing_ok=True)
    with sqlite3.connect(stage) as db:
        db.execute("PRAGMA journal_mode=DELETE")
        catalog = Catalog(db)
        rows = list(index_rows(args.probe / "fileindex.txt"))
        catalog.assets(rows)
        server = args.package / "服务端/服务端/serverbr"
        if not server.is_dir():
            raise FileNotFoundError(server)
        for service in sorted(server.iterdir()):
            for area in sorted(service.iterdir()) if service.is_dir() else ():
                if area.is_dir() and area.name.lower() in SAFE_DIRS:
                    for path in sorted(area.rglob("*")):
                        if path.is_file() and path.name.lower().endswith((".xml", ".xml.bak")) and not PRIVATE.search(path.name):
                            edition = service.name
                            name = path.relative_to(server).as_posix()
                            if any(part.lower() == "strings" for part in path.relative_to(service).parts[:-1]):
                                edition += "/Strings"
                            if path.name.lower().endswith(".bak"):
                                edition += "/backup"
                            catalog.document(name, edition, path)
        print("服务端文件已收录", flush=True)
        client_xml = set()
        for _, volume, path, size, _ in rows:
            if not path.lower().endswith(".xml") or PRIVATE.search(path):
                continue
            source = args.probe / "maintenance_xml" / volume / path
            name = f"Client/{volume}/{path}"
            if name not in client_xml:
                catalog.document(name, "Client", source, size)
                client_xml.add(name)
        print(f"客户端 XML 文件目录已收录 {len(client_xml):,} 条", flush=True)
        catalog.link(db.execute("""
            SELECT n.key,n.file,n.owner,coalesce(o.category,n.category),n.source_id,n.tag,n.fields,n.text,f.edition,n.family
            FROM nodes n JOIN files f ON f.path=n.file LEFT JOIN nodes o ON o.key=n.owner
        """))
        print("结构化关联已提取", flush=True)
        db.execute("CREATE INDEX node_registration ON nodes(file,source_id)")
        with (ROOT / "共享/ids/registry.csv").open(encoding="utf-8-sig", newline="") as stream:
            for row in csv.DictReader(stream):
                table, ident = row["source_table"], row["source_id"]
                matches = db.execute("""SELECT key FROM nodes WHERE source_id=?
                    AND (file=? OR file=? OR file=?) ORDER BY key""",
                                     (ident, "GameServer/" + table, "Client/Data/system.mrf/" + table, table)).fetchall()
                picked = "候选匹配" if matches else (
                    "项目原创或尚未登记来源" if not table else "组合键、外部来源或待人工核对")
                db.execute("INSERT INTO project_ids VALUES(?,?,?,?,?,?,?,?,?,?,?,?)",
                           (row["id"], row["type"], row["purpose"], row["status"], table, ident,
                            row["source_version"], row["source_package"], "", json.dumps(row, ensure_ascii=False),
                            picked, json.dumps([entry[0] for entry in matches])))
        export(db, args.output)
        print("CSV、查询索引和工作簿数据已写入，正在校验数据库", flush=True)
        assert db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
    db.close()
    stage.replace(args.output / "source_catalog.sqlite")


if __name__ == "__main__":
    main()
