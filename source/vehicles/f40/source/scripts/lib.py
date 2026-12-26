"""Shared geometry / scene helpers for the from-scratch F40 rebuild (reNFS)."""
import bpy
import bmesh
import math
from mathutils import Vector, Matrix

# ----------------------------------------------------------------------------
# Global collection registry (filled by build_gt1.py)
# ----------------------------------------------------------------------------
COL = {}


def deg(a):
    return math.radians(a)


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def lerp(a, b, t):
    return a + (b - a) * t


# ----------------------------------------------------------------------------
# Interpolation
# ----------------------------------------------------------------------------
def _slopes(xs, ys):
    n = len(xs)
    m = [0.0] * n
    for i in range(1, n - 1):
        m[i] = (ys[i + 1] - ys[i - 1]) / (xs[i + 1] - xs[i - 1])
    m[0] = (ys[1] - ys[0]) / (xs[1] - xs[0])
    m[-1] = (ys[-1] - ys[-2]) / (xs[-1] - xs[-2])
    # monotonic limiter to avoid overshoot on flat regions
    for i in range(n - 1):
        d = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i])
        if abs(d) < 1e-12:
            m[i] = 0.0
            m[i + 1] = 0.0
        else:
            if m[i] / d < 0:
                m[i] = 0.0
            if m[i + 1] / d < 0:
                m[i + 1] = 0.0
            a = m[i] / d
            b = m[i + 1] / d
            if a * a + b * b > 9.0:
                t = 3.0 / math.sqrt(a * a + b * b)
                m[i] = t * a * d
                m[i + 1] = t * b * d
    return m


def hermite(x, xs, ys):
    """Monotone cubic Hermite interpolation, clamped at the ends."""
    if x <= xs[0]:
        return ys[0]
    if x >= xs[-1]:
        return ys[-1]
    lo, hi = 0, len(xs) - 1
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if xs[mid] <= x:
            lo = mid
        else:
            hi = mid
    m = _slopes(xs, ys)
    h = xs[hi] - xs[lo]
    t = (x - xs[lo]) / h
    t2, t3 = t * t, t * t * t
    h00 = 2 * t3 - 3 * t2 + 1
    h10 = t3 - 2 * t2 + t
    h01 = -2 * t3 + 3 * t2
    h11 = t3 - t2
    return h00 * ys[lo] + h10 * h * m[lo] + h01 * ys[hi] + h11 * h * m[hi]


def catmull_chain(points, nsub=3):
    """Uniform Catmull-Rom chain through 2D/3D points (tuples)."""
    pts = [points[0]] + list(points) + [points[-1]]
    out = []
    dim = len(points[0])
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for s in range(nsub):
            t = s / nsub
            t2, t3 = t * t, t * t * t
            v = []
            for d in range(dim):
                v.append(0.5 * ((2 * p1[d]) + (-p0[d] + p2[d]) * t +
                                (2 * p0[d] - 5 * p1[d] + 4 * p2[d] - p3[d]) * t2 +
                                (-p0[d] + 3 * p1[d] - 3 * p2[d] + p3[d]) * t3))
            out.append(tuple(v))
    out.append(tuple(points[-1]))
    return out


# ----------------------------------------------------------------------------
# Mesh object creation
# ----------------------------------------------------------------------------
def link_obj(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def new_mesh(name, verts, faces, col, mats=None, smooth=True, sharp_angle=None,
             recalc=False, outward_hint=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(float(c) for c in v) for v in verts], [], [tuple(f) for f in faces])
    me.update(calc_edges=True)
    if recalc:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
    obj = bpy.data.objects.new(name, me)
    col.objects.link(obj)
    if mats:
        if not isinstance(mats, (list, tuple)):
            mats = [mats]
        for m in mats:
            if m is not None:
                me.materials.append(m)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
        if sharp_angle is not None:
            me.set_sharp_from_angle(angle=math.radians(sharp_angle))
    if outward_hint is not None:
        ensure_outward(obj, outward_hint)
    return obj


def ensure_outward(obj, hint):
    """Flip all faces if the average normal points against hint.

    hint can be a Vector or a callable(center)->Vector.
    """
    me = obj.data
    me.calc_loop_triangles()
    score = 0.0
    for p in me.polygons:
        c = p.center
        if callable(hint):
            h = Vector(hint(c))
        else:
            h = Vector(hint)
        score += p.normal.dot(h) * p.area
    if score < 0:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.update()


