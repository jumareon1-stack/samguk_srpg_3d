extends OmniLight3D
## Fire / lantern light: energy = base x mult (set by Nature: brighter at night, in rain and fog);
## fire wobbles, lanterns hold steady.
var _t := 0.0

func _ready() -> void:
	_t = randf() * 10.0

func _process(dt: float) -> void:
	_t += dt
	var e := float(get_meta("base_e", 1.0)) * float(get_meta("mult", 1.0))
	if bool(get_meta("fire", false)):
		e *= 0.82 + 0.12 * sin(_t * 7.3) + 0.08 * sin(_t * 13.1 + 1.7)
	light_energy = e
