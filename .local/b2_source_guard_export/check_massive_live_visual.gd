extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var world: Node = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var player: Control
	for child in world.get_children():
		if child.get_script() == load("res://playable_client.gd"):
			player = child
	if player == null:
		quit(1)
		return
	var batch_weapon := OS.get_environment("YUANLIE_BATCH_WEAPON")
	if batch_weapon.is_empty():
		player.connect_to_test_server()
	else:
		var buttons: Array[Node] = player.start_screen.find_children("*", "Button", true, false)
		var selected := false
		for button: Button in buttons:
			if button.text == player.WEAPON_NAMES[batch_weapon]:
				button.pressed.emit()
				selected = true
				break
		if not selected:
			printerr("WEAPON BATCH BUTTON MISSING ", batch_weapon)
			quit(1)
			return
	if not await wait_for(func(): return player.start_screen == null and not player.attack_target().is_empty()):
		quit(1)
		return
	if not batch_weapon.is_empty():
		var ok := await check_basic_weapon(player, batch_weapon)
		quit(0 if ok else 1)
		return
	if OS.get_environment("YUANLIE_DEFENDER") == "1":
		var passed := await check_defender(player)
		quit(0 if passed else 1)
		return
	var slot: int = player.massive_strike_slot()
	if slot < 0:
		printerr("MASSIVE LIVE SLOT MISSING")
		quit(1)
		return
	var key: int = player.PALETTE_KEYS[slot]
	key_event(key)
	if not await wait_for(func(): return player.status.text == "需要反击资格"):
		quit(1)
		return
	key_event(KEY_G, true, false)
	if not await wait_for(func(): return player.status.text == "格挡中 · 耐力 95"):
		quit(1)
		return
	key_event(KEY_B)
	if not await wait_for(func(): return int(player.state.get("counter_ticks", 0)) > 0):
		quit(1)
		return
	if OS.get_environment("YUANLIE_GUARD_MOTION") == "1":
		var guard_ok := await check_guard_motion(player)
		quit(0 if guard_ok else 1)
		return
	var button: Button = player.palette_buttons[slot]
	if button.icon == null or not button.tooltip_text.begins_with("重击 · 5 阶 · 反击剩余"):
		printerr("MASSIVE LIVE ACTIVE SLOT FAIL ", button.tooltip_text)
		quit(1)
		return
	key_event(KEY_G, false)
	var expire := OS.get_environment("YUANLIE_STRIKE_EXPIRE") == "1"
	if expire:
		if not await wait_for(func(): return int(player.state.get("counter_ticks", 0)) == 0, 12000):
			quit(1)
			return
		key_event(key)
		if not await wait_for(func(): return player.status.text == "需要反击资格"):
			quit(1)
			return
		if player.world_3d_view.scene.has_node("MassiveStrikeImpactFlash") \
				or player.world_3d_view.scene.has_node("MassiveStrikeHitAudio"):
			printerr("UNAUTHORIZED HIT FEEDBACK")
			quit(1)
			return
		key_event(KEY_G, true, false)
		if not await wait_for(func(): return player.status.text == "格挡中 · 耐力 95"):
			quit(1)
			return
		print("MASSIVE LIVE EXPIRE PASS")
		quit()
		return
	key_event(KEY_SPACE)
	if not await wait_for(func(): return float(player.state.get("monster_hp", 10000)) < 10000):
		quit(1)
		return
	if not await wait_for(func(): return Time.get_ticks_msec() >= player.attack_move_until):
		quit(1)
		return
	await create_timer(0.15).timeout
	key_event(key)
	if not await wait_for(func(): return player.status.text.begins_with("重击施放 · 耐力 65")):
		quit(1)
		return
	if not await wait_for(func():
		var sound: AudioStreamPlayer3D = player.world_3d_view.scene.get_node_or_null("MassiveStrikeHitAudio")
		return sound != null and sound.playing and sound.get_playback_position() > 0.0):
		printerr("MASSIVE SOUND DID NOT PLAY")
		quit(1)
		return
	print("MASSIVE SOUND PLAYBACK PASS")
	var scene: Node3D = player.world_3d_view.scene
	var flash: Sprite3D = scene.get_node_or_null("MassiveStrikeImpactFlash")
	if flash == null or flash.texture == null:
		printerr("MASSIVE IMPACT FLASH MISSING")
		quit(1)
		return
	var flash_shot := OS.get_environment("YUANLIE_STRIKE_FLASH_SHOT")
	if not flash_shot.is_empty():
		var monster: Node3D = player.world_3d_view.monster_model(player.attack_target())
		if is_instance_valid(monster):
			monster.hide()
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(flash_shot) != OK:
			quit(1)
			return
	var motion := OS.get_environment("YUANLIE_STRIKE_MOTION") == "1"
	if motion and not await check_motion(player):
		quit(1)
		return
	if not await wait_for(func(): return button.tooltip_text.contains("冷却") and int(player.state.get("counter_ticks", 1)) == 0):
		quit(1)
		return
	await create_timer(0.3 if motion else 2.3).timeout
	key_event(key)
	if not await wait_for(func(): return player.status.text == "重击冷却中"):
		quit(1)
		return
	if scene.has_node("MassiveStrikeImpactFlash"):
		printerr("MASSIVE IMPACT FLASH DID NOT FREE")
		quit(1)
		return
	print("MASSIVE IMPACT FLASH PASS")
	await RenderingServer.frame_post_draw
	if not motion and root.get_texture().get_image().save_png(OS.get_environment("YUANLIE_STRIKE_SCREENSHOT")) != OK:
		quit(1)
		return
	print("MASSIVE LIVE PALETTE PASS")
	quit()