def select_only(obj):
    for o in bpy.context.scene.objects:
        if o is not None:
            try:
                o.select_set(False)
            except Exception:
                pass
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply_modifier(obj, mod):
    name = mod.name if not isinstance(mod, str) else mod
    select_only(obj)
    bpy.ops.object.modifier_apply(modifier=name)


def add_bevel(obj, width=0.01, segments=2, angle=35.0, apply=True, harden=True):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    mod.use_clamp_overlap = True
    try:
        mod.harden_normals = harden
        mod.miter_outer = "MITER_ARC"
    except Exception:
        pass
    if apply:
        apply_modifier(obj, mod)
    return mod


def shade(obj, angle=None, smooth=True):
    for p in obj.data.polygons:
        p.use_smooth = smooth
    if angle is not None:
        obj.data.set_sharp_from_angle(angle=math.radians(angle))


def apply_boolean(target, cutter, operation="DIFFERENCE", material_mode="INDEX"):
    """Apply an exact boolean and remove the cutter.

    material_mode="TRANSFER" carries the cutter's material slots onto the new
    cut faces (used for dark vent pockets / door jambs); "INDEX" keeps the
    target's slot 0 on every new face.
    """
    mod = target.modifiers.new("BooleanCut", "BOOLEAN")
    mod.operation = operation
    mod.solver = "EXACT"
    mod.object = cutter
    mod.material_mode = material_mode
    apply_modifier(target, mod)
    bpy.data.objects.remove(cutter, do_unlink=True)


def apply_boolean_diff(target, cutter):
    """Apply an exact boolean difference and remove the cutter."""
    apply_boolean(target, cutter, "DIFFERENCE", "INDEX")


def normalize_materials(obj):
    """Drop unused / duplicate material slots and remap polygon indices.

    Booleans with material_mode="TRANSFER" append a slot per cut; two cuts with
    the same material (or a copy that no longer uses a slot) would otherwise
    leave duplicated / dead slots behind.  Slot order follows first use, so the
    paint slot stays at index 0.
    """
    me = obj.data
    old = list(me.materials)
    if not old:
        return
    used = {p.material_index for p in me.polygons}
    order = []
    remap = {}
    for i, m in enumerate(old):
        if m is None or i not in used:
            continue
        remap[i] = len(order)
        order.append(m)
    indices = [remap.get(p.material_index, 0) for p in me.polygons]
    me.materials.clear()
    for m in order:
        me.materials.append(m)
    for p, i in zip(me.polygons, indices):
        p.material_index = i


def frame_matrix(origin, z_axis, x_hint=(1, 0, 0)):
    """4x4 frame with local Z = z_axis and local X as close as possible to x_hint."""
    o = Vector(origin)
    z = Vector(z_axis).normalized()
    xh = Vector(x_hint)
    x = xh - z * xh.dot(z)
    if x.length < 1e-6:
        xh = Vector((0, 1, 0))
        x = xh - z * xh.dot(z)
    x.normalize()
    y = z.cross(x).normalized()
    return Matrix(((x.x, y.x, z.x, o.x),
                   (x.y, y.y, z.y, o.y),
                   (x.z, y.z, z.z, o.z),
                   (0, 0, 0, 1)))


# ----------------------------------------------------------------------------
# Primitives
# ----------------------------------------------------------------------------
def make_box(name, size, loc, col, mat, bevel=0.0, segs=2, rot=None, sharp_angle=40):
    sx, sy, sz = (s * 0.5 for s in size)
    verts = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
             (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    obj = new_mesh(name, verts, faces, col, mat, smooth=True, recalc=True)
    obj.location = loc
    if rot is not None:
        if isinstance(rot, Matrix):
            obj.rotation_euler = rot.to_euler()
        else:
            obj.rotation_euler = rot
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=segs, angle=30)
        shade(obj, sharp_angle)
    else:
        shade(obj, 30)
    return obj


def make_box_matrix(name, size, matrix, col, mat, bevel=0.0, segs=2, sharp_angle=40):
    obj = make_box(name, size, (0, 0, 0), col, mat, bevel=bevel, segs=segs)
    obj.matrix_world = matrix
    return obj


