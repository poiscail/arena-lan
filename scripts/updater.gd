extends Node
## Mise à jour intégrée : cherche la dernière version publiée sur GitHub (Releases), affiche un bandeau
## dans le menu, et sur clic télécharge ArenaLAN.exe, remplace l'ancien et relance le jeu.
## Les données du joueur (options, XP, armurerie, classes...) sont dans user://, hors de l'exécutable :
## elles ne sont jamais touchées par la mise à jour.

const UiTheme := preload("res://scripts/ui_theme.gd")

const REPO := "poiscail/arena-lan"
const API_URL := "https://api.github.com/repos/" + REPO + "/releases/latest"
const DOWNLOAD_PREFIX := "https://github.com/" + REPO + "/releases/download/"
const PAGE_URL := "https://github.com/" + REPO + "/releases/latest"
const EXE_NAME := "ArenaLAN.exe"

var _panel: PanelContainer
var _box: VBoxContainer
var _title: Label
var _notes: Label
var _bar: ProgressBar
var _install_btn: Button
var _check_btn: Button
var _info: Label
var _api: HTTPRequest
var _dl: HTTPRequest
var _latest := {}  # tag, url, size, sha256, notes
var _busy := false
var _dl_path := ""


## Version du jeu (réglée dans project.godot, "application/config/version").
static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))


## Vrai si "b" est strictement plus récent que "a" ("4.10" > "4.9", "v" ignoré).
static func is_newer(a: String, b: String) -> bool:
	var pa := a.trim_prefix("v").split(".")
	var pb := b.trim_prefix("v").split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return y > x
	return false


## Le jeu tourne-t-il depuis l'exécutable exporté (et non depuis l'éditeur Godot) ?
static func can_self_update() -> bool:
	return OS.get_name() == "Windows" and OS.has_feature("template") and not OS.has_feature("editor")


## Construit le bandeau en haut du menu, puis vérifie en silence s'il y a une nouvelle version.
func setup(menu: VBoxContainer) -> void:
	_cleanup_old()
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	var panel := PanelContainer.new()
	_panel = panel
	panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.35, 0.18, 0.9)
	sb.border_color = Color(0.3, 0.9, 0.5)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	panel.add_child(_box)
	_title = Label.new()
	_title.add_theme_font_override("font", UiTheme.font_bold())
	_title.add_theme_font_size_override("font_size", 18)
	_box.add_child(_title)
	_notes = Label.new()
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes.add_theme_font_size_override("font_size", 14)
	_notes.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_box.add_child(_notes)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.visible = false
	_box.add_child(_bar)
	_install_btn = Button.new()
	_install_btn.custom_minimum_size.y = 38
	_install_btn.pressed.connect(_on_install_pressed)
	_box.add_child(_install_btn)
	menu.add_child(panel)
	menu.move_child(panel, 0)

	# Pied de menu : version + vérification manuelle
	var foot := HBoxContainer.new()
	_info = Label.new()
	_info.text = "Version %s" % version()
	_info.add_theme_font_size_override("font_size", 14)
	_info.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_info)
	_check_btn = Button.new()
	_check_btn.text = "Rechercher une mise à jour"
	_check_btn.pressed.connect(func() -> void: check(true))
	foot.add_child(_check_btn)
	menu.add_child(foot)

	_api = HTTPRequest.new()
	_api.timeout = 8.0
	_api.request_completed.connect(_on_api_done)
	add_child(_api)
	_dl = HTTPRequest.new()
	_dl.use_threads = true
	_dl.max_redirects = 10
	_dl.request_completed.connect(_on_download_done)
	add_child(_dl)
	set_process(false)
	check(false)


## Interroge GitHub. manual = true : affiche aussi « à jour » ou l'erreur ; sinon reste muet (jeu hors ligne).
func check(manual: bool) -> void:
	if _busy:
		return
	_busy = true
	_check_btn.disabled = true
	if manual:
		_info.text = "Recherche en cours…"
	_api.set_meta("manual", manual)
	var err := _api.request(API_URL, ["User-Agent: ArenaLAN/" + version(), "Accept: application/vnd.github+json"])
	if err != OK:
		_busy = false
		_check_btn.disabled = false
		if manual:
			_info.text = "Impossible de contacter GitHub."


func _on_api_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	_check_btn.disabled = false
	var manual: bool = _api.get_meta("manual", false)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if manual:
			_info.text = "Impossible de contacter GitHub (pas de connexion ?)."
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary):
		if manual:
			_info.text = "Réponse de GitHub illisible."
		return
	var tag := str(data.get("tag_name", ""))
	if tag == "" or not is_newer(version(), tag):
		_panel.visible = false
		_info.text = "Version %s  ·  à jour" % version()
		return
	_latest = {"tag": tag, "notes": str(data.get("body", "")), "url": "", "size": 0, "sha256": ""}
	for a in data.get("assets", []):
		if str(a.get("name", "")) == EXE_NAME:
			_latest["url"] = str(a.get("browser_download_url", ""))
			_latest["size"] = int(a.get("size", 0))
			var dg := str(a.get("digest", ""))
			if dg.begins_with("sha256:"):
				_latest["sha256"] = dg.substr(7).to_lower()
	_show_banner()


