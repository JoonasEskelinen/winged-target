extends Node3D
## Four-layer arcade blast with cached particle/material resources. Frees itself cleanly.

static var _cached_ready: bool = false
static var _fire_proc: ParticleProcessMaterial
static var _smoke_proc: ParticleProcessMaterial
static var _debris_proc: ParticleProcessMaterial
static var _shock_mat: StandardMaterial3D
static var _fire_draw_mesh: Mesh
static var _smoke_draw_mesh: Mesh
static var _debris_draw_mesh: Mesh
static var _shock_draw_mesh: Mesh

@onready var _fireball: GPUParticles3D = $Fireball
@onready var _smoke: GPUParticles3D = $Smoke
@onready var _debris: GPUParticles3D = $Debris
@onready var _shockwave: MeshInstance3D = $Shockwave
@onready var _flash: OmniLight3D = $Flash


func _ready() -> void:
	_ensure_cached(_fireball, _smoke, _debris, _shockwave)
	_play_explosion_sound()
	_ignite(_fireball, _fire_proc)
	_ignite(_smoke, _smoke_proc)
	_ignite(_debris, _debris_proc)
	_flash.light_energy = 18.0
	var light := create_tween()
	light.tween_property(_flash, "light_energy", 0.0, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_expand_shockwave()
	get_tree().create_timer(1.2, false).timeout.connect(queue_free)


func _play_explosion_sound() -> void:
	var stream := AudioManager.get_explosion_stream()
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = -4.0
	player.pitch_scale = randf_range(0.90, 1.10)
	add_child(player)
	player.play()


func _ignite(particles: GPUParticles3D, cached_mat: ParticleProcessMaterial) -> void:
	if cached_mat:
		particles.process_material = cached_mat
	particles.emitting = true
	particles.restart()


func _expand_shockwave() -> void:
	if _shock_mat:
		_shockwave.material_override = _shock_mat
	_shockwave.transparency = 0.0
	_shockwave.scale = Vector3.ONE * 0.15
	var wave := create_tween()
	wave.tween_property(_shockwave, "scale", Vector3.ONE * 3.6, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wave.parallel().tween_property(_shockwave, "transparency", 1.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	wave.tween_callback(_shockwave.hide)


static func _make_scaled_process(source: Material, scale_start: float, scale_end: float) -> ParticleProcessMaterial:
	if not (source is ParticleProcessMaterial):
		return null
	var process := (source as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, scale_start))
	curve.add_point(Vector2(1.0, scale_end))
	var curve_texture := CurveTexture.new()
	curve_texture.curve = curve
	process.scale_curve = curve_texture
	return process


static func _ensure_cached(fire: GPUParticles3D, smoke: GPUParticles3D, debris: GPUParticles3D, shock: MeshInstance3D) -> void:
	if _cached_ready:
		return
	_cached_ready = true
	_fire_proc = _make_scaled_process(fire.process_material, 1.0, 0.02)
	_smoke_proc = _make_scaled_process(smoke.process_material, 0.35, 1.25)
	_debris_proc = _make_scaled_process(debris.process_material, 1.0, 0.35)
	_fire_draw_mesh = fire.draw_pass_1
	_smoke_draw_mesh = smoke.draw_pass_1
	_debris_draw_mesh = debris.draw_pass_1
	_shock_draw_mesh = shock.mesh
	if shock.material_override is StandardMaterial3D:
		_shock_mat = shock.material_override as StandardMaterial3D


static func add_prewarm_nodes(parent: Node3D) -> void:
	if not _cached_ready:
		var scene := load("res://scenes/explosion_vfx.tscn") as PackedScene
		if scene == null:
			return
		var tmp := scene.instantiate()
		var fire := tmp.get_node_or_null("Fireball") as GPUParticles3D
		var smoke := tmp.get_node_or_null("Smoke") as GPUParticles3D
		var debris := tmp.get_node_or_null("Debris") as GPUParticles3D
		var shock := tmp.get_node_or_null("Shockwave") as MeshInstance3D
		if fire and smoke and debris and shock:
			_ensure_cached(fire, smoke, debris, shock)
		tmp.free()

	var specs: Array[Array] = [
		[_fire_proc, _fire_draw_mesh],
		[_smoke_proc, _smoke_draw_mesh],
		[_debris_proc, _debris_draw_mesh],
	]
	for entry in specs:
		var proc: ParticleProcessMaterial = entry[0]
		var draw_mesh: Mesh = entry[1]
		if proc == null or draw_mesh == null:
			continue
		var p := GPUParticles3D.new()
		p.amount = 1
		p.lifetime = 0.08
		p.one_shot = true
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.process_material = proc
		p.draw_pass_1 = draw_mesh
		parent.add_child(p)
		p.emitting = true
		p.restart()

	if _shock_draw_mesh and _shock_mat:
		var s := MeshInstance3D.new()
		s.mesh = _shock_draw_mesh
		s.material_override = _shock_mat
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(s)
