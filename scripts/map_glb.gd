extends RefCounted
## Charge une carte modélisée dans Blender (fichier .glb) à la place de la carte construite par code.
## La convention de noms des objets est décrite dans assets/maps/LISEZMOI.md.
##
## - Les maillages deviennent visibles et solides ; « col_… » = solide invisible, « nocol_… » = décor sans collision.
## - Les objets vides (« empties ») nommés spawn_a_01, spawn_b_01, spawn_ffa_01, health_01, barrel_01,
##   bonus_armor_01, bonus_ammo_01, bonus_damage_01, lamp_01 et bounds donnent les points de jeu.
## - La navigation des bots est calculée après le chargement, sur plusieurs niveaux (étages, rampes, escaliers).

const WALL_HEIGHT_GLB := 40.0
const MAX_FLOORS := 6
const STEP_UP := 0.9        # dénivelé maximal entre deux points voisins du graphe des bots
const BODY_RADIUS := 0.45


## Charge la carte dans root et remplit les listes de `m` (map.gd). Renvoie false si la carte est inutilisable
## (alors map.gd retombe sur la carte construite par code).
static func load_into(m, root: Node3D, path: String) -> bool:
	var packed = load(path)
	if not (packed is PackedScene):
		push_error("[carte] %s n'est pas une scène importable" % path)
		return false
	var inst: Node3D = packed.instantiate()
	root.add_child(inst)

	var faces := {}  # matière de pénétration ("" = rien ne traverse) -> PackedVector3Array
	var a_list := []
	var b_list := []
	var ffa_list := []
	var health_list := []
	var barrel_list := []
	var bonus_list := []
	var lamp_list := []
	var bounds_rect := Rect2()
	var has_bounds := false
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)

	for n in inst.find_children("*", "Node3D", true, false):
		var low := String(n.name).to_lower()
		var xf := _relative_transform(n, inst)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			if mi.mesh == null or low.begins_with("nocol"):
				continue
			if low.begins_with("col_"):
				mi.visible = false
			var pen := _penetration(m, low)
			if not faces.has(pen):
				faces[pen] = PackedVector3Array()
			var dst: PackedVector3Array = faces[pen]
			for v in mi.mesh.get_faces():
				var w := xf * v
				dst.append(w)
				lo = lo.min(w)
				hi = hi.max(w)
			faces[pen] = dst
			continue
		var pos := xf.origin
		if low.begins_with("bounds"):
			var s := xf.basis.get_scale().abs()
			bounds_rect = Rect2(pos.x - s.x, pos.z - s.z, s.x * 2.0, s.z * 2.0)
			has_bounds = true
		elif low.begins_with("spawn_ffa"):
			ffa_list.append([low, pos])
		elif low.begins_with("spawn_a"):
			a_list.append([low, pos])
		elif low.begins_with("spawn_b"):
			b_list.append([low, pos])
		elif low.begins_with("health"):
			health_list.append([low, pos])
		elif low.begins_with("barrel"):
			barrel_list.append([low, pos])
		elif low.begins_with("bonus_armor"):
			bonus_list.append([low, "armor", pos])
		elif low.begins_with("bonus_ammo"):
			bonus_list.append([low, "ammo", pos])
		elif low.begins_with("bonus_damage"):
			bonus_list.append([low, "damage", pos])
		elif low.begins_with("lamp"):
			lamp_list.append([low, pos])

	if faces.is_empty():
		push_error("[carte] %s ne contient aucun maillage" % path)
		inst.queue_free()
		return false
	if a_list.is_empty() or b_list.is_empty():
		push_error("[carte] %s : il faut au moins un spawn_a_xx et un spawn_b_xx" % path)
		inst.queue_free()
		return false

	if not has_bounds:
		bounds_rect = Rect2(lo.x, lo.z, hi.x - lo.x, hi.z - lo.z)
	m.bounds = bounds_rect
	m.half = maxf(bounds_rect.size.x, bounds_rect.size.y) / 2.0
	m.bounds_top = maxf(hi.y + 1.0, 12.0)
	m.nav_step = 2.0

	# Collisions : un seul corps par matière de pénétration
	for pen in faces:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces[pen])
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		if pen != "":
			body.set_meta("pen", pen)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)
	_build_walls(root, bounds_rect)

	# Points de jeu (triés par nom pour que tout le monde ait le même ordre)
	for e in _sorted(a_list):
		m.team_spawns[0].append(e[1] + Vector3(0, 0.1, 0))
	for e in _sorted(b_list):
		m.team_spawns[1].append(e[1] + Vector3(0, 0.1, 0))
	for e in _sorted(ffa_list):
		m.ffa_spawns.append(e[1] + Vector3(0, 0.1, 0))
	if m.ffa_spawns.is_empty():
		m.ffa_spawns = m.team_spawns[0] + m.team_spawns[1]
	for e in _sorted(health_list):
		m.health_points.append(e[1])
	for e in _sorted(barrel_list):
		m.barrel_points.append(e[1])
	for e in _sorted(bonus_list):
		m.bonus_points.append([e[1], e[2]])
	if m.night or m.cycle or m.indoor:
		var lamps := []
		for e in _sorted(lamp_list):
			lamps.append([e[1].x, e[1].y, e[1].z])
		if not lamps.is_empty():
			m._build_night_lights(root, lamps)
	print("[carte] %s : %d x %d m, %d + %d spawns, %d libres, %d soins, %d barils, %d bonus" % [
			path.get_file(), int(bounds_rect.size.x), int(bounds_rect.size.y), a_list.size(), b_list.size(),
			ffa_list.size(), health_list.size(), barrel_list.size(), bonus_list.size()])
	return true


