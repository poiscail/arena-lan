extends CharacterBody3D
## Personnage : joueur local (contrôlé au clavier/souris), joueur distant
## (positions reçues du réseau) ou bot (piloté par le serveur).

const BotScript := preload("res://scripts/bot.gd")
const Data := preload("res://scripts/data.gd")
const Models := preload("res://scripts/models.gd")
const Arms := preload("res://scripts/arms.gd")
const People := preload("res://scripts/people.gd")

const GRAVITY := 20.0
const JUMP_VELOCITY := 7.0
const WALK_SPEED := 6.0
const SPRINT_SPEED := 9.0
const EYE_HEIGHT := 1.6
const FOV := 80.0
const ZOOM_FOV := 25.0
const VIEWMODEL_POS := Vector3(0.17, -0.165, -0.6)
const ADS_EYE := 0.27  # distance entre l'œil et le point rouge en visée
const DEATH_SHOW_TIME := 1.6
const SLIDE_SPEED := 13.0
const SLIDE_END_SPEED := 4.5
const SLIDE_TIME := 0.85
const SLIDE_COOLDOWN := 0.5
const SLIDE_EYE := 0.85
const INSPECT_TIME := 3.4
const RELOAD_SOUNDS := [[0.24, "metalClick", -8.0], [0.42, "cloth1", -12.0], [0.76, "metalClick", -5.0]]
# Inspection de l'arme : [moment (0-1), décalage de position, rotation]
const INSPECT_POSES := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.16, Vector3(-0.12, 0.04, 0.12), Vector3(0.15, 1.0, 0.35)],
	[0.42, Vector3(-0.1, 0.06, 0.1), Vector3(0.05, 1.15, 0.45)],
	[0.6, Vector3(-0.04, 0.07, 0.04), Vector3(0.42, -0.3, -0.25)],
	[0.82, Vector3(-0.03, 0.08, 0.03), Vector3(0.47, -0.35, -0.3)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

var game
var char_id := ""
var display_name := ""
var team := -1
var is_bot := false
var owner_peer := 1
var is_local := false
var skin := 0
var class_id := 0
var armory := {}  # personnalisation des armes du joueur (voir Net.armory)
var next_class := -1  # classe demandée pour la prochaine réapparition (serveur)
var next_armory := {}  # armes / accessoires modifiés en jeu, appliqués à la prochaine réapparition (serveur)
var interacting := false  # (serveur) touche d'action maintenue (poser / désamorcer la bombe)
var zombie := false  # mode Zombies : pas d'arme, attaque au corps à corps
var zombie_fast := false
var driving := ""  # véhicule conduit (id) ou ""
var loadout: Array = [0, 1, 2]
var slot := 0
var hp := 100
var armor := 0
var grenades := [2, 1]  # explosives, fumigènes
var speed_t := 0.0   # adrénaline (série de 3)
var damage_t := 0.0  # bonus dégâts x2
var _melee_cd := 0.0
var _knife: Node3D
var _swing := 0.0
var _draw := 0.0       # arme qui remonte après un changement
var _land := 0.0       # petit choc à l'atterrissage
var _sway := Vector2.ZERO
var _sprint_blend := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
var _step := 0.0
var _ads := 0.0
var inspect := 0.0  # temps restant de l'inspection de l'arme
var lean := 0.0  # inclinaison : -1 gauche, +1 droite
var _tilt := 0.0
# Mouvements avancés (joueur local) : escalade des rebords, double saut, course sur les murs
var _grav_scale := 1.0
var _mantle_t := 0.0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _air_jumps := 0
var _wallrun_t := 0.0
var _wall_side := 0.0
var _wall_normal := Vector3.ZERO
var _flashlight: SpotLight3D
var alive := true
var bot = null

var head: Node3D
var camera: Camera3D

var weapon := 0
var ammo := []
var reloading := 0.0
var zoomed := false

var _model: Node3D
var _tree: AnimationTree
var _anim_acc := 0.0   # temps d'animation en attente (animation à cadence réduite)
var _anim_phase := 0.0
var _onscreen: VisibleOnScreenNotifier3D
var _state := "alive"
var _gun: Node3D
var _ring: MeshInstance3D
var _label: Label3D
var _shape: CollisionShape3D
var _viewmodel: Node3D
var _view_guns := []
var _reload_g: Node3D = null  # arme dont la main gauche et le chargeur sont animés
var _reload_step := 0  # sons du rechargement déjà joués
var _fire_cd := 0.0
var _trigger_released := true
var _kick := 0.0
var _bob := 0.0
var _hide_t := 0.0
var _prev_pos := Vector3.ZERO
var _speed := 0.0
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_pitch := 0.0
var _net_ignore_until := 0
var sliding := false
var _slide_t := 0.0
var _slide_cd := 0.0
var _slide_dir := Vector3.ZERO
var _slide_blend := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var color := get_color()

	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	_shape.shape = cap
	_shape.position.y = 0.9
	add_child(_shape)

	var parts: Array = Data.SKINS[clampi(skin, 0, Data.SKINS.size() - 1)]["parts"]
	_model = People.build(parts, 1.8)
	add_child(_model)
	_tree = _model.get_meta("tree")
	if not is_local:
		# Animation avancée à la main (voir _animate_lod) : moins souvent de loin ou hors de l'écran
		_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_anim_phase = randf() * 0.05  # décale les personnages pour ne pas tous les animer à la même image
		# Visible à l'écran ? Tient compte des murs (occlusion) : un personnage caché est animé au ralenti
		_onscreen = VisibleOnScreenNotifier3D.new()
		_onscreen.aabb = AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 2.0, 1.2))
		add_child(_onscreen)
	_set_loadout(class_id)

	# Anneau de couleur au sol pour repérer l'équipe
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.45
	torus.outer_radius = 0.55
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.15, 1)
	_ring.position.y = 0.04
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = color
	_ring.material_override = ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	head = Node3D.new()
	head.position.y = EYE_HEIGHT
	add_child(head)

	_label = Label3D.new()
	_label.text = display_name
	_label.position.y = 2.15
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.outline_size = 10
	_label.modulate = color.lightened(0.35)
	add_child(_label)

	face_center()
	_net_pos = position
	_net_yaw = rotation.y
	_prev_pos = position

	if is_bot and multiplayer.is_server():
		bot = BotScript.new()
		bot.c = self
		bot.game = game
		bot.map = game.map
		bot.difficulty = clampi(int(game.settings.difficulty), 0, 2)

	if is_local:
		_model.visible = false
		_label.visible = false
		_ring.visible = false
		camera = Camera3D.new()
		camera.fov = float(Net.gfx.fov)
		camera.far = Net.view_distance()
		Net.graphics_changed.connect(_on_graphics_changed)
		camera.near = 0.03
		head.add_child(camera)
		camera.make_current()
		_viewmodel = Node3D.new()
		_viewmodel.position = VIEWMODEL_POS
		camera.add_child(_viewmodel)
		_build_viewmodel()
		_update_viewmodel()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Lampe torche la nuit : celle du joueur local suit la caméra, celles des autres sont sur leur tête
	if game != null and game.map != null and (game.map.night or game.map.cycle):
		_flashlight = SpotLight3D.new()
		_flashlight.add_to_group("flashlights")  # allumées et éteintes par le cycle jour/nuit
		_flashlight.visible = game.map.night or (game.daycycle != null and game.daycycle.dark > 0.6)
		_flashlight.light_color = Color(1.0, 0.95, 0.85)
		_flashlight.spot_range = 28.0 if is_local else 18.0
		_flashlight.spot_angle = 24.0
		_flashlight.light_energy = 2.4 if is_local else 1.6
		_flashlight.shadow_enabled = false
		if is_local:
			_flashlight.position = Vector3(0.15, -0.1, 0)
			camera.add_child(_flashlight)
		else:
			_flashlight.position = Vector3(0, 0.1, -0.3)
			head.add_child(_flashlight)


