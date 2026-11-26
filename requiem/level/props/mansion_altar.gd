extends StaticBody2D
## Altar de Ofrenda Tradicional para la Hacienda Requiem
##
## Respeta las especificaciones del ritual de rezo:
##   - Mantiene "pray" (E) continuo durante 12.0 s.
##   - Enraíza al jugador vía GameState.begin_prayer(self).
##   - Emite ruido cada 0.5 s (radio 6 u) y un pulso a t=2.0 s (radio 8 u) que atrae a la entidad.
##   - Al completarse, ejecuta la animación de apagado del altar (flare → corte de luz + humo → altar apagado)
##     y corta las luces del altar para que el jugador distinga al instante los altares ya completados.

signal altar_completed(altar: Node)
signal lights_cut(altar: Node)

const PX_PER_UNIT: float = Units.PX_PER_UNIT
const LIT_FRAME_MS := [260, 180, 140]
const EXTINGUISH_START_FRAME := 3
const EXTINGUISH_LIGHT_CUT_FRAME := 5
const EXTINGUISHED_REST_FRAME := 10
const EXTINGUISH_FRAME_MS := [140, 120, 140, 150, 160, 170, 180]
const SPENT_PROP_TINT := Color(0.62, 0.59, 0.60, 1.0)

@export_group("Ritual")
@export var altar_name: String = "Ofrenda"
@export var pray_duration: float = 12.0
var offering_display: Sprite2D
var _can_place_offering: Callable

@export_group("Ruido (u)")
@export var pray_noise_radius_u: float = 6.0
@export var pray_noise_interval: float = 0.5

@export_group("Pulso")
@export var pulse_at_time: float = 2.0
@export var pulse_radius_u: float = 8.0
@export var pulse_duration: float = 1.5

@export_group("Audio")
## She prays aloud here. The voice itself is played by her prayer audio (player/prayer_audio.gd,
## the set viv/prayer_voice), once, at the level in audio/sound_settings.gd: this altar plays
## nothing itself.
@export var prayer_spoken := true

var jugador_cerca: bool = false
var tiempo_interaccion: float = 0.0
var is_completed: bool = false
var offering_placed := false
var _wait_for_prayer_release := false

@onready var label_texto: Label = $Label
@onready var barra_progreso: ProgressBar = $ProgressBar
@onready var sprite: Sprite2D = $Sprite
@onready var area_2d: Area2D = get_node_or_null("Area2D")
@onready var light_left: PointLight2D = get_node_or_null("LightLeft")
@onready var light_right: PointLight2D = get_node_or_null("LightRight")
@onready var light_center: PointLight2D = get_node_or_null("LightCenter")
@onready var copal_smoke: Sprite2D = get_node_or_null("CopalSmoke")
@onready var copal_burner: Sprite2D = get_node_or_null("CopalBurner")
@onready var crucifix: Sprite2D = get_node_or_null("Crucifix")

var jugador_ref: CharacterBody2D = null
var _estaba_rezando: bool = false
var _timer_ruido: float = 0.0
var _pulse_disparado: bool = false
var _pulse_restante: float = 0.0
var _color_base: Color = Color.WHITE
var _anim_clock: float = 0.0
var _extinguishing: bool = false
var _lights_cut: bool = false
var _light_tween: Tween = null


func _ready() -> void:
	if is_instance_valid(sprite):
		_color_base = sprite.modulate
	if is_instance_valid(barra_progreso):
		barra_progreso.hide()
		barra_progreso.value = 0.0
	if is_instance_valid(label_texto):
		# The prompt to pray is the HUD's ("E · Pray at ..."): this label only marks a prayed altar.
		label_texto.text = ""
		label_texto.hide()
	if is_instance_valid(area_2d):
		area_2d.body_entered.connect(_on_area_2d_body_entered)
		area_2d.body_exited.connect(_on_area_2d_body_exited)


