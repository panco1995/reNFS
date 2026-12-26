"""Shared Blender helpers for model-map builds (collections, meshes, node DSL, materials).

Extracted from source/maps/atoll/scripts/common.py.  No map-specific state lives here:
reset_scene(name) takes the scene name; everything else is generic Blender/glTF plumbing.
The eight TOP_COLLECTIONS names are the map <-> game contract (see source/maps/lib/README.md).
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

TOP_COLLECTIONS = ["Track", "Kerbs", "Barriers", "Signage", "Props", "Vegetation", "Water", "Sky"]


# --------------------------------------------------------------------------
# Scene / collections
# --------------------------------------------------------------------------
def reset_scene(name="RaceMap"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.name = name
    sc.unit_settings.system = "METRIC"
    for cname in TOP_COLLECTIONS:
        coll(cname)
    return sc


def coll(name, parent=None):
    """Get or create a collection (linked under `parent` or the scene root)."""
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(c)
    return c


def find_layer_collection(layer_coll, name):
    if layer_coll.collection.name == name:
        return layer_coll
    for ch in layer_coll.children:
        r = find_layer_collection(ch, name)
        if r:
            return r
    return None


def exclude_collection(name):
    lc = find_layer_collection(bpy.context.view_layer.layer_collection, name)
    if lc:
        lc.exclude = True


def link(obj, coll_name):
    coll(coll_name).objects.link(obj)
    return obj


# --------------------------------------------------------------------------
# Meshes
# --------------------------------------------------------------------------
def mesh_data(name, V, F, mats=None, face_mat=None, face_smooth=None, uv=None, attrs=None,
              smooth=True, sharp_angle=None):
    """Mesh datablock from numpy arrays (fast path) or python lists - no object.

    V (N,3) float, F (M,k) int (k = 3 or 4) or a list of index lists,
    face_mat (M,) material slot per face, uv (M,k,2) per-corner UVs,
    attrs {name: (N,4) float} point colour attributes.
    """
    me = bpy.data.meshes.new(name)
    if isinstance(F, np.ndarray):
        k = F.shape[1]
        me.vertices.add(len(V))
        me.vertices.foreach_set("co", np.asarray(V, dtype=np.float32).ravel())
        me.loops.add(F.size)
        me.loops.foreach_set("vertex_index", np.asarray(F, dtype=np.int32).ravel())
        me.polygons.add(len(F))
        me.polygons.foreach_set("loop_start", np.arange(0, F.size, k, dtype=np.int32))
        me.update(calc_edges=True)
    else:
        me.from_pydata([tuple(map(float, v)) for v in V], [], [list(map(int, f)) for f in F])
        me.update()
    if mats:
        for m in mats:
            me.materials.append(m)
    if face_mat is not None:
        me.polygons.foreach_set("material_index", np.asarray(face_mat, dtype=np.int32))
    if smooth:
        if face_smooth is not None:
            me.polygons.foreach_set("use_smooth", np.asarray(face_smooth, dtype=bool))
        else:
            me.shade_smooth()
        if sharp_angle is not None:
            me.set_sharp_from_angle(angle=math.radians(sharp_angle))
    if uv is not None:
        layer = me.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", np.asarray(uv, dtype=np.float32).ravel())
    if attrs:
        for an, arr in attrs.items():
            ca = me.color_attributes.new(an, "FLOAT_COLOR", "POINT")
            ca.data.foreach_set("color", np.asarray(arr, dtype=np.float32).ravel())
            if len(me.color_attributes) == 1:
                me.color_attributes.active_color = ca
                me.color_attributes.render_color_index = 0
    me.update()
    return me


def make_mesh(name, V, F, coll_name, mats=None, face_mat=None, face_smooth=None, uv=None, attrs=None,
              smooth=True, sharp_angle=None):
    """Object from numpy arrays / python lists (see mesh_data)."""
    me = mesh_data(name, V, F, mats, face_mat, face_smooth, uv, attrs, smooth, sharp_angle)
    ob = bpy.data.objects.new(name, me)
    link(ob, coll_name)
    return ob


def grid_mesh(name, X, Y, Z, coll_name, mats=None, attrs=None):
    """Tensor-grid quad mesh from 2-D coordinate arrays."""
    ny, nx = Z.shape
    V = np.stack([X.ravel(), Y.ravel(), Z.ravel()], axis=1)
    j, i = np.meshgrid(np.arange(ny - 1), np.arange(nx - 1), indexing="ij")
    a = (j * nx + i).ravel()
    F = np.stack([a, a + 1, a + nx + 1, a + nx], axis=1)
    return make_mesh(name, V, F, coll_name, mats=mats, attrs=attrs)


def grid_faces_mesh(X, Y, Z, keep, mat_per_face, attrs, mats, name, coll_name, smooth=True):
    """Quad mesh of a tensor grid keeping only the cells where `keep` is True.

    `mat_per_face` is one material slot per kept cell (in row-major order, already
    filtered by `keep`); `attrs` maps an attribute name to a (rows, cols, k) array on the
    grid nodes (re-indexed to the kept vertices).  Unused vertices are dropped so a hole
    (e.g. a tunnel slot) is a real hole and the mesh stays compact.  Returns
    `(object, used_vertex_indices)`.
    """
    ny, nx = Z.shape
    jj, ii = np.nonzero(keep)
    a = (jj * nx + ii).astype(np.int64)
    faces = np.stack([a, a + 1, a + nx + 1, a + nx], axis=1)
    used = np.unique(faces.ravel())
    remap = np.full(nx * ny, -1, dtype=np.int64)
    remap[used] = np.arange(len(used), dtype=np.int64)
    V = np.stack([X.ravel()[used], Y.ravel()[used], Z.ravel()[used]], axis=1)
    F = remap[faces]
    at = None
    if attrs is not None:
        at = {k: v.reshape(-1, v.shape[-1])[used] for k, v in attrs.items()}
    return make_mesh(name, V, F, coll_name, mats=mats, face_mat=mat_per_face,
                     attrs=at, smooth=smooth), used


def grid_collision_sheet(name, CX, CY, CZ, keep=None, coll_name="Props"):
    """Hidden collision sheet from the coarse grid `CX, CY, CZ` (the `COL_Terrain` pattern):
    one quad per cell (optionally filtered by `keep`), unused vertices dropped,
    `hide_render` + wire display + the `collision` custom property the Godot importer
    reads.  Returns `(object, quad_count)`."""
    cny, cnx = CZ.shape
    jj, ii = np.meshgrid(np.arange(cny - 1), np.arange(cnx - 1), indexing="ij")
    a0 = (jj * cnx + ii).ravel()
    if keep is not None:
        a0 = a0[np.asarray(keep, dtype=bool).ravel()]
    faces = np.stack([a0, a0 + 1, a0 + cnx + 1, a0 + cnx], axis=1)
    cv = np.stack([CX.ravel(), CY.ravel(), CZ.ravel()], axis=1)
    cused = np.unique(faces.ravel())
    cremap = np.full(len(cv), -1, dtype=np.int64)
    cremap[cused] = np.arange(len(cused), dtype=np.int64)
    col = make_mesh(name, cv[cused], cremap[faces], coll_name, smooth=False)
    col.hide_render = True
    col.display_type = "WIRE"
    col["collision"] = True
    return col, int(len(a0))


class MB:
    """Tiny accumulating mesh builder (boxes, cylinders, raw geometry)."""

    def __init__(self):
        self.v = []
        self.f = []
        self.m = []
        self.s = []
        self.uv = []
        self.c = []          # per-vertex RGBA (None = (1, 1, 1, 1) default fill)
        self.n = 0

    def add(self, verts, faces, mat=0, matrix=None, smooth=False, uvs=None, colors=None):
        base = self.n
        if matrix is not None:
            M = np.array(matrix)
            verts = np.asarray(verts, dtype=np.float64) @ M[:3, :3].T + M[:3, 3]
        nv = len(verts)
        self.v.extend([tuple(map(float, p)) for p in verts])
        if colors is None:
            self.c.extend([None] * nv)
        else:
            cols = [tuple(map(float, cl)) for cl in colors]
            if len(cols) == 1:
                cols = cols * nv
            if len(cols) != nv:
                raise ValueError("MB.add: %d verts got %d colors" % (nv, len(cols)))
            self.c.extend(cols)
        for fi, f in enumerate(faces):
            self.f.append([base + int(i) for i in f])
            self.m.append(mat)
            self.s.append(smooth)
            self.uv.append(None if uvs is None else [tuple(map(float, q)) for q in uvs[fi]])
        self.n += nv

    def box(self, center, size, rot_z=0.0, mat=0, matrix=None):
        sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
        v = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
             (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        M = Matrix.Translation(Vector(center)) @ Matrix.Rotation(rot_z, 4, "Z")
        if matrix is not None:
            M = matrix @ M
        self.add(v, f, mat, M)

    def cyl(self, p0, p1, r0, r1=None, sides=8, mat=0, caps=True, matrix=None):
        r1 = r0 if r1 is None else r1
        p0 = np.array(p0, dtype=np.float64)
        p1 = np.array(p1, dtype=np.float64)
        ax = p1 - p0
        ln = np.linalg.norm(ax)
        if ln < 1e-9:
            return
        ax /= ln
        ref = np.array([0.0, 0.0, 1.0]) if abs(ax[2]) < 0.9 else np.array([1.0, 0.0, 0.0])
        u = np.cross(ax, ref)
        u /= np.linalg.norm(u)
        w = np.cross(ax, u)
        ang = np.arange(sides) * (2 * math.pi / sides)
        ring = np.cos(ang)[:, None] * u[None, :] + np.sin(ang)[:, None] * w[None, :]
        v = np.vstack([p0 + ring * r0, p1 + ring * r1])
        f = [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        if caps:
            f.append(tuple(range(sides - 1, -1, -1)))
            f.append(tuple(range(sides, 2 * sides)))
        self.add(v, f, mat, matrix, smooth=True)

    def to_mesh(self, name, mats=None, sharp_angle=40.0, force_uv=False, force_color=False):
        """`force_uv` / `force_color`: write the UVMap / "Col" colour layers even when no
        geometry filled them (zeros / white).  The Godot side reads them as data channels
        (window UV + per-window RGBA: seed / style / v01 / 1); a mesh that omits the layer
        makes the consumer silently fall back."""
        cols = None
        if self.c and (force_color or any(c is not None for c in self.c)):
            cols = np.array([(1.0, 1.0, 1.0, 1.0) if c is None else c for c in self.c],
                            dtype=np.float32)
            if len(cols) != len(self.v):
                raise ValueError("%s: %d verts got %d colours" % (name, len(self.v), len(cols)))
        me = mesh_data(name, self.v, self.f, mats=mats, face_mat=self.m, face_smooth=self.s,
                       sharp_angle=sharp_angle, attrs=None if cols is None else {"Col": cols})
        if force_uv or any(u is not None for u in self.uv):
            layer = me.uv_layers.new(name="UVMap")
            flat = []
            for f, u in zip(self.f, self.uv):
                n = len(f)                       # faces are not all quads (caps, gables)
                if u is None:
                    flat.extend([(0.0, 0.0)] * n)
                elif len(u) == n:
                    flat.extend(u)
                else:
                    raise ValueError("%s: face with %d loops got %d uvs" % (name, n, len(u)))
            if not flat:
                flat = [(0.0, 0.0)] * len(me.loops)
            layer.data.foreach_set("uv", np.asarray(flat, dtype=np.float32).ravel())
        return me

    def build(self, name, coll_name, mats=None, sharp_angle=40.0):
        me = self.to_mesh(name, mats, sharp_angle)
        ob = bpy.data.objects.new(name, me)
        link(ob, coll_name)
        return ob


def instance(name, src, loc, rot_z=0.0, scale=1.0, coll_name="Props", rot=None):
    """Linked duplicate: a new object sharing the mesh datablock of `src` (object or mesh)."""
    me = src.data if isinstance(src, bpy.types.Object) else src
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    ob.rotation_euler = rot if rot is not None else (0.0, 0.0, rot_z)
    ob.scale = (scale, scale, scale) if isinstance(scale, (int, float)) else scale
    link(ob, coll_name)
    return ob


# --------------------------------------------------------------------------
# Node DSL
# --------------------------------------------------------------------------
class NB:
    """Concise shader-node builder."""

    def __init__(self, tree):
        self.tree = tree
        self.nodes = tree.nodes
        self.links = tree.links

    def new(self, idname, **props):
        n = self.nodes.new(idname)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def set(self, sock, v):
        if v is None:
            return
        if isinstance(v, bpy.types.NodeSocket):
            self.links.new(v, sock)
        elif isinstance(v, (int, float)):
            if sock.type == "RGBA":
                sock.default_value = (v, v, v, 1.0)
            elif sock.type == "VECTOR":
                sock.default_value = (v, v, v)
            else:
                sock.default_value = v
        else:
            v = tuple(v)
            if sock.type == "RGBA" and len(v) == 3:
                v = v + (1.0,)
            sock.default_value = v

    # -- scalar / vector math
    def math(self, op, a, b=None, c=None, clamp=False):
        n = self.new("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.set(n.inputs[0], a)
        if b is not None:
            self.set(n.inputs[1], b)
        if c is not None:
            self.set(n.inputs[2], c)
        return n.outputs[0]

    def add(self, a, b):
        return self.math("ADD", a, b)

    def sub(self, a, b):
        return self.math("SUBTRACT", a, b)

    def mul(self, a, b):
        return self.math("MULTIPLY", a, b)

    def vmath(self, op, a, b=None, c=None, scale=None):
        n = self.new("ShaderNodeVectorMath", operation=op)
        self.set(n.inputs[0], a)
        if b is not None:
            self.set(n.inputs[1], b)
        if c is not None:
            self.set(n.inputs[2], c)
        if scale is not None:
            self.set(n.inputs["Scale"], scale)
        return n.outputs["Value"] if op in ("LENGTH", "DOT_PRODUCT", "DISTANCE") else n.outputs["Vector"]

    def sep(self, v):
        n = self.new("ShaderNodeSeparateXYZ")
        self.set(n.inputs[0], v)
        return n.outputs[0], n.outputs[1], n.outputs[2]

    def comb(self, x, y, z):
        n = self.new("ShaderNodeCombineXYZ")
        self.set(n.inputs[0], x)
        self.set(n.inputs[1], y)
        self.set(n.inputs[2], z)
        return n.outputs[0]

    def mix(self, fac, a, b, blend="MIX"):
        n = self.new("ShaderNodeMixRGB", blend_type=blend)
        self.set(n.inputs["Fac"], fac)
        self.set(n.inputs["Color1"], a)
        self.set(n.inputs["Color2"], b)
        return n.outputs["Color"]

    def mixf(self, fac, a, b):
        n = self.new("ShaderNodeMix", data_type="FLOAT")
        self.set(n.inputs[0], fac)
        self.set(n.inputs[2], a)
        self.set(n.inputs[3], b)
        return n.outputs[0]

    def map_range(self, v, fmin, fmax, tmin=0.0, tmax=1.0, smooth=False, clamp=True):
        n = self.new("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP" if smooth else "LINEAR", clamp=clamp)
        self.set(n.inputs["Value"], v)
        self.set(n.inputs["From Min"], fmin)
        self.set(n.inputs["From Max"], fmax)
        self.set(n.inputs["To Min"], tmin)
        self.set(n.inputs["To Max"], tmax)
        return n.outputs[0]

    def ramp(self, fac, stops, interp="LINEAR"):
        n = self.new("ShaderNodeValToRGB")
        cr = n.color_ramp
        cr.interpolation = interp
        while len(cr.elements) < len(stops):
            cr.elements.new(0.5)
        for e, (pos, col) in zip(cr.elements, stops):
            e.position = pos
            e.color = tuple(col) + (1.0,) if len(col) == 3 else tuple(col)
        self.set(n.inputs[0], fac)
        return n.outputs[0]

    # -- textures
    def noise(self, vec=None, scale=5.0, detail=2.0, rough=0.5, dist=0.0, dim="3D", w=None, lac=2.0):
        n = self.new("ShaderNodeTexNoise", noise_dimensions=dim)
        if vec is not None:
            self.set(n.inputs["Vector"], vec)
        if w is not None:
            self.set(n.inputs["W"], w)
        self.set(n.inputs["Scale"], scale)
        self.set(n.inputs["Detail"], detail)
        self.set(n.inputs["Roughness"], rough)
        self.set(n.inputs["Lacunarity"], lac)
        self.set(n.inputs["Distortion"], dist)
        return n.outputs[0], n.outputs[1]

    def voronoi(self, vec=None, scale=5.0, feature="F1", dist="EUCLIDEAN", dim="3D", w=None, rand=1.0):
        n = self.new("ShaderNodeTexVoronoi", feature=feature, distance=dist, voronoi_dimensions=dim)
        if vec is not None:
            self.set(n.inputs["Vector"], vec)
        if w is not None:
            self.set(n.inputs["W"], w)
        self.set(n.inputs["Scale"], scale)
        self.set(n.inputs["Randomness"], rand)
        return n

    def wave(self, vec=None, scale=5.0, distortion=0.0, detail=0.0, dscale=1.0, detail_rough=0.5,
             kind="BANDS", direction="X", profile="SIN"):
        n = self.new("ShaderNodeTexWave", wave_type=kind, wave_profile=profile)
        if kind == "BANDS":
            n.bands_direction = direction
        else:
            n.rings_direction = direction
        if vec is not None:
            self.set(n.inputs["Vector"], vec)
        self.set(n.inputs["Scale"], scale)
        self.set(n.inputs["Distortion"], distortion)
        self.set(n.inputs["Detail"], detail)
        self.set(n.inputs["Detail Scale"], dscale)
        self.set(n.inputs["Detail Roughness"], detail_rough)
        return n.outputs[1]

    def bump(self, height, strength=1.0, distance=0.1, normal=None):
        n = self.new("ShaderNodeBump")
        self.set(n.inputs["Strength"], strength)
        self.set(n.inputs["Distance"], distance)
        self.set(n.inputs["Height"], height)
        if normal is not None:
            self.set(n.inputs["Normal"], normal)
        return n.outputs[0]

    def attr(self, name, kind="GEOMETRY"):
        n = self.new("ShaderNodeAttribute", attribute_type=kind, attribute_name=name)
        return n

    def value(self, v, name=None):
        n = self.new("ShaderNodeValue")
        n.outputs[0].default_value = v
        if name:
            n.name = name
            n.label = name
        return n.outputs[0]

    def rgb(self, c):
        n = self.new("ShaderNodeRGB")
        n.outputs[0].default_value = tuple(c) + (1.0,) if len(c) == 3 else tuple(c)
        return n.outputs[0]


def new_material(name):
    """Returns (material, NB, principled, output)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    return m, NB(nt), bsdf, out


