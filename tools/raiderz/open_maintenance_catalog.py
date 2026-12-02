"""按源 ID、项目 ID、动作名或资源路径查询本机维护目录。"""

import argparse
import json
import sqlite3
import tkinter as tk
from pathlib import Path
from tkinter import messagebox, ttk


DATABASE = (Path(__file__).resolve().parents[2] / "outputs/raiderz-maintenance-20261129/source_catalog.sqlite")


def search(db, term, category=""):
    pattern = "%" + term.replace("!", "!!").replace("%", "!%").replace("_", "!_") + "%"
    sources = db.execute("""
        SELECT 'nodes' AS kind,key,category,source_id,label,edition,file,line FROM catalog
        WHERE (source_id = ? COLLATE NOCASE OR (?=0 AND (source_id LIKE ? ESCAPE '!' OR label LIKE ? ESCAPE '!')))
          AND (?='' OR category=?)
        ORDER BY source_id = ? COLLATE NOCASE DESC,
          CASE edition WHEN 'GameServer' THEN 0 WHEN 'Client' THEN 1 ELSE 2 END,category,file,line
        LIMIT 250
    """, (term, term.isdecimal(), pattern, pattern, category, category, term)).fetchall()
    if category:
        return sources
    project = db.execute("""
        SELECT 'project',id,type,id,purpose,source_registration,source_table,NULL
        FROM project_ids WHERE id=? COLLATE NOCASE OR (?=0 AND id LIKE ? ESCAPE '!') LIMIT 40
    """, (term, term.isdecimal(), pattern)).fetchall()
    assets = db.execute("""
        SELECT 'assets',key,'archive',path,'','Client',archive,NULL FROM assets
        WHERE path LIKE ? ESCAPE '!' LIMIT 70
    """, (pattern,)).fetchall() if not term.isdecimal() else []
    translations = db.execute("""
        SELECT 'nodes',key,category,source_id,json_extract(fields,'$.string'),edition,file,line
        FROM catalog WHERE category='str' AND json_extract(fields,'$.string') LIKE ? ESCAPE '!'
          AND file LIKE '%/lang/en_US/%' LIMIT 70
    """, (pattern,)).fetchall() if not term.isdecimal() else []
    recovery = db.execute("""
        SELECT 'raw',r.key,r.tag,r.source_id,'恢复待核对',f.edition,r.file,r.line
        FROM recovery_candidates r JOIN files f ON f.path=r.file
        WHERE r.source_id=? COLLATE NOCASE LIMIT 120
    """, (term,)).fetchall()
    return project + sources + translations + recovery + assets


def verify_catalog(db):
    for term in ("190540", "73000", "62134900", "107081", "S_190540", "item_arrowhead01.png"):
        assert search(db, term), term
    expectations = (
        ("talent.xml", "190540", "icon", "Data/Interface/icon/item_arrowhead01.png"),
        ("talent_ext.xml", "190540", "ProjectileEffectName", "arrow_projectile"),
        ("xitem.xml", "73000", "mesh_name", "weapons/1hd_07.elu"),
        ("xitem.xml", "62134900", "mesh_name", "Player/hf/hf_heavy_scale.elu"),
        ("xitem.xml", "62134900", "mesh_name", "Player/hm/hm_heavy_scale.elu"),
        ("recipe.xml", "73000", "mat1", "50011"),
        ("recipeNPC.xml", "73000", "NPC1", "3003"),
        ("quest.xml", "107081", "param1", "10019"),
    )
    for file, ident, field, value in expectations:
        assert db.execute("""
            SELECT 1 FROM nodes n JOIN links l ON l.owner=n.key
            WHERE n.file=? AND n.source_id=? AND l.field=? AND l.value=?
        """, ("GameServer/system/" + file, ident, field, value)).fetchone(), (file, ident, field, value)
    targets = db.execute("""
        SELECT DISTINCT source.file
        FROM nodes n JOIN links l ON l.owner=n.key JOIN link_targets t ON t.link=l.rowid
        JOIN nodes source ON source.key=t.target
        WHERE n.file='GameServer/system/recipeNPC.xml' AND n.source_id='73000' AND l.field='NPC1'
    """).fetchall()
    assert targets == [("GameServer/system/npc.xml",)], targets
    print("维护查询 6 项、源关联 8 项、定义表及反向索引 1 项通过")