func _process(delta: float) -> void:
	_tick_altar_animation(delta)
	if is_completed:
		return
	var pray_key := Input.is_action_pressed("pray") or Input.is_key_pressed(KEY_E)
	if pray_key and Input.is_action_pressed("hold_breath"):
		_wait_for_prayer_release = true
	if _wait_for_prayer_release and not pray_key:
		_wait_for_prayer_release = false

	# Detección directa por distancia al jugador (máxima robustez)
	var player := get_tree().get_first_node_in_group("player") as CharacterBody2D
	if is_instance_valid(player):
		jugador_ref = player
		var offset: Vector2 = get_meta("interaction_offset", Vector2.ZERO)
		var distance := (global_position + offset).distance_to(player.global_position)
		jugador_cerca = distance <= 85.0
	else:
		jugador_cerca = false
		jugador_ref = null

	if not _player_can_pray():
		cancel_prayer(true)
		return

	if jugador_cerca and pray_key:
		if is_instance_valid(barra_progreso):
			barra_progreso.show()

		if not _estaba_rezando:
			_timer_ruido = 0.0
			_pulse_disparado = false
			_pulse_restante = 0.0
			if not GameState.begin_prayer(self):
				if is_instance_valid(barra_progreso):
					barra_progreso.hide()
				return
			_estaba_rezando = true
			_avisar_ruido()

		tiempo_interaccion += delta
		_tick_pulso(delta)

		_timer_ruido += delta
		if _timer_ruido >= pray_noise_interval:
			_timer_ruido = 0.0
			_avisar_ruido()

		if is_instance_valid(barra_progreso):
			barra_progreso.value = (tiempo_interaccion / pray_duration) * 100.0

		if tiempo_interaccion >= pray_duration:
			_interaccion_completada()
	else:
		if _estaba_rezando:
			cancel_prayer(false)


func _player_can_pray() -> bool:
	return not is_completed and not GameState.is_dead and is_instance_valid(jugador_ref) \
		and jugador_ref.can_process() and can_begin_prayer() \
		and not _wait_for_prayer_release


func can_begin_prayer() -> bool:
	return not is_completed and offering_placed and _can_place_offering.is_valid() and _can_place_offering.call()


func place_offering() -> void:
	if not _can_place_offering.is_valid() or not _can_place_offering.call():
		return
	offering_placed = true
	_wait_for_prayer_release = true
	if is_instance_valid(offering_display):
		offering_display.show()


func configure_offering(display: Sprite2D, can_place: Callable) -> void:
	offering_display = display
	_can_place_offering = can_place


func get_prayer_elapsed() -> float:
	return tiempo_interaccion


func get_prayer_target() -> Vector2:
	return global_position


func _tick_pulso(delta: float) -> void:
	if not _pulse_disparado and tiempo_interaccion >= pulse_at_time:
		_pulse_disparado = true
		_pulse_restante = pulse_duration
		_avisar_ruido()

	if _pulse_restante > 0.0:
		_pulse_restante = maxf(0.0, _pulse_restante - delta)

	_refrescar_color()


func _radio_actual_u() -> float:
	return pulse_radius_u if _pulse_restante > 0.0 else pray_noise_radius_u


func _refrescar_color() -> void:
	if not is_instance_valid(sprite):
		return
	if _pulse_restante > 0.0:
		var t: float = _pulse_restante / maxf(pulse_duration, 0.001)
		sprite.modulate = _color_base.lerp(Color(1.6, 1.4, 0.9), t)
	else:
		sprite.modulate = _color_base


func cancel_prayer(immediate := true) -> void:
	_estaba_rezando = false
	tiempo_interaccion = 0.0
	_timer_ruido = 0.0
	_pulse_disparado = false
	_pulse_restante = 0.0
	_refrescar_color()
	if is_instance_valid(barra_progreso):
		barra_progreso.value = 0.0
		barra_progreso.hide()
	GameState.end_prayer(self, immediate)


func _exit_tree() -> void:
	if _estaba_rezando or GameState.prayer_source == self:
		cancel_prayer(true)


func _interaccion_completada() -> void:
	is_completed = true
	cancel_prayer(false)

	if is_instance_valid(label_texto):
		label_texto.text = "Prayed"
		label_texto.show()
	if is_instance_valid(barra_progreso):
		barra_progreso.hide()

	# Animación de apagado sincronizada con el corte de luz del altar
	_start_extinguish_sequence()

	altar_completed.emit(self)
	GameState.register_altar_prayed(self)