def simple_material(name, color, rough=0.6, metallic=0.0, spec=0.5, emission=None, alpha=1.0):
    m, nb, bsdf, _ = new_material(name)
    bsdf.inputs["Base Color"].default_value = tuple(color) + (1.0,)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Specular IOR Level"].default_value = spec
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = tuple(emission[:3]) + (1.0,)
        bsdf.inputs["Emission Strength"].default_value = emission[3]
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
    return m


# --------------------------------------------------------------------------
# Drivers
# --------------------------------------------------------------------------
def drive(idblock, path, expr, props=None, index=-1):
    """Scripted driver with SINGLE_PROP variables.  `props` maps variable name
    -> (id, data_path).  Expressions must stay in Blender's "simple expression"
    subset so they work without Python auto-execution."""
    fc = idblock.driver_add(path, index) if index >= 0 else idblock.driver_add(path)
    d = fc.driver
    d.type = "SCRIPTED"
    for name, (tid, tpath) in (props or {}).items():
        v = d.variables.new()
        v.name = name
        v.type = "SINGLE_PROP"
        v.targets[0].id = tid
        v.targets[0].data_path = tpath
    d.expression = expr
    return fc


def gn_input(md, ident):
    """Property holder of a Geometry Nodes modifier input (Blender 5.x layout)."""
    return getattr(md.properties.inputs, ident)


