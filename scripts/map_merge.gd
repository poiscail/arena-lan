extends RefCounted
## Fusionne les maillages fixes d'une carte au chargement : chaque groupe de maillages de même matière,
## dans la même case de CELL mètres, devient un seul maillage. Beaucoup moins d'appels de dessin
## (le principal frein sur les petites cartes graphiques), sans rien changer à l'image ni aux collisions.
##
## Laissés à part : matières transparentes ou à shader (vent des arbres, eau), maillages animés ou
## à squelette, matières émissives (ampoules réglées par le cycle jour/nuit : gardées telles quelles,
## mais fusionnées entre elles), objets cachés, et tout ce qui n'est pas sous `root` au moment de l'appel
## (objets destructibles, véhicules, bonus : créés après la carte).

const CELL := 12.0  # taille d'une case : assez petite pour le tri par la caméra et la limite de lampes par objet


static func merge(root: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	var sig_cache := {}   # id de matière -> signature
	var rep := {}         # signature -> matière gardée
	var groups := {}      # clé -> {"mat", "shadow", "fmt", "parts": [[arrays, xform]]}
	var merged := []
	var before := 0
	var occ_v := PackedVector3Array()
	var occ_i := PackedInt32Array()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not _mergeable(mi):
			continue
		var mesh := mi.mesh
		var xf := mi.global_transform
		var a: AABB = xf * mi.get_aabb()
		var c := a.get_center()
		var cell := Vector2i(floori(c.x / CELL), floori(c.z / CELL))
		var ok := true
		var parts := []
		for s in mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if not _material_ok(mat):
				ok = false
				break
			if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				ok = false
				break
			var arrays := mesh.surface_get_arrays(s)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_BONES] != null:
				ok = false
				break
			parts.append([mat, arrays])
		if not ok or parts.is_empty():
			continue
		before += 1
		# Occulteur : les objets pleins assez grands cachent ce qui est derrière eux (pas les grillages) ;
		# les grandes dalles aussi (planchers entre étages)
		if (a.size.y >= 1.2 and maxf(a.size.x, a.size.z) >= 1.0) or (minf(a.size.x, a.size.z) >= 3.0 and a.size.y >= 0.1):  # pas les marquages au sol (impacts posés dessus)
			var solid := true
			for p in parts:
				if p[0] is BaseMaterial3D and (p[0] as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					solid = false
			if solid:
				for p in parts:
					_add_occluder(occ_v, occ_i, p[1], xf)
		for p in parts:
			var mat: Material = p[0]
			var arrays: Array = p[1]
			var sig := _signature(mat, sig_cache)
			if not rep.has(sig):
				if mat is BaseMaterial3D and _cutout(mat):
					mat = mat.duplicate()
					(mat as BaseMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					(mat as BaseMaterial3D).alpha_scissor_threshold = 0.5
				rep[sig] = mat
			var fmt := ""
			for k in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				fmt += "1" if arrays[k] != null else "0"
			var key := "%s|%d|%s|%d,%d" % [sig, mi.cast_shadow, fmt, cell.x, cell.y]
			if not groups.has(key):
				groups[key] = {"mat": rep[sig], "shadow": mi.cast_shadow, "fmt": fmt, "cell": cell, "parts": []}
			groups[key]["parts"].append([arrays, xf])
		merged.append(mi)

	# Un maillage par case, avec une surface par matière
	var by_cell := {}  # "cellule|ombre" -> [groupes]
	for key in groups:
		var g: Dictionary = groups[key]
		var ck := "%d,%d|%d" % [g.cell.x, g.cell.y, g.shadow]
		if not by_cell.has(ck):
			by_cell[ck] = []
		by_cell[ck].append(g)
	var holder := Node3D.new()
	holder.name = "DecorFusionne"
	root.add_child(holder)
	var after := 0
	for ck in by_cell:
		var am := ArrayMesh.new()
		var shadow := 0
		for g in by_cell[ck]:
			shadow = g.shadow
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _combine(g.parts, g.fmt))
			am.surface_set_material(am.get_surface_count() - 1, g.mat)
		var out := MeshInstance3D.new()
		out.mesh = am
		out.cast_shadow = shadow
		holder.add_child(out)
		after += 1
	if not occ_i.is_empty():
		# Occlusion : ce qui est entièrement caché derrière ces objets n'est pas dessiné
		var occ := ArrayOccluder3D.new()
		occ.set_arrays(occ_v, occ_i)
		var oi := OccluderInstance3D.new()
		oi.name = "Occulteurs"
		oi.occluder = occ
		holder.add_child(oi)
	for mi in merged:
		mi.queue_free()
	print("[carte] décor fusionné : %d maillages -> %d, occulteurs %d triangles (%d ms)" % [before, after, occ_i.size() / 3, Time.get_ticks_msec() - t0])


static func _mergeable(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or not mi.is_visible_in_tree() or mi.is_queued_for_deletion():
		return false
	if mi.skeleton != NodePath("") and mi.get_node_or_null(mi.skeleton) is Skeleton3D:
		return false
	if mi.material_overlay != null or (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0):
		return false
	if mi.mesh is PrimitiveMesh and not (mi.mesh is BoxMesh or mi.mesh is PlaneMesh or mi.mesh is QuadMesh \
			or mi.mesh is CylinderMesh or mi.mesh is SphereMesh or mi.mesh is PrismMesh):
		return false
	# Pas de maillage animé (AnimationPlayer dans le même modèle)
	var p := mi.get_parent()
	while p != null and p is Node3D:
		for ch in p.get_children():
			if ch is AnimationPlayer:
				return false
		p = p.get_parent()
	return true


static func _material_ok(mat: Material) -> bool:
	if mat == null:
		return true
	if not (mat is BaseMaterial3D):
		return false  # shader (vent, eau...)
	var b := mat as BaseMaterial3D
	# Découpe nette (grillages) : se fusionne ; vraie transparence : non (tri des objets transparents)
	if b.transparency not in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,
			BaseMaterial3D.TRANSPARENCY_ALPHA_HASH] and not _cutout(b) or b.next_pass != null:
		return false
	if b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		return false
	# Placage triplanaire local : dépend de la position de l'objet, on ne peut pas le fusionner
	if (b.uv1_triplanar and not b.uv1_world_triplanar) or (b.uv2_triplanar and not b.uv2_world_triplanar):
		return false
	return true


## Texture à trous (grillage) en transparence : rendue en découpe nette, qu'on peut fusionner.
static func _cutout(b: BaseMaterial3D) -> bool:
	return b.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] and b.albedo_texture != null and b.albedo_color.a > 0.99


