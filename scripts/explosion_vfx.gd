extends Node3D
## Four-layer arcade blast. Frees itself after the smoke finishes.

@onready var _fireball: GPUParticles3D = $Fireball
@onready var _smoke: GPUParticles3D = $Smoke
@onready var _debris: GPUParticles3D = $Debris
@onready var _shockwave: MeshInstance3D = $Shockwave
@onready var _flash: OmniLight3D = $Flash


func _ready() -> void:
	_play_explosion_sound()
	_ignite(_fireball, 1.0, 0.02)
	_ignite(_smoke, 0.35, 1.25)
	_ignite(_debris, 1.0, 0.35)
	_flash.light_energy = 18.0
	var light := create_tween()
	light.tween_property(_flash, "light_energy", 0.0, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_expand_shockwave()
	get_tree().create_timer(1.2).timeout.connect(queue_free)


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


func _ignite(particles: GPUParticles3D, scale_start: float, scale_end: float) -> void:
	var source := particles.process_material as ParticleProcessMaterial
	if source:
		var process := source.duplicate() as ParticleProcessMaterial
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, scale_start))
		curve.add_point(Vector2(1.0, scale_end))
		var curve_texture := CurveTexture.new()
		curve_texture.curve = curve
		process.scale_curve = curve_texture
		particles.process_material = process
	particles.emitting = true
	particles.restart()


func _expand_shockwave() -> void:
	var material := _shockwave.material_override as StandardMaterial3D
	if material:
		material = material.duplicate() as StandardMaterial3D
		_shockwave.material_override = material
	_shockwave.scale = Vector3.ONE * 0.15
	var wave := create_tween()
	wave.tween_property(_shockwave, "scale", Vector3.ONE * 3.6, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if material:
		wave.parallel().tween_property(material, "albedo_color:a", 0.0, 0.25)
		wave.parallel().tween_property(material, "emission_energy_multiplier", 0.0, 0.25)
	wave.tween_callback(_shockwave.hide)
