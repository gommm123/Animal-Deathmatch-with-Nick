class_name TuningPanel
extends PanelContainer
## F3: every number in Tuning as a live slider. Built from the resource's own
## exports, so new tuning values show up here without touching this file.


func _ready() -> void:
	visible = false
	position = Vector2(1130, 210)
	custom_minimum_size = Vector2(450, 540)
	add_theme_stylebox_override(&"panel", UiKit.panel(Color(UiKit.DEEP, 0.95), 4, 8, 12))
	var box := VBoxContainer.new()
	add_child(box)
	box.add_child(UiKit.label("PHYSICS & DAMAGE TUNING  (F3)", 19, UiKit.GOLD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var t := Tuning.active()
	for p in t.get_property_list():
		if p.usage & PROPERTY_USAGE_GROUP and p.name != "Resource":
			list.add_child(UiKit.label(String(p.name).to_upper(), 16, UiKit.GOLD))
		if p.type != TYPE_FLOAT or not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var row := HBoxContainer.new()
		var l := UiKit.label(String(p.name).replace("_", " "), 15)
		l.custom_minimum_size.x = 200
		row.add_child(l)
		var s := HSlider.new()
		var hint := String(p.hint_string).split(",")
		s.min_value = float(hint[0]) if hint.size() > 1 else 0.0
		s.max_value = float(hint[1]) if hint.size() > 1 else 10.0
		s.step = (s.max_value - s.min_value) / 200.0
		s.value = t.get(p.name)
		s.focus_mode = Control.FOCUS_NONE
		s.custom_minimum_size = Vector2(130, 20)
		row.add_child(s)
		var v := UiKit.label("%.2f" % t.get(p.name), 15)
		row.add_child(v)
		s.value_changed.connect(func(x: float) -> void:
			t.set(p.name, x)
			v.text = "%.2f" % x)
		list.add_child(row)
	if OS.has_feature("editor"):
		var save := UiKit.button("SAVE TO data/tuning.tres", func() -> void: ResourceSaver.save(t, "res://data/tuning.tres"), 18)
		save.focus_mode = Control.FOCUS_NONE
		box.add_child(save)
