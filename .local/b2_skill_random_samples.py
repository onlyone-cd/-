import json
import random
import sys
from pathlib import Path

sys.path.insert(0, "tools/a1_freeport")
from export_b2_config import read_source

seed = 20261201
rng = random.Random(seed)
server = Path(sys.argv[1])
local = Path(".local")
project = local / "raiderz_conversion/a1_map"
catalog = json.loads((local / "gameplay_source_catalog/skill_test_groups.json").read_text(encoding="utf-8"))
combat = json.loads((project / "b2_combat_config.json").read_text(encoding="utf-8"))
raw = {}
for node in read_source(server / "system/talent.xml").findall("TALENT"):
    if node.get("UseOnlyGM", "").lower() != "true" and node.get("TalentLine"):
        raw.setdefault((node.get("Style"), node.get("TalentLine"), node.get("Rank", "1")), []).append(node.attrib)

def key(case):
    return case["style"], case["line"], case["rank"]

sample = []
seen = set()
for group, rows in {**catalog["weapon"], "common": catalog["common"], "pending": catalog["pending"]}.items():
    if not rows:
        print("EMPTY_WEAPON_GROUP", group)
        continue
    take = rng.sample([row for row in rows if key(row) not in seen], 9 if group in ("common", "pending") else 7)
    sample.extend((group, row) for row in take)
    seen.update(map(key, take))
assert len(sample) == len(seen) == 60

results = []
for group, case in sample:
    style, line, rank = key(case)
    source = raw.get((style, line, rank), [])
    expected = {(x["id"], x.get("WeaponAllowed", "")) for x in source}
    actual = {(x["id"], x["weapon_allowed"]) for x in case["source_rows"]}
    rules = [x for x in combat["source_skill_rules"].get(line, {}).get(rank, []) if x["style"] == style]
    expected_rules = {
        (x["id"], x.get("WeaponAllowed", ""), float(x.get("CoolTime", "0")), x.get("CooltimeLine", ""),
         x.get("ComboTalentLine", ""), float(x["ComboStartTime"]) if "ComboStartTime" in x else None,
         x.get("PrevComboTalentLine", "")) for x in source
    }
    actual_rules = {
        (x["source_id"], ",".join(x["weapon_forms"]), x["cooldown_seconds"], x["cooldown_group"],
         x["next_line"], x["combo_start_seconds"], ",".join(x["previous_lines"])) for x in rules
    }
    ok = bool(source) and expected == actual and expected_rules == actual_rules
    result = {"group": group, "line": line, "rank": rank, "sources": sorted(expected), "ok": ok}
    if group == "pending":
        result["pending_reason"] = case["reason"]
    results.append(result)
    print("PASS" if ok else "FAIL", group, line, rank, ",".join(sorted(i for i, _ in expected)), result.get("pending_reason", ""))

runtime = []
for weapon in ("1hs", "1hb"):
    picks = [(skill, rng.choice(sorted(ranks))) for skill, ranks in
             rng.sample(sorted(combat["defender_combo_ranks"].items()), 4)]
    runtime.extend({"weapon": weapon, "skill": skill, "rank": rank} for skill, rank in picks)
buffs = [{"weapon": weapon, "rank": rng.randrange(1, 4)} for weapon in ("1hs", "1hb")]
(local / "b2_skill_random_samples.json").write_text(json.dumps(
    {"seed": seed, "source": results, "runtime": runtime, "buffs": buffs}, indent=2), encoding="utf-8")
print("SOURCE_SAMPLE", sum(r["ok"] for r in results), "/", len(results), "seed", seed)
sys.exit(0 if all(r["ok"] for r in results) else 1)
