"""Construit la carte « Immeuble » de Frag (intérieur sur 3 étages) dans Blender et l'exporte en immeuble.glb.

Dans Blender : onglet Scripting > Ouvrir ce fichier > Exécuter (la scène actuelle est vidée).
Hors Blender : python frag_carte_immeuble.py [dossier_de_sortie]   (module bpy requis)

Bâtiment de 90 m x 60 m, trois niveaux de 4,5 m reliés par de grandes rampes, avec un atrium central ouvert
jusqu'au toit, des pièces cloisonnées à chaque étage et des couverts. Symétrique par rotation de 180 degrés.
Voir assets/maps/LISEZMOI.md pour les noms d'objets.
"""
import math
import os
import sys

import bpy
import bmesh

HX, HY = 45.0, 30.0
NIVEAUX = [0.0, 4.5, 9.0]   # hauteur du sol de chaque étage
H_PIECE = 4.0               # hauteur sous plafond
EP = 0.5                    # épaisseur des dalles
TOIT = 13.5                 # dessus du toit
LAMPES = [(-24, 0), (24, 0), (0, -16), (0, 16)]
PORTEE_LAMPE = 16.0         # doit correspondre à map.gd (_build_night_lights)
CELLULE = 20.0              # taille des blocs fusionnés (m)

COULEURS = {
    "dalle": (0.50, 0.50, 0.48), "mur": (0.72, 0.70, 0.63), "cloison": (0.80, 0.78, 0.72),
    "plafond": (0.34, 0.34, 0.37), "pilier": (0.62, 0.62, 0.60), "bois": (0.45, 0.32, 0.18),
    "bleu": (0.14, 0.27, 0.48), "rouge": (0.55, 0.16, 0.12), "vert": (0.27, 0.33, 0.21),
    "gris": (0.30, 0.31, 0.33), "garde": (0.55, 0.55, 0.58),
}
_mats = {}


def materiau(cle):
    if cle not in _mats:
        m = bpy.data.materials.new("mat_" + cle)
        m.use_nodes = True
        r, g, b = COULEURS[cle]
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.9
        m.diffuse_color = (r, g, b, 1.0)
        _mats[cle] = m
    return _mats[cle]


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


def boite(nom, x0, y0, z0, x1, y1, z1, couleur="mur", s=1):
    x0, x1 = sorted((x0 * s, x1 * s))
    y0, y1 = sorted((y0 * s, y1 * s))
    v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
         (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return objet(nom, v, f, couleur)


def rampe(nom, bas, haut, y0, y1, z0, hauteur, couleur="dalle", s=1):
    """Plan incliné le long de x : bas (hauteur z0) -> haut (hauteur z0 + hauteur), large de y0 à y1."""
    bas, haut = bas * s, haut * s
    y0, y1 = sorted((y0 * s, y1 * s))
    v = [(bas, y0, z0), (haut, y0, z0), (haut, y1, z0), (bas, y1, z0), (haut, y0, z0 + hauteur), (haut, y1, z0 + hauteur)]
    f = [(0, 3, 2, 1), (1, 2, 5, 4), (0, 1, 4), (3, 5, 2), (0, 4, 5, 3)]
    return objet(nom, v, f, couleur)


def vide(nom, x, y, z=0.0, forme='PLAIN_AXES', taille=1.0, echelle=(1, 1, 1)):
    o = bpy.data.objects.new(nom, None)
    o.empty_display_type = forme
    o.empty_display_size = taille
    o.location = (x, y, z)
    o.scale = echelle
    bpy.context.scene.collection.objects.link(o)
    return o


def decouper(a0, a1, pas=10.0):
    """Découpe l'intervalle [a0, a1] en morceaux d'au plus `pas` mètres (éclairage : un objet reçoit peu de lampes)."""
    n = max(1, math.ceil((a1 - a0) / pas - 1e-9))
    return [(a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1) / n) for i in range(n)]


