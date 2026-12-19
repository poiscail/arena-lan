extends SceneTree
## Planche de contrôle des accessoires : toutes les armes vues de profil, à la même taille,
## avec les accessoires demandés (seulement ceux que chaque arme accepte), dans une seule image.
## Godot --path . --script res://tools/apercu_armes.gd -- --atts=silencer,mag,grip,flashlight,stock,optic --out=C:/chemin/planche.png
## Options : --cols=6, --only=0,3,14 (numéros d'armes), --size=2560x1600

const Data := preload("res://scripts/data.gd")
const Models := preload("res://scripts/models.gd")


func _init() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else ""
	var want: Array = Array(String(opts.get("atts", "silencer,mag,grip,flashlight,stock,optic")).split(",", false))
	var out := String(opts.get("out", "user://planche_armes.png"))
	var cols := int(opts.get("cols", "6"))
	var sz := String(opts.get("size", "2560x1600")).split("x")
	var list := []
	if opts.has("only"):
		for s in String(opts["only"]).split(",", false):
			list.append(int(s))
	else:
		for wi in Data.WEAPONS.size():
			if float(Data.WEAPONS[wi].splash) == 0.0 and not String(Data.WEAPONS[wi].model).begins_with("Knife"):
				list.append(wi)

	var vp := SubViewport.new()
	vp.size = Vector2i(int(sz[0]), int(sz[1]))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.78, 0.8, 0.83)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_energy = 1.2
	world.add_child(sun)

	var cell := Vector2(1.35, 0.75)
	var rows := ceili(list.size() / float(cols))
	for i in list.size():
		var wi: int = list[i]
		var w: Dictionary = Data.WEAPONS[wi]
		var allowed: Array = Data.attachments_for(wi)
		var atts := []
		for a in want:
			if allowed.has(a):
				atts.append(a)
		var handgun: bool = w.cat in ["pistol", "revolver", "sawed"]
		var g := Models.weapon(w.model, 0.62 if handgun else 1.0)  # armes de poing : plus hautes, donc plus courtes
		Models.add_attachments(g.get_child(0).get_child(0), atts)
		g.rotation.y = PI / 2.0  # canon vers la gauche, vu de côté par la caméra
		var c := Vector2(i % cols, i / cols)
		g.position = Vector3((c.x - (cols - 1) / 2.0) * cell.x, ((rows - 1) / 2.0 - c.y) * cell.y + 0.06, 0)
		world.add_child(g)
		var lab := Label3D.new()
		lab.text = "%d %s" % [wi, w.name]
		lab.font_size = 40
		lab.pixel_size = 0.0018
		lab.modulate = Color(0.1, 0.1, 0.12)
		lab.outline_size = 0
		lab.position = g.position + Vector3(0, -0.3, 0.3)
		world.add_child(lab)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(rows * cell.y, cols * cell.x * vp.size.y / float(vp.size.x)) + 0.1
	cam.position = Vector3(0, 0, 5)
	world.add_child(cam)
	cam.current = true
	for k in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(out)
	print("[apercu] %d armes, accessoires %s -> %s" % [list.size(), str(want), out])
	quit()