func _tick_altar_animation(delta: float) -> void:
	if not is_instance_valid(sprite) or sprite.hframes < 11:
		return
	_anim_clock += delta
	if _extinguishing:
		var elapsed_ms := _anim_clock * 1000.0
		var acc := 0.0
		for i in EXTINGUISH_FRAME_MS.size():
			acc += float(EXTINGUISH_FRAME_MS[i])
			if elapsed_ms < acc:
				var next_frame := EXTINGUISH_START_FRAME + i
				sprite.frame = next_frame
				if next_frame >= EXTINGUISH_LIGHT_CUT_FRAME and not _lights_cut:
					_cut_altar_lights()
				return
		if not _lights_cut:
			_cut_altar_lights()
		sprite.frame = EXTINGUISHED_REST_FRAME
		_extinguishing = false
		return
	if is_completed:
		sprite.frame = EXTINGUISHED_REST_FRAME
		return
	var cycle_ms := 0.0
	for ms in LIT_FRAME_MS:
		cycle_ms += float(ms)
	var time_ms := fposmod(_anim_clock * 1000.0 + global_position.x * 0.37 + global_position.y * 0.19, cycle_ms)
	for i in LIT_FRAME_MS.size():
		if time_ms < float(LIT_FRAME_MS[i]):
			sprite.frame = i
			return
		time_ms -= float(LIT_FRAME_MS[i])


func _start_extinguish_sequence() -> void:
	_extinguishing = true
	_lights_cut = false
	_anim_clock = 0.0
	if is_instance_valid(sprite) and sprite.hframes >= 11:
		sprite.frame = EXTINGUISH_START_FRAME
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	# Breve destello (frame 3: 140 ms) y caída por corriente de aire (frame 4: 120 ms)
	# antes del corte seco en el frame 5 (_cut_altar_lights).
	var lights := _altar_lights()
	if not lights.is_empty():
		_light_tween = create_tween()
		for light in lights:
			_light_tween.parallel().tween_property(light, "energy", light.energy * 1.35, 0.13)
		_light_tween.chain()
		for light in lights:
			_light_tween.parallel().tween_property(light, "energy", 0.35, 0.12)


func _cut_altar_lights() -> void:
	_lights_cut = true
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
		_light_tween = null
	# Corte seco en las luces laterales para que la habitación caiga en penumbra al instante (frame 5).
	for side_light in [light_left, light_right]:
		if is_instance_valid(side_light):
			side_light.energy = 0.0
			side_light.enabled = false
	# Breve residuo frío y tenue en el centro (0.45 s) para que el humo de las veladoras
	# sea claramente legible al apagarse, antes de quedar totalmente en 0.
	if is_instance_valid(light_center):
		light_center.color = Color(0.68, 0.72, 0.78, 1.0)
		light_center.energy = 0.42
		_light_tween = create_tween()
		_light_tween.tween_property(light_center, "energy", 0.0, 0.45)
		_light_tween.tween_callback(_finish_center_light_cut)
	if is_instance_valid(copal_smoke):
		copal_smoke.visible = false
		copal_smoke.set_process(false)
	if is_instance_valid(copal_burner):
		copal_burner.modulate = SPENT_PROP_TINT
	if is_instance_valid(crucifix):
		crucifix.modulate = SPENT_PROP_TINT
	lights_cut.emit(self)


func _finish_center_light_cut() -> void:
	if is_instance_valid(light_center):
		light_center.energy = 0.0
		light_center.enabled = false


func _altar_lights() -> Array[PointLight2D]:
	var lights: Array[PointLight2D] = []
	for light in [light_left, light_right, light_center]:
		if is_instance_valid(light):
			lights.append(light)
	return lights


func _on_area_2d_body_entered(body: Node2D) -> void:
	if is_completed:
		return
	if body is CharacterBody2D and body.is_in_group("player"):
		jugador_cerca = true
		jugador_ref = body


func _on_area_2d_body_exited(body: Node2D) -> void:
	if body == jugador_ref:
		jugador_cerca = false
		cancel_prayer(false)
		jugador_ref = null


func _avisar_ruido() -> void:
	var posicion := jugador_ref.global_position if jugador_ref != null else global_position
	NoiseManager.emit_noise(posicion, _radio_actual_u() * PX_PER_UNIT, NoiseManager.SourceType.PRAY)
