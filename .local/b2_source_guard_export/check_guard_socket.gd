extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var peer := WebSocketPeer.new()
	peer.connect_to_url("ws://127.0.0.1:" + args[0])
	var until := Time.get_ticks_msec() + 15000
	var step := -1
	var requests := [true, true, false, true]
	var expected := [["101060", true, 95], ["", true, 95], ["", false, 95], ["101060", true, 95]]
	while Time.get_ticks_msec() < until:
		await process_frame
		peer.poll()
		if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
			continue
		if step == -1:
			peer.send_text(JSON.stringify({"type": "C2S_Hello", "version": "1.0",
				"collision_sha256": args[1], "resume_key": args[2], "move_prediction": true,
				"start_weapon_id": "W_0001", "hunt_layout": "reed_hunt_1"}))
			step = 0
		while peer.get_available_packet_count() > 0:
			var msg: Dictionary = JSON.parse_string(peer.get_packet().get_string_from_utf8())
			if msg.type == "S2C_Welcome":
				if not msg.get("guard_enabled", false):
					printerr("GUARD ENABLE NEGOTIATION FAIL")
					quit(1)
					return
			elif msg.type == "S2C_GuardState":
				if [msg.source_action_id, msg.guarding, int(msg.stamina)] != expected[step - 1] or not msg.accepted:
					printerr("GUARD STATE FAIL ", msg)
					quit(1)
					return
				print("GUARD SOCKET ", msg)
				if step == requests.size():
					print("GUARD SOCKET PASS")
					quit()
					return
			elif msg.type == "S2C_Error":
				printerr("GUARD SOCKET REJECT ", msg)
				quit(1)
				return
			else:
				continue
			if step == 1 or step == 3:
				# 跨过恢复周期，验证按住暂停耐力恢复，释放后恢复。
				await create_timer(5.2).timeout
			peer.send_text(JSON.stringify({"type": "C2S_Guard", "held": requests[step]}))
			step += 1
	printerr("GUARD SOCKET TIMEOUT step=", step)
	quit(1)
