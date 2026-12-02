extends RefCounted

# 本机战斗样板只结算事件。距离与角的瞄准点是灰盒测试几何。
const REACH := 3.0
const FACING_LIMIT := 0.5
const BUG_ARMOR_FACTOR := {"W_0001": 1.2, "W_0002": 1.2, "W_0003": 0.9, "W_0004": 1.3,
	"W_0005": 1.2, "W_0006": 0.9, "W_0007": 0.9, "W_0008": 1.3}
var params: Dictionary
var definitions: Dictionary
var monsters := {}
var attacks := {}
var last_source_acts := {}
var source_skill_rules := {}
var source_skill_ready_ticks := {}
var arrows: Array[Dictionary] = []
var area_spells: Array[Dictionary] = []
var sequence := 0
var part_break_enabled := true


static func physical_armor_factor(attacker_level: int, victim_level: int, armor: int, victim_is_player: bool) -> float:
	# 独立奇兵源码 GLevelFactorTable / GDefenseFactorCalculator 的物理护甲因子。
	var level_factor := source_level_factor(victim_level, attacker_level)
	var level_multiplier := 1.0 + (level_factor - 5) * (0.1 if level_factor >= 5 else 0.05)
	var factor := float(attacker_level * 200) / (armor + attacker_level * 200.0) * level_multiplier
	return maxf(snappedf(factor, 0.01), 0.2 if victim_is_player else 0.0)


static func source_level_factor(actor_level: int, target_level: int) -> int:
	var difference := actor_level - target_level
	return clampi(6 - difference, 0, 5) if difference >= 0 else mini(4 - difference, 10)


static func player_dodge_percent(attack: Dictionary, attacker: Dictionary, victim: Dictionary) -> float:
	if int(attack.dodge_difficulty) == 255 or victim.get("stunned", false):
		return 0.0
	var category: String = attack.category
	var difficulty := (255.0 - float(attack.dodge_difficulty)) / 4.0
	var level := (source_level_factor(attacker.level, victim.level) - 10) * 0.3
	var attack_dex := snappedf((float(attacker.dexterity) - 60.0) * 0.0005, 0.01) * 100.0
	var defense_dex := 0.0
	if victim.get("allows_dex_dodge", true):
		defense_dex = snappedf((float(victim.dexterity) - 60.0) * 0.0005, 0.01) * 100.0
	var dodge_amp := float(victim.get("dodge_amp", {}).get(category, 0.0)) * 100.0
	var hit_amp := float(attacker.get("hit_amp", {}).get(category, 0.0)) * 100.0
	var chance := snappedf(clampf(difficulty + level + defense_dex - attack_dex + dodge_amp, 0.0, 100.0), 0.01)
	return clampf(chance - hit_amp, 0.0, 100.0)


static func physical_damage_taken(damage: int, attacker_level: int, victim_level: int, armor: int,
		extra_reduction := 0.0) -> int:
	var factor := physical_armor_factor(attacker_level, victim_level, armor, true)
	return maxi(1, roundi(damage * maxf(0.2, factor * (1.0 - extra_reduction))))


static func source_monster_physical_factor(attacker_level: int, weapon_id: String, monster: Dictionary) -> float:
	# 当前开放的五种原怪均为虫类护甲。武器物理分类取同版武器表，系数取原防御表的虫类列。
	var material_factor: float = BUG_ARMOR_FACTOR.get(weapon_id, 1.0) if monster.armor_type == "bug" else 1.0
	return physical_armor_factor(maxi(1, attacker_level), int(monster.source_level),
		int(monster.armor_points), false) * material_factor


static func finalize_damage(damage: float) -> int:
	# 校正浮点尾差，避免 100 × 4.1 的 409.99999999999994 少扣 1。
	return floori(maxf(0.0, damage) + 0.000000001)


static func fire_resist_reference(points: int, difficulty: int) -> float:
	# 隔离对照固定等级和品质修正为零。结果是效果抵抗率。
	return elemental_resist_percent(points, difficulty, 1, 1, 1.0)


