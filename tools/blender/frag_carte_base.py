"""Construit la carte « Base militaire » de Frag dans Blender et l'exporte en base.glb.

Dans Blender : onglet Scripting > Ouvrir ce fichier > Exécuter (la scène actuelle est vidée).
Hors Blender : python frag_carte_base.py [dossier_de_sortie]   (module bpy requis)

Carte de 110 m x 80 m : un bunker central à deux niveaux, deux tours de guet, des conteneurs,
des sacs de sable et un mur d'enceinte. Les équipes apparaissent aux deux bouts (A au sud, B au nord).
Tout est symétrique par rotation de 180 degrés, donc équitable pour les deux équipes.
Voir assets/maps/LISEZMOI.md pour les noms d'objets.
"""
import math
import os
import sys

import bpy
import bmesh

LARGEUR = 110.0
PROFONDEUR = 80.0
HX = LARGEUR / 2.0
HY = PROFONDEUR / 2.0

COULEURS = {
    "sol": (0.40, 0.39, 0.36),
    "beton": (0.58, 0.58, 0.55),
    "beton_sombre": (0.38, 0.38, 0.37),
    "vert": (0.27, 0.33, 0.21),
    "sable": (0.64, 0.57, 0.40),
    "rouge": (0.55, 0.16, 0.12),
    "bleu": (0.14, 0.27, 0.48),
    "jaune": (0.70, 0.55, 0.12),
    "gris": (0.30, 0.31, 0.33),
    "acier": (0.45, 0.47, 0.50),
}
_materiaux = {}


def materiau(cle):
    if cle not in _materiaux:
        m = bpy.data.materials.new("mat_" + cle)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        r, g, b = COULEURS[cle]
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.9
        m.diffuse_color = (r, g, b, 1.0)
        _materiaux[cle] = m
    return _materiaux[cle]