def make_cylinder(name, radius, depth, loc, col, mat, axis="Z", segments=32,
                  bevel=0.0, radius2=None, smooth=True):
    ax = Vector({"X": (1, 0, 0), "Y": (0, 1, 0), "Z": (0, 0, 1)}[axis])
    if axis == "X":
        e1, e2 = Vector((0, 1, 0)), Vector((0, 0, 1))
    elif axis == "Y":
        e1, e2 = Vector((1, 0, 0)), Vector((0, 0, 1))
    else:
        e1, e2 = Vector((1, 0, 0)), Vector((0, 1, 0))
    c = Vector(loc)
    r1 = radius
    r2 = radius if radius2 is None else radius2
    verts = []
    for u, r in ((-depth / 2, r1), (depth / 2, r2)):
        for i in range(segments):
            a = 2 * math.pi * i / segments
            verts.append(c + ax * u + e1 * (r * math.cos(a)) + e2 * (r * math.sin(a)))
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, 2 * segments)))
    obj = new_mesh(name, verts, faces, col, mat, smooth=smooth, recalc=True)
    if smooth:
        shade(obj, 50)
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=2, angle=40)
        shade(obj, 50)
    return obj


def make_uv_sphere(name, radii, matrix, col, mat, segments=40, rings=20):
    if not isinstance(radii, (tuple, list)):
        radii = (radii, radii, radii)
    rx, ry, rz = radii
    verts = [(0, 0, rz)]
    for r in range(1, rings):
        phi = math.pi * r / rings
        for s in range(segments):
            th = 2 * math.pi * s / segments
            verts.append((rx * math.sin(phi) * math.cos(th),
                          ry * math.sin(phi) * math.sin(th),
                          rz * math.cos(phi)))
    verts.append((0, 0, -rz))
    top, bot = 0, len(verts) - 1
    faces = []
    for s in range(segments):
        faces.append((top, 1 + (s + 1) % segments, 1 + s))
    for r in range(rings - 2):
        a = 1 + r * segments
        b = a + segments
        for s in range(segments):
            t = (s + 1) % segments
            faces.append((a + s, a + t, b + t, b + s))
    last = 1 + (rings - 2) * segments
    for s in range(segments):
        faces.append((bot, last + s, last + (s + 1) % segments))
    obj = new_mesh(name, verts, faces, col, mat, smooth=True, recalc=True)
    obj.matrix_world = Matrix(matrix)
    return obj


def lathe(name, profile, segments, origin, axis_vec, e1, e2, col, mat,
          closed_profile=False, smooth=True, sharp_angle=None, recalc=None):
    """Revolve a (axial, radius) profile around axis_vec through origin."""
    O = Vector(origin)
    A = Vector(axis_vec)
    E1 = Vector(e1)
    E2 = Vector(e2)
    rings = []
    verts = []
    for u, r in profile:
        if abs(r) < 1e-7:
            rings.append([len(verts)])
            verts.append(O + A * u)
        else:
            idx = []
            for i in range(segments):
                a = 2 * math.pi * i / segments
                idx.append(len(verts))
                verts.append(O + A * u + E1 * (r * math.cos(a)) + E2 * (r * math.sin(a)))
            rings.append(idx)
    faces = []
    n = len(profile)
    pairs = [(i, i + 1) for i in range(n - 1)]
    if closed_profile:
        pairs.append((n - 1, 0))
    for ia, ib in pairs:
        ra, rb = rings[ia], rings[ib]
        if len(ra) == 1 and len(rb) == 1:
            continue
        if len(ra) == 1:
            for i in range(segments):
                faces.append((ra[0], rb[i], rb[(i + 1) % segments]))
        elif len(rb) == 1:
            for i in range(segments):
                faces.append((ra[i], rb[0], ra[(i + 1) % segments]))
        else:
            for i in range(segments):
                j = (i + 1) % segments
                faces.append((ra[i], ra[j], rb[j], rb[i]))
    if recalc is None:
        recalc = closed_profile
    return new_mesh(name, verts, faces, col, mat, smooth=smooth, sharp_angle=sharp_angle,
                    recalc=recalc)


