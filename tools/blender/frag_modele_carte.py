"""Crée dans Blender un modèle de carte pour Frag : sol, zone de jeu et marqueurs déjà nommés.

Utilisation : onglet Scripting > Ouvrir ce fichier > Exécuter. La scène actuelle est vidée.
Ensuite modélise la carte autour des marqueurs (voir assets/maps/LISEZMOI.md).
"""
import bpy

LARGEUR = 120.0   # taille de la zone de jeu en mètres (axe X)
PROFONDEUR = 90.0  # (axe Y dans Blender)

# Nettoyage de la scène
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()

coll = bpy.context.scene.collection


def vide(nom, x, y, z=0.0, forme='PLAIN_AXES', taille=1.0, echelle=(1, 1, 1)):
    o = bpy.data.objects.new(nom, None)
    o.empty_display_type = forme
    o.empty_display_size = taille
    o.location = (x, y, z)
    o.scale = echelle
    coll.objects.link(o)
    return o


# Zone de jeu : cube vide de taille 1, l'échelle donne les demi-dimensions
vide("bounds", 0, 0, 5, 'CUBE', 1.0, (LARGEUR / 2, PROFONDEUR / 2, 5))

# Sol
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, 0))
sol = bpy.context.active_object
sol.name = "sol"
sol.scale = (LARGEUR, PROFONDEUR, 1)
bpy.ops.object.transform_apply(scale=True)

# Équipes : A au sud (Y négatif), B au nord (Y positif)
y = PROFONDEUR / 2 - 6
for i in range(6):
    x = -25 + i * 10
    vide("spawn_a_%02d" % (i + 1), x, -y, 0, 'ARROWS', 1.5)
    vide("spawn_b_%02d" % (i + 1), x, y, 0, 'ARROWS', 1.5)

# Chacun pour soi
for i, (x, yy) in enumerate([(-40, 0), (40, 0), (0, -20), (0, 20), (-25, 15), (25, -15), (-25, -15), (25, 15)]):
    vide("spawn_ffa_%02d" % (i + 1), x, yy, 0, 'SPHERE', 1.0)

# Objets
for i, (x, yy) in enumerate([(-15, 0), (15, 0), (0, -12), (0, 12)]):
    vide("health_%02d" % (i + 1), x, yy, 0, 'PLAIN_AXES', 0.8)
for i, (x, yy) in enumerate([(-8, 8), (8, -8), (-30, 0), (30, 0)]):
    vide("barrel_%02d" % (i + 1), x, yy, 0, 'PLAIN_AXES', 0.6)
for i, (nom, x, yy) in enumerate([("bonus_armor", -35, 10), ("bonus_armor", 35, -10),
                                  ("bonus_ammo", -20, -10), ("bonus_ammo", 20, 10),
                                  ("bonus_damage", 0, 0)]):
    vide("%s_%02d" % (nom, i + 1), x, yy, 0, 'SPHERE', 0.6)
for i, (x, yy) in enumerate([(-20, 20), (20, -20), (-20, -20), (20, 20)]):
    vide("lamp_%02d" % (i + 1), x, yy, 6, 'PLAIN_AXES', 0.5)

print("Modèle de carte créé : %d x %d m" % (LARGEUR, PROFONDEUR))
