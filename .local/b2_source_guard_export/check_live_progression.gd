extends SceneTree

const SERVICE = preload("res://c1_reward_probe.gd")
const SOURCE := "107003"

func _initialize() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://c1_reward_config.json"))
	var s := SERVICE.new()
	s.growth_config = config.growth.duplicate(true)
	s.growth_config.staged_book_ranks.merge(s.growth_config.early_book_ranks)
	for skill: String in s.growth_config.early_book_ranks:
		var shared: Dictionary = s.growth_config.shared_skill_wear.get_or_add(skill, {})
		for rank: String in s.growth_config.early_book_ranks[skill]:
			shared[rank] = s.growth_config.early_book_ranks[skill][rank].weapon_ids
	s.early_guide_enabled = true
	s.staged_books_enabled = true
	if not s.apply_live_progression():
		fail("configuration")
		return
	var p := s.growth_state("a")
	var intro: String = s.growth_config.intro_id
	if actual(s, "0", 99.9) != intro:
		fail("weapon introduction")
		return
	p.weapons.W_0001 = "book"
	var guide := s.early_book_guide("a")
	var weapon: String = guide.book_id
	var common: String = guide.common_book_id
	if weapon.is_empty() or common.is_empty() or guide.weapon_rate != 2.0 or guide.common_rate != 0.1:
		fail(str(guide))
		return
	if actual(s, "1", 2.1) != "" or actual(s, "1", 0.0) != "" or actual(s, "2", 2.0) != common or actual(s, "3", 1.999) != weapon:
		fail("roll caps and idempotency")
		return
	s.rewards.clear()
	var green: Dictionary = s.book_definition(weapon)
	green.book_quality = "green"
	if actual(s, "4", 0.999) != weapon:
		fail("green roll below boundary")
		return
	s.rewards.clear()
	if actual(s, "5", 1.0) != common:
		fail("green roll at boundary")
		return
	var w: Dictionary = s.book_definition(weapon)
	p.mastery.W_0001 = 49999
	s.inventories.a = {weapon:1, common:2}
	if s.learn_skill("a", {"command_id":"1","skill_id":w.skill_id,"rank":1}).get("type") == "S2C_LearnSkillResult":
		fail("weapon below threshold")
		return
	p.mastery.W_0001 = 50000
	if s.learn_skill("a", {"command_id":"2","skill_id":w.skill_id,"rank":1}).get("type") != "S2C_LearnSkillResult":
		fail("weapon threshold")
		return
	var next: Dictionary = s.skill_rank(w.skill_id, 2)
	if next.mastery_required != 100000:
		fail("rank 2")
		return
	for ranks in s.growth_config.staged_book_ranks.values():
		for book in ranks.values():
			if not book.weapon_id.is_empty() and int(book.mastery_required) != 50000 * int(book.rank):
				fail("rank configuration")
				return
	var c: Dictionary = s.book_definition(common)
	p.common_xp = 199900
	var first_hit := {"instance":"deceased","type":"hit","actor":"a","weapon_id":"W_0001","skill_id":w.skill_id,"skill_rank":1}
	s.apply_combat_event(first_hit)
	s.apply_combat_event(first_hit.merged({"periodic":true,"skill_id":""}, true))
	s.apply_combat_event(first_hit.merged({"actor":"b","skill_id":"","weapon_id":"W_0002"}, true))
	s.award_kill_experience({"instance":"deceased","monster_level":10})
	s.award_kill_experience({"instance":"deceased","monster_level":10})
	if p.common_xp != 200000 or s.learn_skill("a", {"command_id":"3","skill_id":c.skill_id,"rank":1}).get("type") != "S2C_LearnSkillResult" or p.common_xp != 0:
		fail("common XP award or spending")
		return
	if p.skill_mastery[w.skill_id] != 101 or s.growth_state("b").mastery.W_0002 != 101 or s.growth_state("b").common_xp != 100:
		fail("participant attribution")
		return
	for level in [1, 8, 25, 50, 60]:
		var instance := "level" + str(level)
		s.apply_combat_event(first_hit.merged({"instance":instance,"actor":"c","skill_id":"","weapon_id":"W_0001"}, true))
		var previous := int(s.growth_state("c").get("common_xp", 0))
		s.award_kill_experience({"instance":instance,"monster_level":level})
		if int(s.growth_state("c").common_xp) - previous != mini(level * 10, 500):
			fail("level curve")
			return
	p.trial_state = "active"
	s.apply_combat_event(first_hit.merged({"instance":"trial"}, true))
	s.complete_trial("a", "trial", 25)
	if p.trial_state != "ready" or p.common_xp != 250 or p.skill_mastery[w.skill_id] != 352:
		fail("trial reward")
		return
	print("LIVE PROGRESSION PASS | weapon thresholds | level curve and cap | common 200000 | attribution, trial and death dedupe | book thresholds")
	quit()


func actual(s: RefCounted, instance: String, roll: float) -> String:
	var rows: Array = s.staged_death_books({"instance":instance,"type":"death","source_pool":SOURCE}, {"a":true}, roll)
	return "" if rows.is_empty() else rows[0].notice.item_id


func fail(reason: String) -> void:
	printerr("LIVE PROGRESSION FAIL ",reason)
	quit(1)
