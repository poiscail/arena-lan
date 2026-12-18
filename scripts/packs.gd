extends RefCounted
## Packs graphiques : un pack règle l'ambiance de l'image (couleurs, contraste, vignette, grain, netteté, exposition).
## Les packs inclus sont ci-dessous. Chacun peut en ajouter : un fichier « .cfg » dans le dossier des packs
## (bouton « Dossier » des options), voir le fichier LISEZMOI.txt qui y est créé.

const DIR := "user://packs"
const STANDARD := "Standard"

# Valeurs quand le pack ne les précise pas (= l'image d'origine du jeu)
const DEFAULTS := {
	"contrast": 1.08, "saturation": 1.12, "vignette": 0.35, "grain": 0.025,
	"tint": Color(1, 1, 1), "lift": Color(0, 0, 0), "sharpen": 0.0, "exposure": 1.0,
	"sky": {},  # vide = ciel du jeu ; sinon voir SKY_DEFAULTS
}

# Ciel de pack (shader assets/shaders/pack_sky.gdshader). Les valeurs absentes viennent d'ici.
# fog : couleur du brouillard (vide = inchangée) ; sun : teinte du soleil ou de la lune (vide = inchangée)
const SKY_DEFAULTS := {
	"top": Color(0.12, 0.05, 0.28), "horizon": Color(0.55, 0.2, 0.55), "ground": Color(0.05, 0.02, 0.1),
	"stars": 0.8, "shooting": 1.0, "nebula_color": Color(0.6, 0.2, 0.9), "nebula": 0.5,
	"moon": 1.0, "moon_color": Color(1.0, 0.92, 0.85), "aurora": 0.0, "aurora_color": Color(0.2, 1.0, 0.6),
	"fog": Color(0, 0, 0, 0), "sun": Color(0, 0, 0, 0),
}

const BUILTIN := {
	"Réaliste": {"contrast": 1.12, "saturation": 0.9, "vignette": 0.3, "grain": 0.015, "sharpen": 0.35, "exposure": 0.95,
			"tint": Color(1.0, 0.99, 0.97)},
	"Cinéma": {"contrast": 1.2, "saturation": 1.05, "vignette": 0.5, "grain": 0.035, "sharpen": 0.15,
			"tint": Color(1.06, 1.0, 0.92), "lift": Color(0.0, 0.012, 0.025)},
	"Éclatant": {"contrast": 1.1, "saturation": 1.4, "vignette": 0.2, "grain": 0.0, "sharpen": 0.3},
	"Guerre": {"contrast": 1.22, "saturation": 0.62, "vignette": 0.45, "grain": 0.05, "sharpen": 0.25, "exposure": 0.92,
			"tint": Color(1.0, 0.97, 0.9)},
	"Noir et blanc": {"contrast": 1.28, "saturation": 0.0, "vignette": 0.5, "grain": 0.06},
	"Vision nocturne": {"contrast": 1.2, "saturation": 0.5, "vignette": 0.6, "grain": 0.07, "exposure": 1.25,
			"tint": Color(0.7, 1.15, 0.75)},
	"Coucher de soleil": {"contrast": 1.1, "saturation": 1.2, "vignette": 0.4, "tint": Color(1.12, 0.96, 0.82)},
	"Hiver": {"contrast": 1.08, "saturation": 0.85, "vignette": 0.3, "tint": Color(0.9, 0.98, 1.1)},
	"Nuit violette": {"contrast": 1.12, "saturation": 1.2, "vignette": 0.45, "grain": 0.02, "exposure": 1.05,
			"tint": Color(1.04, 0.92, 1.1), "lift": Color(0.012, 0.0, 0.03),
			"sky": {"top": Color(0.1, 0.03, 0.3), "horizon": Color(0.62, 0.2, 0.6), "ground": Color(0.06, 0.02, 0.12),
				"stars": 1.0, "shooting": 1.3, "nebula": 0.7, "moon": 1.0,
				"fog": Color(0.35, 0.18, 0.5), "sun": Color(0.75, 0.6, 1.0)}},
	"Aurore boréale": {"contrast": 1.12, "saturation": 1.1, "vignette": 0.5, "grain": 0.02, "tint": Color(0.95, 1.02, 1.06),
			"sky": {"top": Color(0.01, 0.04, 0.12), "horizon": Color(0.05, 0.16, 0.22), "ground": Color(0.01, 0.03, 0.06),
				"stars": 1.0, "shooting": 0.8, "nebula": 0.15, "nebula_color": Color(0.2, 0.5, 0.8), "aurora": 1.0,
				"moon": 0.8, "moon_color": Color(0.85, 0.95, 1.0), "fog": Color(0.12, 0.25, 0.3), "sun": Color(0.65, 0.85, 1.0)}},
	"Crépuscule rose": {"contrast": 1.1, "saturation": 1.25, "vignette": 0.35, "tint": Color(1.1, 0.96, 0.98),
			"sky": {"top": Color(0.25, 0.1, 0.45), "horizon": Color(1.0, 0.45, 0.4), "ground": Color(0.15, 0.05, 0.12),
				"stars": 0.35, "shooting": 0.6, "nebula": 0.25, "nebula_color": Color(1.0, 0.4, 0.6), "moon": 0.7,
				"fog": Color(0.8, 0.4, 0.45), "sun": Color(1.0, 0.7, 0.65)}},
}

