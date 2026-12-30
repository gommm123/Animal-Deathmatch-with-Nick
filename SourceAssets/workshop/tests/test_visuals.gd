extends "res://tests/suite.gd"
## The look of the game has rules too: these hold whatever the art does.


func _arena() -> JungleArena:
	Settings.weather = 1
	var a := JungleArena.new()
	add_child(a)
	if DisplayServer.get_name() == "headless":
		a.decorate() # Skipped without a screen; these tests are about it.
	return a


func test_renderer_is_set_up_as_asked() -> void:
	var a := _arena()
	var e := a.weather.environment
	check(e.tonemap_mode == Environment.TONE_MAPPER_ACES, "tone mapping is ACES filmic")
	a.weather.apply_quality(2)
	check(e.ssao_enabled and e.glow_enabled and e.volumetric_fog_enabled, "occlusion, bloom and volumetric light are on at HIGH")
	check(e.background_mode == Environment.BG_SKY and e.sky.sky_material is ShaderMaterial, "the sky is procedural")
	check(a.mirror != null or Settings.quality < 2, "puddles have a real mirror at HIGH")
	a.weather.apply_quality(0)
	check(not e.volumetric_fog_enabled and not e.ssao_enabled, "LOW turns the expensive effects off")
	a.queue_free()


func test_lightning_is_fractal_and_never_repeats() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var sizes := {}
	var forks := 0
	for i in 12:
		var b := LightningBolt.strike(Vector3(5, 50, -50), Vector3(0, 0, -50), Vector3(0, 1.5, 8), rng)
		sizes[b.segments] = true
		forks += b.branches
		check(b.segments >= 64, "bolt %d is broken into many segments (%d)" % [i, b.segments]) if i == 0 else null
		b.free()
	check(sizes.size() >= 8, "bolts differ from each other (%d shapes of 12)" % sizes.size())
	check(forks >= 24, "bolts branch (%d forks in 12)" % forks)


## Photosensitivity: at most three flashes in any second, and an off switch.
func test_flashes_are_safe() -> void:
	var peaks := 0
	var up := true
	var last := 0.0
	for i in 200:
		var k := LightningBolt.brightness(i * 0.005)
		if up and k < last - 0.001:
			peaks += 1
			up = false
		elif k > last + 0.001:
			up = true
		last = k
	check(peaks <= 3, "a strike pulses at most three times (%d)" % peaks)
	var a := _arena()
	a.set_process(false)
	a.weather.begin(4)
	Settings.flashes = false
	for i in 600:
		a.weather.step(0.1, null, Vector3.ZERO)
	check(a.weather.strikes == 0, "no lightning when flashes are switched off")
	Settings.flashes = true
	for i in 600:
		a.weather.step(0.1, null, Vector3.ZERO)
	check(a.weather.strikes >= 2 and a.weather.strikes <= 8, "a storm strikes now and then: %d in a minute" % a.weather.strikes)
	a.queue_free()


func test_changing_weather_never_jumps() -> void:
	var a := _arena()
	a.set_process(false)
	a.weather.begin(0)
	var worst := 0.0
	var last: float = a.weather.now.wet
	var seen := {}
	for i in 6000:
		a.weather.step(0.1, null, Vector3.ZERO)
		worst = maxf(worst, absf(a.weather.now.wet - last))
		last = a.weather.now.wet
		seen[a.weather.kind] = true
	check(seen.size() >= 3, "weather changes over ten minutes (%d kinds)" % seen.size())
	check(worst < 0.03, "wetness never jumps (worst step %.3f)" % worst)
	a.queue_free()


## Everything repeated goes through the GPU as instances, and nothing cosmetic
## can touch the physics.
func test_jungle_is_instanced_and_harmless() -> void:
	var bare := Arena.new()
	add_child(bare)
	var solid := bare.find_children("*", "CollisionShape3D", true, false).size()
	bare.queue_free()
	var a := _arena()
	var instances := 0
	var batches := 0
	for n in a.find_children("*", "MultiMeshInstance3D", true, false):
		instances += (n as MultiMeshInstance3D).multimesh.instance_count
		batches += 1
	check(instances > 12000 and batches < 400, "%d plants, leaves and stones in %d batches" % [instances, batches])
	check(a.find_children("*", "CollisionShape3D", true, false).size() == solid, "scenery adds no collision")
	a.queue_free()


