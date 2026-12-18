"""Exporte la scène Blender en .glb dans assets/maps/ pour Frag.

Utilisation : onglet Scripting > Ouvrir ce fichier > régler les deux lignes ci-dessous > Exécuter.
"""
import os
import bpy

# base, ville, entrepot, foret ou port (voir assets/maps/LISEZMOI.md)
NOM_CARTE = "base"
# Dossier du projet Godot (celui qui contient project.godot)
DOSSIER_PROJET = r"C:\Users\admin\arena-lan"

dossier = os.path.join(DOSSIER_PROJET, "assets", "maps")
os.makedirs(dossier, exist_ok=True)
chemin = os.path.join(dossier, NOM_CARTE + ".glb")

if bpy.context.object and bpy.context.object.mode != 'OBJECT':
    bpy.ops.object.mode_set(mode='OBJECT')

bpy.ops.export_scene.gltf(
    filepath=chemin,
    export_format='GLB',
    export_yup=True,
    export_apply=True,
)
print("Carte exportée :", chemin)