static func elemental_resist_percent(points: int, difficulty: int, attacker_level: int, victim_level: int,
		attacker_grade_modifier: float) -> float:
	var base := (255.0 - difficulty) / 4.0
	var level := (source_level_factor(attacker_level, victim_level) - 5) * 2.0
	var grade := snappedf(2.5 * (1.0 - attacker_grade_modifier * attacker_grade_modifier), 0.01)
	var defense := snappedf((points - 60.0) / 11.0, 0.01)
	return snappedf(clampf(base + level + grade + defense, 0.0, 100.0), 0.01)


static func resolve_attribute_hit(damage: float, category: String, attacker: Dictionary, victim: Dictionary,
		resist: Dictionary, critical_enabled: bool, resist_roll: float, critical_roll: float) -> Dictionary:
	var resist_percent := 0.0
	var result := {"damage": damage, "critical": false, "resisted": "", "resist_percent": 0.0}
	if category == "magic" and not resist.is_empty():
		var points := int(victim.get("resists", {}).get(resist.type, 0))
		resist_percent = elemental_resist_percent(points, int(resist.difficulty), attacker.level, victim.level,
			float(attacker.get("grade_modifier", 1.0)))
		result.resist_percent = resist_percent
		if resist_roll < resist_percent:
			result.resisted = resist.method
			if resist.method == "binary":
				result.damage = 0.0
				return result
			# 参考旧版部分抵抗，命中时以抵抗百分比作为剩余伤害因子。
			result.damage *= resist_percent / 100.0
	var grade := float(victim.get("grade_modifier", 1.0))
	var chance := (5 - source_level_factor(attacker.level, victim.level)) * 0.6 + snappedf(1.0 - grade * grade, 0.01)
	var base_key := "base_magic_critical_percent" if category == "magic" else "base_physical_critical_percent"
	chance += float(attacker.get(base_key, 0.0))
	if critical_enabled and critical_roll < clampf(chance, 0.0, 100.0):
		result.critical = true
		result.damage *= 1.5
	return result


func configure(config: Dictionary) -> void:
	params = config.params
	definitions = config.definitions
	source_skill_rules = config.get("source_skill_rules", {})


func spawn(role: String, point: Vector2) -> String:
	sequence += 1
	var id := str(sequence)
	var hp := int(definitions.get(role, {}).get("hp", params.get("monster_hp_" + role, 0)))
	monsters[id] = {"role": role, "point": point, "hp": hp,
		"part_damage": 0, "broken": false, "respawn_at": -1}
	return id


func start_attack(actor: String, target: String, aim: Vector2, tick: int, damage := -1.0, skill_id := "",
		weapon_id := "", bow := {}, timing := {}, skill_rank := 0) -> bool:
	var monster: Dictionary = monsters.get(target, {})
	if (not timing.get("area", false) and (monster.is_empty() or monster.hp <= 0)) or aim.is_zero_approx() or attacks.has(actor):
		return false
	last_source_acts.erase(actor)
	var active := ticks(params.atk_windup)
	var window := ticks(params.atk_active)
	var duration := active + window + ticks(params.atk_recovery)
	if not timing.is_empty():
		active = ticks(timing.hit_seconds)
		window = 1
		duration = ticks(timing.duration_seconds)
	attacks[actor] = {"actor": actor, "target": target, "aim": aim.normalized(), "active": tick + active, "window": window,
		"ends": tick + duration, "hit": false, "source_action_id": timing.get("source_action_id", ""),
		"damage": float(params.char_atk) if damage < 0.0 else damage, "skill_id": skill_id,
		"weapon_id": weapon_id, "skill_rank": skill_rank, "bow": bow, "shots": 0}
	if timing.has("hit_capsule"):
		attacks[actor].hit_capsule = timing.hit_capsule
	if timing.has("basic_impacts"):
		var impacts: Array[Dictionary] = []
		for impact: Dictionary in timing.basic_impacts:
			impacts.append({"tick": tick + ticks(impact.seconds), "capsule": impact.capsule})
		attacks[actor].basic_impacts = impacts
		attacks[actor].stop_after_hit = timing.get("stop_after_hit", false)
	if not bow.is_empty() and bow.has("shot_gap") and not skill_id.is_empty():
		attacks[actor].ends += ticks(bow.shot_gap)
	return true