def set_gn_input(md, ident, value):
    gn_input(md, ident).value = value


def gn_input_path(md_name, ident):
    return 'modifiers["%s"].properties.inputs.%s.value' % (md_name, ident)


def check_drivers():
    bad = []
    for idb in list(bpy.data.objects) + list(bpy.data.materials) + list(bpy.data.worlds) + list(bpy.data.node_groups) \
            + list(bpy.data.lights) + list(bpy.data.scenes) + list(bpy.data.textures):
        ad = getattr(idb, "animation_data", None)
        if not ad:
            continue
        for fc in ad.drivers:
            if not fc.driver.is_simple_expression or not fc.driver.is_valid:
                bad.append((idb.name, fc.data_path, fc.driver.expression, fc.driver.is_simple_expression, fc.driver.is_valid))
        nt = getattr(idb, "node_tree", None)
        if nt and nt.animation_data:
            for fc in nt.animation_data.drivers:
                if not fc.driver.is_simple_expression or not fc.driver.is_valid:
                    bad.append((idb.name + ".node_tree", fc.data_path, fc.driver.expression,
                                fc.driver.is_simple_expression, fc.driver.is_valid))
    return bad


def tri_count(ob):
    me = ob.data
    return sum(len(p.vertices) - 2 for p in me.polygons)