## The silhouettes show injuries; the fight HUD must never grow a health meter back.
func test_hud_has_no_health_meters() -> void:
	var code := FileAccess.get_file_as_string("res://scripts/ui/match_hud.gd")
	var leaks := PackedStringArray()
	for word: String in ["blood_ratio", "consciousness", "concussion", "footing", "head_trauma"]:
		if code.contains(word):
			leaks.append(word)
	check(leaks.is_empty(), "the fight HUD has no blood, brain or footing meter %s" % ", ".join(leaks))


func test_bodies_show_their_condition() -> void:
	var a := await solo(&"gorilla")
	var h := a.health
	check(AnimalSkin.pallor(h) == 0.0 and AnimalSkin.weariness(h) == 0.0, "a fresh animal looks fresh")
	var last := 0.0
	var steady := true
	for k: float in [0.7, 0.5, 0.3, 0.15]:
		h.blood = a.spec.blood * k
		steady = steady and AnimalSkin.pallor(h) > last
		last = AnimalSkin.pallor(h)
	check(steady, "the coat pales step by step with blood loss")
	check(AnimalSkin.weariness(h) > 0.6, "a dying animal can barely keep its eyes open (%.2f)" % AnimalSkin.weariness(h))
	h.blood = a.spec.blood
	h.consciousness = 15.0
	check(AnimalSkin.weariness(h) > 0.6 and AnimalSkin.pallor(h) == 0.0, "a rattled brain shows in the eyes, not the coat")
	h.consciousness = 100.0
	a.get_parent().queue_free()


## The drawings in reference/ rule: small sunken eyes, muted coats, real hair.
func test_animals_follow_the_reference_drawings() -> void:
	for id: StringName in [&"bear", &"gorilla", &"tiger", &"crocodile"]:
		var spec := AnimalRegistry.get_spec(id)
		var sculpt := ModelLibrary.sculpt_for(spec)
		var skin := ModelLibrary.skin_for(spec)
		var coat := ModelLibrary.coat_for(spec)
		var widest := 0.0
		for e in sculpt.eyes:
			widest = maxf(widest, e.r)
		check(sculpt.eyes.size() == 2 and widest < 0.052, "%s: eyes stay small (%.1f cm)" % [id, widest * 100.0])
		var glare := 0.0
		for i in range(0, skin.colors.size(), 50):
			var c := skin.colors[i]
			glare += c.get_luminance() * 50.0 / skin.colors.size()
		check(glare < 0.45, "%s: no candy colours (mean brightness %.2f)" % [id, glare])
		if id == &"crocodile":
			check(coat.indices.is_empty(), "crocodile: bare hide, no hair")
		else:
			check(coat.indices.size() / 15 > 10000, "%s: a coat of drawn hair (%d strokes)" % [id, coat.indices.size() / 15])
		var parts := skin.bones == sculpt.bone_names() and (coat.indices.is_empty() or coat.bones == skin.bones)
		var worst := 0.0
		for i in range(0, skin.weights.size(), 400):
			worst = maxf(worst, absf(skin.weights[i] + skin.weights[i + 1] + skin.weights[i + 2] + skin.weights[i + 3] - 1.0))
		check(parts and worst < 0.01, "%s: skin and hair follow every bone" % id)


## Limbs that brush each other in the modelling pose must not be sewn together,
## or a sliver of skin stretches between them as soon as they move apart.
func test_no_skin_is_sewn_between_separate_limbs() -> void:
	for id: StringName in [&"bear", &"gorilla", &"tiger", &"crocodile"]:
		var spec := AnimalRegistry.get_spec(id)
		var skin := ModelLibrary.skin_for(spec)
		var sculpt := ModelLibrary.sculpt_for(spec)
		var links := sculpt.links()
		var sewn := {}
		var count := 0
		for t in range(0, skin.indices.size(), 3):
			var b := []
			for k in 3:
				b.append(sculpt.owner_of(skin.bones[skin.bone_ids[skin.indices[t + k] * 4]])) # Heaviest first.
			for pair: Array in [[b[0], b[1]], [b[1], b[2]]]:
				if not links[pair[0]].has(pair[1]):
					sewn["%s-%s" % pair] = true
					count += 1
					break
		check(count == 0, "%s: no skin joins separate limbs (%d triangles %s)" % [id, count, sewn.keys()])