func get_color() -> Color:
	if team >= 0:
		return Data.TEAM_COLORS[team]
	return Color.from_hsv(float(absi(char_id.hash()) % 360) / 360.0, 0.65, 0.95)


func eye_position() -> Vector3:
	return global_position + Vector3(0, EYE_HEIGHT, 0)


## Hauteur du torse visée par les bots (plus basse pendant une glissade).
func aim_height() -> float:
	return 0.7 if sliding else 1.3


func muzzle_position() -> Vector3:
	if is_local and _viewmodel != null and _viewmodel.visible:
		var length: float = Data.WEAPONS[weapon].len
		return _viewmodel.global_position - camera.global_transform.basis.z * (length / 2.0)
	return _gun.global_position - head.global_transform.basis.z * 0.55 + Vector3(0, 0.1, 0)


func face_center() -> void:
	rotation.y = atan2(position.x, position.z)


# --- Réseau -----------------------------------------------------------------------

func net_target(pos: Vector3, yaw: float, pitch: float) -> void:
	if Time.get_ticks_msec() < _net_ignore_until:
		return
	_net_pos = pos
	_net_yaw = yaw
	_net_pitch = pitch
	if position.distance_to(pos) > 8.0:
		position = pos


## Monte dans un véhicule (id) ou en descend (""). Le personnage est caché et ne bloque plus rien.
func set_driving(id: String) -> void:
	driving = id
	var inside := id != ""
	_shape.set_deferred("disabled", inside)
	if _model != null:
		_model.visible = not inside
	if _label != null and not is_local:
		_label.visible = not inside and alive
	if _viewmodel != null:
		_viewmodel.visible = not inside
	velocity = Vector3.ZERO
	zoomed = false


func set_dead(dead: bool) -> void:
	if dead and driving != "":
		set_driving("")
	alive = not dead
	set_sliding(false)
	_shape.set_deferred("disabled", dead)
	if dead:
		zoomed = false
		inspect = 0.0
		velocity = Vector3.ZERO
		if is_local:
			visible = false
		else:
			_set_state("dead")
			_label.visible = false
			_ring.visible = false
			_hide_t = DEATH_SHOW_TIME
	else:
		visible = true
		_hide_t = 0.0
		if not is_local:
			_label.visible = true
			_ring.visible = true
		_set_state("alive")


func respawn(pos: Vector3, cls := -1, arm := {}) -> void:
	if driving != "":
		set_driving("")  # nouvelle manche : on sort du véhicule
		if is_local:
			camera.make_current()
	var changed := false
	if not arm.is_empty():
		armory = arm  # armes / accessoires modifiés pendant la partie
		changed = true
		_gun = null  # force le nouveau skin / accessoires sur l'arme tenue
	if cls >= 0 and (cls != class_id or changed):
		_set_loadout(cls)
	position = pos
	_net_pos = pos
	_prev_pos = pos
	velocity = Vector3.ZERO
	hp = 100
	armor = 0
	grenades = Data.GRENADES_START.duplicate()
	speed_t = 0.0
	damage_t = 0.0
	_net_ignore_until = Time.get_ticks_msec() + 300
	face_center()
	_net_yaw = rotation.y
	set_dead(false)
	if is_local:
		for i in ammo.size():
			ammo[i] = wstats(i).mag
		reloading = 0.0
		head.rotation.x = 0.0
		head.rotation.z = 0.0
		head.position.y = EYE_HEIGHT
	if bot != null:
		bot.reset()


