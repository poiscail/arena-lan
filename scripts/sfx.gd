extends Node3D
## Sons et petits effets visuels de la partie : tirs, impacts, pas, flash du canon, douilles,
## traces de balles et tremblement de caméra.
## Sons : The Free Firearm Sound Library (CC0) et Kenney (CC0), dans assets/sfx/.

const SFX_PATH := "res://assets/sfx/%s"
const MAX_DECALS := 80

var _cache := {}
var _decals := []
var _flash_mat: StandardMaterial3D
var _shell_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D
var shake := 0.0  # tremblement de caméra du joueur local (0..1)


func _ready() -> void:
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(1.0, 0.75, 0.35, 1.0)
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.9, 1))
	g.set_color(1, Color(1, 0.5, 0.1, 0))
	g.add_point(0.35, Color(1, 0.8, 0.4, 0.8))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	_flash_mat.albedo_texture = gt
	_shell_mat = StandardMaterial3D.new()
	_shell_mat.albedo_color = Color(0.85, 0.65, 0.25)
	_shell_mat.metallic = 0.8
	_shell_mat.roughness = 0.35
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(1.0, 0.8, 0.4)
	_build_fx_resources()


# --- Ressources partagées des effets (créées une fois) -----------------------------------------

var _soft_tex: GradientTexture2D   # disque blanc aux bords doux (fumée, poussière)
var _fire_tex: GradientTexture2D   # boule de feu : cœur blanc, jaune, orange, bord transparent
var _hole_mat: StandardMaterial3D  # trou de balle rond
var _scorch_mat: StandardMaterial3D  # trace noire d'explosion au sol
var _decal_mesh: QuadMesh
var _quad: QuadMesh                # 1 x 1, pour les particules face caméra
var _streak: BoxMesh               # étincelle étirée dans le sens de sa vitesse
var _streak_mat: StandardMaterial3D
var _debris_mesh: BoxMesh
var _debris_mat: StandardMaterial3D
var _fade_curve: Curve             # taille des particules : grandit puis se stabilise
var _shrink_curve: Curve           # taille des étincelles : rétrécit