static func _sorted(list: Array) -> Array:
	var out := list.duplicate()
	out.sort_custom(func(x, y): return String(x[0]) < String(y[0]))
	return out


static func _relative_transform(n: Node3D, top: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != top and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Matière pour la pénétration des balles : « _wood », « _metal » ou « _fabric » dans le nom, sinon d'après les mots-clés habituels.
static func _penetration(m, low: String) -> String:
	for k in ["wood", "metal", "fabric"]:
		if ("_" + k) in low:
			return k
	return m.penetration_material(low)


## Murs invisibles autour de la zone de jeu.
static func _build_walls(root: Node3D, r: Rect2) -> void:
	var h := WALL_HEIGHT_GLB
	var c := r.get_center()
	var specs := [
		[Vector3(c.x, h / 2.0, r.position.y - 0.5), Vector3(r.size.x + 2.0, h, 1.0)],
		[Vector3(c.x, h / 2.0, r.end.y + 0.5), Vector3(r.size.x + 2.0, h, 1.0)],
		[Vector3(r.position.x - 0.5, h / 2.0, c.y), Vector3(1.0, h, r.size.y + 2.0)],
		[Vector3(r.end.x + 0.5, h / 2.0, c.y), Vector3(1.0, h, r.size.y + 2.0)],
	]
	for s in specs:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = s[1]
		cs.shape = box
		body.add_child(cs)
		body.position = s[0]
		root.add_child(body)


# --- Navigation des bots --------------------------------------------------------------

## Graphe de navigation sur plusieurs niveaux, calculé avec des tirs de rayons dans la scène physique.
## Appelé sans « await » par map.gd : les bots restent sur place le temps du calcul (quelques images).
static func build_nav(m, root: Node3D) -> void:
	if not root.is_inside_tree():
		await root.tree_entered
	var tree := root.get_tree()
	await tree.physics_frame
	await tree.physics_frame
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	m._space = space
	var step: float = m.nav_step
	var rect: Rect2 = m.bounds
	var nx := int(floor(rect.size.x / step))
	var nz := int(floor(rect.size.y / step))
	var ox := rect.position.x + (rect.size.x - nx * step) / 2.0
	var oz := rect.position.y + (rect.size.y - nz * step) / 2.0
	m._cell_origin = Vector2(ox, oz)

	var cyl := CylinderShape3D.new()
	cyl.radius = BODY_RADIUS
	cyl.height = 1.3
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cyl
	sq.collision_mask = 1

	var cells := {}
	for ix in nx:
		for iz in nz:
			var x := ox + (ix + 0.5) * step
			var z := oz + (iz + 0.5) * step
			var y_from: float = m.bounds_top
			for k in MAX_FLOORS:
				var rq := PhysicsRayQueryParameters3D.create(Vector3(x, y_from, z), Vector3(x, -3.0, z), 1)
				rq.hit_back_faces = false
				var hit: Dictionary = space.intersect_ray(rq)
				if hit.is_empty():
					break
				var p: Vector3 = hit["position"]
				y_from = p.y - 0.4
				if (hit["normal"] as Vector3).y < 0.7:
					continue
				var up := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.05, 0), p + Vector3(0, 2.0, 0), 1)
				if not space.intersect_ray(up).is_empty():
					continue
				sq.transform = Transform3D(Basis(), p + Vector3(0, 1.0, 0))
				if not space.intersect_shape(sq, 1).is_empty():
					continue
				var id: int = m.astar.get_available_point_id()
				m.astar.add_point(id, p)
				m.nav_points.append(p)
				var key := Vector2i(ix, iz)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(id)
		if ix % 4 == 0:
			await tree.process_frame
	m._cells = cells

	var n := 0
	for key in cells:
		for off in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			var other: Vector2i = key + off
			if not cells.has(other):
				continue
			for ia in cells[key]:
				var pa: Vector3 = m.astar.get_point_position(ia)
				for ib in cells[other]:
					var pb: Vector3 = m.astar.get_point_position(ib)
					if absf(pa.y - pb.y) <= STEP_UP and segment_free(space, pa, pb):
						m.astar.connect_points(ia, ib)
		n += 1
		if n % 150 == 0:
			await tree.process_frame
	print("[carte] navigation : %d points" % m.nav_points.size())


## Vrai si rien ne coupe le trajet de a à b à hauteur de hanche et de poitrine.
static func segment_free(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	for h in [0.5, 1.3]:
		var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, h, 0), b + Vector3(0, h, 0), 1)
		if not space.intersect_ray(q).is_empty():
			return false
	return true