func check_basic_weapon(player: Control, weapon: String) -> bool:
	var model: Node3D = player.world_3d_view.actors[player.identity].model
	if model.extra_weapon_meshes.get(weapon, []).is_empty() or player.assets.growth.weapon_id != weapon:
		printerr("WEAPON BATCH MESH OR SELECTION FAIL ", weapon)
		return false
	for piece: MeshInstance3D in model.extra_weapon_meshes[weapon]:
		if not piece.visible or piece.material_override.albedo_texture == null:
			return false
	if model.sword.visible or model.trial_bow.visible:
		return false
	var action: String = {"W_0003": "102001", "W_0005": "104001", "W_0006": "105001",
		"W_0007": "107001", "W_0008": "109001"}[weapon]
	var scene: Node3D = player.world_3d_view.scene
	var sound_path := "BasicHitAudio_" + action
	var flash_path := "BasicHitFlash_" + action
	if weapon == "W_0003":
		key_event(KEY_SPACE)
		if not await wait_for(func(): return model.player.current_animation == weapon + "_atk1"):
			return false
		while Time.get_ticks_msec() < player.attack_move_until:
			if scene.has_node(sound_path) or scene.has_node(flash_path) or player.state.get("monster_hp", 10000) != 10000:
				printerr("WEAPON MISS DID NOT STAY SILENT")
				return false
			await process_frame
		await create_timer(0.15).timeout
	key_event(KEY_SPACE)
	if not await wait_for(func(): return model.player.current_animation == weapon + "_atk1"):
		return false
	var sound := model.find_child("Swing_" + weapon + "_atk1", true, false) as AudioStreamPlayer3D
	if sound == null or not await wait_for(func(): return sound.playing):
		printerr("WEAPON SWING AUDIO FAIL ", weapon)
		return false
	print("WEAPON SWING AUDIO PASS ", weapon)
	var expected: int = {"W_0003": 21, "W_0005": 27, "W_0006": 27, "W_0007": 30, "W_0008": 16}[weapon]
	var wants_sound := weapon != "W_0008"
	var wants_flash := weapon != "W_0006"
	if not await wait_for(func(): return scene.has_node(sound_path) == wants_sound and scene.has_node(flash_path) == wants_flash):
		return false
	if wants_flash:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("YUANLIE_STRIKE_MOTION_SHOT"))
	if wants_sound and not await wait_for(func():
		var impact := scene.get_node_or_null(sound_path) as AudioStreamPlayer3D
		return impact != null and impact.playing and impact.get_playback_position() > 0.0):
		return false
	print("WEAPON HIT FEEDBACK PASS ", weapon, " sound=", wants_sound, " flash=", wants_flash)
	if not await wait_for(func(): return player.state.get("monster_hp", 10000) == 10000 - expected):
		return false
	if not await wait_for(func():
		for label: Label3D in player.world_3d_view.scene.find_children("*", "Label3D", true, false):
			if label.text == str(expected):
				return true
		return false):
		printerr("INTEGER DAMAGE LABEL FAIL ", weapon)
		return false
	print("WEAPON BATCH CLIENT PASS ", weapon)
	return await wait_for(func(): return not scene.has_node(sound_path) and not scene.has_node(flash_path))