func _radial(points: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(points.map(func(p): return p[0]))
	g.colors = PackedColorArray(points.map(func(p): return p[1]))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	return t


func _sprite_mat(tex: Texture2D, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


func _build_fx_resources() -> void:
	_soft_tex = _radial([[0.0, Color(1, 1, 1, 1)], [0.45, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0)]])
	_fire_tex = _radial([[0.0, Color(1, 1, 0.92, 1)], [0.25, Color(1, 0.85, 0.4, 1)], [0.6, Color(1, 0.4, 0.08, 0.6)], [1.0, Color(0.6, 0.1, 0, 0)]])
	_hole_mat = StandardMaterial3D.new()
	_hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole_mat.albedo_texture = _radial([[0.0, Color(0.02, 0.02, 0.02, 1)], [0.35, Color(0.05, 0.05, 0.05, 0.95)], [0.5, Color(0.2, 0.18, 0.16, 0.45)], [1.0, Color(0.3, 0.28, 0.25, 0)]])
	_scorch_mat = _hole_mat.duplicate()
	_scorch_mat.albedo_texture = _radial([[0.0, Color(0.03, 0.03, 0.03, 0.9)], [0.5, Color(0.06, 0.05, 0.05, 0.6)], [1.0, Color(0.1, 0.08, 0.07, 0)]])
	_decal_mesh = QuadMesh.new()
	_quad = QuadMesh.new()
	_streak = BoxMesh.new()
	_streak.size = Vector3(0.012, 0.14, 0.012)
	_streak_mat = StandardMaterial3D.new()
	_streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_mat.albedo_color = Color(1.0, 0.82, 0.45)
	_streak_mat.vertex_color_use_as_albedo = true
	_streak.material = _streak_mat
	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3(0.09, 0.06, 0.07)
	_debris_mat = StandardMaterial3D.new()
	_debris_mat.albedo_color = Color(0.22, 0.2, 0.18)
	_debris_mat.roughness = 1.0
	_debris_mesh.material = _debris_mat
	_fade_curve = Curve.new()
	_fade_curve.add_point(Vector2(0.0, 0.35))
	_fade_curve.add_point(Vector2(0.4, 0.85))
	_fade_curve.add_point(Vector2(1.0, 1.0))
	_shrink_curve = Curve.new()
	_shrink_curve.add_point(Vector2(0.0, 1.0))
	_shrink_curve.add_point(Vector2(1.0, 0.2))


## Qualité des effets (Options) : 0 bas, 1 moyen, 2 élevé, 3 ultra.
func _q() -> int:
	return clampi(int(Net.gfx.get("fx", 2)), 0, 3)


func _ramp(points: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(points.map(func(p): return p[0]))
	g.colors = PackedColorArray(points.map(func(p): return p[1]))
	return g


## Gerbe de particules d'un coup, supprimée après « life » secondes.
func _burst(pos: Vector3, mesh: Mesh, mat: Material, amount: int, lifetime: float, dir: Vector3, spread: float,
		v_min: float, v_max: float, gravity: Vector3, s_min: float, s_max: float, ramp: Gradient = null,
		curve: Curve = null, damping := 0.0, align := false, delay := 0.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false  # émis une fois placé : sinon les particules partent de l'origine de la carte
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.randomness = 0.5
	p.mesh = mesh
	p.material_override = mat
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.gravity = gravity
	p.damping_min = damping
	p.damping_max = damping * 1.4
	p.scale_amount_min = s_min
	p.scale_amount_max = s_max
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.particle_flag_align_y = align
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ramp != null:
		p.color_ramp = ramp
	if curve != null:
		p.scale_amount_curve = curve
	add_child(p)
	p.global_position = pos
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if is_instance_valid(p):
				p.emitting = true)
	else:
		p.emitting = true
	get_tree().create_timer(lifetime * 1.6 + delay + 0.1).timeout.connect(p.queue_free)
	return p


## Trace posée sur une surface (trou de balle, brûlure), effacée quand il y en a trop.
func _decal(pos: Vector3, normal: Vector3, size: float, mat: Material) -> void:
	var d := MeshInstance3D.new()
	d.mesh = _decal_mesh
	d.material_override = mat
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(d)
	d.global_position = pos + normal * 0.012
	var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT
	# Le quad est visible du côté +Z : on oriente -Z vers l'intérieur de la surface
	d.look_at(pos - normal, up)
	d.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	d.scale = Vector3(size, size, 1.0)
	_decals.append(d)
	if _decals.size() > MAX_DECALS:
		var old = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _stream(name: String) -> AudioStream:
	if not _cache.has(name):
		var path := SFX_PATH % name
		if not ResourceLoader.exists(path):
			path = SFX_PATH % (name + ".ogg")
		if not ResourceLoader.exists(path):
			path = SFX_PATH % (name + ".wav")
		_cache[name] = load(path) if ResourceLoader.exists(path) else null
	return _cache[name]


## Joue un son : en 2D (pos = null, pour le joueur local) ou placé dans le monde.
func play(name: String, pos = null, volume_db := 0.0, pitch_var := 0.06, max_dist := 120.0, pitch := 1.0) -> void:
	var s := _stream(name)
	if s == null:
		return
	var p: Node
	if pos == null:
		var p2 := AudioStreamPlayer.new()
		p2.stream = s
		p2.bus = Net.BUS_EFFECTS
		p2.volume_db = volume_db
		p2.pitch_scale = pitch + randf_range(-pitch_var, pitch_var)
		add_child(p2)
		p2.play()
		p2.finished.connect(p2.queue_free)
		p = p2
	else:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = s
		p3.bus = Net.BUS_EFFECTS
		p3.volume_db = volume_db
		p3.unit_size = 10.0
		p3.max_distance = max_dist
		p3.pitch_scale = pitch + randf_range(-pitch_var, pitch_var)
		add_child(p3)
		p3.global_position = pos
		p3.play()
		p3.finished.connect(p3.queue_free)
		p = p3


func play_random(base: String, count: int, pos = null, volume_db := 0.0) -> void:
	play("%s_%03d" % [base, randi() % count], pos, volume_db)


## Flash au bout du canon : étoile lumineuse, langue de feu dans l'axe du tir, lumière très brève
## et petite fumée (vue des autres joueurs).
func muzzle_flash(pos: Vector3, big := false, local := false, dir := Vector3.ZERO) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var s := (0.55 if big else 0.32) * (0.4 if local else 1.0) * randf_range(0.85, 1.15)
	qm.size = Vector2(s, s)
	q.mesh = qm
	q.material_override = _flash_mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.rotation.z = randf() * TAU
	add_child(q)
	q.global_position = pos
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 3.0 if big else 2.5
	light.omni_range = 5.0 if big else 4.0
	q.add_child(light)
	get_tree().create_timer(0.045).timeout.connect(q.queue_free)
	# Vue à la première personne : le flash suffit (une flamme si près de la caméra éblouirait)
	if _q() == 0 or dir == Vector3.ZERO or local:
		return
	_burst(pos, _quad, _sprite_mat_fire(), 6 if big else 4, 0.06, dir, 8.0, 6.0, 12.0, Vector3.ZERO,
			0.1, 0.3 if big else 0.2, _ramp([[0.0, Color(1, 0.9, 0.7, 0.8)], [1.0, Color(1, 0.5, 0.1, 0)]]))
	_burst(pos, _quad, _sprite_mat_smoke(), 3 if big else 2, 0.8, dir + Vector3(0, 0.6, 0), 25.0, 0.4, 1.0,
			Vector3(0, 0.5, 0), 0.15, 0.3, _ramp([[0.0, Color(0.8, 0.8, 0.8, 0.0)], [0.15, Color(0.8, 0.8, 0.8, 0.25)], [1.0, Color(0.8, 0.8, 0.8, 0)]]),
			_fade_curve, 2.0)


var _fire_sprite: StandardMaterial3D
var _smoke_sprite: StandardMaterial3D
func _sprite_mat_fire() -> StandardMaterial3D:
	if _fire_sprite == null:
		_fire_sprite = _sprite_mat(_fire_tex, true)
	return _fire_sprite


var _fireball_sprite: StandardMaterial3D
func _fireball_mat() -> StandardMaterial3D:
	if _fireball_sprite == null:
		_fireball_sprite = _sprite_mat(_fire_tex, false)
	return _fireball_sprite


func _sprite_mat_smoke() -> StandardMaterial3D:
	if _smoke_sprite == null:
		_smoke_sprite = _sprite_mat(_soft_tex, false)
	return _smoke_sprite


## Impact de balle : trou rond sur la surface, étincelles étirées et petit nuage de poussière
## (ou de sang sur un personnage).
func bullet_impact(pos: Vector3, normal: Vector3, on_character: bool) -> void:
	var q := _q()
	var n := normal if normal != Vector3.ZERO else Vector3.UP
	if not on_character and normal != Vector3.ZERO:
		_decal(pos, normal, randf_range(0.09, 0.13), _hole_mat)
	if on_character:
		_burst(pos, _quad, _sprite_mat_smoke(), 2 + q, 0.35, n, 60.0, 0.5, 1.5, Vector3(0, -1, 0), 0.15, 0.3,
				_ramp([[0.0, Color(0.55, 0.03, 0.03, 0.85)], [1.0, Color(0.4, 0.02, 0.02, 0)]]), _fade_curve, 3.0)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.025, 0.025, 0.025)
		bm.material = _blood_mat()
		_burst(pos, bm, null, 4 + q * 2, 0.3, n, 50.0, 1.5, 4.0, Vector3(0, -12, 0), 0.5, 1.0)
		return
	# Étincelles : traits fins qui suivent leur vitesse
	_burst(pos, _streak, null, 3 + q * 2, 0.22, n, 45.0, 3.0, 7.0, Vector3(0, -14, 0), 0.5, 1.0,
			_ramp([[0.0, Color(1, 0.95, 0.7)], [1.0, Color(1, 0.45, 0.1)]]), _shrink_curve, 0.0, true)
	if q == 0:
		return
	# Poussière : quelques bouffées qui s'écartent de la surface et retombent lentement
	_burst(pos + n * 0.05, _quad, _sprite_mat_smoke(), 2 + q, 0.7, n, 35.0, 0.6, 1.6, Vector3(0, -0.4, 0), 0.12, 0.25,
			_ramp([[0.0, Color(0.8, 0.76, 0.68, 0.4)], [1.0, Color(0.8, 0.76, 0.68, 0)]]), _fade_curve, 3.5)


## Explosion : flash, boule de feu, étincelles, débris, fumée qui monte et trace noire au sol.
func explosion(pos: Vector3, radius: float) -> void:
	var q := _q()
	var r := radius / 5.0  # 1 pour une grenade
	# Flash : grande lueur additive très brève
	var flash := MeshInstance3D.new()
	flash.mesh = _quad
	var fm := _sprite_mat(_fire_tex, true)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.vertex_color_use_as_albedo = false
	fm.albedo_color = Color(1, 0.95, 0.85, 1)
	flash.material_override = fm
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash.global_position = pos
	flash.scale = Vector3.ONE * 2.0 * r
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.28)
	light.light_energy = 9.0
	light.omni_range = radius * 3.0
	flash.add_child(light)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 7.0 * r, 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_property(fm, "albedo_color:a", 0.0, 0.18)
	tw.tween_property(light, "light_energy", 0.0, 0.5).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(flash.queue_free)
	# Boule de feu : sprites additifs qui jaillissent, gonflent et passent du blanc au rouge sombre
	# (mélange normal et non additif : sinon le feu disparaît sur les cartes claires)
	_burst(pos, _quad, _fireball_mat(), 10 + q * 5, 0.6, Vector3.UP, 90.0, 2.5 * r, 7.0 * r, Vector3(0, 2.0, 0),
			2.0 * r, 3.4 * r, _ramp([[0.0, Color(1, 1, 0.9, 1)], [0.25, Color(1, 0.75, 0.3, 0.95)], [0.6, Color(0.9, 0.3, 0.05, 0.6)], [1.0, Color(0.3, 0.05, 0, 0)]]),
			_fade_curve, 4.0)
	# Étincelles
	_burst(pos, _streak, null, 10 + q * 8, 0.7, Vector3.UP, 80.0, 8.0 * r, 18.0 * r, Vector3(0, -12, 0), 1.0, 2.0,
			_ramp([[0.0, Color(1, 0.95, 0.7)], [1.0, Color(1, 0.4, 0.05)]]), _shrink_curve, 0.5, true)
	if q >= 1:
		# Débris de sol projetés en cloche
		_burst(pos, _debris_mesh, null, 6 + q * 4, 1.3, Vector3.UP, 60.0, 5.0 * r, 11.0 * r, Vector3(0, -16, 0), 0.5, 1.4)
	# Fumée sombre qui monte après le feu et se dissipe
	_burst(pos + Vector3(0, 0.3, 0), _quad, _sprite_mat_smoke(), 8 + q * 5, 3.2, Vector3.UP, 75.0, 1.2 * r, 3.5 * r,
			Vector3(0, 0.8, 0), 3.2 * r, 5.2 * r,
			_ramp([[0.0, Color(0.2, 0.18, 0.17, 0.0)], [0.12, Color(0.22, 0.2, 0.19, 0.7)], [0.6, Color(0.35, 0.33, 0.32, 0.4)], [1.0, Color(0.45, 0.44, 0.43, 0)]]),
			_fade_curve, 1.6, false, 0.06)
	# Trace noire sur le sol (ou le mur) le plus proche
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.3, 0), pos + Vector3(0, -2.0, 0), 1))
	if not hit.is_empty():
		_decal(hit.position, hit.normal, 2.6 * r, _scorch_mat)