func source_skill_rule(line: String, rank: int, weapon_form: String) -> Dictionary:
	var matches: Array[Dictionary] = []
	for rule: Dictionary in source_skill_rules.get(line, {}).get(str(rank), []):
		if weapon_form in rule.weapon_forms:
			matches.append(rule)
	return matches[0] if matches.size() == 1 else {}


func start_source_skill(actor: String, target: String, aim: Vector2, tick: int, line: String,
		rank: int, weapon_form: String, damage: float, timing: Dictionary, skill_id := "", weapon_id := "") -> bool:
	var rule := source_skill_rule(line, rank, weapon_form)
	if rule.is_empty() or timing.get("source_action_id") != rule.source_id:
		return false
	var previous := source_skill_active(actor, tick)
	if not source_skill_block_reason(actor, rule, tick, previous).is_empty():
		return false
	var was_attacking := attacks.erase(actor)
	if not start_attack(actor, target, aim, tick, damage, skill_id, weapon_form if weapon_id.is_empty() else weapon_id, {}, timing, rank):
		if was_attacking:
			attacks[actor] = previous
		return false
	attacks[actor].source_skill_rule = rule
	attacks[actor].act_tick = tick
	mark_source_skill_act(actor, rule, tick)
	return true


func source_skill_active(actor: String, tick: int) -> Dictionary:
	if attacks.has(actor):
		return attacks[actor]
	var finished: Dictionary = last_source_acts.get(actor, {})
	return finished if tick == int(finished.get("ends", -1)) else {}


func source_skill_block_reason(actor: String, rule: Dictionary, tick: int, active: Dictionary) -> String:
	var ready: Dictionary = source_skill_ready_ticks.get(actor, {})
	if tick < int(ready.get("line:" + rule.line, 0)) \
			or (not rule.cooldown_group.is_empty() and tick < int(ready.get("group:" + rule.cooldown_group, 0))):
		return "cooldown"
	var previous: Dictionary = active.get("source_skill_rule", {})
	var follows: bool = not previous.is_empty() and previous.next_line == rule.line \
		and previous.line != rule.line and previous.combo_start_seconds != null
	if follows and not rule.previous_lines.is_empty() and previous.line not in rule.previous_lines:
		follows = false
	if follows and (tick < int(active.act_tick) + ticks(float(previous.combo_start_seconds)) or tick > int(active.ends)):
		follows = false
	if not rule.previous_lines.is_empty() and not follows:
		return "combo_required"
	if not active.is_empty() and tick < int(active.ends) and not follows:
		return "action_busy"
	return ""


func mark_source_skill_act(actor: String, rule: Dictionary, tick: int) -> void:
	var ready: Dictionary = source_skill_ready_ticks.get_or_add(actor, {})
	var until := tick + ticks(float(rule.cooldown_seconds)) if float(rule.cooldown_seconds) > 0.0 else tick
	ready["line:" + rule.line] = until
	if not rule.cooldown_group.is_empty():
		ready["group:" + rule.cooldown_group] = until


