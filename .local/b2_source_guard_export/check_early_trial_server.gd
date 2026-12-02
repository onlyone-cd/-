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
				if session.get("id", "") != "test_a" or not session.has("walker"):
					continue
				var rewards: RefCounted = server.reward_service
				var actor: String = session.id
				var progress: Dictionary = rewards.growth_state(actor)
				progress.level = 20
				progress.pending = 1
				var trial: Dictionary = rewards.trial_for_level(20)
				rewards.growth_trial(actor, {"command_id":"777","quest_id":trial.quest_id,"action":"accept"})
				await physics_frame
				await physics_frame
				var trials: Dictionary = server.isolated_trials
				if trials.size() != 1 or not rewards.tutorials.is_empty():
					push_error("trial not spawned independently")
					return
				var id: String = trials.keys()[0]
				var target: Dictionary = server.combat.monsters[id]
				var point: Vector3 = target.world_position
				session.walker.global_position = point + Vector3(0,0.03,-2)
				if not server.can_target_monster(session.walker.position,id,actor) or server.can_target_monster(session.walker.position,id,"test_b"):
					push_error("trial visibility or owner check failed")
					return
				session.interest_initialized = false
				print("EARLY LIVE TRIAL SERVER PASS ", target.role)
				return
	push_error("live trial no player")