def mur(nom, x0, y0, x1, y1, z0, z1, couleur="mur", trou=None, s=1, ep=0.5):
    """Mur droit (axe x ou y) découpé en panneaux, avec une porte éventuelle `trou` = (debut, fin) le long de l'axe."""
    sur_x = abs(y1 - y0) < 1e-9
    a0, a1 = (x0, x1) if sur_x else (y0, y1)
    plages = [(a0, a1)]
    if trou:
        plages = [p for p in [(a0, trou[0]), (trou[1], a1)] if p[1] - p[0] > 1e-6]
    for p0, p1 in plages:
        for q0, q1 in decouper(p0, p1):
            if sur_x:
                boite(nom, q0, y0 - ep / 2, z0, q1, y0 + ep / 2, z1, couleur, s)
            else:
                boite(nom, x0 - ep / 2, q0, z0, x0 + ep / 2, q1, z1, couleur, s)


def dalle(nom, z_haut, trous, couleur="dalle", maille=5.0):
    """Plancher pavé de dalles de 10 m x 5 m maximum, avec des trous rectangulaires (x0, x1, y0, y1)."""
    nx, ny = int(2 * HX / maille), int(2 * HY / maille)
    for j in range(ny):
        y0 = -HY + j * maille
        i = 0
        while i < nx:
            cx, cy = -HX + (i + 0.5) * maille, y0 + maille / 2
            if any(t[0] < cx < t[1] and t[2] < cy < t[3] for t in trous):
                i += 1
                continue
            k = i
            while k < nx and k - i < 2 and not any(t[0] < -HX + (k + 0.5) * maille < t[1] and t[2] < cy < t[3] for t in trous):
                k += 1
            boite(nom, -HX + i * maille, y0, z_haut - EP, -HX + k * maille, y0 + maille, z_haut, couleur)
            i = k