# --- Boucle ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	speed_t = maxf(0.0, speed_t - delta)
	damage_t = maxf(0.0, damage_t - delta)
	_melee_cd -= delta
	if is_local:
		if alive:
			if driving == "":
				_local_control(delta)
	elif bot != null:
		if alive:
			bot.think(delta)
			# Les bots glissent de temps en temps pendant un combat
			if bot._enemy != null and bot.difficulty > 0 and randf() < delta * 0.25:
				start_slide()
			_move(delta, bot.move_dir, bot.jump, bot.sprint)
	else:
		var k := minf(1.0, delta * 15.0)
		position = position.lerp(_net_pos, k)
		rotation.y = lerp_angle(rotation.y, _net_yaw, k)
		head.rotation.x = lerpf(head.rotation.x, _net_pitch, k)

	if not is_local:
		_update_animation(delta)
	_footsteps(delta)


## Bruits de pas : un pas tous les ~2 m parcourus au sol (sauf en glissade).
func _footsteps(delta: float) -> void:
	if not alive or game == null or game.sfx == null or sliding:
		return
	var spd: float = Vector2(velocity.x, velocity.z).length() if (is_local or bot != null) else _speed
	var grounded: bool = is_on_floor() if (is_local or bot != null) else absf(position.y - _net_pos.y) < 0.3
	if not grounded or spd < 1.5:
		return
	_step += spd * delta
	if _step >= 2.1:
		_step = 0.0
		var n := "footstep_concrete_%03d" % (randi() % 5)
		if is_local:
			game.sfx.play(n, null, -14.0, 0.1)
		else:
			game.sfx.play(n, global_position, -4.0, 0.1, 35.0)


func _update_animation(delta: float) -> void:
	var moved := Vector2(position.x - _prev_pos.x, position.z - _prev_pos.z).length() / maxf(delta, 0.001)
	_prev_pos = position
	_speed = lerpf(_speed, moved, minf(1.0, delta * 10.0))
	if not alive:
		if _hide_t > 0.0:
			_hide_t -= delta
			if _hide_t <= 0.0:
				visible = false
		return
	# Jambes selon la vitesse (0 arrêt, 2.5 marche, 6 jogging, 9.5 sprint), buste selon l'angle de visée
	_tree.set("parameters/loco/blend_position", clampf(_speed, 0.0, 10.0))
	_tree.set("parameters/aim/blend_position", clampf(head.rotation.x, -1.0, 1.0))
	_slide_blend = move_toward(_slide_blend, 1.0 if sliding else 0.0, delta * 8.0)
	_tree.set("parameters/slide/blend_amount", _slide_blend)


## Joue l'animation de tir du haut du corps (vue par les autres joueurs).
func play_shoot() -> void:
	if _tree != null and alive:
		_tree.set("parameters/shoot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _set_state(state: String) -> void:
	if _tree == null or _state == state:
		return
	_state = state
	_tree.set("parameters/state/transition_request", state)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var s: float = Net.mouse_sensitivity * (_zoom_fov() / float(Net.gfx.fov) if zoomed else 1.0)
		rotation.y -= event.relative.x * s
		_sway += event.relative.clampf(-60.0, 60.0) * 0.5
		_sway = _sway.limit_length(80.0)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * s, -1.5, 1.5)
		return
	if not alive:
		return
	if event.is_action_pressed("weapon_1"):
		switch_weapon(0)
	elif event.is_action_pressed("weapon_2"):
		switch_weapon(1)
	elif event.is_action_pressed("weapon_3"):
		switch_weapon(2)
	elif event.is_action_pressed("reload"):
		start_reload()
	elif event.is_action_pressed("grenade"):
		throw_grenade(0)
	elif event.is_action_pressed("smoke"):
		throw_grenade(1)
	elif event.is_action_pressed("flashlight") and _flashlight != null:
		_flashlight.visible = not _flashlight.visible
		game.sfx.play("metalClick", null, -14.0, 0.0)
	elif event.is_action_pressed("melee"):
		melee()
	elif event.is_action_pressed("inspect"):
		start_inspect()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			switch_weapon((slot + 2) % 3)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			switch_weapon((slot + 1) % 3)


const MANTLE_TIME := 0.38

## Escalade : en avançant contre un rebord entre 0,5 et 1,9 m (au saut ou en l'air), on monte dessus.
func _try_mantle(input: Vector2, jump_now: bool) -> bool:
	if sliding or input.y > -0.3 or (is_on_floor() and not jump_now):
		return false
	if not is_on_floor() and velocity.y > 3.0:
		return false  # encore en pleine montée de saut
	var fwd := -global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var ex: Array[RID] = [get_rid()]
	var chest := global_position + Vector3(0, 0.9, 0)
	var wall: Dictionary = game._ray(chest, chest + fwd * 0.75, ex, 1)
	if wall.is_empty():
		return false
	# Dessus du rebord : on cherche le sol un peu derrière le mur
	var probe: Vector3 = wall.position + fwd * 0.4
	var top: Dictionary = game._ray(Vector3(probe.x, global_position.y + 2.3, probe.z), Vector3(probe.x, global_position.y + 0.3, probe.z), ex, 1)
	if top.is_empty():
		return false
	var h: float = top.position.y - global_position.y
	if h < 0.5 or h > 1.9 or top.normal.y < 0.7:
		return false
	# Assez de place au-dessus pour se tenir debout
	var head_room: Dictionary = game._ray(top.position + Vector3(0, 0.05, 0), top.position + Vector3(0, 1.75, 0), ex, 1)
	if not head_room.is_empty():
		return false
	_mantle_from = global_position
	_mantle_to = top.position + fwd * 0.15 + Vector3(0, 0.05, 0)
	_mantle_t = MANTLE_TIME
	velocity = Vector3.ZERO
	game.sfx.play("cloth1", null, -6.0, 0.1)
	return true


