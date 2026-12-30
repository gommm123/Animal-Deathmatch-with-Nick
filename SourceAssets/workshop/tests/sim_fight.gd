extends Node
## CPU vs CPU fights for balance work.
## args: <a> <b> <first seed> <count> [opt]
## opt: v = verbose, mashN = side A mashes against CPU level N,
##      oldNM = side A is the previous CPU at level N against the new one at M,
##      lvNM = new CPU at level N against new CPU at level M
const Bench := preload("res://tests/bench.gd")

var mash_level := -1
var legacy := false
var levels := [1, 1]
var tweaks := {}
var hi_wins := 0

func run(args: PackedStringArray) -> void:
	var root := get_tree().root
	get_tree().create_timer(3000.0).timeout.connect(func() -> void: print("WATCHDOG"); get_tree().quit(2))
	var ids: Array[StringName] = [StringName(args[0]), StringName(args[1])]
	var opt := args[4] if args.size() > 4 else ""
	var verbose := opt == "v"
	if opt.begins_with("mash"):
		mash_level = int(opt.right(1))
	if opt.begins_with("sw"): # swNM: like lvNM but the levels trade sides every fight
		verbose_swap = true
		levels = [int(opt[-2]), int(opt[-1])]
	if opt.begins_with("old") or opt.begins_with("lv"):
		legacy = opt.begins_with("old")
		levels = [int(opt[-2]), int(opt[-1])]
	if args.size() > 5:
		for kv in args[5].split(",", false):
			tweaks[kv.get_slice("=", 0)] = float(kv.get_slice("=", 1))
	for s in range(int(args[2]), int(args[2]) + int(args[3])):
		await fight(ids, s, verbose)
	get_tree().quit()


var verbose_swap := false
var hi_side := 0

func fight(ids: Array[StringName], s: int, verbose: bool) -> void:
	var w := Node3D.new()
	get_tree().root.add_child(w)
	var ring := Arena.new()
	w.add_child(ring)
	var a := Bench.animal(w, ids[0], 0, -340, 1)
	var b := Bench.animal(w, ids[1], 1, 340, -1)
	a.opponent = b
	b.opponent = a
	var combat := CombatSystem.new()
	w.add_child(combat)
	combat.setup(a, b)
	combat.seed_rng(s)
	for an in [a, b]:
		var d: AnimalDriver
		if mash_level >= 0 and an == a:
			d = preload("res://tests/masher.gd").new()
			d.rng.seed = s
		else:
			if legacy and an == a:
				d = load("res://tests/legacy/old_ai.gd").new()
			else:
				d = AIDriver.new()
				(d as AIDriver).watch(combat)
			d.seed_rng(s * 7 + an.player_index)
			var lv: int = levels[(an.player_index + s) % 2] if verbose_swap else levels[an.player_index]
			d.difficulty = mash_level if mash_level >= 0 else lv
			if d is AIDriver and lv == levels.max():
				(d as AIDriver).brain.merge(tweaks, true)
				hi_side = an.player_index
		d.animal = an
		w.add_child(d)
	var tally := [{}, {}]
	var t := [0.0]
	var sep := 0.0
	combat.hit.connect(func(r: HitResult) -> void:
		var who := r.attacker.player_index if r.attacker else 1 - r.victim.player_index
		var k := String(r.kind) + ("+" if r.fracture > 0 else "")
		tally[who][k] = tally[who].get(k, 0) + 1
		tally[who]["dmg_" + r.kind] = snappedf(tally[who].get("dmg_" + r.kind, 0.0) + r.damage, 0.1)
		if verbose:
			print("  %.2f P%d %s %s->%s v%.0f F%.1f D%.1f %s%s" % [t[0], who + 1, r.kind, r.attacker_part.spec.id if r.attacker_part else &"-", r.victim_part.spec.id, r.speed, r.force, r.damage, "OVER " if r.overhand else "", ["", "FRACTURE", "SHATTER"][r.fracture]]))
	combat.whiffed.connect(func(an: Animal, _p: BodyPart, _v: Vector3) -> void: tally[an.player_index]["whiff"] = tally[an.player_index].get("whiff", 0) + 1)
	combat.bite_missed.connect(func(an: Animal, _p: Vector3) -> void: tally[an.player_index]["snap"] = tally[an.player_index].get("snap", 0) + 1)
	for an: Animal in [a, b]:
		an.fell.connect(func() -> void: tally[an.player_index]["fell"] = tally[an.player_index].get("fell", 0) + 1)
		an.health.knocked_out.connect(func(_s: float) -> void: tally[an.player_index]["ko"] = tally[an.player_index].get("ko", 0) + 1)
	while t[0] < 240.0 and not a.health.dead and not b.health.dead:
		await get_tree().physics_frame
		t[0] += 1.0 / 120.0
		sep = maxf(sep, maxf(a.max_separation(), b.max_separation()))
	if verbose_swap:
		for an: Animal in [a, b]:
			var d: AIDriver = w.get_children().filter(func(n: Node) -> bool: return n is AIDriver and n.animal == an)[0]
			var k := {"down": 0.0, "footwork": 0.0, "dodge": 0.0, "holding": 0.0, "windup": 0.0, "strike": 0.0}
			for key: String in d.stats:
				if k.has(key.get_slice(" ", 0)): k[key.get_slice(" ", 0)] += d.stats[key]
			print("ROW %s %.1f down=%.0f%% foot=%.0f%% dodge=%.0f%% hold=%.0f%% wind=%.0f%% strike=%.0f%% heldby=%.0f%% moves=%s" % ["HI" if an.player_index == hi_side else "lo", t[0], k.down / t[0] * 100, k.footwork / t[0] * 100, k.dodge / t[0] * 100, k.holding / t[0] * 100, k.windup / t[0] * 100, k.strike / t[0] * 100, float(d.stats.get("held", 0.0)) / t[0] * 100, d.learned.keys()])
	var win := "DRAW" if not a.health.dead and not b.health.dead else ("%s P%d" % ([ids[1], 2] if a.health.dead else [ids[0], 1]))
	if verbose_swap:
		print("HI %s" % ("win" if (b.health.dead if hi_side == 0 else a.health.dead) else "loss"))
	print("seed %d  %.0fs  WIN %s  (%s)  sep %.1f" % [s, t[0], win, (a if a.health.dead else b).health.cause_text(), sep])
	for an: Animal in [a, b]:
		print("    %s %s blood %.0f trauma %.0f broken %d" % [an.name, tally[an.player_index], an.health.blood, an.health.head_trauma, an.health.broken_limbs()])
	w.free()