def construire():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    f1, f2, f3 = NIVEAUX

    # --- Enveloppe ---------------------------------------------------------------------------------------
    mur("facade_sud", -HX, -HY + 0.5, HX, -HY + 0.5, -EP, TOIT, "mur", ep=1.0)
    mur("facade_nord", -HX, HY - 0.5, HX, HY - 0.5, -EP, TOIT, "mur", ep=1.0)
    mur("facade_ouest", -HX + 0.5, -HY + 1, -HX + 0.5, HY - 1, -EP, TOIT, "mur", ep=1.0)
    mur("facade_est", HX - 0.5, -HY + 1, HX - 0.5, HY - 1, -EP, TOIT, "mur", ep=1.0)

    # --- Planchers ----------------------------------------------------------------------------------------
    atrium = (-10, 10, -10, 10)
    dalle("sol_rdc", f1, [])
    dalle("plancher_etage_1", f2 , [atrium, (-HX, -25, -25, -20), (25, HX, 20, 25)])
    dalle("plancher_etage_2", f3, [atrium, (25, HX, -25, -20), (-HX, -25, 20, 25)])
    dalle("toit", TOIT, [], "plafond")

    # --- Rampes (pente 12 degrés) -------------------------------------------------------------------------
    for s in (1, -1):
        rampe("rampe_rdc_etage_1", -45, -25, -25, -20, f1, f2 - f1, "dalle", s)
        rampe("rampe_etage_1_etage_2", 45, 25, -25, -20, f2, f3 - f2, "dalle", s)

    # --- Aménagement de chaque étage ----------------------------------------------------------------------
    for niveau, z in enumerate(NIVEAUX):
        zt = z + H_PIECE
        for s in (1, -1):
            # Grande pièce à gauche (deux portes) et petits bureaux
            mur("cloison", -45, -12, -26, -12, z, zt, "cloison", (-36, -33), s)
            mur("cloison", -26, -12, -26, 8, z, zt, "cloison", (-4, -1), s)
            mur("cloison", -45, 8, -26, 8, z, zt, "cloison", (-40, -37), s)
            # Mobilier : bureaux dans la pièce, caisses et murets dans les couloirs
            boite("bureau_wood", -41, -5, z, -37, -3.6, z + 0.9, "bois", s)
            boite("bureau_wood", -35, 2, z, -31, 3.4, z + 0.9, "bois", s)
            boite("armoire_metal", -44, -2, z, -42.6, 3, z + 2.0, "gris", s)
            boite("caisse_wood", 18, -16, z, 20, -14, z + 1.5, "bois", s)
            boite("muret", 12, -22, z, 17, -21.5, z + 1.1, "garde", s)
            boite("canape", -22, -2, z, -19, -0.6, z + 0.9, "bleu", s)
            boite("bloc", 24, 12, z, 27, 14, z + 1.3, "vert", s)
            # Obstacles supplémentaires (couverts)
            boite("etagere_metal", 15, -9, z, 16.2, 5, z + 2.2, "gris", s)
            boite("comptoir_wood", -20, -19, z, -12, -18, z + 1.1, "bois", s)
            boite("colonne", -21, -21, z, -19, -19, zt, "pilier", s)
            boite("colonne", -21, 19, z, -19, 21, zt, "pilier", s)
            boite("muret", -8, -16, z, -2, -15.5, z + 1.1, "garde", s)
            boite("caisse_wood", -8, 22, z, -5, 24.5, z + 1.6, "bois", s)
            boite("caisse_wood", -5, 22, z, -3.5, 23.5, z + 0.9, "bois", s)
            boite("bureau_wood", -44, -10, z, -40, -9, z + 0.9, "bois", s)
            boite("bureau_wood", -31, -9, z, -28, -8, z + 0.9, "bois", s)
            boite("etagere_metal", -14, 24, z, -2, 25, z + 2.2, "gris", s)
            boite("muret", 24, -28, z, 30, -27.5, z + 1.1, "garde", s) if niveau > 0 else None
            if niveau == 0:
                boite("bac_plantes", -7, -7, z, -5, -5, z + 1.0, "vert", s)
                boite("bac_plantes", -7, 5, z, -5, 7, z + 1.0, "vert", s)
        # Piliers autour de l'atrium
        for sx in (-1, 1):
            for sy in (-1, 1):
                boite("pilier", sx * 12.6 - 0.6, sy * 12.6 - 0.6, z, sx * 12.6 + 0.6, sy * 12.6 + 0.6, zt, "pilier")
        # Garde-corps autour de l'atrium aux étages
        if niveau > 0:
            for (a, b, c, d) in [(-10.4, -10.4, 10.4, -10), (-10.4, 10, 10.4, 10.4), (-10.4, -10, -10, 10), (10, -10, 10.4, 10)]:
                boite("garde_corps", a, b, z, c, d, z + 1.1, "garde")
        # Lampes du plafond (5 par étage)
        for i, (x, y) in enumerate(LAMPES):
            vide("lamp_%d%d" % (niveau + 1, i + 1), x, y, zt - 0.5)

    # --- Points de jeu -------------------------------------------------------------------------------------
    vide("bounds", 0, 0, 7, 'CUBE', 1.0, (HX - 1, HY - 1, 7))
    for i in range(6):
        x = -25 + i * 10
        vide("spawn_a_%02d" % (i + 1), x, -HY + 3, f1, 'ARROWS', 1.5)
        vide("spawn_b_%02d" % (i + 1), -x, HY - 3, f1, 'ARROWS', 1.5)
    ffa = [(-35, -5, f1), (35, 5, f1), (0, -15, f1), (0, 15, f1),
           (-35, -5, f2), (35, 5, f2), (0, -15, f2), (0, 15, f2),
           (-35, -5, f3), (35, 5, f3), (0, -15, f3), (0, 15, f3)]
    for i, (x, y, z) in enumerate(ffa):
        vide("spawn_ffa_%02d" % (i + 1), x, y, z, 'SPHERE', 1.0)
    soins = [(0, 0, f1), (-18, 0, f2), (18, 0, f2), (-18, 0, f3), (18, 0, f3)]
    for i, (x, y, z) in enumerate(soins):
        vide("health_%02d" % (i + 1), x, y, z, 'PLAIN_AXES', 0.8)
    barils = [(-20, -12, f1), (20, 12, f1), (-20, -14, f2), (20, 14, f2), (-20, -14, f3), (20, 14, f3)]
    for i, (x, y, z) in enumerate(barils):
        vide("barrel_%02d" % (i + 1), x, y, z, 'PLAIN_AXES', 0.6)
    bonus = [("bonus_armor_01", -38, 2, f3), ("bonus_armor_02", 38, -2, f3),
             ("bonus_ammo_01", -38, 2, f2), ("bonus_ammo_02", 38, -2, f2),
             ("bonus_damage_01", 0, -18, f3), ("bonus_damage_02", 0, 18, f3)]
    for nom, x, y, z in bonus:
        vide(nom, x, y, z, 'SPHERE', 0.6)


