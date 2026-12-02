import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createHash, randomUUID } from "node:crypto";
import { mkdtemp, readFile, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";

const [godot, project, mode] = process.argv.slice(2);
const flow = mode === "flow";
const dir = await mkdtemp(path.join(tmpdir(), "yuanlie-preset-"));
const save = path.join(dir, "assets.json");
const key = randomUUID();
const visualKey = randomUUID();
const { sha256 } = JSON.parse(await readFile(path.join(project, "shared_collision.json"), "utf8"));
const payload = JSON.stringify({
  inventories: {}, equipment: { test_a: {
    1: { item_id: "I_62134900", slot: "hands" },
    2: { item_id: "test_head", slot: "head" },
  } }, gold: {}, slots: { test_a: { hands: "1", head: "2" } }, tutorials: {},
  rewards: {}, commands: {}, resolved_events: {}, sequence: 0, equipment_sequence: 2,
  combat_sequence: 0, remaining_normal_wave: 1, workshop_open: false, positions: {},
  growth: { test_a: { mastery: {}, learned: { S_0003: 3 }, level: 40, weapon_id: "W_0001",
    weapons: { W_0001: "starter", W_0002: "book" } },
    ...(flow ? { test_b: { mastery: {}, learned: { S_0003: 3 }, level: 0, weapon_id: "W_0002", weapons: { W_0002: "starter" } } } : {}) },
});
await writeFile(save, JSON.stringify({ schema: 3, revision: 1, payload,
  sha256: createHash("sha256").update("3:1:" + payload).digest("hex") }));
const server = spawn(godot, ["--path", project, "--headless", "--", "--b2-network", "--b2-world",
  "--b2-normal", "--c1-tutorial", "--c3-storage", "--playable", "--play-growth", "--play-bow",
  ...(flow ? ["--play-trial", "--play-flow-kits"] : []),
  "--b0-socket", "server", "0", save, key, visualKey], { windowsHide: true });
let ws;
let log = "";
server.stdout.on("data", bytes => { log += bytes; });
server.stderr.on("data", bytes => { log += bytes; });
const sleep = (ms) => new Promise(resolve => setTimeout(resolve, ms));
try {
  for (let i = 0; i < 200 && !/B0_LISTEN (\d+)/.test(log); i++) await sleep(50);
  const match = log.match(/B0_LISTEN (\d+)/);
  assert.ok(match, log);
  ws = new WebSocket("ws://127.0.0.1:" + match[1]);
  const messages = [];
  ws.addEventListener("message", event => messages.push(JSON.parse(event.data)));
  await new Promise((resolve, reject) => {
    ws.addEventListener("open", resolve, { once: true });
    ws.addEventListener("error", reject, { once: true });
  });
  async function command(message, expect) {
    ws.send(JSON.stringify(message));
    for (let i = 0; i < 90; i++) {
      const index = messages.findIndex(expect);
      if (index >= 0) return messages.splice(index, 1)[0];
      await sleep(30);
    }
    throw Error(JSON.stringify({ message, messages: messages.slice(-5), log: log.slice(-600) }));
  }
  const request = (type, id, data = {}) => command({ type, command_id: id, ...data }, x => x.command_id === id);
  const query = () => command({ type: "C2S_AssetQuery" }, x => x.type === "S2C_AssetSnapshot");
  await command({ type: "C2S_Hello", version: "1.0", collision_sha256: sha256, resume_key: key },
    x => x.type === "S2C_Welcome");
  if (flow) {
    const first = await query();
    assert.equal(Object.keys(first.equipment).length, 14);
    assert.deepEqual(Object.values(first.growth.equipment_loadouts).map(x => x.label), ["力量配装", "敏捷配装", "均衡配装"]);
    const wear = await request("C2S_SwitchWeapon", "1", { weapon_id: "W_0001", preset_slot: "1" });
    assert.equal(wear.equipment_preset_applied, true);
    const equipped = await query();
    assert.equal(equipped.stats.strength, 177); assert.equal(equipped.stats.toughness_physical_reduction, 0.03); assert.equal(equipped.growth.definition.flow.sword_rank_step, 0.35);
    assert.equal(equipped.health.current, equipped.health.maximum);
    assert.equal(equipped.health.maximum, 5267);
    const comparison = await command({ type: "C2S_ArmorComparison" }, x => x.type === "S2C_ArmorComparison");
    assert.deepEqual(comparison.rows.map(x => x.damage), [800, 400, 400, 408, 736, 712, 680, 640]);
    assert.equal(comparison.fire_with, 12.84);
    await sleep(2200);
    const bow = await request("C2S_SwitchWeapon", "2", { weapon_id: "W_0002", preset_slot: "2" });
    assert.equal(bow.equipment_preset_applied, true); assert.equal((await query()).stats.toughness_physical_reduction, 0.03);
    const snapshot = await command({ type: "C2S_Ping" },
      x => x.type === "S2C_StateSync" && typeof x.combat_target === "string" && x.combat_target !== "");
    const target = snapshot.combat_target;
    const event = name => x => x.event?.type === name && x.event?.actor === "test_a";
    await command({ type: "C2S_Attack", bow_phase: "aim" }, event("bow_basic_aim"));
    await command({ type: "C2S_Attack", bow_phase: "release", target }, event("bow_basic_aim_end"));
    await sleep(250);
    assert.equal(messages.some(event("arrow_fired")), false);
    await command({ type: "C2S_Attack", bow_phase: "aim" }, event("bow_basic_aim"));
    await sleep(850);
    await command({ type: "C2S_Attack", bow_phase: "release", target }, event("bow_basic_aim_end"));
    const arrow = await command({ type: "C2S_Ping" }, event("arrow_fired"));
    assert.equal(arrow.event.source_action_id, "106001");
    assert.ok(arrow.event.flight_seconds > 0);
    console.log("UNIFIED ARMOR AND SOURCE BOW NETWORK PASS");
  } else {
  assert.equal((await request("C2S_SaveEquipmentPreset", "1", { weapon_id: "W_0001", preset_slot: "1" })).item_count, 2);
  assert.equal((await request("C2S_SwitchWeapon", "2", { weapon_id: "W_0002" })).equipment_preset_applied, false);
  assert.equal((await request("C2S_Equip", "3", { equipment_id: "1", unequip: true })).type, "S2C_EquipResult");
  assert.equal((await request("C2S_SaveEquipmentPreset", "4", { weapon_id: "W_0002", preset_slot: "2" })).item_count, 1);
  assert.equal((await request("C2S_SwitchWeapon", "5", { weapon_id: "W_0001" })).code, "weapon_switch_busy");
  const until = Date.now() + 4500;
  let success = false;
  for (let id = 6; Date.now() < until; id++) {
    const result = await request("C2S_SwitchWeapon", String(id), { weapon_id: "W_0001" });
    if (result.equipment_preset_applied) {
      success = true;
      break;
    }
    assert.equal(result.code, "weapon_switch_busy");
    await sleep(170);
  }
  assert.ok(success);
  assert.equal((await request("C2S_SaveEquipmentPreset", "200", { weapon_id: "W_0001", preset_slot: "3" })).preset_slot, "3");
  assert.equal((await request("C2S_SaveEquipmentPreset", "201", { weapon_id: "W_0001", preset_slot: "4" })).code, "invalid_equipment_preset_slot");
  const current = await query();
  assert.deepEqual(current.slots, { hands: "1", head: "2" });
  assert.equal(current.growth.level, 40);
  assert.equal(current.growth.weapon_id, "W_0001");
  assert.equal(current.growth.equipment_loadout_capacity, 3);
  for (const slot of ["1", "2", "3"]) assert.equal(current.growth.equipment_loadouts[slot].slots.head, "2");
  assert.equal(Object.keys(current.equipment).length, 2);
  const saved = JSON.parse(JSON.parse(await readFile(save, "utf8")).payload);
  assert.deepEqual(saved.slots.test_a, current.slots);
  assert.deepEqual(saved.growth.test_a.equipment_loadouts, current.growth.equipment_loadouts);
  }
  console.log("EQUIPMENT PRESET NETWORK PASS");
  ws.close();
  const client = spawn(godot, ["--path", project, "--", "--play-client", "ws://127.0.0.1:" + match[1],
    "--play-check", "--play-hunt-demo", "--play-bow", ...(flow ? ["--play-flow-kits"] : []), "--play-check-equipment-preset"], {
    env: { ...process.env, YUANLIE_PLAY_KEY: visualKey }, stdio: "inherit",
  });
  const timer = setTimeout(() => client.kill(), 30000);
  const code = await new Promise(resolve => client.once("exit", resolve));
  clearTimeout(timer);
  assert.equal(code, 0);
} finally {
  ws?.close();
  server.kill();
}