## Notes de la Release (Markdown) en texte simple : sans titres, gras ni code, puces « • ».
static func _plain_notes(md: String) -> String:
	var lines := PackedStringArray()
	for line in md.replace("\r", "").split("\n"):
		var l := line.strip_edges()
		if l.begins_with("#") or (l == "" and (lines.is_empty() or lines[-1] == "")):
			continue
		if l.begins_with("- ") or l.begins_with("* "):
			l = "• " + l.substr(2)
		lines.append(l.replace("**", "").replace("__", "").replace("`", ""))
	return "\n".join(lines).strip_edges()


func _show_banner() -> void:
	var tag: String = _latest.tag
	_title.text = "Mise à jour disponible : %s  (tu as la %s)" % [tag, version()]
	var notes := _plain_notes(_latest.notes)
	_notes.text = notes.left(300) + ("…" if notes.length() > 300 else "")
	_notes.visible = notes != ""
	_info.text = "Version %s  ·  %s disponible" % [version(), tag]
	if can_self_update() and _latest.url.begins_with(DOWNLOAD_PREFIX):
		_install_btn.text = "Installer la mise à jour (%d Mo)" % roundi(float(_latest.size) / 1048576.0)
	else:
		_install_btn.text = "Ouvrir la page de téléchargement"
	_install_btn.disabled = false
	_panel.visible = true


func _on_install_pressed() -> void:
	if not can_self_update() or not _latest.url.begins_with(DOWNLOAD_PREFIX):
		OS.shell_open(PAGE_URL)
		return
	var dir := OS.get_executable_path().get_base_dir()
	_dl_path = dir.path_join("ArenaLAN.new")
	DirAccess.remove_absolute(_dl_path)  # restes d'un essai précédent
	_dl.download_file = _dl_path
	var err := _dl.request(_latest.url, ["User-Agent: ArenaLAN/" + version()])
	if err != OK:
		_fail("Impossible de lancer le téléchargement.")
		return
	_install_btn.disabled = true
	_check_btn.disabled = true
	_bar.visible = true
	_bar.value = 0
	_title.text = "Téléchargement de %s…" % _latest.tag
	set_process(true)


func _process(_dt: float) -> void:
	if _dl == null or _dl.get_http_client_status() != HTTPClient.STATUS_BODY:
		return
	var total := _dl.get_body_size()
	if total <= 0:
		total = int(_latest.size)
	if total > 0:
		_bar.value = 100.0 * float(_dl.get_downloaded_bytes()) / float(total)


func _on_download_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	set_process(false)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Téléchargement interrompu (code %d). Réessaie." % code)
		return
	_title.text = "Vérification du fichier…"
	if not _file_ok(_dl_path):
		_fail("Le fichier téléchargé est incomplet ou corrompu. Réessaie.")
		return
	_swap_and_restart()


## Vérifie : taille annoncée par GitHub, en-tête d'exécutable Windows ("MZ"), et empreinte SHA-256 si fournie.
func _file_ok(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var size := f.get_length()
	var head := f.get_buffer(2)
	f.close()
	if int(_latest.size) > 0 and size != int(_latest.size):
		return false
	if head.size() < 2 or head[0] != 0x4D or head[1] != 0x5A:
		return false
	var want: String = _latest.sha256
	return want == "" or FileAccess.get_sha256(path).to_lower() == want


## Windows autorise de renommer un .exe en cours d'exécution : l'ancien devient .old, le nouveau prend sa place,
## puis on relance le jeu et on quitte. Au prochain démarrage, le .old est supprimé.
func _swap_and_restart() -> void:
	var exe := OS.get_executable_path()
	var old := exe + ".old"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	if DirAccess.rename_absolute(exe, old) != OK:
		_fail("Impossible de remplacer le jeu (dossier protégé ?). Déplace ArenaLAN.exe dans un dossier à toi (Bureau, Documents).")
		return
	if DirAccess.rename_absolute(_dl_path, exe) != OK:
		DirAccess.rename_absolute(old, exe)  # retour en arrière : on garde l'ancienne version
		_fail("Impossible d'installer la nouvelle version. L'ancienne est conservée.")
		return
	_title.text = "Mise à jour installée, redémarrage…"
	Net.save_options()  # les données du joueur sont déjà dans user:// : on s'assure qu'elles sont écrites
	OS.create_process(exe, [])
	get_tree().create_timer(0.4).timeout.connect(func() -> void: get_tree().quit())


func _fail(msg: String) -> void:
	DirAccess.remove_absolute(_dl_path)
	_bar.visible = false
	_install_btn.disabled = false
	_check_btn.disabled = false
	_title.text = msg
	_install_btn.text = "Réessayer"


func _cleanup_old() -> void:
	var old := OS.get_executable_path() + ".old"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
