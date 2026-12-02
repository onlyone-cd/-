import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "@oai/artifact-tool";

const output = path.resolve(process.argv[2]);
const data = JSON.parse(await readFile(path.join(output, "工作簿数据.json"), "utf8"));
const workbook = Workbook.create();
let tableNumber = 0;

function addSheet(name, headers, rows, widths, filter = true) {
  const sheet = workbook.worksheets.add(name);
  sheet.showGridLines = false;
  sheet.tabColor = filter ? "#247C78" : "#20394B";
  sheet.getRangeByIndexes(0, 0, 1, headers.length).values = [headers];
  for (let offset = 0; offset < rows.length; offset += 2000) {
    const block = rows.slice(offset, offset + 2000);
    sheet.getRangeByIndexes(offset + 1, 0, block.length, headers.length).values = block;
  }
  if (filter && rows.length) {
    const range = `A1:${String.fromCharCode(64 + headers.length)}${rows.length + 1}`;
    const table = sheet.tables.add(range, true, `SourceRows${++tableNumber}`);
    table.style = "TableStyleMedium2";
    table.showFilterButton = true;
  }
  const header = sheet.getRangeByIndexes(0, 0, 1, headers.length);
  header.format.fill = "#20394B";
  header.format.font.color = "#FFFFFF";
  header.format.font.bold = true;
  header.format.rowHeight = 24;
  widths.forEach((width, column) => {
    sheet.getCell(0, column).format.columnWidth = width;
  });
  sheet.freezePanes.freezeRows(1);
  return sheet;
}

const countLabels = {
  files: "文件覆盖", nodes: "XML 元素", catalog: "带原 ID 或名称的记录",
  assets: "归档索引记录", links: "结构化字段关联", project_ids: "项目注册 ID",
};
addSheet("开始", ["查阅项", "操作与说明", "行数"], [
  ["按原 ID 查", "打开技能、武器防具、NPC 与怪物、配方、任务等页，筛选原 ID。", null],
  ["查具体依赖", "打开同目录的明细或本机查询入口。目录行键可以定位整条记录。", null],
  ["核对原版本", "同 ID 可能来自客户端、服务端和副本，先核对来源和行号。", null],
  ["判断证据状态", "名称候选、跨版本候选和待解析项需要进一步核对。", null],
  ["项目采用状态", "项目注册表显示现有登记状态，转换和实机证据另查开发台账。", null],
  ["数据范围", "本工作簿收录常用主表。其余版本、局部对象和全部归档记录可在明细查询。", null],
  ...Object.entries(data.summary.tables).map(([key, count]) => [countLabels[key], key, count]),
], [29, 76, 18], false);
addSheet("关联示例", ["源 ID", "类别", "源字段", "关联类型", "引用值", "解析状态", "出处文件", "行号"],
  data.examples, [16, 18, 23, 17, 38, 23, 54, 10]);
for (const [name, rows] of Object.entries(data.sheets)) {
  addSheet(name, ["原 ID", "原名或代号", "来源版本", "出处文件", "行号", "目录行键", "解析状态"],
    rows, [16, 45, 23, 64, 11, 16, 18]);
}
addSheet("项目ID", ["项目 ID", "类型", "用途", "登记状态", "原 ID", "源表", "目录映射"],
  data.mapping, [28, 18, 44, 20, 24, 46, 34]);
addSheet("类别覆盖", ["源类别", "带 ID 或名称的记录数"], data.summary.types, [40, 36]);
addSheet("文件覆盖", ["来源版本", "解析状态", "文件数"], data.summary.files, [34, 27, 16]);
addSheet("关联覆盖", ["解析状态", "关联数"], data.summary.links, [34, 20]);

workbook.recalculate();
const inspected = await workbook.inspect({ kind: "table", range: "开始!A1:C13", tableMaxRows: 13 });
console.log(inspected.ndjson);
const preview = await workbook.render({ sheetName: "开始", range: "A1:C13", scale: 1, format: "png" });
await writeFile(path.join(output, "工作簿预览.png"), new Uint8Array(await preview.arrayBuffer()));
const file = await SpreadsheetFile.exportXlsx(workbook);
await file.save(path.join(output, "奇兵_ID维护目录.xlsx"));
