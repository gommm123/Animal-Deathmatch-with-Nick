extends Control
## Pick a beast for each side, pick the crowd, start the fight.

var cards: Array[BeastCard] = []
## Which side the next click on a card is for.
var side := 0

var _slots: Array[Button] = []
var _mode: Button
var _diff: Button
var _fight: Button
var _prompt := ""
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in AnimalRegistry.ORDER.size():
		var card := BeastCard.new()
		card.setup(AnimalRegistry.get_spec(AnimalRegistry.ORDER[i]))
		card.position = Vector2(38 + i * 386, 128)
		card.pressed.connect(pick.bind(card.spec.id))
		add_child(card)
		cards.append(card)
	for i in 2:
		var b := UiKit.button("", func() -> void: set_side(i), 26)
		b.position = Vector2(40 if i == 0 else 1290, 716)
		b.custom_minimum_size = Vector2(270, 62)
		add_child(b)
		_slots.append(b)
	_mode = UiKit.button("", toggle_mode, 26, Color("3f7fa8"))
	_mode.position = Vector2(40, 806)
	_mode.custom_minimum_size = Vector2(270, 62)
	add_child(_mode)
	_diff = UiKit.button("", func() -> void:
		Settings.update("difficulty", (Settings.difficulty + 1) % 3)
		_refresh(), 26, Color("3f7fa8"))
	_diff.position = Vector2(1290, 806)
	_diff.custom_minimum_size = Vector2(270, 62)
	add_child(_diff)
	_fight = UiKit.button("FIGHT!", start, 64)
	_fight.position = Vector2(655, 772)
	_fight.custom_minimum_size = Vector2(290, 96)
	add_child(_fight)
	var back := UiKit.button("BACK", func() -> void: Game.goto(Game.MENU), 26, Color("2f8f6a"))
	back.position = Vector2(34, 28)
	add_child(back)
	set_side(0)
	cards[maxi(0, AnimalRegistry.ORDER.find(Game.picks[0]))].grab_focus()


func pick(id: StringName) -> void:
	Game.picks[side] = id
	Sfx.play(&"roar_" + id, 0.7)
	if side == 0:
		set_side(1)
	else:
		side = 0
		_refresh()
		_fight.grab_focus()


func set_side(i: int) -> void:
	side = i
	_refresh()


func toggle_mode() -> void:
	Game.mode = Game.Mode.VERSUS if Game.mode == Game.Mode.CPU else Game.Mode.CPU
	_refresh()


func start() -> void:
	Game.goto(Game.MATCH)


func _refresh() -> void:
	var versus := Game.mode == Game.Mode.VERSUS
	var tags := ["P1", "P2" if versus else "CPU"]
	var colors := [Color("e8402c"), Color("3f7fa8")]
	for i in 2:
		_slots[i].text = "%s: %s" % [tags[i], AnimalRegistry.get_spec(Game.picks[i]).display_name]
		UiKit.style_button(_slots[i], colors[i] if side == i else Color("4b5a55"))
	for c in cards:
		c.badges = []
		for i in 2:
			if Game.picks[i] == c.spec.id:
				c.badges.append([tags[i], colors[i], i])
	_mode.text = "2 PLAYERS" if versus else "VS CPU"
	_diff.text = "CPU: " + Settings.DIFFICULTIES[Settings.difficulty]
	_diff.visible = not versus
	_prompt = "CHOOSE YOUR BEAST" if side == 0 else ("PLAYER 2, CHOOSE" if versus else "CHOOSE YOUR VICTIM")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Game.goto(Game.MENU)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), Color("123a33"))
	for i in 15:
		var x := i * 128.0 - 60.0 + sin(_t * 0.5 + i) * 6.0
		for k in 5:
			var a := PI * 0.5 + (k - 2) * 0.34
			draw_colored_polygon(AnimalArt.spike(Vector2(x, -20), Vector2(x, -20) + Vector2.from_angle(a) * (150 + (i % 3) * 40), 30.0, (k - 2) * 7.0), Color("0f2f2a") if i % 2 else Color("195046"))
	draw_rect(Rect2(0, 700, 1600, 200), Color("0c2320"))
	draw_line(Vector2(0, 700), Vector2(1600, 700), UiKit.INK, 8.0)
	UiKit.ink_text(self, Vector2(800, 92), _prompt, 78, UiKit.GOLD if side == 0 else Color("7fd8ff"), 24)
	# Arena ticket.
	UiKit.ink_text(self, Vector2(800, 752), "ARENA:  THE JUNGLE", 26, Color("9ed08f"), 9)
	var spec := AnimalRegistry.get_spec(Game.picks[side])
	for c in cards:
		if c.has_focus():
			spec = c.spec
	var f := UiKit.body_font()
	for i in spec.traits.size():
		draw_string(f, Vector2(340, 762 + i * 34), "• " + spec.traits[i], HORIZONTAL_ALIGNMENT_LEFT, 300, 17, UiKit.PAPER)
	draw_multiline_string(f, Vector2(972, 758), spec.blurb, HORIZONTAL_ALIGNMENT_LEFT, 300, 17, -1, UiKit.PAPER)
