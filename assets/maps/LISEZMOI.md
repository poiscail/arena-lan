# Cartes modélisées dans Blender

Chaque disposition du jeu peut être remplacée par un fichier `.glb` posé dans ce dossier.
**Si le fichier n'existe pas, la carte construite par code est utilisée** : on remplace donc les cartes une par une.

| Fichier | Disposition | Cartes du menu qui l'utilisent |
|---|---|---|
| `base.glb` | Base militaire | Base militaire, Base militaire (nuit) |
| `ville.glb` | Ville | Ville, Ville (nuit) |
| `entrepot.glb` | Entrepôt | Entrepôt |
| `foret.glb` | Forêt | Forêt |
| `port.glb` | Port industriel | Port industriel |

La nuit, la météo et le cycle jour/nuit sont gérés par le jeu : il suffit de modéliser la carte une seule fois.

## Règles générales
- **1 unité Blender = 1 mètre.** Le joueur fait environ 1,8 m ; une marche franchissable fait moins de 0,5 m.
- Le sol de jeu est à **Z = 0** dans Blender (Y = 0 dans Godot). La carte peut avoir autant d'étages que tu veux.
- Les cartes n'ont plus besoin d'être carrées ni de faire 60 m : la taille vient de l'objet `bounds`.
- Applique les échelles des objets avant l'export (**Ctrl+A > Échelle**), sauf pour les objets vides.

## Noms des objets (les majuscules n'ont pas d'importance)

### Maillages (objets avec de la géométrie)
| Nom commence par | Effet |
|---|---|
| *(n'importe quel autre nom)* | Visible **et** solide (on ne passe pas à travers, les balles s'arrêtent) |
| `col_` | Solide mais **invisible** (murs invisibles, rampes de collision simplifiées, plafonds de ciel) |
| `nocol_` | Visible mais **sans collision** (herbe, fumée, détails, cadres de fenêtres…) |

Matière pour la pénétration des balles : ajoute `_wood`, `_metal` ou `_fabric` dans le nom (ex. `caisse_wood_03`).
Sans cela, le jeu devine d'après des mots comme `crate`, `container`, `fence`, `car`… ; sinon rien ne traverse.

### Objets vides (Empty, **Add > Empty > Plain Axes**) : points de jeu
Place-les **au sol**, là où le joueur ou l'objet doit apparaître. Le numéro à la fin est libre (`_01`, `_02`…).

| Nom | Rôle |
|---|---|
| `spawn_a_01` … | Apparition de l'équipe A (au moins 1) |
| `spawn_b_01` … | Apparition de l'équipe B (au moins 1) |
| `spawn_ffa_01` … | Apparition en « Chacun pour soi » (si absent, on utilise les spawns A et B) |
| `health_01` … | Trousse de soin |
| `barrel_01` … | Baril explosif |
| `bonus_armor_01`, `bonus_ammo_01`, `bonus_damage_01` | Bonus d'armure, de munitions, de dégâts |
| `lamp_01` … | Lampadaire allumé la nuit (place-le à la hauteur de l'ampoule) |
| `bounds` | **Zone de jeu** : un Empty de type **Cube**, taille 1, à l'échelle de la demi-longueur voulue. Ex. échelle X = 60, Y = 45 pour une carte de 120 m × 90 m |

Le jeu ajoute lui-même des murs invisibles autour de `bounds`. Sans `bounds`, la zone est déduite de la géométrie.

## Navigation des bots
Rien à faire : le jeu calcule tout seul où les bots peuvent marcher (étages, rampes, escaliers inclus), à partir de la géométrie solide.
- Un escalier ou une rampe est praticable pour les bots si sa pente reste douce (environ 25° maximum) ; sinon ajoute un objet `col_rampe` lisse qui la recouvre.
- Un passage de moins de 1 m de large ou de moins de 2 m de haut est considéré comme fermé pour les bots.

## Export
1. Dans Blender, ouvre l'onglet **Scripting**, charge `tools/blender/frag_export.py`, règle `NOM_CARTE` en haut du script, puis **Exécuter**.
   Le fichier est écrit dans `assets/maps/` (mets le chemin du projet dans `DOSSIER_PROJET`).
2. Ou à la main : **Fichier > Exporter > glTF 2.0 (.glb/.gltf)**, format **glTF binaire (.glb)**, cocher **+Y Up** et **Appliquer les modificateurs**.
3. Ouvre le projet dans Godot : il importe le `.glb` tout seul. Lance une partie : la console affiche une ligne `[carte] …` qui résume ce qui a été trouvé (nombre de spawns, soins, barils, bonus).

## Carte déjà faite : `base.glb`
`base.glb` (110 m × 80 m, bunker central à deux niveaux, deux tours de guet, conteneurs, sacs de sable) est générée par
`tools/blender/frag_carte_base.py`. Ouvre ce script dans Blender (onglet Scripting) pour la reconstruire, la modifier ou
t'en servir de modèle ; `base_vue_dessus.png` en montre le plan.

## Départ rapide
`tools/blender/frag_modele_carte.py` crée dans Blender un modèle de carte avec tous les marqueurs déjà nommés et une zone `bounds`.

## immeuble.glb : Immeuble (3 étages)

Carte intérieure fermée (disposition 5), 90 m x 60 m, trois niveaux de 4,5 m. Atrium central ouvert de 20 m x 20 m
jusqu'au toit, deux grandes rampes par niveau (pente d'environ 13 degrés, aux coins opposés), bureaux cloisonnés
avec portes, couverts, lampes au plafond. Symétrique par rotation de 180 degrés.
Générée par `tools/blender/frag_carte_immeuble.py`. Pas de ciel, de météo ni de véhicules à l'intérieur.