func _mantle(delta: float) -> void:
	_mantle_t = maxf(0.0, _mantle_t - delta)
	var k := 1.0 - _mantle_t / MANTLE_TIME
	# D'abord monter, puis avancer sur le rebord
	var up := smoothstep(0.0, 0.65, k)
	var fwd := smoothstep(0.45, 1.0, k)
	global_position = Vector3(lerpf(_mantle_from.x, _mantle_to.x, fwd), lerpf(_mantle_from.y, _mantle_to.y, up), lerpf(_mantle_from.z, _mantle_to.z, fwd))
	if _mantle_t <= 0.0:
		velocity = Vector3.ZERO


## Double saut et course sur les murs (si l'hôte a activé les mouvements avancés).
func _advanced_air(delta: float, input: Vector2, jump_now: bool, sprint: bool) -> void:
	_grav_scale = 1.0
	if is_on_floor():
		_air_jumps = 0
		_wallrun_t = 0.0
		_wall_side = 0.0
		return
	if game == null or not bool(game.settings.get("advmove", false)):
		return
	var ex: Array[RID] = [get_rid()]
	var right := global_transform.basis.x
	var hspeed := Vector2(velocity.x, velocity.z).length()
	# Course sur les murs : en l'air, en avançant vite, un mur juste à gauche ou à droite
	var side := 0.0
	var normal := Vector3.ZERO
	if input.y < -0.3 and hspeed > WALK_SPEED * 0.9 and _wallrun_t < 1.4:
		var from := global_position + Vector3(0, 1.0, 0)
		for s in [1.0, -1.0]:
			var hit: Dictionary = game._ray(from, from + right * s * 0.8, ex, 1)
			if not hit.is_empty() and absf(hit.normal.y) < 0.3:
				side = s
				normal = hit.normal
				break
	if side != 0.0:
		if _wall_side == 0.0:
			velocity.y = maxf(velocity.y, 1.5)  # petit élan en accrochant le mur
		_wall_side = side
		_wall_normal = normal
		_wallrun_t += delta
		_grav_scale = 0.18
		velocity.y = maxf(velocity.y, -1.2)
		_air_jumps = 0  # le mur redonne le double saut
		if jump_now:
			# Saut depuis le mur : on est repoussé de l'autre côté
			velocity += _wall_normal * 6.5
			velocity.y = JUMP_VELOCITY
			_wallrun_t = 1.4
			_wall_side = 0.0
			game.sfx.play("cloth1", null, -6.0, 0.1)
		return
	_wall_side = 0.0
	if jump_now and _air_jumps == 0:
		_air_jumps = 1
		velocity.y = JUMP_VELOCITY * 0.92
		game.sfx.play("cloth1", null, -8.0, 0.1)