def centre(ob):
    vs = ob.data.vertices
    n = len(vs)
    return (sum(v.co.x for v in vs) / n, sum(v.co.y for v in vs) / n, sum(v.co.z for v in vs) / n)


def fusionner():
    """Regroupe les petits objets : une seule pièce par (matériau, type de balle, cellule, étage)."""
    groupes = {}
    for ob in [o for o in bpy.data.objects if o.type == 'MESH']:
        bas = ob.name.lower()
        classe = "wood" if "_wood" in bas else "metal" if "_metal" in bas else "fabric" if "_fabric" in bas else "sol"
        cx, cy, cz = centre(ob)
        niv = 0 if cz < 4.2 else 1 if cz < 8.7 else 2
        cle = (ob.data.materials[0].name, classe, int((cx + HX) // CELLULE), int((cy + HY) // CELLULE), niv)
        groupes.setdefault(cle, []).append(ob)
    for (mat, classe, ix, iy, niv), obs in groupes.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        obs[0].name = "bloc_%s_%s_%d%d%d" % (mat[4:], ("" if classe == "sol" else classe), ix, iy, niv)
    return len(groupes)


def verifier_lampes():
    """Nombre maximal de lampes qui touchent un même bloc (limite du moteur : 8)."""
    lampes = [o.location[:] for o in bpy.data.objects if o.name.startswith("lamp")]
    pire = 0
    for ob in [o for o in bpy.data.objects if o.type == 'MESH']:
        xs = [v.co.x for v in ob.data.vertices]
        ys = [v.co.y for v in ob.data.vertices]
        zs = [v.co.z for v in ob.data.vertices]
        n = 0
        for (lx, ly, lz) in lampes:
            dx = max(min(xs) - lx, 0, lx - max(xs))
            dy = max(min(ys) - ly, 0, ly - max(ys))
            dz = max(min(zs) - lz, 0, lz - max(zs))
            if dx * dx + dy * dy + dz * dz < PORTEE_LAMPE ** 2:
                n += 1
        pire = max(pire, n)
        if n > 8:
            print('  trop de lampes:', ob.name, n)
    return pire


def exporter(dossier):
    os.makedirs(dossier, exist_ok=True)
    chemin = os.path.join(dossier, "immeuble.glb")
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', export_yup=True, export_apply=True)
    print("Carte exportée :", chemin)


construire()
print("Blocs :", fusionner(), "| lampes max par bloc :", verifier_lampes(), "(limite 8)")
if bpy.app.background:
    sortie = sys.argv[-1] if len(sys.argv) > 1 and os.path.isdir(sys.argv[-1]) else os.path.join(os.getcwd(), "out")
    exporter(sortie)
else:
    base = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else os.path.expanduser("~")
    exporter(os.path.join(base, "cartes"))
