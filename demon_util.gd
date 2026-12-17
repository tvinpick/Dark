extends RefCounted
## Helpers shared by the arena (council demons) and the mobs.

const LOOPING := ["idle", "idle2", "walk", "run", "back", "left", "right"]


static func find_animator(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := find_animator(child)
		if found != null:
			return found
	return null


static func anim_map(animator: AnimationPlayer) -> Dictionary:
	# Imported clip names can carry a library prefix ("Library/idle"); map short names to full ones.
	var out := {}
	for full in animator.get_animation_list():
		var text := String(full)
		var short := text.get_slice("/", text.get_slice_count("/") - 1).to_lower()
		out[short] = StringName(full)
		if short in LOOPING:
			animator.get_animation(full).loop_mode = Animation.LOOP_LINEAR
	return out


static func tint(model: Node, skin: Color, dark: Color, eye_energy: float) -> void:
	# Per-instance skin colours: duplicate the imported surface materials and recolour them.
	var body := model.find_child("DemonBody", true, false) as MeshInstance3D
	if body == null or body.mesh == null:
		return
	for i in range(body.mesh.get_surface_count()):
		var src := body.mesh.surface_get_material(i) as BaseMaterial3D
		if src == null:
			continue
		var m := src.duplicate() as BaseMaterial3D
		if src.resource_name == "Skin":
			m.albedo_color = skin
		elif src.resource_name == "SkinDark":
			m.albedo_color = dark
		elif src.resource_name == "Eye":
			m.emission_enabled = true
			m.emission = Color(1.0, 0.55, 0.1)
			m.emission_energy_multiplier = eye_energy
		body.set_surface_override_material(i, m)