def objet(nom, verts, faces, couleur):
    me = bpy.data.meshes.new(nom)
    me.from_pydata(verts, [], faces)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(materiau(couleur))
    ob = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def boite(nom, x0, y0, z0, x1, y1, z1, couleur="beton", s=1):
    """Pavé entre deux coins. s = -1 : retourné de 180 degrés autour du centre de la carte."""
    x0, x1 = sorted((x0 * s, x1 * s))
    y0, y1 = sorted((y0 * s, y1 * s))
    v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
         (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return objet(nom, v, f, couleur)


def rampe(nom, axe, bas, haut, a0, a1, hauteur, couleur="beton", s=1):
    """Plan incliné. axe 'x' : monte le long de x de `bas` (z=0) à `haut` (z=hauteur), large de a0 à a1 en y.
    axe 'y' : même chose avec les rôles de x et y échangés."""
    bas, haut, a0, a1 = bas * s, haut * s, a0 * s, a1 * s
    a0, a1 = sorted((a0, a1))
    if axe == "x":
        p = lambda u, w, z: (u, w, z)
    else:
        p = lambda u, w, z: (w, u, z)
    v = [p(bas, a0, 0), p(haut, a0, 0), p(haut, a1, 0), p(bas, a1, 0), p(haut, a0, hauteur), p(haut, a1, hauteur)]
    f = [(0, 3, 2, 1), (1, 2, 5, 4), (0, 1, 4), (3, 5, 2), (0, 4, 5, 3)]
    return objet(nom, v, f, couleur)


def cylindre(nom, cx, cy, rayon, hauteur, couleur="acier", n=20):
    v = []
    for i in range(n):
        a = 2 * math.pi * i / n
        v.append((cx + rayon * math.cos(a), cy + rayon * math.sin(a), 0.0))
    for i in range(n):
        a = 2 * math.pi * i / n
        v.append((cx + rayon * math.cos(a), cy + rayon * math.sin(a), hauteur))
    f = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        f.append((i, j, n + j, n + i))
    return objet(nom, v, f, couleur)


def vide(nom, x, y, z=0.0, forme='PLAIN_AXES', taille=1.0, echelle=(1, 1, 1)):
    o = bpy.data.objects.new(nom, None)
    o.empty_display_type = forme
    o.empty_display_size = taille
    o.location = (x, y, z)
    o.scale = echelle
    bpy.context.scene.collection.objects.link(o)
    return o


def construire():
    # Scène vide
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)

    # --- Sol et enceinte ------------------------------------------------------------
    boite("sol", -HX - 8, -HY - 8, -1.0, HX + 8, HY + 8, 0.0, "sol")
    e = 0.6
    boite("mur_sud", -HX, -HY, 0, HX, -HY + e, 4.0, "beton_sombre")
    boite("mur_nord", -HX, HY - e, 0, HX, HY, 4.0, "beton_sombre")
    boite("mur_ouest", -HX, -HY + e, 0, -HX + e, HY - e, 4.0, "beton_sombre")
    boite("mur_est", HX - e, -HY + e, 0, HX, HY - e, 4.0, "beton_sombre")

    # --- Bunker central à deux niveaux ----------------------------------------------
    t, h1, dalle, h2 = 0.6, 3.4, 0.5, 1.2
    z2 = h1 + dalle  # sol de l'étage
    # Rez-de-chaussée : murs avec une porte de 4 m au milieu de chaque côté
    boite("bunker_nord_a", -12, 8 - t, 0, -2, 8, h1)
    boite("bunker_nord_b", 2, 8 - t, 0, 12, 8, h1)
    boite("bunker_sud_a", -12, -8, 0, -2, -8 + t, h1)
    boite("bunker_sud_b", 2, -8, 0, 12, -8 + t, h1)
    boite("bunker_ouest_a", -12, -8, 0, -12 + t, -2, h1)
    boite("bunker_ouest_b", -12, 2, 0, -12 + t, 8, h1)
    boite("bunker_est_a", 12 - t, -8, 0, 12, -2, h1)
    boite("bunker_est_b", 12 - t, 2, 0, 12, 8, h1)
    boite("bunker_dalle", -12, -8, h1, 12, 8, z2, "beton_sombre")
    # Piliers à l'intérieur (couverts)
    for sx in (-1, 1):
        for sy in (-1, 1):
            boite("bunker_pilier", sx * 5 - 1.2, sy * 3 - 1.2, 0, sx * 5 + 1.2, sy * 3 + 1.2, h1, "beton_sombre")
    # Étage : muret de 1,2 m, ouvert là où arrivent les rampes (ouest, y de 3 à 7 ; est, y de -7 à -3)
    boite("etage_nord", -12, 8 - t, z2, 12, 8, z2 + h2)
    boite("etage_sud", -12, -8, z2, 12, -8 + t, z2 + h2)
    boite("etage_ouest_a", -12, -8 + t, z2, -12 + t, 3, z2 + h2)
    boite("etage_ouest_b", -12, 7, z2, -12 + t, 8 - t, z2 + h2)
    boite("etage_est_a", 12 - t, -8 + t, z2, 12, -7, z2 + h2)
    boite("etage_est_b", 12 - t, -3, z2, 12, 8 - t, z2 + h2)
    # Couverts sur le toit
    boite("etage_caisse_wood", -2.5, -1.5, z2, 2.5, 1.5, z2 + 1.4, "sable")
    for s in (1, -1):
        boite("etage_bloc", -9, -5, z2, -7, -3, z2 + 1.6, "vert", s)
        # Rampes d'accès à l'étage
        rampe("bunker_rampe", "x", -28, -12, 3, 7, z2, "beton", s)
        # Muret le long de la rampe (garde-corps bas, côté extérieur)
        boite("bunker_rampe_muret", -28, 7, 0, -12, 7.5, 1.0, "beton_sombre", s)

    # --- Tours de guet aux deux extrémités (x = +/-40) ----------------------------------
    zp = 5.0
    for s in (1, -1):
        for lx in (-44.5, -35.5):
            for ly in (-4.5, 4.5):
                boite("tour_pied", lx - 0.5, ly - 0.5, 0, lx + 0.5, ly + 0.5, zp, "acier", s)
        boite("tour_plateforme", -45, -5, zp, -35, 5, zp + 0.5, "beton_sombre", s)
        # Garde-corps (ouvert au sud-ouest où arrive la rampe)
        boite("tour_rambarde_n", -45, 4.6, zp + 0.5, -35, 5, zp + 1.6, "beton", s)
        boite("tour_rambarde_o", -45, -5, zp + 0.5, -44.6, 4.6, zp + 1.6, "beton", s)
        boite("tour_rambarde_e", -35.4, -5, zp + 0.5, -35, 4.6, zp + 1.6, "beton", s)
        boite("tour_rambarde_s", -41, -5, zp + 0.5, -35.4, -4.6, zp + 1.6, "beton", s)
        boite("tour_caisse_wood", -40, -1, zp + 0.5, -38, 1, zp + 2.0, "sable", s)
        rampe("tour_rampe", "y", -21, -5, -45, -41, zp + 0.5, "beton", s)

    # --- Conteneurs ----------------------------------------------------------------------
    for s in (1, -1):
        boite("conteneur_a", -30, -16, 0, -24, -13.6, 2.6, "rouge", s)
        boite("conteneur_b", -30, -12, 0, -24, -9.6, 2.6, "bleu", s)
        boite("conteneur_c", -20, -24, 0, -17.6, -18, 2.6, "jaune", s)
        boite("conteneur_d", 14, -14, 0, 20, -11.6, 2.6, "vert", s)
        boite("conteneur_e", 24, -30, 0, 30, -27.6, 2.6, "rouge", s)
    # --- Sacs de sable et barrières ------------------------------------------------------
        boite("sacs_sable", -14, -20, 0, -6, -19, 1.0, "sable", s)
        boite("sacs_sable", 6, -9, 0, 9, -8, 1.0, "sable", s)
        boite("barriere", -20, -30, 0, -17, -29.2, 1.2, "beton", s)
        boite("barriere", 6, -30, 0, 9, -29.2, 1.2, "beton", s)
        boite("barriere", 16, -22, 0, 19, -21.2, 1.2, "beton", s)
        boite("caisse_wood", -34, 8, 0, -32, 10, 1.5, "sable", s)
        boite("caisse_wood", -33, -22, 0, -31, -20, 1.5, "sable", s)
        boite("caisse_wood", 34, -12, 0, 36, -10, 1.5, "sable", s)
        cylindre("citerne", -34, -27, 3.0, 5.0, "acier") if s == 1 else cylindre("citerne", 34, 27, 3.0, 5.0, "acier")

    # --- Lampadaires (poteau visible + point de lumière pour la nuit) ---------------------
    lampes = [(-25, -22), (25, 22), (-25, 22), (25, -22)]
    for i, (x, y) in enumerate(lampes):
        boite("poteau", x - 0.15, y - 0.15, 0, x + 0.15, y + 0.15, 6.0, "gris")
        vide("lamp_%02d" % (i + 1), x, y, 6.0)

    # --- Points de jeu --------------------------------------------------------------------
    vide("bounds", 0, 0, 5, 'CUBE', 1.0, (HX - e, HY - e, 5))
    for i in range(6):
        x = -25 + i * 10
        vide("spawn_a_%02d" % (i + 1), x, -HY + 6, 0, 'ARROWS', 1.5)
        vide("spawn_b_%02d" % (i + 1), -x, HY - 6, 0, 'ARROWS', 1.5)
    ffa = [(-48, 0), (48, 0), (0, -30), (0, 30), (-30, 20), (30, -20), (-14, -14), (14, 14),
           (-30, -30), (30, 30), (-10, 16), (10, -16)]
    for i, (x, y) in enumerate(ffa):
        vide("spawn_ffa_%02d" % (i + 1), x, y, 0, 'SPHERE', 1.0)
    soins = [(0, 0, 0), (0, -22, 0), (0, 22, 0), (-33, 0, 0), (33, 0, 0)]
    for i, (x, y, z) in enumerate(soins):
        vide("health_%02d" % (i + 1), x, y, z, 'PLAIN_AXES', 0.8)
    barils = [(-10, -12), (10, 12), (-36, -14), (36, 14), (22, -26), (-22, 26)]
    for i, (x, y) in enumerate(barils):
        vide("barrel_%02d" % (i + 1), x, y, 0, 'PLAIN_AXES', 0.6)
    bonus = [("bonus_armor_01", -40, 0, zp + 0.5), ("bonus_armor_02", 40, 0, zp + 0.5),
             ("bonus_armor_03", -33, 12, 0), ("bonus_armor_04", 33, -12, 0),
             ("bonus_ammo_01", -20, -28, 0), ("bonus_ammo_02", 20, 28, 0),
             ("bonus_damage_01", 0, 0, z2)]
    for nom, x, y, z in bonus:
        vide(nom, x, y, z, 'SPHERE', 0.6)


def exporter(dossier):
    os.makedirs(dossier, exist_ok=True)
    chemin = os.path.join(dossier, "base.glb")
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', export_yup=True, export_apply=True)
    print("Carte exportée :", chemin)


construire()
if bpy.app.background or "--export" in sys.argv:
    sortie = sys.argv[-1] if len(sys.argv) > 1 and os.path.isdir(sys.argv[-1]) else os.path.join(os.getcwd(), "out")
    exporter(sortie)
else:
    # Dans Blender : exporte à côté du fichier .blend, ou dans le dossier personnel
    base = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else os.path.expanduser("~")
    exporter(os.path.join(base, "cartes"))
