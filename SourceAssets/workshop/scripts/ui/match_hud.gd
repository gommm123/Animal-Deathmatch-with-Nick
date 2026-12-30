class_name MatchHud
extends Control
## As little as possible over the fight: who is who, each animal's silhouette
## with its injuries marked limb by limb, the countdown, the prompts you must
## act on and the count over a fallen animal. No health bars, by design.

const CHART := Vector2(176, 116)

var game: Match
var names: Array = []

var _poses: Array[Dictionary] = []
var _hurt := [{}, {}]
var _t := 0.0


func setup(m: Match, p_names: Array) -> void:
	game = m
	names = p_names
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for a in m.stage.fighters:
		_poses.append(a.spec.rest_pose())
	m.stage.combat.hit.connect(func(r: HitResult) -> void:
		_hurt[r.victim.player_index][r.victim_part.spec.id] = 1.0)


func _process(delta: float) -> void:
	_t += delta
	for i in 2:
		for k: StringName in _hurt[i].keys():
			_hurt[i][k] = maxf(0.0, _hurt[i][k] - delta * 2.0)
	queue_redraw()


func _draw() -> void:
	for i in 2:
		_name_tag(i)
		_silhouette(i, Vector2(24 if i == 0 else 1576.0 - CHART.x, 54))
	_banner()