## Deux matières aux réglages identiques (copies faites par le jeu) ont la même signature.
## Une matière émissive garde la sienne : le cycle jour/nuit la modifie pendant la partie.
static func _signature(mat: Material, cache: Dictionary) -> String:
	if mat == null:
		return "null"
	var id := mat.get_instance_id()
	if cache.has(id):
		return cache[id]
	var s := ""
	if (mat as BaseMaterial3D).emission_enabled:
		s = "emi%d" % id
	else:
		var parts := PackedStringArray([mat.get_class()])
		for prop in mat.get_property_list():
			if not (prop.usage & PROPERTY_USAGE_STORAGE) or prop.name in ["resource_name", "resource_path", "resource_local_to_scene"]:
				continue
			var v = mat.get(prop.name)
			parts.append(str(v.get_instance_id()) if v is Object else var_to_str(v))
		s = "|".join(parts).md5_text()
	cache[id] = s
	return s


static func _add_occluder(verts: PackedVector3Array, idx: PackedInt32Array, arr: Array, xf: Transform3D) -> void:
	var base := verts.size()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for p in v:
		verts.append(xf * p)
	var src = arr[Mesh.ARRAY_INDEX]
	if src == null:
		for i in v.size():
			idx.append(base + i)
	else:
		for i in (src as PackedInt32Array):
			idx.append(base + i)


static func _combine(parts: Array, fmt: String) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	for part in parts:
		var arr: Array = part[0]
		var xf: Transform3D = part[1]
		var nb := xf.basis.inverse().transposed()
		var flip := xf.basis.determinant() < 0.0
		var base := verts.size()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for p in v:
			verts.append(xf * p)
		if fmt[0] == "1":
			for nn in (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array):
				normals.append((nb * nn).normalized())
		if fmt[1] == "1":
			var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
			for i in range(0, tg.size(), 4):
				var t := (xf.basis * Vector3(tg[i], tg[i + 1], tg[i + 2])).normalized()
				tangents.append_array([t.x, t.y, t.z, -tg[i + 3] if flip else tg[i + 3]])
		if fmt[2] == "1":
			colors.append_array(arr[Mesh.ARRAY_COLOR])
		if fmt[3] == "1":
			uvs.append_array(arr[Mesh.ARRAY_TEX_UV])
		if fmt[4] == "1":
			uv2s.append_array(arr[Mesh.ARRAY_TEX_UV2])
		var src = arr[Mesh.ARRAY_INDEX]
		var ind: PackedInt32Array = src if src != null else PackedInt32Array(range(v.size()))
		for i in range(0, ind.size() - 2, 3):
			# Échelle négative (modèle en miroir) : on inverse le sens des triangles
			if flip:
				idx.append_array([base + ind[i], base + ind[i + 2], base + ind[i + 1]])
			else:
				idx.append_array([base + ind[i], base + ind[i + 1], base + ind[i + 2]])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_INDEX] = idx
	if fmt[0] == "1":
		out[Mesh.ARRAY_NORMAL] = normals
	if fmt[1] == "1":
		out[Mesh.ARRAY_TANGENT] = tangents
	if fmt[2] == "1":
		out[Mesh.ARRAY_COLOR] = colors
	if fmt[3] == "1":
		out[Mesh.ARRAY_TEX_UV] = uvs
	if fmt[4] == "1":
		out[Mesh.ARRAY_TEX_UV2] = uv2s
	return out