func advance(tick: int, positions: Dictionary, resolve_contact: Callable = Callable(),
		resolve_arrow: Callable = Callable(), resolve_damage: Callable = Callable(),
		resolve_area: Callable = Callable(), resolve_bow_path: Callable = Callable()) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var pending := arrows
	arrows = []
	for arrow in pending:
		if tick < arrow.impact_tick:
			arrows.append(arrow)
		elif arrow.contact >= 0 and (arrow.get("source_action_id", "").is_empty() or positions.has(arrow.actor)):
			settle_hit(arrow.actor, arrow, tick, arrow.contact, events, resolve_damage)
	advance_area_spells(tick, positions, resolve_area, resolve_damage, events)
	for actor: String in attacks.keys():
		var attack: Dictionary = attacks[actor]
		if not positions.has(actor) or tick >= int(attack.ends):
			if positions.has(actor) and tick == int(attack.ends) and attack.has("source_skill_rule"):
				last_source_acts[actor] = attack
			attacks.erase(actor)
			continue
		if attack.bow.has("project_bow"):
			if tick >= int(attack.active) and attack.shots < int(attack.bow.get("shots", 1)) and resolve_bow_path.is_valid():
				fire_project_bow(attack, positions[actor], tick, resolve_bow_path, events)
			continue
		var monster: Dictionary = monsters.get(attack.target, {})
		if monster.is_empty() or monster.hp <= 0:
			continue
		if attack.get("area_action", false):
			continue
		if not attack.bow.is_empty():
			if attack.bow.has("source_action_id"):
				if tick >= int(attack.active) and attack.shots == 0:
					fire_guided_arrow(actor, attack, tick, resolve_arrow, events)
				continue
			if tick >= int(attack.active) and attack.shots < (1 if attack.skill_id.is_empty() else 2):
				var shot: Dictionary = resolve_arrow.call(actor, attack.target, attack.bow.reach)
				attack.shots += 1
				attack.active = tick + ticks(attack.bow.shot_gap)
				var flight: float = maxf(shot.from.distance_to(shot.to) / float(attack.bow.speed), 1.0 / Engine.physics_ticks_per_second)
				arrows.append({"actor": actor, "target": attack.target, "weapon_id": attack.weapon_id,
					"skill_id": attack.skill_id, "damage": attack.damage, "contact": shot.contact,
					"skill_rank": attack.skill_rank,
					"source_action_id": attack.source_action_id,
					"impact_tick": tick + ticks(flight)})
				events.append({"type": "arrow_fired", "actor": actor, "instance": attack.target,
					"source_action_id": attack.source_action_id,
					"from_cm": point_cm(shot.from), "to_cm": point_cm(shot.to), "flight_seconds": flight})
			continue
		if attack.has("basic_impacts"):
			var impacts: Array = attack.basic_impacts
			if not impacts.is_empty() and tick >= int(impacts[0].tick):
				var impact: Dictionary = impacts.pop_front()
				attack.hit_capsule = impact.capsule
				var basic_contact := int(resolve_contact.call(actor, attack.target, attack.aim, monster.broken)) \
					if resolve_contact.is_valid() else graybox_contact(positions[actor], attack.aim, monster)
				if basic_contact >= 0:
					settle_hit(actor, attack, tick, basic_contact, events, resolve_damage)
					if attack.stop_after_hit:
						impacts.clear()
			continue
		if attack.hit or tick < int(attack.active) or tick >= int(attack.active) + int(attack.window):
			continue
		var contact := -1
		if resolve_contact.is_valid():
			contact = int(resolve_contact.call(actor, attack.target, attack.aim, monster.broken))
		else:
			contact = graybox_contact(positions[actor], attack.aim, monster)
		if contact < 0:
			continue
		attack.hit = true
		settle_hit(actor, attack, tick, contact, events, resolve_damage)
	for id: String in monsters.keys():
		var monster: Dictionary = monsters[id]
		if monster.respawn_at < 0 or tick < monster.respawn_at:
			continue
		monsters.erase(id)
		var fresh := spawn(monster.role, monster.point)
		events.append({"type": "respawn", "instance": fresh, "previous": id, "tick": tick})
	return events


