extends "res://tests/suite.gd"
## Phase 6: the whole game driven through its real screens and real key events.


func press(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func tap(key: Key) -> void:
	press(key, true)
	await get_tree().process_frame
	press(key, false)
	await get_tree().process_frame


func open(scene: String) -> Node:
	Game.goto(scene)
	await get_tree().scene_changed
	await secs(0.6)
	return get_tree().current_scene


func button(root: Node, text: String) -> Button:
	for b: Button in root.find_children("*", "Button", true, false):
		if b.text.begins_with(text) and b.is_visible_in_tree():
			return b
	return null


func arrive() -> Node:
	await get_tree().scene_changed
	await secs(0.6)
	return get_tree().current_scene


func test_menu_to_match_to_rematch() -> void:
	var menu: Node = await open(Game.MENU)
	for t: String in ["PLAY", "SETTINGS", "EXIT"]:
		check(button(menu, t) != null, "main menu has " + t)
	button(menu, "PLAY").pressed.emit()
	var select: Node = await arrive()
	check(select.scene_file_path == Game.SELECT, "PLAY opens character select")
	check(select.cards.size() == 4 and select.cards.map(func(c: BeastCard) -> StringName: return c.spec.id) == Array(AnimalRegistry.ORDER), "all four animals are offered")

	for mine in AnimalRegistry.ORDER:
		select.set_side(0)
		select.cards[AnimalRegistry.ORDER.find(mine)].pressed.emit()
		select.cards[AnimalRegistry.ORDER.find(AnimalRegistry.other(mine))].pressed.emit()
		button(select, "FIGHT").pressed.emit()
		var m: Match = await arrive()
		check(m.stage.fighters[0].spec.id == mine, "you play the %s" % mine)
		check(m.stage.arena is JungleArena, "in the jungle")
		await _fight_and_finish(m)
		if mine == &"bear":
			m = await _rematch(m)
		await button_or_fail(m, "CHARACTER SELECT")
		select = await arrive()
		check(select.scene_file_path == Game.SELECT, "back to character select")


func button_or_fail(m: Match, text: String) -> void:
	await secs(1.6)
	var panel := m.find_child("ResultPanel", true, false)
	var b := button(panel, text) if panel else null
	check(b != null, "result screen offers " + text)
	if b:
		b.pressed.emit()


func _rematch(m: Match) -> Match:
	await button_or_fail(m, "REMATCH")
	var again: Match = await arrive()
	check(again != m and again.state == Match.State.INTRO and again.stage.fighters.all(func(a: Animal) -> bool: return a.health.blood_ratio() == 1.0), "rematch starts fresh")
	await _wait_state(again, Match.State.FIGHT, 5.0)
	again.stage.fighters[0].health.die(&"knockout")
	await _wait_state(again, Match.State.RESULT, 8.0)
	check((again.find_child("ResultPanel", true, false) as ResultPanel).headline == "DEFEAT", "losing shows DEFEAT")
	return again


func _wait_state(m: Match, s: Match.State, limit: float) -> void:
	var t := 0.0
	while m.state != s and t < limit:
		await secs(0.05)
		t += 0.05
	check(m.state == s, "reaches %s" % Match.State.keys()[s])


func _fight_and_finish(m: Match) -> void:
	var me := m.stage.fighters[0]
	press(KEY_E, true)
	await secs(0.3)
	check(me.motors[&"upper_arm_r"].driven == false, "keys do nothing during the countdown")
	press(KEY_E, false)
	await _wait_state(m, Match.State.FIGHT, 5.0)
	var start: float = me.motors[&"upper_arm_r"].angle()
	press(KEY_E, true)
	await secs(0.4)
	check(me.motors[&"upper_arm_r"].angle() < start - 0.4, "holding E raises the right shoulder")
	check(not me.motors[&"upper_arm_l"].driven, "and only the right one")
	press(KEY_E, false)
	press(KEY_SPACE, true)
	await secs(0.3)
	check(me.bite.jaw_open_ratio() > 0.5, "holding SPACE opens the jaw")
	press(KEY_SPACE, false)
	var foe := m.stage.fighters[1]
	foe.health.blood = 0.001
	foe.part(&"chest").injury.bleeding = 1.0
	await secs(0.1)
	check(m.state == Match.State.FINISH and m.winner == 0, "bleeding out ends the match at once")
	var hurt := me.part_list.map(func(p: BodyPart) -> float: return p.injury.total())
	await _wait_state(m, Match.State.RESULT, 8.0)
	check(me.part_list.map(func(p: BodyPart) -> float: return p.injury.total()) == hurt, "no damage after the bell")
	check((m.find_child("ResultPanel", true, false) as ResultPanel).headline == "VICTORY", "winning shows VICTORY")


func test_two_players_share_a_keyboard() -> void:
	Game.mode = Game.Mode.VERSUS
	var m: Match = await open(Game.MATCH)
	await _wait_state(m, Match.State.FIGHT, 5.0)
	press(Controls.key_for(Controls.P1, &"shoulder_r_up"), true)
	press(Controls.key_for(Controls.P2, &"hip_l_up"), true)
	await secs(0.2)
	var a := m.stage.fighters[0]
	var b := m.stage.fighters[1]
	check(a.motors[&"upper_arm_r"].driven and not b.motors[&"upper_arm_r"].driven, "player 1's key moves only player 1")
	check(b.motors[&"thigh_l"].driven and not a.motors[&"thigh_l"].driven, "player 2's key moves only player 2")
	press(Controls.key_for(Controls.P1, &"shoulder_r_up"), false)
	press(Controls.key_for(Controls.P2, &"hip_l_up"), false)
	Game.mode = Game.Mode.CPU
	var used := {}
	for p: StringName in [Controls.P1, Controls.P2]:
		for k: StringName in Controls.bindings[p]:
			used[Controls.bindings[p][k]] = true
	check(used.size() == JointActions.all().size() * 2, "the two shared layouts never overlap")


func test_pause_and_settings() -> void:
	var m: Match = await open(Game.MATCH)
	await tap(KEY_ESCAPE)
	check(get_tree().paused, "ESC pauses")
	await tap(KEY_ESCAPE)
	check(not get_tree().paused, "ESC resumes")
	var guide := m.guide.visible
	await tap(KEY_F1)
	check(m.guide.visible != guide, "F1 toggles the control guide")
	await tap(KEY_F1)
	await tap(KEY_F3)
	check(m._tuning.visible and m._tuning.find_children("*", "HSlider", true, false).size() > 20, "F3 opens live tuning sliders")


func test_rebinding() -> void:
	check(Controls.rebind(Controls.SOLO, &"neck_up", KEY_Z) and Controls.key_for(Controls.SOLO, &"neck_up") == KEY_Z, "a key can be rebound")
	Controls.rebind(Controls.SOLO, &"neck_up", KEY_A)
	check(Controls.key_for(Controls.SOLO, &"shoulder_l_down") == KEY_Z, "taking a used key swaps the two")
	check(not Controls.rebind(Controls.SOLO, &"neck_up", KEY_ESCAPE), "reserved keys are refused")
	Controls.reset_all(false)
	check(Controls.key_for(Controls.SOLO, &"neck_up") == KEY_T, "defaults come back")
	for p in Controls.PROFILES:
		var keys := {}
		for a in JointActions.all():
			keys[Controls.key_for(p, a)] = true
		check(keys.size() == JointActions.all().size(), "%s binds all %d actions to different keys" % [p, keys.size()])


func test_ai_uses_only_player_actions() -> void:
	var known := JointActions.all()
	var ok := true
	for id in AnimalRegistry.ORDER:
		var tac := AIDriver.tactics_for(id)
		for m: StringName in tac.moves:
			for k: Array in tac.moves[m].wind + tac.moves[m].strike:
				ok = ok and (k[0] in known or String(k[0]).begins_with("@"))
	check(ok, "every CPU move is made of the player's own keys")


func test_every_sound_is_audible() -> void:
	Sfx._build_all()
	await get_tree().process_frame
	await get_tree().process_frame
	var used := {}
	var rx := RegEx.create_from_string("Sfx\\.play\\(&\"(\\w+)\"")
	for dir: String in ["fx", "match", "ui", "core"]:
		for f in DirAccess.get_files_at("res://scripts/" + dir):
			if f.ends_with(".gd"):
				for hit in rx.search_all(FileAccess.get_file_as_string("res://scripts/%s/%s" % [dir, f])):
					if not hit.get_string(1).ends_with("_"):
						used[StringName(hit.get_string(1))] = true
	for id in AnimalRegistry.ORDER:
		used[StringName("roar_" + id)] = true
	var silent: Array = []
	for s: StringName in used:
		var peak := 0
		if Sfx._bank.has(s):
			var d: PackedByteArray = Sfx._bank[s].data
			for i in range(0, d.size(), 2):
				peak = maxi(peak, absi(d.decode_s16(i)))
		if peak < 4000:
			silent.append("%s (%d)" % [s, peak])
	check(used.size() >= 12 and silent.is_empty(), "%d sounds in use, all synthesised and audible %s" % [used.size(), silent])
