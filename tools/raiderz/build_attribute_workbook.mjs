import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { SpreadsheetFile, Workbook } from "@oai/artifact-tool";

const output = path.resolve(process.argv[2]);
const data = JSON.parse(await readFile(path.join(output, "属性表数据.json"), "utf8"));
const workbook = Workbook.create();
const previews = [];

function addSheet(name, headers, rows, widths, previewRows = 6) {
  const sheet = workbook.worksheets.add(name);
  sheet.showGridLines = false;
  sheet.getRangeByIndexes(0, 0, 1, headers.length).values = [headers];
  for (let offset = 0; offset < rows.length; offset += 2500) {
    const block = rows.slice(offset, offset + 2500);
    sheet.getRangeByIndexes(offset + 1, 0, block.length, headers.length).values = block;
  }
  const lastColumn = String.fromCharCode(64 + headers.length);
  const table = sheet.tables.add(`A1:${lastColumn}${rows.length + 1}`, true, `AttributeRows${previews.length + 1}`);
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
  previews.push([name, `A1:${lastColumn}${Math.min(rows.length + 1, previewRows)}`]);
  return sheet;
}

const overview = [
  ["力量／敏捷／智力／体质", "装备直加，镶嵌、套装和部分技能经 Buff 生效。旧源码用力量算近战，力量与敏捷算远程，智力算法术，体质算生命。", "龙骑兵板甲手套 62134900：力量 +4、体质 +9、生命 +297。力量宝石 30005200 → Buff 1005200：力量 +9。"],
  ["暴击率", "物理、法术和通用加成分列。技能可设置是否允许暴击；部分效果修改目标受到暴击的判定。", "亡者长剑 70040：ModCriticalAmp=0.02。Stone Armor 13200：ModCriticalPhysicForMe=-0.03。"],
  ["暴击伤害", "技能和 Buff 可改物理／法术暴击伤害。装备主表有分类字段，已读取的记录里这些分类字段均为零。镶嵌可通过 Buff 影响它。", "No Mercy 23000：ModCriticalPhysicDamageAmp=0.05。Buff 2001100：ModCriticalPhysicDamageAmpForMe=-0.024。"],
  ["物理／法术输出", "武器各有伤害区间。技能和 Buff 可修正伤害，另有技能伤害区间和 ApplyRate。", "海盗之剑 73000：物理 22–29，法术 16–20。Magic Affinity 53700：ModMagicAtkAmp=0.04。"],
  ["护甲／法防", "防具提供 AP、MagicAP。旧源码可确认 AP 进入护甲减伤；指定美服的 MagicAP 最终换算待同版验证。", "龙骑兵板甲手套 62134900：AP 780、MagicAP 260。补给盾 7：AP 32、MagicAP 26。"],
  ["能量／体力／治疗", "装备与 Buff 能改上限或恢复。技能可消耗 EN、STA，Buff 可按周期消耗或按比例恢复。旧源码以智力算基础能量，基础体力返回固定 100。", "龙骑兵板甲手套 62134900：能量上限 +5。原弓技 190540：STACost=5。"],
  ["攻速／施法速度／移速", "Buff 可改攻速和施法速度。装备、强化等级配置及 Buff 有移速字段，普通、战斗和骑乘分别存在。", "Cyclone Strike 11406 → Buff 1120：ModAttackSpeed=0.10。施法 Buff 2030：ModCastSpeed=0.01。霜狼头巾 62500：移速 0.01。"],
  ["冷却", "有单招冷却、共享冷却组、竞技场重置与触发冷却。此次清点未核实常驻通用冷却缩减属性。", "原弓技 190540：CoolTime=0.7 秒。"],
  ["格挡", "技能设能否格挡、部分／完美格挡和破防。旧源码的 Defense Mastery 与盾牌／武器状态进入格挡判定。", "Defense Mastery 10301–10303：ExtraPassive=GUARD。装备主表未核实非零常驻 ModGuardRate。"],
  ["闪避与命中", "有近战、远程、法术的 Buff 修正，还有逐招闪避难度和动作窗口。旧源码按攻击类别读取 Buff，并在限定条件下计算敏捷贡献。", "Blur Buff 3000：ModMeleeDodgeAmp=0.05。装备可从宝石等间接影响，需核对 Buff 关联。"],
  ["元素防护与输出", "火、冰、雷、毒、圣、暗有分项。原表区分抗性点、元素护甲字段、承伤倍率、武器附伤，不能混为一个百分比。", "皮盔 9900022：火抗 ModFR=50。Buff 1011：ModDefFireAmp=-0.30。"],
  ["控制判定", "技能和 Buff 分别写抵抗类型、难度、受击重量等。旧源码用目标 CHA 或对应元素抗性参与判定；装备、技能和 Buff 有 ModCHA。", "Buff 1001 的 ResistType=CHA、ResistDifficulty=220。常驻统一控制抗性面板待核实。"],
  ["怎样查全量", "按属性组和原 ID 筛物品、技能、Buff。按字段查精确计数；查 Buff 来源可反搜施加技能、物品、镶嵌和套装。强化逐件见同目录 CSV。", "技能表含怪物、测试、动作与奇兵玩家记录；相关 ID 未经习得资格筛选。原值保留正负与单位口径。"],
  ["数据口径", "指定完整版 GameServer/system 的八个 XML，本表统计选定属性字段。一般跳过零值，判定开关与难度保留显式零或 False。", "三份 XML 用既有目录恢复解析；覆盖页记录原文件 SHA-256 和诊断。独立旧源码仅用于核对公式。"],
];
const guide = addSheet("属性总览", ["属性", "影响方式", "源包例子与核对结果"], overview, [24, 66, 70], 15);
guide.getRange("A2:C15").format.wrapText = true;
guide.getRange("A2:C15").format.rowHeight = 51;
addSheet("字段统计", ["属性组", "来源", "原字段", "影响方式", "记录数", "样例原ID", "样例原值", "原文件", "样例行"], data.fields, [18, 17, 34, 54, 13, 25, 18, 29, 12]);
const directHeaders = ["属性组", "原ID或档位", "原名", "源类别或槽位", "原字段与值", "生效条件或记录设置", "原文件", "原文件行"];
for (const name of ["物品属性", "技能属性", "Buff属性", "强化与元素附魔"]) {
  addSheet(name, directHeaders, data.sheets[name], [18, 26, 35, 26, 70, 67, 25, 13]);
}
addSheet("Buff来源关联", ["来源类别", "源原ID", "源原名", "引用字段", "Buff原ID", "Buff原名", "目标效果", "触发条件或套装部件", "源文件", "源文件行", "Buff文件行"], data.sheets["Buff来源关联"], [15, 18, 30, 23, 17, 30, 75, 75, 24, 13, 14]);
addSheet("文件覆盖", ["文件", "解析状态", "编码", "扫描记录数", "含目标字段的记录", "有字段的不同原ID或档位", "SHA-256", "解析诊断摘录"], data.coverage, [29, 17, 14, 17, 25, 29, 67, 63], 9);

const file = await SpreadsheetFile.exportXlsx(workbook);
await file.save(path.join(output, "奇兵_属性影响来源表.xlsx"));
for (const [sheetName, range] of previews) {
  const preview = await workbook.render({ sheetName, range, scale: 0.8, format: "png" });
  await writeFile(path.join(output, `预览_${sheetName}.png`), new Uint8Array(await preview.arrayBuffer()));
}