def extrude_polygon(name, pts2d, z0, z1, matrix, col, mat, bevel=0.0, segs=2,
                    sharp_angle=40):
    n = len(pts2d)
    local = [Vector((p[0], p[1], z0)) for p in pts2d] + [Vector((p[0], p[1], z1)) for p in pts2d]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
    obj = new_mesh(name, local, faces, col, mat, smooth=True, recalc=True)
    obj.matrix_world = Matrix(matrix)
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=segs, angle=30)
        shade(obj, sharp_angle)
    else:
        shade(obj, sharp_angle)
    return obj


def rounded_rect_uv(u, v, cx, cy, rx, ry, p=5.0):
    """Map [-1,1]^2 to a superellipse-rounded rectangle centred at (cx, cy).

    p=5 keeps long straight edges with tight round corners (better for race-car
    intakes / lamps than an ellipse-like mapping).
    """
    if abs(u) < 1e-9 and abs(v) < 1e-9:
        return cx, cy
    r = max(abs(u), abs(v))
    th = math.atan2(v, u)
    c, s = math.cos(th), math.sin(th)
    R = (abs(c) ** p + abs(s) ** p) ** (-1.0 / p)
    return cx + rx * r * R * c, cy + ry * r * R * s


def grid_mesh(name, fn, nu, nv, col, mat, u0=0.0, u1=1.0, v0=0.0, v1=1.0,
              outward_hint=None, smooth=True, sharp_angle=None):
    verts = []
    for j in range(nv + 1):
        v = lerp(v0, v1, j / nv)
        for i in range(nu + 1):
            u = lerp(u0, u1, i / nu)
            verts.append(Vector(fn(u, v)))
    faces = []
    row = nu + 1
    for j in range(nv):
        for i in range(nu):
            a = j * row + i
            faces.append((a, a + 1, a + row + 1, a + row))
    obj = new_mesh(name, verts, faces, col, mat, smooth=smooth, sharp_angle=sharp_angle)
    if outward_hint is not None:
        ensure_outward(obj, outward_hint)
    return obj


def polyline_curve(name, points, radius, col, mat, cyclic=False, resolution=2,
                   bevel_res=2, fill_caps=True):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = resolution
    cu.bevel_depth = radius
    cu.bevel_resolution = bevel_res
    cu.use_fill_caps = fill_caps
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for p, co in zip(sp.points, points):
        p.co = (co[0], co[1], co[2], 1.0)
    sp.use_cyclic_u = cyclic
    obj = bpy.data.objects.new(name, cu)
    col.objects.link(obj)
    cu.materials.append(mat)
    return obj


def add_text(name, body, size, col, mat, matrix, spacing=1.05, extrude=0.002,
             align="CENTER", font_path=None, offset_y=0.0):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = body
    cu.size = size
    cu.align_x = align
    cu.align_y = "CENTER"
    cu.space_character = spacing
    cu.extrude = extrude
    cu.resolution_u = 6
    if font_path:
        try:
            cu.font = bpy.data.fonts.load(font_path, check_existing=True)
            try:
                cu.font.pack()  # keep the .blend self-contained on other machines
            except Exception:
                pass
        except Exception as e:
            print("font load failed:", e)
    obj = bpy.data.objects.new(name, cu)
    col.objects.link(obj)
    cu.materials.append(mat)
    m = Matrix(matrix) @ Matrix.Translation((0, offset_y, 0))
    obj.matrix_world = m
    return obj


def add_light(name, kind, loc, target, energy, size, col, color=(1, 1, 1),
              size_y=None, spread=None):
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    if kind == "AREA":
        ld.shape = "RECTANGLE" if size_y else "SQUARE"
        ld.size = size
        if size_y:
            ld.size_y = size_y
        if spread is not None:
            try:
                ld.spread = spread
            except Exception:
                pass
    elif kind == "SPOT":
        ld.spot_size = size
        ld.spot_blend = 0.6
    obj = bpy.data.objects.new(name, ld)
    col.objects.link(obj)
    obj.location = loc
    d = Vector(target) - Vector(loc)
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return obj


def camera_matrix(loc, target, up=(0, 0, 1)):
    loc = Vector(loc)
    f = (Vector(target) - loc).normalized()
    upv = Vector(up)
    r = f.cross(upv).normalized()
    u = r.cross(f).normalized()
    return Matrix(((r.x, u.x, -f.x, loc.x),
                   (r.y, u.y, -f.y, loc.y),
                   (r.z, u.z, -f.z, loc.z),
                   (0, 0, 0, 1)))