class Browser:
    def __init__(self, root, db):
        self.root = root
        self.db = db
        self.root.title("《渊猎》奇兵源目录")
        self.root.geometry("1220x810")
        self.root.minsize(900, 630)
        self.root.columnconfigure(0, weight=1)
        self.root.rowconfigure(1, weight=1)
        bar = ttk.Frame(root, padding=10)
        bar.grid(row=0, column=0, sticky="ew")
        bar.columnconfigure(1, weight=1)
        ttk.Label(bar, text="原 ID、项目 ID、动作或资源名").grid(row=0, column=0, padx=(0, 10))
        self.term = ttk.Entry(bar)
        self.term.grid(row=0, column=1, sticky="ew", padx=(0, 10))
        self.term.bind("<Return>", self.run_search)
        categories = [""] + [row[0] for row in db.execute("SELECT DISTINCT category FROM catalog ORDER BY category")]
        self.category = ttk.Combobox(bar, values=categories, state="readonly", width=20)
        self.category.current(0)
        self.category.grid(row=0, column=2, padx=(0, 10))
        ttk.Button(bar, text="查询", command=self.run_search).grid(row=0, column=3)
        self.status = ttk.Label(bar, text="输入 190540、73000、62134900 或任意原 ID。双击关联可以跳到目标。")
        self.status.grid(row=1, column=0, columnspan=4, sticky="w", pady=(7, 0))
        panes = ttk.PanedWindow(root, orient="vertical")
        panes.grid(row=1, column=0, sticky="nsew", padx=10, pady=(0, 10))
        self.result = self.make_table(panes, ("类别", "ID 或路径", "名称", "来源", "源文件", "行"), (120, 170, 300, 140, 350, 45))
        self.result.bind("<<TreeviewSelect>>", self.show_selected)
        detail = ttk.Frame(panes)
        detail.rowconfigure(0, weight=1)
        detail.columnconfigure(0, weight=1)
        self.details = tk.Text(detail, height=10, wrap="word", state="disabled", padx=8, pady=8)
        scroll = ttk.Scrollbar(detail, command=self.details.yview)
        self.details.configure(yscrollcommand=scroll.set)
        self.details.grid(row=0, column=0, sticky="nsew")
        scroll.grid(row=0, column=1, sticky="ns")
        panes.add(detail, weight=1)
        self.links = self.make_table(panes, ("方向", "源字段", "类型", "引用值", "状态", "候选"),
                                     (62, 150, 115, 460, 150, 65))
        self.links.bind("<Double-1>", self.jump)
        self.term.focus_set()
        self.result_keys = {}
        self.link_keys = {}

    @staticmethod
    def make_table(parent, columns, widths):
        frame = ttk.Frame(parent)
        frame.rowconfigure(0, weight=1)
        frame.columnconfigure(0, weight=1)
        table = ttk.Treeview(frame, columns=columns, show="headings", selectmode="browse")
        for column, width in zip(columns, widths):
            table.heading(column, text=column)
            table.column(column, width=width)
        vertical = ttk.Scrollbar(frame, command=table.yview)
        horizontal = ttk.Scrollbar(frame, command=table.xview, orient="horizontal")
        table.configure(yscrollcommand=vertical.set, xscrollcommand=horizontal.set)
        table.grid(row=0, column=0, sticky="nsew")
        vertical.grid(row=0, column=1, sticky="ns")
        horizontal.grid(row=1, column=0, sticky="ew")
        parent.add(frame, weight=2)
        return table

    def run_search(self, _event=None):
        term = self.term.get().strip()
        if not term:
            return
        self.show_results(search(self.db, term, self.category.get()))

    def show_results(self, rows):
        self.result.delete(*self.result.get_children())
        self.result_keys = {self.result.insert("", "end", values=row[2:]): row[:2] for row in rows}
        selection = self.result.get_children()
        self.status.configure(text=f"显示 {len(rows)} 条。匹配过多时，可填完整 ID 或选择类别缩小范围。")
        if selection:
            self.result.selection_set(selection[0])
        else:
            self.set_detail("没有匹配项。核对源版本、原 ID 或归档路径。")
            self.links.delete(*self.links.get_children())

    def set_detail(self, text):
        self.details.configure(state="normal")
        self.details.delete("1.0", "end")
        self.details.insert("1.0", text)
        self.details.configure(state="disabled")

    def show_selected(self, _event=None):
        selection = self.result.selection()
        if not selection or selection[0] not in self.result_keys:
            return
        kind, key = self.result_keys[selection[0]]
        self.links.delete(*self.links.get_children())
        self.link_keys.clear()
        if kind == "raw":
            path, line, text = self.db.execute(
                "SELECT file,line,raw_line FROM recovery_candidates WHERE key=?", (key,)).fetchone()
            self.set_detail(f"{path}:{line}\n恢复待核对。该行可能在注释中、未生效或因 XML 语法无法读取。\n\n{text}")
            return
        if kind == "project":
            data, state, targets = self.db.execute(
                "SELECT body,source_match,source_keys FROM project_ids WHERE id=?", (key,)).fetchone()
            self.set_detail(state + "\n" + json.dumps(json.loads(data), ensure_ascii=False, indent=2))
            self.add_link("源定义", "登记来源", "nodes", key, state, json.loads(targets))
            return
        if kind == "nodes":
            file, line, fields, content, state, owner, parent = self.db.execute("""
                SELECT n.file,n.line,n.fields,n.text,f.status,n.owner,n.parent FROM nodes n
                JOIN files f ON n.file=f.path WHERE n.key=?
            """, (key,)).fetchone()
            self.set_detail(f"{file}:{line}   [{state}]   目录行键 {key}\n"
                            + json.dumps(json.loads(fields), ensure_ascii=False, indent=2)
                            + ("\n原文本：" + content if content else ""))
            if owner:
                self.add_link("上级", "定义归属", "nodes", str(owner), "文件结构", [owner])
            if parent and parent != owner:
                self.add_link("上级", "父节点", "nodes", str(parent), "文件结构", [parent])
            children = self.db.execute("""SELECT key,tag,source_id,label FROM nodes WHERE parent=? LIMIT 200""", (key,))
            for child, tag, ident, label in children:
                self.add_link("下级", tag, "nodes", ident or label, "文件结构", [child])
            direct = self.db.execute("""
                SELECT field,target_type,value,status,target_kind,targets FROM links
                WHERE node=? OR owner=? ORDER BY node,field LIMIT 400
            """, (key, key))
            for field, type_, value, link_state, target_kind, targets in direct:
                self.add_link("引用", field, type_, value, link_state, json.loads(targets), target_kind)
        else:
            archive, path, size, checksum = self.db.execute(
                "SELECT archive,path,bytes,checksum FROM assets WHERE key=?", (key,)).fetchone()
            self.set_detail(f"{archive}/{path}\n大小 {size:,} 字节   源索引校验值 {checksum}   资源行键 {key}")
        reverse = self.db.execute("""
            SELECT l.node,n.category,n.source_id,l.field,l.status FROM link_targets t
            JOIN links l ON t.link=l.rowid JOIN nodes n ON n.key=l.node
            WHERE t.target_kind=? AND t.target=? LIMIT 250
        """, (kind, key))
        for source, category, ident, field, state in reverse:
            self.add_link("被引用", field, category, ident or str(source), state, [source], "nodes")

    def add_link(self, direction, field, category, value, state, keys, kind="nodes"):
        iid = self.links.insert("", "end", values=(direction, field, category, value, state, len(keys)))
        self.link_keys[iid] = (kind, keys)

    def jump(self, event):
        row = self.links.identify_row(event.y)
        kind, keys = self.link_keys.get(row, ("", []))
        if not keys:
            return
        placeholders = ",".join("?" for _ in keys[:300])
        query = (f"SELECT 'assets',key,'archive',path,'','Client',archive,NULL FROM assets WHERE key IN ({placeholders})"
                 if kind == "assets" else
                 f"""SELECT 'nodes',n.key,coalesce(nullif(n.category,''),n.tag),n.source_id,n.label,f.edition,n.file,n.line
                     FROM nodes n JOIN files f ON n.file=f.path WHERE n.key IN ({placeholders})""")
        self.show_results(self.db.execute(query, keys[:300]).fetchall())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", type=Path, default=DATABASE)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if not args.database.is_file():
        raise FileNotFoundError(args.database)
    with sqlite3.connect(args.database.resolve().as_uri() + "?mode=ro", uri=True) as db:
        if args.check:
            verify_catalog(db)
            return
        root = tk.Tk()
        Browser(root, db)
        root.mainloop()


if __name__ == "__main__":
    main()
