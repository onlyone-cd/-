import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "@oai/artifact-tool";

const folder = path.resolve(process.argv[2]);
const data = JSON.parse(await readFile(path.join(folder, "装备流派数据.json"), "utf8"));
const workbook = Workbook.create();
let tableIndex = 0;

function addSheet(name, headers, rows, widths) {
  const sheet = workbook.worksheets.add(name);
  sheet.showGridLines = false;
  sheet.getRangeByIndexes(0, 0, 1, headers.length).values = [headers];
  for (let offset = 0; offset < rows.length; offset += 1200) {
    const part = rows.slice(offset, offset + 1200);
    sheet.getRangeByIndexes(offset + 1, 0, part.length, headers.length).values = part;
  }
  const range = `A1:${String.fromCharCode(64 + headers.length)}${rows.length + 1}`;
  const table = sheet.tables.add(range, true, `EquipmentStyles${++tableIndex}`);
  table.style = "TableStyleMedium2";
  table.showFilterButton = true;
  const header = sheet.getRangeByIndexes(0, 0, 1, headers.length);
  header.format.fill = "#20394B";
  header.format.font.color = "#FFFFFF";
  header.format.font.bold = true;
  header.format.rowHeight = 26;
  widths.forEach((width, index) => {
    sheet.getCell(0, index).format.columnWidth = width;
  });
  sheet.freezePanes.freezeRows(1);
  return sheet;
}

const guide = addSheet("查阅说明", ["项目", "记录数", "读法"], [
  ["范围", data.sheets["武器"].length + data.sheets["防具盾牌饰品"].length, "指定美服 GameServer 物品主表恢复解析所得的全部武器与防具类记录，含盾和饰品、测试条目。"],
  ["武器", data.sheets["武器"].length, "按形态、原 ID、品质或词条筛选。武器伤害区间保留原值。"],
  ["防具盾牌饰品", data.sheets["防具盾牌饰品"].length, "按装备部位、甲种、力量、敏捷、智力、护甲等直接比较。"],
  ["外观装备", data.sheets["外观装备"].length, "一并保留带属性或触发效果的原外观记录，逐件可查四维与原词条。"],
  ["流派标签", null, "主四维显示单件最高的四维点数，并列会同时显示。其余标签来自正向词条，可用文本包含筛选或直接排序。"],
  ["流派示例", null, "64034608、64034609、64034610 是 40 级同档板甲头，分别偏力量、敏捷和智力。"],
  ["套装与触发", data.sheets["套装与触发"].length, "按装备原 ID 查套装件数和 Buff，含未匹配引用。配装时另看触发条件与正负方向。"],
  ["源口径", null, "装备词条与穿戴条件来自 xitem.xml 和 conditions_item.xml。Buff 来自 buff.xml，状态为 " + data.buff_status + "。"],
  ...Object.entries(data.counts).sort((first, second) => second[1] - first[1])
    .map(([tag, count]) => [tag, count, "命中该标签的装备记录数，多标签可以重叠。"]),
], [27, 14, 92]);
guide.getRange("A2:C9").format.wrapText = true;
guide.getRange("A2:C9").format.rowHeight = 33;
const headers = ["原ID", "原始名称", "部位", "形态或甲种", "原品质", "流派参考标签", "力量", "敏捷", "智力", "体质",
  "护甲 AP", "MagicAP", "额外生命", "额外能量", "物理最小", "物理最大", "法术最小", "法术最大",
  "物理暴击修正", "法术暴击修正", "原非零词条", "条件ID", "原穿戴条件", "关联套装ID", "触发Buff", "xitem 行"];
for (const name of ["武器", "防具盾牌饰品", "外观装备"]) {
  addSheet(name, headers, data.sheets[name], [16, 38, 14, 17, 17, 46, 11, 11, 11, 11, 12, 12, 13, 13, 13, 13, 13, 13, 17, 17, 73, 13, 45, 23, 15, 13]);
}
addSheet("套装与触发", ["装备原ID", "关系", "套装ID", "所需件数", "Buff ID", "词条参考标签", "原非零词条",
  "Buff关联状态", "引用文件", "引用原行", "buff.xml 行"], data.sheets["套装与触发"], [18, 15, 15, 14, 15, 41, 75, 17, 23, 13, 13]);

const file = await SpreadsheetFile.exportXlsx(workbook);
await file.save(path.join(folder, "奇兵_全装备流派目录.xlsx"));
for (const [name, range] of [["查阅说明", "A1:C13"], ["武器", "A1:J6"], ["防具盾牌饰品", "A1:J6"], ["外观装备", "A1:J6"], ["套装与触发", "A1:K6"]]) {
  const preview = await workbook.render({ sheetName: name, range, format: "png", scale: 0.8 });
  await writeFile(path.join(folder, `预览_${name}.png`), new Uint8Array(await preview.arrayBuffer()));
}
