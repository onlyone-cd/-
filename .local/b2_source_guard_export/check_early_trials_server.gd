extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var world: Node3D = load("res://main.tscn").instantiate()
	root.add_child(world)
	for frame in range(1200):
		await physics_frame
		for server in world.get_children():
			if server.get_script() != load("res://b0_socket_probe.gd"):
				continue
			for session: Dictionary in server.peers.values():
				if not session.has("walker") or session.get("id", "") != "test_a":
					continue
				var defs: Dictionary = server.combat.definitions
				var expected := {"trial_10":[870,68,75,27],"trial_20":[2652,271,300,25],"trial_30":[3240,351,388,25]}
				var point: Vector3 = server.combat_origin + Vector3(0,0,2)
				for role: String in expected:
					var d: Dictionary = defs[role]
					var id: String = server.spawn_regional_monster(point,role)
					var ai: RefCounted = server.regional_hunters[id].ai
					if [server.combat.monsters[id].hp, ai.damage, ai.damage_max, ai.windup_ticks] != expected[role]:
						printerr("TRIAL SOURCE FAIL ",role," ",d," tick=",ai.windup_ticks)
						quit(1)
						return
					server.isolated_trials[id] = session.id
					if server.can_target_monster(point,id,"another_player"):
						quit(1)
						return
					server.regional_hunters[id].walker.queue_free()
					server.regional_hunters.erase(id)
					server.isolated_trials.erase(id)
					server.combat.monsters.erase(id)
				var rewards: RefCounted = server.reward_service
				var progress: Dictionary = rewards.growth_state(session.id)
				progress.level = 10
				progress.pending = 1
				var accepted: Dictionary = rewards.growth_trial(session.id, {"command_id":"881","quest_id":"Q_0002","action":"accept"})
				if accepted.type != "S2C_GrowthTrialResult" or rewards.growth_config.has("books") or rewards.workshop.start_gold != 0:
					quit(1)
					return
				var marker: Array = server.terrain.plains.quest_markers.objective.position
				session.walker.global_position = server.get_parent().b2_floor_at(float(marker[0]),float(marker[2])+2.0)
				print("TRIAL SOURCE SERVER PASS")
				print("SUPPLY LIVE FIXTURE READY")
				return
	quit(1)