func fire_project_bow(attack: Dictionary, origin: Vector3, tick: int, resolve_path: Callable,
		events: Array[Dictionary]) -> void:
	var bow: Dictionary = attack.bow
	var angles: Array = [-float(bow.angle), 0.0, float(bow.angle)] if bow.mode == "scatter" else [0.0]
	var weights: Array = bow.get("weights", [1.0])
	var share := 1.0 / float(angles.size() * int(bow.get("shots", 1)))
	attack.shots += 1
	attack.active = tick + ticks(bow.shot_gap)
	for degrees: float in angles:
		var direction: Vector3 = bow.direction.rotated(Vector3.UP, deg_to_rad(degrees))
		var path: Dictionary = resolve_path.call(attack.actor, origin, direction, bow.reach, weights.size())
		for index in mini(path.contacts.size(), weights.size()):
			var hit: Dictionary = path.contacts[index]
			var flight := maxf(path.from.distance_to(hit.point) / float(bow.speed), 1.0 / Engine.physics_ticks_per_second)
			arrows.append({"actor": attack.actor, "target": hit.target, "weapon_id": attack.weapon_id,
				"skill_id": attack.skill_id, "skill_rank": attack.skill_rank, "damage": attack.damage * share * float(weights[index]),
				"contact": hit.contact, "impact_tick": tick + ticks(flight), "shot_tick": tick,
				"attacker_level": bow.attacker_level, "bow_effect": bow})
		events.append({"type": "arrow_fired", "actor": attack.actor, "instance": attack.target, "tick": tick,
			"from_cm": point_cm(path.from), "to_cm": point_cm(path.to), "bow_effect": bow.mode,
			"flight_seconds": maxf(path.from.distance_to(path.to) / float(bow.speed), 1.0 / Engine.physics_ticks_per_second)})


func queue_area_spell(actor: String, profile: Dictionary, origin: Vector3, spell: Dictionary, tick: int) -> void:
	var attack: Dictionary = attacks[actor]
	attack.area_action = true
	var area := attack.duplicate()
	area.origin = origin
	area.spell = spell
	area.profile = profile
	area.impacts = []
	area.targets_hit = {}
	for impact: Dictionary in profile.impacts:
		area.impacts.append({"tick": tick + ticks(impact.seconds), "capsule": impact.capsule})
	area_spells.append(area)


func advance_area_spells(tick: int, positions: Dictionary, resolve_area: Callable,
		resolve_damage: Callable, events: Array[Dictionary]) -> void:
	var pending: Array[Dictionary] = []
	for area: Dictionary in area_spells:
		if not positions.has(area.actor) or not resolve_area.is_valid():
			continue
		while not area.impacts.is_empty() and tick >= int(area.impacts[0].tick):
			var impact: Dictionary = area.impacts.pop_front()
			var contacts: Dictionary = resolve_area.call(area, impact.capsule)
			for target: String in contacts:
				if area.targets_hit.has(target) and not area.profile.separate_hits:
					continue
				if not area.targets_hit.has(target) and int(area.profile.target_limit) > 0 \
						and area.targets_hit.size() >= int(area.profile.target_limit):
					continue
				area.targets_hit[target] = true
				var hit := area.duplicate()
				hit.target = target
				settle_hit(area.actor, hit, tick, contacts[target], events, resolve_damage)
		if not area.impacts.is_empty():
			pending.append(area)
	area_spells = pending


func fire_guided_arrow(actor: String, attack: Dictionary, tick: int, resolve_arrow: Callable,
		events: Array[Dictionary]) -> void:
	attack.shots = 1
	var shot: Dictionary = resolve_arrow.call(actor, attack.target, attack.bow.flight_reach, attack.bow.height)
	var flight := maxf(shot.from.distance_to(shot.to) / float(attack.bow.speed), 1.0 / Engine.physics_ticks_per_second)
	var arrow := {"actor": actor, "target": attack.target, "weapon_id": attack.weapon_id,
		"skill_id": attack.skill_id, "source_action_id": attack.source_action_id,
		"skill_rank": attack.skill_rank, "damage": attack.damage, "contact": shot.contact,
		"impact_tick": tick + ticks(flight), "shot_tick": tick}
	if attack.bow.has("spell"):
		arrow.spell = attack.bow.spell
	arrows.append(arrow)
	events.append({"type": "arrow_fired", "actor": actor, "instance": attack.target, "tick": tick,
		"source_action_id": attack.source_action_id, "from_cm": point_cm(shot.from), "to_cm": point_cm(shot.to),
		"flight_seconds": flight, "guided": int(shot.contact) >= 0,
		"spell_element": attack.bow.get("spell", {}).get("resist", {}).get("type", "")})