func _local_control(delta: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var input := Vector2.ZERO
	if captured:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := transform.basis * Vector3(input.x, 0, input.y)
	dir.y = 0
	var sprint := captured and Input.is_action_pressed("sprint") and input.y < -0.1
	if captured and Input.is_action_just_pressed("slide"):
		start_slide()
	var jump_now := captured and Input.is_action_just_pressed("jump")
	if _mantle_t > 0.0:
		_mantle(delta)
	elif not _try_mantle(input, jump_now):
		_advanced_air(delta, input, jump_now, sprint)
		_move(delta, dir, captured and Input.is_action_pressed("jump"), sprint)
	_weapons(delta, captured)
	# Caméra plus basse et légèrement penchée pendant la glissade
	var k := minf(1.0, delta * 12.0)
	head.position.y = lerpf(head.position.y, SLIDE_EYE if sliding else EYE_HEIGHT, k)
	# Inclinaison à gauche / droite (limitée si un mur est trop près)
	var want := 0.0
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not sliding:
		want = Input.get_action_strength("lean_right") - Input.get_action_strength("lean_left")
	if want != 0.0:
		var from: Vector3 = global_position + Vector3(0, head.position.y, 0)
		var side: Vector3 = global_transform.basis.x * signf(want)
		var hit: Dictionary = game._ray(from, from + side * 0.7, [get_rid()] as Array[RID], 1)
		if not hit.is_empty():
			want *= clampf((from.distance_to(hit.position) - 0.25) / 0.45, 0.0, 1.0)
	lean = move_toward(lean, want, delta * 5.0)
	_apply_lean()
	_tilt = lerpf(_tilt, (0.06 if sliding else 0.0) + _wall_side * 0.12, k)  # penché pendant la course sur un mur
	head.rotation.z = _tilt - lean * 0.2


## Glissade : possible au sol en courant, garde l'élan puis ralentit.
func start_slide() -> void:
	var hvel := Vector3(velocity.x, 0, velocity.z)
	if sliding or _slide_cd > 0.0 or not is_on_floor() or hvel.length() < 4.0:
		return
	_slide_dir = hvel.normalized()
	_slide_t = SLIDE_TIME
	set_sliding(true)


func set_sliding(on: bool) -> void:
	if sliding == on:
		return
	sliding = on
	# Hitbox plus basse pendant la glissade (aussi sur l'hôte, qui valide les tirs)
	var cap: CapsuleShape3D = _shape.shape
	cap.height = 1.1 if on else 1.8
	_shape.position.y = cap.height / 2.0
	if not on:
		_slide_cd = SLIDE_COOLDOWN


func _move(delta: float, dir: Vector3, want_jump: bool, want_sprint: bool) -> void:
	_slide_cd -= delta
	if sliding:
		_slide_move(delta, dir, want_jump)
		return
	if is_on_floor():
		if want_jump:
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * _grav_scale * delta
	var speed := (SPRINT_SPEED if want_sprint else WALK_SPEED) * float(Data.CLASSES[class_id].speed)
	if zombie:
		speed = SPRINT_SPEED * 0.95 if zombie_fast else WALK_SPEED * 0.75
	if speed_t > 0.0:
		speed *= 1.3
	var accel := (60.0 if is_on_floor() else 15.0) * delta
	velocity.x = move_toward(velocity.x, dir.x * speed, accel)
	velocity.z = move_toward(velocity.z, dir.z * speed, accel)
	move_and_slide()


func _slide_move(delta: float, dir: Vector3, want_jump: bool) -> void:
	_slide_t -= delta
	var t := 1.0 - _slide_t / SLIDE_TIME
	var speed := lerpf(SLIDE_SPEED, SLIDE_END_SPEED, t * t)
	# On peut un peu orienter la glissade avec les touches
	if dir.length() > 0.1:
		_slide_dir = _slide_dir.slerp(dir.normalized(), minf(1.0, delta * 2.0)).normalized()
	velocity.x = _slide_dir.x * speed
	velocity.z = _slide_dir.z * speed
	if is_on_floor():
		velocity.y = -1.0
		if want_jump:
			# Saut glissé : on garde l'élan
			velocity.y = JUMP_VELOCITY
			set_sliding(false)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	var real := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if _slide_t <= 0.0 or (real < 2.0 and _slide_t < SLIDE_TIME - 0.1):
		set_sliding(false)


# --- Armes (joueur local) ----------------------------------------------------------

func switch_weapon(i: int) -> void:
	if i == slot or not alive or i < 0 or i >= loadout.size():
		return
	slot = i
	weapon = loadout[i]
	reloading = 0.0
	inspect = 0.0
	zoomed = false
	_fire_cd = 0.25
	_draw = 1.0
	game.sfx.play("cloth1", null, -10.0)
	_update_viewmodel()


## Inspection de l'arme tenue (touche Y par défaut).
func start_inspect() -> void:
	if inspect > 0.0 or reloading > 0.0 or zoomed or _draw > 0.3 or zombie or driving != "":
		return
	inspect = INSPECT_TIME
	game.sfx.play("cloth1", null, -12.0)


## Position et rotation de l'arme au moment p (0-1) de l'inspection, avec des transitions douces.
func _inspect_pose(p: float) -> Array:
	for i in range(1, INSPECT_POSES.size()):
		var b: Array = INSPECT_POSES[i]
		if p <= float(b[0]):
			var a: Array = INSPECT_POSES[i - 1]
			var k := smoothstep(float(a[0]), float(b[0]), p)
			return [(a[1] as Vector3).lerp(b[1], k), (a[2] as Vector3).lerp(b[2], k)]
	return [Vector3.ZERO, Vector3.ZERO]


func start_reload() -> void:
	var w: Dictionary = wstats(weapon)
	if reloading > 0.0 or ammo[weapon] >= w.mag:
		return
	reloading = w.reload
	_reload_step = 0
	game.sfx.play("cloth1", null, -12.0)
	zoomed = false


## Rechargement à la première personne (r : progression 0 -> 1) : la main gauche va au chargeur,
## le retire (il tombe), en prend un neuf plus bas, l'enfonce puis revient sur l'arme.
func _reload_anim(r: float) -> void:
	var g: Node3D = _view_guns[slot] if slot < _view_guns.size() else null
	if _reload_g != g and is_instance_valid(_reload_g):
		_pose_reload(_reload_g, 0.0)
	_reload_g = g
	if g == null:
		return
	_pose_reload(g, r)
	if r <= 0.0:
		return
	# Chargeur retiré, main dans la poche, chargeur enfoncé
	if _reload_step < RELOAD_SOUNDS.size() and r >= float(RELOAD_SOUNDS[_reload_step][0]):
		game.sfx.play(RELOAD_SOUNDS[_reload_step][1], null, RELOAD_SOUNDS[_reload_step][2])
		_reload_step += 1


func _pose_reload(g: Node3D, r: float) -> void:
	var left := g.get_node_or_null("Arms/LeftArm") as Node3D
	var mag := g.get_node_or_null("Mag") as Node3D
	if left == null:
		return
	var grab: Vector3 = g.get_meta("mag_grab", Vector3.ZERO) - g.get_meta("lh_rest", Vector3.ZERO)
	var pulled: Vector3 = (g.get_meta("mag_out", Vector3.DOWN) as Vector3) * float(g.get_meta("mag_len", 0.05))
	var pouch := grab + Vector3(-0.1, -0.4, 0.12)  # sous l'écran : la poche à chargeurs
	var hand := Vector3.ZERO
	var m := Vector3.ZERO
	var shown := true
	if r <= 0.0:
		pass
	elif r < 0.18:  # la main va au chargeur
		hand = grab * smoothstep(0.0, 0.18, r)
	elif r < 0.32:  # elle le retire
		m = pulled * smoothstep(0.18, 0.32, r)
		hand = grab + m
	elif r < 0.5:  # l'ancien chargeur tombe, la main descend en chercher un neuf
		var k := (r - 0.32) / 0.18
		hand = (grab + pulled).lerp(pouch, smoothstep(0.0, 1.0, k))
		m = pulled + Vector3(-0.03 * k, -1.2 * k * k, 0.0)
		shown = k < 0.85
	elif r < 0.68:  # elle remonte avec le neuf
		hand = pouch.lerp(grab + pulled, smoothstep(0.5, 0.68, r))
		m = hand - grab
	elif r < 0.8:  # elle l'enfonce
		m = pulled * (1.0 - smoothstep(0.68, 0.8, r))
		hand = grab + m
	else:  # puis revient sous l'arme
		hand = grab * (1.0 - smoothstep(0.8, 1.0, r))
	left.position = hand
	if mag != null:
		mag.position = m
		mag.visible = shown


func _weapons(delta: float, captured: bool) -> void:
	var w: Dictionary = wstats(weapon)
	_fire_cd -= delta
	_kick = move_toward(_kick, 0.0, delta * 0.6)
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			reloading = 0.0
			ammo[weapon] = w.mag
			game.sfx.play("metalLatch", null, -6.0)
	zoomed = captured and int(w.zoom) > 0 and reloading <= 0.0 and Input.is_action_pressed("zoom")
	var base_fov := float(Net.gfx.fov) + (8.0 if sliding else 0.0)
	camera.fov = lerpf(camera.fov, _zoom_fov() if zoomed else base_fov, minf(1.0, delta * (18.0 if zoomed else 8.0)))
	var ads: bool = zoomed and w.get("optic", false)  # visée au point rouge : l'arme reste visible, centrée
	_viewmodel.visible = not zoomed or ads
	_ads = move_toward(_ads, 1.0 if ads else 0.0, delta * 7.0)

	# Animations à la première personne : balancement, course, recul, rechargement, changement d'arme,
	# atterrissage et inertie quand on tourne la souris
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hspeed > 0.5:
		_bob += delta * hspeed * 1.6
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor and _fall_speed < -4.0:
		_land = clampf(-_fall_speed / 14.0, 0.2, 1.0)
	_was_on_floor = on_floor
	_fall_speed = velocity.y
	_land = move_toward(_land, 0.0, delta * 4.0)
	_draw = move_toward(_draw, 0.0, delta * 3.5)
	_sway = _sway.lerp(Vector2.ZERO, minf(1.0, delta * 8.0))
	var sprinting := on_floor and hspeed > WALK_SPEED * 1.15 and not sliding
	_sprint_blend = move_toward(_sprint_blend, 1.0 if sprinting else 0.0, delta * 5.0)
	var amp := minf(hspeed / WALK_SPEED, 1.5) * (1.0 + _sprint_blend)
	var bob := Vector3(sin(_bob) * 0.012, -absf(cos(_bob)) * 0.012, 0) * amp
	var r := 0.0  # progression du rechargement (0 -> 1)
	if reloading > 0.0:
		r = 1.0 - reloading / float(w.reload)
	var reload_curve := sin(r * PI)
	_reload_anim(r)
	# En visée, le point rouge du viseur est placé exactement dans l'axe de la caméra
	var ads_pos := Vector3(0, -0.105, -0.36)
	if slot < _view_guns.size() and _view_guns[slot].has_meta("sight"):
		ads_pos = Vector3(0, 0, -ADS_EYE) - (_view_guns[slot].get_meta("sight") as Vector3)
	var target := VIEWMODEL_POS.lerp(ads_pos, _ads) + bob * (1.0 - _ads * 0.9) + Vector3(0, 0, _kick)
	target += Vector3(-0.08, -0.08, 0.04) * _sprint_blend
	target += Vector3(0.03, -0.07, 0.03) * reload_curve
	target += Vector3(0, -0.35, 0.1) * _draw
	target += Vector3(0, -0.05, 0) * _land
	target += Vector3(-_sway.x, _sway.y, 0) * 0.0006
	# Inspection : on fait tourner l'arme pour la regarder (annulée en visant, tirant, rechargeant ou sprintant)
	var insp_rot := Vector3.ZERO
	if inspect > 0.0:
		if zoomed or reloading > 0.0 or _sprint_blend > 0.5 or (captured and Input.is_action_pressed("shoot")):
			inspect = 0.0
		else:
			inspect = maxf(0.0, inspect - delta)
			var pose := _inspect_pose(1.0 - inspect / INSPECT_TIME)
			target += pose[0]
			insp_rot = pose[1]
	_viewmodel.position = _viewmodel.position.lerp(target, minf(1.0, delta * 20.0))
	var rot := Vector3(_kick * 2.0 - 0.25 * reload_curve - 0.5 * _draw - 0.15 * _land, 0.55 * _sprint_blend - _sway.x * 0.002, 0.45 * reload_curve + 0.25 * _sprint_blend)
	rot *= 1.0 - _ads * 0.85  # en visée, l'arme reste droite pour garder le point au centre
	rot += insp_rot
	_viewmodel.rotation = _viewmodel.rotation.lerp(rot, minf(1.0, delta * 15.0))
	# Tremblement de caméra (explosions proches)
	var sh: float = game.sfx.shake if game.sfx != null else 0.0
	camera.h_offset = randf_range(-1.0, 1.0) * sh * 0.08
	camera.v_offset = randf_range(-1.0, 1.0) * sh * 0.08
	_update_swing(delta)

	var trigger := captured and Input.is_action_pressed("shoot")
	if not trigger:
		_trigger_released = true
		return
	if _fire_cd > 0.0 or reloading > 0.0 or _swing > 0.3 or (not w.auto and not _trigger_released):
		return
	if ammo[weapon] <= 0:
		start_reload()
		return
	_trigger_released = false
	_fire_cd = w.rate
	ammo[weapon] -= 1

	var steady: bool = w.get("bipod", false) and Vector2(velocity.x, velocity.z).length() < 0.5 and is_on_floor()
	var spread: float = w.spread * (0.75 if ads else 1.0) * (0.5 if steady else 1.0) * (float(w.get("hip_spread", 1.0)) if not zoomed else 1.0)
	if int(w.zoom) > 0 and not zoomed and not w.get("optic", false):
		spread = 6.0
	if int(w.pellets) == 1 and (not is_on_floor() or (hspeed > 6.5 and not sliding)):
		spread += 2.5
	var b := camera.global_transform.basis
	var dirs := PackedVector3Array()
	for i in int(w.pellets):
		dirs.append(_spread_dir(b, spread))
	game.local_fire(self, weapon, camera.global_position, dirs)

	head.rotation.x = clampf(head.rotation.x + float(w.recoil) * (0.5 if steady else 1.0), -1.5, 1.5)
	_kick = clampf(float(w.recoil) * 1.5, 0.04, 0.14)
	if ammo[weapon] <= 0:
		start_reload()


func _spread_dir(b: Basis, degrees: float) -> Vector3:
	var a := deg_to_rad(degrees) * sqrt(randf())
	var t := randf() * TAU
	return (b * Vector3(sin(a) * cos(t), sin(a) * sin(t), -cos(a))).normalized()


func _update_viewmodel() -> void:
	for i in _view_guns.size():
		_view_guns[i].visible = i == slot


func _zoom_fov() -> float:
	var z := int(wstats(weapon).zoom)
	return float(z) if z > 0 else ZOOM_FOV


## Change de classe : 3 nouvelles armes, chargeurs pleins.
func _set_loadout(cls: int) -> void:
	class_id = clampi(cls, 0, Data.CLASSES.size() - 1)
	loadout = Data.class_weapons(class_id, armory if armory is Dictionary else {})
	slot = 0
	weapon = bot_weapon() if is_bot else loadout[0]
	slot = loadout.find(weapon)
	reloading = 0.0
	zoomed = false
	ammo.clear()
	for i in Data.WEAPONS.size():
		ammo.append(wstats(i).mag)
	show_weapon(weapon)
	if _viewmodel != null:
		_build_viewmodel()
		_update_viewmodel()


func _build_viewmodel() -> void:
	for g in _view_guns:
		g.queue_free()
	_view_guns.clear()
	for wi in loadout:
		var g := Models.weapon(Data.WEAPONS[wi].model, Data.WEAPONS[wi].len)
		Models.add_attachments(g.get_child(0).get_child(0), custom(wi)["att"])
		Models.add_trinkets(g.get_child(0).get_child(0), custom(wi))
		Models.apply_camo(g, Data.CAMOS[custom(wi)["skin"]])
		Arms.add_to(g, Data.WEAPONS[wi].model)
		_viewmodel.add_child(g)
		# Centre du viseur point rouge dans le repère de l'arme : sert à aligner l'œil en visée
		var sp := g.find_child("SightPoint", true, false) as Node3D
		if sp != null:
			g.set_meta("sight", g.to_local(sp.global_position))
		_view_guns.append(g)


## Arme tenue en main vue par les autres joueurs.
## Transforme ce personnage en zombie : peau verdâtre, yeux rouges, pas d'arme, nom en rouge.
func make_zombie(p_hp: int, fast: bool) -> void:
	zombie = true
	zombie_fast = fast
	hp = p_hp
	People.hold_gun(_model, "")
	_gun = null
	var tint := StandardMaterial3D.new()
	tint.albedo_color = Color(0.55, 0.85, 0.45) if not fast else Color(0.85, 0.55, 0.45)
	tint.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		m.material_overlay = tint
	# Yeux rouges lumineux
	var eyes := OmniLight3D.new()
	eyes.light_color = Color(1, 0.1, 0.05)
	eyes.light_energy = 0.8
	eyes.omni_range = 1.2
	eyes.position = Vector3(0, 1.65, -0.15)
	add_child(eyes)
	if _label != null:
		_label.text = "Zombie" if not fast else "Zombie coureur"
		_label.modulate = Color(0.6, 1.0, 0.4) if not fast else Color(1.0, 0.5, 0.3)


func show_weapon(wi: int) -> void:
	if zombie:
		return
	if _gun != null and _gun.get_meta("weapon", -1) == wi:
		return
	_gun = People.hold_gun(_model, Data.WEAPONS[wi].model, float(Data.WEAPONS[wi].len) * 1.2)
	_gun.set_meta("weapon", wi)
	Models.add_attachments(_gun, custom(wi)["att"])
	Models.add_trinkets(_gun, custom(wi))
	Models.apply_camo(_gun, Data.CAMOS[custom(wi)["skin"]])


func _on_graphics_changed() -> void:
	camera.far = Net.view_distance()


func _process(_delta: float) -> void:
	if not is_local:
		_animate_lod(_delta)
	# L'arme pointe toujours dans la direction visée (et pas selon la rotation de la main)
	if not is_local and alive and visible and _gun != null:
		People.aim_gun(_gun, _model, -head.global_transform.basis.z)


## Les animations des autres personnages sont le plus gros coût du jeu sur une petite configuration.
## Proche et à l'écran : à chaque image ; plus loin : 15 puis 8 fois par seconde ;
## hors de l'écran, caché derrière un mur ou invisible : 4 fois par seconde (la pose reste à peu près juste pour les ombres).
const ANIM_STEPS := [0.0, 1.0 / 15.0, 1.0 / 8.0, 0.25]

func _animate_lod(delta: float) -> void:
	if _tree == null:
		return
	_anim_acc += delta
	var step: float = ANIM_STEPS[3]
	var cam := get_viewport().get_camera_3d()
	if visible and cam != null:
		var p := global_position + Vector3(0, 1.0, 0)
		# Caché derrière un mur ou hors du champ : comme hors de l'écran ; animé normalement dès qu'il redevient visible
		if _onscreen.is_on_screen() and cam.is_position_in_frustum(p):
			var d := cam.global_position.distance_to(p)
			step = ANIM_STEPS[0] if d < 14.0 else (ANIM_STEPS[1] if d < 32.0 else ANIM_STEPS[2])
	if _anim_acc + _anim_phase < step:
		return
	_anim_phase = 0.0
	_tree.advance(_anim_acc)
	_anim_acc = 0.0


## Arme utilisée par un bot : la première arme « simple » (une balle, sans explosion) de sa classe.
func bot_weapon() -> int:
	for wi in loadout:
		if int(Data.WEAPONS[wi].pellets) == 1 and float(Data.WEAPONS[wi].splash) == 0.0:
			return wi
	return loadout[0]


# --- Grenades, couteau, bonus ---------------------------------------------------------

func throw_grenade(kind: int) -> void:
	if grenades[kind] <= 0 or _melee_cd > 0.0:
		return
	if not multiplayer.is_server():
		grenades[kind] -= 1  # le serveur décompte lui-même sa copie
	_melee_cd = 0.6
	_swing = 1.0  # l'arme s'abaisse pendant le lancer
	game.items.throw_grenade(self, kind)


func melee() -> void:
	if _melee_cd > 0.0:
		return
	_melee_cd = 0.6
	_swing = 1.0
	zoomed = false
	if _knife == null:
		_knife = Models.weapon("Knife_1", 0.32)
		_knife.scale = Vector3.ONE * 0.28  # le modèle est mesuré sur sa largeur : on le réduit
		_viewmodel.get_parent().add_child(_knife)
	_knife.visible = true
	game.local_melee(self)


## Animation du couteau et abaissement de l'arme (appelé chaque image pour le joueur local).
func _update_swing(delta: float) -> void:
	if _swing <= 0.0:
		if _knife != null:
			_knife.visible = false
		return
	_swing = maxf(0.0, _swing - delta * 2.5)
	var t := 1.0 - _swing
	if _knife != null and _knife.visible:
		# Coup de droite à gauche devant la caméra
		_knife.position = Vector3(lerpf(0.35, -0.25, t), -0.18 + sin(t * PI) * 0.06, -0.45)
		_knife.rotation = Vector3(-0.3, lerpf(0.9, -0.9, t), -0.5)
	_viewmodel.position.y -= sin(t * PI) * 0.25


## Effet d'un bonus ramassé (appelé sur toutes les machines).
func apply_pickup(kind: String) -> void:
	match kind:
		"ammo":
			for i in ammo.size():
				ammo[i] = wstats(i).mag
			grenades = Data.GRENADES_START.duplicate()
			reloading = 0.0
		"damage":
			damage_t = Data.DAMAGE_BOOST_TIME


## Armes imposées par le mode de jeu (course aux armes) à la place de celles de la classe.
func set_custom_loadout(weapons: Array) -> void:
	loadout = weapons.duplicate()
	slot = 0
	weapon = loadout[0]
	reloading = 0.0
	zoomed = false
	ammo[weapon] = wstats(weapon).mag
	show_weapon(weapon)
	if _viewmodel != null:
		_build_viewmodel()
		_update_viewmodel()
		_draw = 1.0


## Personnalisation d'une arme (skin + accessoires autorisés), vérifiée.
func custom(wi: int) -> Dictionary:
	var c: Dictionary = armory.get(str(wi), {}) if armory is Dictionary else {}
	var allowed := Data.attachments_for(wi)
	var att := []
	for a in c.get("att", []):
		var slot := Data.attachment_slot(String(a))
		var taken := false
		for b in att:
			if Data.attachment_slot(b) == slot:
				taken = true
		if allowed.has(a) and not att.has(a) and not taken:
			att.append(a)
	return {"skin": clampi(int(c.get("skin", 0)), 0, Data.CAMOS.size() - 1), "att": att,
		"charm": clampi(int(c.get("charm", 0)), 0, Data.CHARMS.size() - 1), "sticker": clampi(int(c.get("sticker", 0)), 0, Data.STICKERS.size() - 1)}


## Caractéristiques de l'arme avec ses accessoires.
func wstats(wi: int) -> Dictionary:
	return Data.weapon_stats(wi, custom(wi))


## Inclinaison : tête décalée sur le côté, corps penché et hitbox déplacée (sur toutes les machines).
func _apply_lean() -> void:
	head.position.x = lean * 0.45
	_shape.position.x = lean * 0.3
	if _model != null and not is_local:
		_model.rotation.z = -lean * 0.22


## Inclinaison reçue par le réseau (joueurs distants).
func set_lean(v: float) -> void:
	lean = clampf(v, -1.0, 1.0)
	head.rotation.z = -lean * 0.2
	_apply_lean()
