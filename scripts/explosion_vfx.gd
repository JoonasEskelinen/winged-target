extends Node3D
## One-shot blast: expanding core, light flash, and a short particle burst.

@onready var _core: Node3D = $Core
@onready var _flash: OmniLight3D = $Flash
@onready var _burst: GPUParticles3D = $Burst


func _ready() -> void:
	_burst.restart()
	_flash.light_energy = 14.0
	var pop := create_tween()
	pop.tween_property(_core, "scale", Vector3.ONE * 2.4, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pop.tween_property(_core, "scale", Vector3.ONE * 0.02, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	pop.tween_callback(_core.hide)
	var light := create_tween()
	light.tween_property(_flash, "light_energy", 0.0, 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(0.85).timeout.connect(queue_free)