func check_defender(player: Control) -> bool:
	var slot: int = player.palette_slot("W_0001")
	var keys: Array[int] = []
	for offset in range(2, 7):
		keys.append(player.PALETTE_KEYS[(slot + offset) % 10])
		if player.palette_buttons[(slot + offset) % 10].icon == null:
			printerr("DEFENDER ICON MISSING slot=", offset)
			return false
	var model: Node3D = player.world_3d_view.actors[player.identity].model
	var animation: AnimationPlayer = model.player
	var scene: Node3D = player.world_3d_view.scene
	var feedback := {}
	var source_ids := ["11601", "10801", "11001", "10901", "12100"]
	var observe := func():
		for id: String in source_ids:
			var flags: int = feedback.get(id, 0)
			for audio in [["Audio_", 1], ["EffectAudio_", 2]]:
				var emitter := scene.get_node_or_null("SkillHit" + String(audio[0]) + id) as AudioStreamPlayer3D
				if emitter != null and emitter.playing and emitter.get_playback_position() > 0.0:
					flags |= int(audio[1])
			if scene.has_node("SkillHitFlash_" + id):
				if id == "11001" and (flags & 4) == 0:
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(OS.get_environment("YUANLIE_STRIKE_MOTION_SHOT"))
				flags |= 4
			feedback[id] = flags
	process_frame.connect(observe)
	key_event(keys[2])
	if not await wait_for(func(): return player.status.text == "需要前置连招"):
		return false
	key_event(keys[0])
	if not await wait_for(func(): return animation.current_animation == "defender_active4"):
		return false
	await create_timer(0.93).timeout
	key_event(keys[1])
	if not await wait_for(func(): return animation.current_animation == "defender_active3"):
		return false
	var until := Time.get_ticks_msec() + 1500
	while animation.current_animation != "defender_active5" and Time.get_ticks_msec() < until:
		await physics_frame
		key_event(keys[2])
	if animation.current_animation != "defender_active5":
		printerr("DEFENDER SHIELD SLAM WINDOW FAIL")
		return false

	if not await wait_for(func(): return not animation.current_animation.begins_with("defender_")):
		return false
	key_event(keys[3])
	if not await wait_for(func(): return animation.current_animation == "defender_active15"):
		return false
	await create_timer(0.50).timeout
	key_event(keys[4])
	if not await wait_for(func(): return animation.current_animation == "defender_active13"):
		return false
	await create_timer(1.1).timeout
	process_frame.disconnect(observe)
	for id: String in source_ids:
		if feedback.get(id) != 7:
			printerr("DEFENDER HIT FEEDBACK FAIL ", id, " flags=", feedback)
			return false
	if not await wait_for(func(): return scene.find_children("SkillHit*", "", false, false).is_empty()):
		return false
	print("DEFENDER HIT FEEDBACK PASS ", feedback)
	print("DEFENDER LIVE PALETTE AND MOTION PASS")
	return true