func _name_tag(i: int) -> void:
	var spec := game.stage.fighters[i].spec
	var title := UiKit.title_font()
	var body := UiKit.body_font()
	var wide := title.get_string_size(spec.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
	var small: float = body.get_string_size(names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var x := 28.0 if i == 0 else 1572.0 - wide
	var x2 := x + wide + 10.0 if i == 0 else x - small - 10.0
	for t: Array in [[title, x, spec.display_name, 27, spec.accent, 9], [body, x2, names[i], 15, UiKit.PAPER, 6]]:
		draw_string_outline(t[0], Vector2(t[1], 40), t[2], HORIZONTAL_ALIGNMENT_LEFT, -1, t[3], t[5], UiKit.INK)
		draw_string(t[0], Vector2(t[1], 40), t[2], HORIZONTAL_ALIGNMENT_LEFT, -1, t[3], t[4])


static func condition_color(inj: InjuryState) -> Color:
	return _tint(inj.total() / 100.0)


## Paws, feet, shoulders and hips are marked apart from the limb they are on.
static func region_color(z: ZoneInjury) -> Color:
	return _tint(maxf(z.severity(), z.trauma) / 100.0)


static func _tint(d: float) -> Color:
	var c := Color("9ed08f").lerp(Color("ffcf45"), clampf(d * 3.0, 0.0, 1.0))
	c = c.lerp(Color("e8402c"), clampf((d - 0.3) * 2.6, 0.0, 1.0))
	return c.lerp(Color("4a1018"), clampf((d - 0.72) * 3.4, 0.0, 1.0))


## The animal's outline: limbs shift colour as they are hurt, flash when hit,
## crack where bones break and drip where wounds are open.
func _silhouette(i: int, at: Vector2) -> void:
	var frame := UiKit.panel(Color(0.03, 0.08, 0.09, 0.5), 2, 6)
	frame.shadow_size = 0
	draw_style_box(frame, Rect2(at, CHART))
	var a := game.stage.fighters[i]
	var dir := 1.0 if i == 0 else -1.0
	# Fit whatever shape this animal is.
	var box := Rect2(Vector2(0, -1), Vector2.ZERO)
	for p in a.part_list:
		for sh in p.spec.shapes:
			for q: Vector2 in [sh.a, sh.b]:
				box = box.merge(Rect2((_poses[i][p.spec.id] as Transform2D) * q, Vector2.ZERO).grow(float(sh.r)))
	var s := minf(0.5, minf((CHART.x - 20.0) / box.size.x, (CHART.y - 16.0) / box.size.y))
	var origin := at + Vector2(CHART.x * 0.5 - dir * box.get_center().x * s, CHART.y * 0.5 - box.get_center().y * s)
	var to_chart := func(id: StringName, p: Vector2) -> Vector2:
		var w: Vector2 = (_poses[i][id] as Transform2D) * p
		return origin + Vector2(w.x * dir, w.y) * s
	var order: Array[BodyPart] = a.part_list.duplicate()
	order.sort_custom(func(x: BodyPart, y: BodyPart) -> bool: return _depth(x) < _depth(y))
	for p in order:
		var cols: Array[Color] = []
		for z in p.injury.zones:
			var tone := region_color(z) if p.injury.zones.size() > 1 else condition_color(p.injury)
			if p.spec.side == &"l":
				tone = tone.darkened(0.22)
			cols.append(tone.lerp(Color.WHITE, float(_hurt[i].get(p.spec.id, 0.0))))
		for pass_i in 2:
			for sh in p.spec.shapes:
				if sh.tag == &"claw":
					continue
				var p0: Vector2 = to_chart.call(p.spec.id, sh.a)
				var p1: Vector2 = to_chart.call(p.spec.id, sh.b)
				var r := float(sh.r) * s + (1.8 if pass_i == 0 else 0.0)
				var end: bool = p.has_end and sh != p.spec.shapes[0]
				var c := UiKit.INK if pass_i == 0 else cols[-1 if end else 0]
				draw_line(p0, p1, c, r * 2.0)
				draw_circle(p0, r, c)
				draw_circle(p1, r, c)
				if pass_i == 1 and cols.size() > 1 and not p.has_end: # Shoulder or hip
					draw_circle(p0, r, cols[1])
	for p in order:
		var c: Vector2 = to_chart.call(p.spec.id, p.spec.com)
		if p.injury.fracture != InjuryState.Fracture.NONE:
			var z := PackedVector2Array([c + Vector2(-9, -4), c + Vector2(-2, 3), c + Vector2(2, -4), c + Vector2(9, 3)])
			draw_polyline(z, UiKit.INK, 7.0)
			draw_polyline(z, Color.WHITE, 3.0)
		if p.injury.bleeding > 0.12:
			var bob := fposmod(_t * 1.6 + c.x * 0.1, 1.0)
			var q := c + Vector2(5, 3 + bob * 8.0)
			draw_circle(q, 4.2, Color(UiKit.INK, 1.0 - bob))
			draw_circle(q, 2.9, Color(AnimalArt.blood(), 1.0 - bob))


func _depth(p: BodyPart) -> int:
	if p.spec.side == &"l":
		return 0
	return 2 if p.is_limb() else 1


func _banner() -> void:
	match game.state:
		Match.State.INTRO:
			var left := game.intro_left()
			if left > 1.9:
				UiKit.ink_text(self, Vector2(800, 330), "%s vs %s" % [game.stage.fighters[0].spec.display_name, game.stage.fighters[1].spec.display_name], 92, UiKit.PAPER, 26)
				return
			var n := ceili(left / 0.64)
			var frac := fposmod(left / 0.64, 1.0)
			UiKit.ink_text(self, Vector2(800, 340 + frac * 14.0), str(clampi(n, 1, 3)), int(130 + frac * 60.0), UiKit.GOLD, 30)
		Match.State.FIGHT:
			if game.fight_time < 0.8:
				UiKit.ink_text(self, Vector2(800, 340), "MAUL!", int(180 - game.fight_time * 40.0), UiKit.BLOOD, 34)
			if game.stage.fx.xray.close_up() > 0.5:
				return # Nothing is written over a breaking bone.
			for i in 2:
				_ko_count(game.stage.fighters[i])
				_grip_meter(game.stage.fighters[i])
		Match.State.FINISH:
			UiKit.ink_text(self, Vector2(800, 320), game.stage.fighters[1 - game.winner].health.cause_text(), 108, UiKit.BLOOD, 30)


## How firmly something is being held, and what to do about it.
func _grip_meter(a: Animal) -> void:
	var biting := a.bite.gripped != null
	if not biting and not a.paws.is_holding():
		return
	var at := game.stage.camera.unproject_position(a.part(&"head").global_position + Vector3(0, 0.75, 0))
	at = at.clamp(Vector2(130, 260), Vector2(1470, 640))
	var k := a.bite.grip if biting else a.paws.grip
	var col := Color("b5463c") if biting else Color("c9b68a")
	draw_rect(Rect2(at - Vector2(62, 9), Vector2(124, 18)), UiKit.INK)
	draw_rect(Rect2(at - Vector2(58, 5), Vector2(116 * k, 10)), col if k > 0.3 or fposmod(_t, 0.2) < 0.1 else Color.WHITE)
	var text := "DEATH ROLL" if a.bite.rolling else ("CLAMPED" if biting else ("PINNED" if a.paws.is_pinning() else "HOLDING"))
	UiKit.ink_text(self, at + Vector2(0, -16), text, 25, col, 9)
	var foe := a.opponent.player_index
	if Game.mode == Game.Mode.VERSUS or foe == 0:
		UiKit.ink_text(self, at + Vector2(0, 36), "MASH KEYS TO BREAK FREE!", 21, UiKit.PAPER, 8)
	elif biting and a.spec.roll_power > 0.0 and not a.bite.rolling:
		UiKit.ink_text(self, at + Vector2(0, 36), "HOLD TORSO + TAIL TO ROLL!", 21, UiKit.PAPER, 8)


## Boxing-style count while somebody is out cold.
func _ko_count(a: Animal) -> void:
	var h := a.health
	if h.is_conscious() or h.dead:
		return
	var n := int(h.ko_elapsed) + 1
	var frac := fposmod(h.ko_elapsed, 1.0)
	var x := 560.0 if a.player_index == 0 else 1040.0
	UiKit.ink_text(self, Vector2(x, 330), str(n), int(150 - frac * 50.0), UiKit.GOLD, 28)
	UiKit.ink_text(self, Vector2(x, 372), "LIGHTS OUT!  FINISHED AT %d" % int(game.stage.fighters[0].tuning.knockout_count), 26, UiKit.PAPER, 10)