func settle_hit(actor: String, attack: Dictionary, tick: int, contact: int, events: Array[Dictionary],
		resolve_damage: Callable) -> void:
	var monster: Dictionary = monsters.get(attack.target, {})
	if monster.is_empty() or monster.hp <= 0:
		return
	var bow: Dictionary = attack.get("bow_effect", {})
	if bow.has("bleed"):
		var direct := attack.duplicate()
		direct.damage *= float(bow.bleed[0])
		for index in range(1, bow.bleed.size()):
			var periodic := attack.duplicate()
			periodic.damage *= float(bow.bleed[index])
			periodic.erase("bow_effect")
			periodic.impact_tick = tick + ticks(float(index))
			periodic.periodic = true
			periodic.contact = 0
			arrows.append(periodic)
		attack = direct
	var definition: Dictionary = definitions[monster.role]
	var outcome: Dictionary = resolve_damage.call(attack) if resolve_damage.is_valid() else {"damage": attack.damage}
	# 先算完倍率和减伤，每次实际命中只在扣血前取整一次。
	var damage := finalize_damage(float(outcome.damage))
	monster.hp = maxi(0, int(monster.hp) - damage)
	var hit := {"type": "hit", "actor": actor, "instance": attack.target, "hp": monster.hp, "tick": tick,
		"damage": damage, "skill_id": attack.skill_id}
	hit.merge(outcome)
	if not attack.weapon_id.is_empty():
		hit.weapon_id = attack.weapon_id
	if int(attack.get("skill_rank", 0)) > 0:
		hit.skill_rank = attack.skill_rank
	if not attack.get("source_action_id", "").is_empty():
		hit.source_action_id = attack.source_action_id
	if attack.has("shot_tick"):
		hit.shot_tick = attack.shot_tick
	if attack.get("periodic", false):
		hit.periodic = true
	if bow.has("slow") and damage > 0:
		var previous: Dictionary = monster.get("bow_slow", {})
		var factor := 1.0 - float(bow.slow)
		if tick >= int(previous.get("ends", 0)) or factor <= float(previous.factor):
			monster.bow_slow = {"factor": factor, "ends": tick + ticks(bow.slow_seconds)}
	events.append(hit)
	if part_break_enabled and contact == 1 and monster.role == "elite" and not monster.broken:
		monster.part_damage += damage
		if monster.part_damage >= params.bpart_threshold_horn:
			monster.broken = true
			events.append({"type": "part_break", "instance": attack.target, "part": definition.part,
				"source_pool": definition.part_pool, "tick": tick})
	if monster.hp == 0:
		monster.respawn_at = tick + ticks(params.monster_respawn)
		events.append({"type": "death", "instance": attack.target, "source_pool": definition.death_pool,
			"monster_level": int(definition.get("source_level", 0)), "tick": tick,
			"starter_hunt": definition.get("starter_hunt", false)})


func point_cm(point: Vector3) -> Array:
	return [roundi(point.x * 100.0), roundi(point.y * 100.0), roundi(point.z * 100.0)]


func can_hit(origin: Vector2, aim: Vector2, target: Vector2, facing: float) -> bool:
	var offset := target - origin
	return offset.length_squared() <= REACH * REACH and offset.normalized().dot(aim) >= facing


func graybox_contact(origin: Vector2, aim: Vector2, monster: Dictionary) -> int:
	var point: Vector2 = monster.point
	if monster.role == "elite" and not monster.broken and can_hit(origin, aim, point + Vector2(-0.6, 0), 0.97):
		return 1
	return 0 if can_hit(origin, aim, point, FACING_LIMIT) else -1


func ticks(seconds: float) -> int:
	return ceili(seconds * Engine.physics_ticks_per_second - 0.00001)