func check_guard_motion(player: Control) -> bool:
	var model: Node3D = player.world_3d_view.actors[player.identity].model
	var animation: AnimationPlayer = model.player
	if not await wait_for(func(): return animation.current_animation == "shield_guard_block"):
		printerr("GUARD BLOCK CLIP FAIL current=", animation.current_animation)
		return false
	if not await wait_for(func(): return animation.current_animation == "shield_guard_idle"):
		return false
	var shield: Node3D = model.training_shield
	if shield == null or not shield.visible or shield.get_parent().bone_name != "dummy_shield":
		printerr("GUARD SHIELD MOUNT FAIL")
		return false
	var part: MeshInstance3D = shield.get_child(0)
	if part.material_override.albedo_texture == null:
		printerr("GUARD SHIELD TEXTURE FAIL")
		return false
	var monster: Node3D = player.world_3d_view.monster_model(player.attack_target())
	if is_instance_valid(monster):
		monster.hide()
	var path := OS.get_environment("YUANLIE_STRIKE_MOTION_SHOT")
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(path) != OK:
		return false
	key_event(KEY_G, false)
	if not await wait_for(func(): return animation.current_animation == "shield_guard_end"):
		return false
	if not await wait_for(func(): return animation.current_animation == "idle"):
		return false
	player.command({"type": "C2S_Equip", "equipment_id": "1", "unequip": true})
	if not await wait_for(func(): return not shield.visible):
		return false
	key_event(KEY_G, true, false)
	if not await wait_for(func(): return animation.current_animation == "weapon_guard_idle"):
		printerr("GUARD WEAPON CLIP FAIL current=", animation.current_animation)
		return false
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(path.get_basename() + "_weapon.png") != OK:
		return false
	key_event(KEY_G, false)
	if not await wait_for(func(): return animation.current_animation == "weapon_guard_end"):
		return false
	if not await wait_for(func(): return animation.current_animation == "idle"):
		return false
	print("GUARD RAW MOTION PASS shield and weapon")
	return true


func check_motion(player: Control) -> bool:
	var entry: Dictionary = player.world_3d_view.actors[player.identity]
	var model: Node3D = entry.model
	var animation: AnimationPlayer = model.player
	if animation.current_animation != "massive_strike" or not is_equal_approx(animation.current_animation_length, 2.0):
		printerr("MASSIVE MOTION WRONG CLIP ", animation.current_animation)
		return false
	if not await wait_for(func(): return animation.current_animation_position >= 0.9):
		return false
	# 固定场地镜头把测试怪移出截图，保留权威位置与命中计算。
	var monster: Node3D = player.world_3d_view.monster_model(player.attack_target())
	if is_instance_valid(monster):
		monster.hide()
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OS.get_environment("YUANLIE_STRIKE_MOTION_SHOT")) != OK:
		return false
	if not await wait_for(func(): return float(player.state.get("monster_hp", 10000)) < 9800):
		return false
	var hit_pose := animation.current_animation_position
	if animation.current_animation != "massive_strike" or not hit_pose >= 0.85 or not hit_pose <= 1.65:
		printerr("MASSIVE MOTION HIT OUTSIDE ACT ", hit_pose)
		return false
	if not await wait_for(func(): return not entry.source_attack and animation.current_animation != "massive_strike"):
		return false
	print("MASSIVE MOTION PASS clip=massive_strike hit_visible_at=", hit_pose, " duration=2")
	return true


func key_event(code: int, down := true, release := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	if down and release:
		key_event(code, false)


func wait_for(check: Callable, timeout := 5000) -> bool:
	var end := Time.get_ticks_msec() + timeout
	while Time.get_ticks_msec() < end:
		await process_frame
		if check.call():
			return true
	printerr("MASSIVE LIVE VISUAL TIMEOUT")
	return false








