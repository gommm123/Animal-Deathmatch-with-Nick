class_name ResultPanel
extends Control
## The verdict: who won, how, and what it cost.

const ROWS := [["hits", "HITS LANDED"], ["slashes", "WOUNDS OPENED"], ["fractures", "BONES BROKEN"], ["bites", "BITES"], ["knockouts", "KNOCKOUTS"], ["best", "HARDEST BLOW"]]

var game: Match
var headline := ""
var won := false
var _t := 0.0
var _champ: Portrait3D
var _loser: Portrait3D
var _buttons: HBoxContainer


func setup(m: Match) -> void:
	game = m
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var w := game.stage.fighters[m.winner]
	if Game.mode == Game.Mode.CPU:
		won = m.winner == 0
		headline = "VICTORY" if won else "DEFEAT"
	else:
		won = true
		headline = "PLAYER %d WINS" % (m.winner + 1)
	name = "ResultPanel"
	w.commands.clear()


func _ready() -> void:
	_champ = Portrait3D.create(game.stage.fighters[game.winner].spec, Vector2i(1000, 940))
	_champ.skin.idle_roar = 0.8
	_loser = Portrait3D.create(game.stage.fighters[1 - game.winner].spec, Vector2i(860, 800), true)
	add_child(_champ)
	add_child(_loser)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override(&"separation", 26)
	_buttons.position = Vector2(395, 780)
	_buttons.add_child(UiKit.button("REMATCH", game.rematch, 38))
	_buttons.add_child(UiKit.button("CHARACTER SELECT", game.to_select, 38, Color("2f8f6a")))
	_buttons.add_child(UiKit.button("MAIN MENU", game.to_menu, 38, Color("3f7fa8")))
	_buttons.visible = false
	add_child(_buttons)
	# Players are still hammering keys (SPACE bites!) when the fight ends.
	await get_tree().create_timer(1.3).timeout
	_buttons.visible = true
	await get_tree().process_frame
	_buttons.position.x = 800 - _buttons.size.x * 0.5
	(_buttons.get_child(0) as Button).grab_focus()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t * 3.0, 0.0, 1.0)
	draw_rect(Rect2(0, 0, 1600, 900), Color(UiKit.DEEP if won else Color("2b0d10"), 0.84 * k))
	var champ := game.stage.fighters[game.winner]
	var loser := game.stage.fighters[1 - game.winner]
	var slam := 1.0 + pow(1.0 - k, 2.0) * 1.5
	UiKit.ink_text(self, Vector2(800, 150), headline, int(150 * slam), UiKit.GOLD if won else UiKit.BLOOD, 36)
	UiKit.ink_text(self, Vector2(800, 206), "%s: %s" % [loser.spec.display_name, loser.health.cause_text()], 38, UiKit.PAPER, 14)
	draw_texture_rect(_champ.get_texture(), Rect2(Vector2(255, 480) - Vector2(250, 235) * k, Vector2(500, 470) * k), false)
	draw_texture_rect(_loser.get_texture(), Rect2(Vector2(1345, 500) - Vector2(215, 200) * k, Vector2(430, 400) * k), false)
	UiKit.ink_text(self, Vector2(255, 730), "WINNER", 40, UiKit.GOLD, 14)
	UiKit.ink_text(self, Vector2(1345, 730), "LUNCH", 40, UiKit.BLOOD, 14)
	draw_style_box(UiKit.panel(UiKit.LEAF, 5, 10), Rect2(480, 246, 640, 480))
	var f := UiKit.title_font()
	for i in 2:
		var a := game.stage.fighters[i]
		UiKit.ink_text(self, Vector2(570 if i == 0 else 1030, 300), a.spec.display_name, 32, a.spec.accent, 10)
	for r in ROWS.size():
		if _t < 0.35 + r * 0.12:
			break
		var y := 352.0 + r * 54.0
		draw_rect(Rect2(500, y - 32, 600, 46), Color(0, 0, 0, 0.18 if r % 2 else 0.05))
		var w := f.get_string_size(ROWS[r][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		draw_string(f, Vector2(800 - w * 0.5, y), ROWS[r][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 27, UiKit.PAPER)
		for i in 2:
			var v := float(game.stats[i].get(ROWS[r][0], 0.0))
			var text := "%.1f" % v if ROWS[r][0] == "best" else str(int(v))
			UiKit.ink_text(self, Vector2(570 if i == 0 else 1030, y + 3), text, 36, Color.WHITE, 10)
	var secs := int(game.fight_time)
	UiKit.ink_text(self, Vector2(800, 700), "OVER IN %d:%02d" % [secs / 60, secs % 60], 28, UiKit.GOLD, 10)