const HELP := """Packs graphiques : un fichier .cfg par pack, dans ce dossier.

Exemple (mon_pack.cfg) :

[pack]
name="Mon pack"
contrast=1.15
saturation=0.9
vignette=0.4
grain=0.03
sharpen=0.3
exposure=1.0
tint=Color(1.05, 1.0, 0.92, 1)
lift=Color(0, 0.01, 0.02, 1)

Ciel (facultatif) : ajoute une section [sky] pour remplacer le ciel par un ciel animé.
Tout ce qui est écrit dans [sky] est facultatif aussi :

[sky]
top=Color(0.1, 0.03, 0.3, 1)         haut du ciel
horizon=Color(0.6, 0.2, 0.6, 1)      couleur à l'horizon
ground=Color(0.05, 0.02, 0.1, 1)     sous l'horizon
stars=1.0                            étoiles (0 à 1)
shooting=1.0                         étoiles filantes (0 = aucune, 2 = pluie d'étoiles)
nebula=0.6                           nébuleuse (0 à 1)    nebula_color=Color(0.6, 0.2, 0.9, 1)
moon=1.0                             lune (0 = aucune)    moon_color=Color(1, 0.92, 0.85, 1)
aurora=0.0                           aurore boréale (0 à 1)    aurora_color=Color(0.2, 1, 0.6, 1)
fog=Color(0.35, 0.18, 0.5, 1)        couleur du brouillard (sans cette ligne : inchangée)
sun=Color(0.75, 0.6, 1, 1)           teinte du soleil / de la lune (sans cette ligne : inchangée)
Le ciel du pack remplace celui de la carte (pas par temps de pluie, d'orage, de neige ou de brouillard,
ni en intérieur).

Tout est facultatif : ce que tu n'écris pas garde la valeur d'origine du jeu.
  contrast / saturation : 1.0 = neutre, saturation 0 = noir et blanc
  vignette : assombrit les bords (0 à 1)      grain : bruit de film (0 à 0.1)
  sharpen : netteté (0 à 1)                   exposure : luminosité générale (1.0 = normal)
  tint : teinte multipliée (blanc = aucune)   lift : couleur ajoutée dans les ombres
Choisis ensuite ton pack dans Options > Graphismes > Pack graphique.
"""

static var _user := {}
static var _loaded := false


## Recharge les packs du dossier de l'utilisateur.
static func reload() -> void:
	_loaded = true
	_user.clear()
	if not DirAccess.dir_exists_absolute(DIR):
		DirAccess.make_dir_recursive_absolute(DIR)
	var help := DIR.path_join("LISEZMOI.txt")
	if not FileAccess.file_exists(help):
		var f := FileAccess.open(help, FileAccess.WRITE)
		if f != null:
			f.store_string(HELP)
	for file in DirAccess.get_files_at(DIR):
		if not file.ends_with(".cfg"):
			continue
		var cfg := ConfigFile.new()
		if cfg.load(DIR.path_join(file)) != OK or not cfg.has_section("pack"):
			continue
		var pack_name := String(cfg.get_value("pack", "name", file.get_basename()))
		var p := {}
		for k in DEFAULTS:
			if k != "sky" and cfg.has_section_key("pack", k):
				p[k] = _clean(k, cfg.get_value("pack", k))
		if cfg.has_section("sky"):
			var sky := {}
			for k in SKY_DEFAULTS:
				if cfg.has_section_key("sky", k):
					var v = cfg.get_value("sky", k)
					var ok: bool = (v is Color) if SKY_DEFAULTS[k] is Color else (v is float or v is int)
					sky[k] = v if ok else SKY_DEFAULTS[k]
			p["sky"] = sky
		_user[pack_name] = p


static func _clean(key: String, v):
	if DEFAULTS[key] is Color:
		return v if v is Color else DEFAULTS[key]
	return clampf(float(v), 0.0, 4.0) if (v is float or v is int) else DEFAULTS[key]


## Noms des packs proposés (Standard, ceux du jeu, puis ceux de l'utilisateur).
static func names() -> Array:
	if not _loaded:
		reload()
	var out := [STANDARD]
	out.append_array(BUILTIN.keys())
	for n in _user:
		if not out.has(n):
			out.append(n)
	return out


## Réglages complets d'un pack (les valeurs absentes viennent de DEFAULTS).
static func get_pack(pack_name: String) -> Dictionary:
	if not _loaded and not BUILTIN.has(pack_name) and pack_name != STANDARD:
		reload()
	var out := DEFAULTS.duplicate()
	var src: Dictionary = _user.get(pack_name, BUILTIN.get(pack_name, {}))
	for k in src:
		out[k] = src[k]
	if not (out["sky"] as Dictionary).is_empty():
		var sky := SKY_DEFAULTS.duplicate()
		for k in out["sky"]:
			sky[k] = out["sky"][k]
		out["sky"] = sky
	return out


static func open_folder() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		reload()
	OS.shell_open(ProjectSettings.globalize_path(DIR))