## Nuage d'une grenade fumigène : bouffées face caméra aux bords doux (matériau par bouffée,
## pour que items.gd puisse les estomper).
func smoke_puff_mat() -> StandardMaterial3D:
	var m := _sprite_mat(_soft_tex, false)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = false
	m.albedo_color = Color(0.82, 0.84, 0.86, 0.85)
	return m


var _blood: StandardMaterial3D
func _blood_mat() -> StandardMaterial3D:
	if _blood == null:
		_blood = StandardMaterial3D.new()
		_blood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blood.albedo_color = Color(0.6, 0.05, 0.05)
	return _blood


## Douille éjectée par l'arme du joueur local.
func eject_shell(pos: Vector3, side: Vector3, big := false) -> void:
	var b := RigidBody3D.new()
	b.collision_layer = 0
	b.collision_mask = 1
	b.mass = 0.02
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.02, 0.02, 0.05)
	cs.shape = bs
	b.add_child(cs)
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.006 if not big else 0.01
	cm.bottom_radius = cm.top_radius
	cm.height = 0.025 if not big else 0.04
	m.mesh = cm
	m.material_override = _shell_mat
	m.rotation.x = PI / 2.0
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(m)
	add_child(b)
	b.global_position = pos
	b.linear_velocity = side * randf_range(2.0, 3.0) + Vector3(0, randf_range(1.5, 2.5), 0)
	b.angular_velocity = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
	get_tree().create_timer(1.5).timeout.connect(b.queue_free)


func _process(delta: float) -> void:
	shake = move_toward(shake, 0.0, delta * 1.8)
