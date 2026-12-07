"""gear_materials.py - shared gear materials + procedural 1K gear atlas (albedo / normal / ORM).

Materials (shared by name; existing datablocks are reused so the body join merges surfaces):
  M_Gear   : atlas (cordura fabric | MOLLE webbing | solid polymer/metal/rubber tiles | insignia | tapes)
  M_Gold   : Purdue old gold #CFB991 anodised metal
  M_Visor  : glossy tinted visor/lens (runtime recolours emission)
  M_Accent : emissive slot-accent trim (runtime recolours albedo+emission)
"""
import os
import math
import bpy
import numpy as np

ATLAS = 1024
ATLAS_VERSION = 5
CALLSIGNS = ["ANVIL", "RELAY", "KILN", "VECTOR", "PATCH"]


def srgb_to_lin(c):
    c = np.asarray(c, dtype=np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def hex_rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


GOLD_SRGB = hex_rgb("CFB991")


# --------------------------------------------------------------------------------------------
def _load_px(path, size):
    """Load an image and box-downsample to size x size, returns float32 (size,size,4)."""
    img = bpy.data.images.load(path, check_existing=False)
    img.colorspace_settings.name = 'Non-Color'
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    bpy.data.images.remove(img)
    f = w // size
    if f > 1:
        a = a[:size * f, :size * f].reshape(size, f, size, f, 4).mean(axis=(1, 3))
    return a


def _noise(shape, seed, scale):
    rng = np.random.default_rng(seed)
    small = rng.random((max(2, shape[0] // scale), max(2, shape[1] // scale))).astype(np.float32)
    # bilinear upsample
    ys = np.linspace(0, small.shape[0] - 1, shape[0])
    xs = np.linspace(0, small.shape[1] - 1, shape[1])
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    y1 = np.minimum(y0 + 1, small.shape[0] - 1)
    x1 = np.minimum(x0 + 1, small.shape[1] - 1)
    fy = (ys - y0)[:, None]
    fx = (xs - x0)[None, :]
    a = small[y0][:, x0] * (1 - fx) + small[y0][:, x1] * fx
    b = small[y1][:, x0] * (1 - fx) + small[y1][:, x1] * fx
    return a * (1 - fy) + b * fy


def _height_to_normal(hm, strength):
    gy, gx = np.gradient(hm)
    nx = -gx * strength
    ny = -gy * strength
    nz = np.ones_like(hm)
    l = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / l, ny / l, nz / l], axis=-1)


def _render_decals(tmp_png, size=512):
    """Render insignia (left half) + callsign tapes (right half) with Workbench into a PNG.
    Returns float array (size/2 tall? no: size x size) RGBA."""
    scn = bpy.data.scenes.new("GearDecalScene")
    coll = scn.collection
    objs = []

    def mat(name, rgb):
        m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        m.diffuse_color = (rgb[0], rgb[1], rgb[2], 1.0)
        return m

    m_bg = mat("_decal_bg", srgb_to_lin((0.035, 0.036, 0.04)).tolist())
    m_gold = mat("_decal_gold", srgb_to_lin(GOLD_SRGB).tolist())
    m_dk = mat("_decal_dark", srgb_to_lin((0.02, 0.02, 0.022)).tolist())

    def add(ob, m):
        coll.objects.link(ob)
        ob.data.materials.append(m)
        objs.append(ob)
        return ob

    import bmesh
    # background plane 2x1 (x -1..1, y -0.5..0.5); insignia in x[-1,0], tapes in x[0,1]
    me = bpy.data.meshes.new("_bg")
    me.from_pydata([(-1, -0.5, 0), (1, -0.5, 0), (1, 0.5, 0), (-1, 0.5, 0)], [], [(0, 1, 2, 3)])
    add(bpy.data.objects.new("_bg", me), m_bg)
    # --- insignia: cog ring with 12 teeth + "BD" + small "BOILER DOWN"
    cx, cy = -0.5, 0.0
    bm = bmesh.new()
    teeth = 12
    pts_o = []
    n = teeth * 8
    for i in range(n):
        a = 2 * math.pi * i / n
        ph = (i % 8)
        r = 0.43 if ph in (1, 2, 3, 4) else 0.37
        pts_o.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    pts_i = [(cx + 0.30 * math.cos(2 * math.pi * i / n), cy + 0.30 * math.sin(2 * math.pi * i / n)) for i in range(n)]
    vo = [bm.verts.new((x, y, 0.01)) for x, y in pts_o]
    vi = [bm.verts.new((x, y, 0.01)) for x, y in pts_i]
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((vo[i], vo[j], vi[j], vi[i]))
    me = bpy.data.meshes.new("_cog")
    bm.to_mesh(me)
    bm.free()
    add(bpy.data.objects.new("_cog", me), m_gold)
    # inner disc dark
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, radius=0.285, segments=64)
    for v in bm.verts:
        v.co.x += cx
        v.co.y += cy
        v.co.z = 0.005
    me = bpy.data.meshes.new("_disc")
    bm.to_mesh(me)
    bm.free()
    add(bpy.data.objects.new("_disc", me), m_dk)

    def text(body, x, y, size, m, ext=0.0, align='CENTER'):
        cu = bpy.data.curves.new("_t", 'FONT')
        cu.body = body
        cu.align_x = align
        cu.align_y = 'CENTER'
        cu.size = size
        cu.extrude = 0.0
        cu.offset = ext
        ob = bpy.data.objects.new("_t", cu)
        ob.location = (x, y, 0.02)
        add(ob, m)
        return ob

    t = text("BD", cx, cy + 0.02, 0.36, m_gold, ext=0.006)
    t.data.space_character = 0.92
    text("BOILER DOWN", cx, cy - 0.17, 0.075, m_gold)
    # --- tapes: 5 rows in x[0,1]
    for i, cs in enumerate(CALLSIGNS):
        yy = 0.5 - (i + 0.5) * 0.2
        text(cs, 0.5, yy, 0.13, m_gold, ext=0.002)
        # thin border lines
        for dy in (-0.085, 0.085):
            me = bpy.data.meshes.new("_ln")
            me.from_pydata([(0.03, yy + dy - 0.006, 0.01), (0.97, yy + dy - 0.006, 0.01),
                            (0.97, yy + dy + 0.006, 0.01), (0.03, yy + dy + 0.006, 0.01)], [], [(0, 1, 2, 3)])
            add(bpy.data.objects.new("_ln", me), m_gold)
    cam_d = bpy.data.cameras.new("_cam")
    cam_d.type = 'ORTHO'
    cam_d.ortho_scale = 2.0
    cam = bpy.data.objects.new("_cam", cam_d)
    cam.location = (0, 0, 2)
    coll.objects.link(cam)
    scn.camera = cam
    scn.render.engine = 'BLENDER_WORKBENCH'
    scn.display.shading.light = 'FLAT'
    scn.display.shading.color_type = 'MATERIAL'
    scn.display_settings.display_device = 'sRGB'
    scn.view_settings.view_transform = 'Standard'
    scn.render.resolution_x = size * 2
    scn.render.resolution_y = size
    scn.render.film_transparent = False
    scn.render.filepath = tmp_png
    scn.render.image_settings.file_format = 'PNG'
    scn.render.use_compositing = False
    scn.render.use_sequencer = False
    scn.display.render_aa = '8'
    win_scene = bpy.context.window.scene if bpy.context.window else None
    bpy.ops.render.render(write_still=True, scene=scn.name)
    for ob in objs + [cam]:
        data = ob.data
        bpy.data.objects.remove(ob)
        try:
            if isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
            elif isinstance(data, bpy.types.Curve):
                bpy.data.curves.remove(data)
            elif isinstance(data, bpy.types.Camera):
                bpy.data.cameras.remove(data)
        except Exception:
            pass
    for m in (m_bg, m_gold, m_dk):
        bpy.data.materials.remove(m)
    bpy.data.scenes.remove(scn)
    img = bpy.data.images.load(tmp_png, check_existing=False)
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)  # sRGB-encoded values (PNG), bottom row first


def build_atlas(out_dir, cc0_dir, force=False):
    """Create gear_albedo.png / gear_normal.png / gear_orm.png in out_dir (cached by version)."""
    os.makedirs(out_dir, exist_ok=True)
    paths = {k: os.path.join(out_dir, "gear_%s.png" % k) for k in ("albedo", "normal", "orm")}
    stamp = os.path.join(out_dir, "gear_atlas.version")
    if not force and all(os.path.exists(p) for p in paths.values()) and os.path.exists(stamp):
        try:
            if int(open(stamp).read().strip()) == ATLAS_VERSION:
                return paths
        except Exception:
            pass
    S = ATLAS
    alb = np.zeros((S, S, 3), np.float32)  # sRGB values
    nrm = np.zeros((S, S, 3), np.float32)
    nrm[..., 2] = 1.0
    rough = np.full((S, S), 0.8, np.float32)
    metal = np.zeros((S, S), np.float32)
    ao = np.ones((S, S), np.float32)

    # ---- cordura base tile 512
    T = 512
    fab_dir = os.path.join(cc0_dir, "ambientcg_Fabric004")
    try:
        fn = _load_px(os.path.join(fab_dir, "Fabric004_2K-PNG_NormalGL.png"), T)[..., :3] * 2 - 1
        fr = _load_px(os.path.join(fab_dir, "Fabric004_2K-PNG_Roughness.png"), T)[..., 0]
        fc = _load_px(os.path.join(fab_dir, "Fabric004_2K-PNG_Color.png"), T)[..., :3].mean(axis=-1)
    except Exception as e:  # fallback weave
        print("[gear] Fabric004 missing, procedural weave:", e)
        yy, xx = np.mgrid[0:T, 0:T].astype(np.float32)
        hm = 0.5 + 0.25 * np.sin(xx * 0.9) * np.sin(yy * 0.9)
        fn = _height_to_normal(hm, 2.0)
        fr = np.full((T, T), 0.85, np.float32)
        fc = 0.5 + 0.1 * np.sin(xx * 0.9)
    # soften the weave normal (game scale) and boost a bit of large-scale variation
    fn[..., :2] *= 0.8
    fn /= np.linalg.norm(fn, axis=-1, keepdims=True)
    fc = (fc - fc.mean()) / (fc.std() + 1e-5)
    var = _noise((T, T), 7, 64) - 0.5
    base = np.array((0.060, 0.062, 0.066), np.float32)
    fab_alb = base[None, None, :] * (1.0 + 0.12 * fc[..., None] + 0.35 * var[..., None])
    fab_rough = np.clip(0.78 + 0.15 * (fr - fr.mean()), 0.6, 0.95)

    # region FABRIC: u[0,0.5] (x 0..511), v[0,1] (rows 0..1023) -> tile twice vertically
    for k in range(2):
        alb[k * T:(k + 1) * T, 0:T] = fab_alb
        nrm[k * T:(k + 1) * T, 0:T] = fn
        rough[k * T:(k + 1) * T, 0:T] = fab_rough
    # seam / stitch lines near region edge help hide wrap boundaries: none

    # ---- MOLLE region: x 512..1023, rows 512..1023
    yy, xx = np.mgrid[0:T, 0:T].astype(np.float32)
    period = T / 6.0  # 6 rows
    band = 0.5 * period  # 25mm webbing / 25mm gap
    ph = np.mod(yy, period)
    edge = 3.0
    hband = np.clip(np.minimum(ph - (period - band) * 0.5, (period + band) * 0.5 - ph) / edge, 0, 1)
    tack_p = T / 6.0
    tx = np.mod(xx + tack_p * 0.5, tack_p)
    tack = np.clip(1.0 - np.abs(tx - tack_p * 0.5) / 3.0, 0, 1) * (hband > 0.5)
    # webbing loops bulge slightly between bartacks
    loop = np.sin(np.clip(tx / tack_p, 0, 1) * np.pi) * 0.12
    h = hband * (0.8 + loop) - tack * 0.3
    # webbing weave: fine horizontal ribs
    rib = 0.04 * np.sin(yy * 2.2) * (hband > 0)
    hn = _height_to_normal(h + rib, 1.0)
    # blend fabric normal (RNM-lite)
    m_n = fn.copy()
    m_n[..., :2] += hn[..., :2]
    m_n /= np.linalg.norm(m_n, axis=-1, keepdims=True)
    m_alb = fab_alb * (1.0 + 0.10 * hband[..., None]) * (1.0 - 0.08 * tack[..., None])
    m_ao = 1.0 - 0.25 * (1 - hband) * (np.abs(ph - period * 0.5) < band * 0.5 + edge * 2)
    m_ao = np.clip(m_ao, 0.80, 1.0)
    alb[T:2 * T, T:2 * T] = m_alb
    nrm[T:2 * T, T:2 * T] = m_n
    rough[T:2 * T, T:2 * T] = fab_rough * 0.97
    ao[T:2 * T, T:2 * T] = m_ao

    # ---- solid tiles: x 512.., rows 0..511, tile = 128 px
    tile = 128
    specs = {  # name: (srgb, rough, metal, noise_amp, normal_noise)
        "polymer": ((0.050, 0.052, 0.056), 0.52, 0.0, 0.05, 0.25),
        "graphite": ((0.135, 0.138, 0.145), 0.45, 0.0, 0.05, 0.2),
        "gunmetal": ((0.20, 0.205, 0.215), 0.36, 0.85, 0.06, 0.15),
        "rubber": ((0.030, 0.030, 0.032), 0.90, 0.0, 0.08, 0.4),
        "coyote": ((0.42, 0.34, 0.24), 0.70, 0.0, 0.08, 0.3),
        "velcro": ((0.085, 0.087, 0.09), 0.97, 0.0, 0.35, 1.5),
        "white": ((0.80, 0.80, 0.78), 0.55, 0.0, 0.04, 0.2),
        "steel": ((0.62, 0.62, 0.63), 0.30, 1.0, 0.04, 0.1),
    }
    from gear_lib import TILES
    for name, (c, r, mtl, na, nn) in specs.items():
        col, row = TILES[name]
        x0 = T + col * tile
        y0 = row * tile
        nz = _noise((tile, tile), hash(name) % 1000, 4) - 0.5
        alb[y0:y0 + tile, x0:x0 + tile] = np.array(c, np.float32)[None, None, :] * (1 + na * nz[..., None])
        rough[y0:y0 + tile, x0:x0 + tile] = np.clip(r + 0.08 * nz, 0.05, 1.0)
        metal[y0:y0 + tile, x0:x0 + tile] = mtl
        if nn:
            hn2 = _height_to_normal(_noise((tile, tile), 33 + col + row * 4, 2), nn)
            nrm[y0:y0 + tile, x0:x0 + tile] = hn2

    # ---- decals: insignia (x 512..767, rows 256..511) + tapes (x 768..1023, rows 256..511)
    try:
        tmp = os.path.join(out_dir, "_decal_tmp.png")
        d = _render_decals(tmp, 256)  # (256, 512, 4)
        try:
            os.remove(tmp)
        except Exception:
            pass
        ins = d[:, :256, :3]
        tap = d[:, 256:, :3]
        alb[256:512, T:T + 256] = ins
        alb[256:512, T + 256:2 * T] = tap
        # gold parts slightly metallic/glossy, embroidered feel via fabric normal
        gold_mask = (np.abs(d[..., 0] - GOLD_SRGB[0]) < 0.12) & (d[..., 0] > 0.4)
        gm = gold_mask.astype(np.float32)
        rough[256:512, T:2 * T] = 0.6 - 0.15 * gm
        metal[256:512, T:2 * T] = 0.0
        ehn = _height_to_normal(gm, 1.5)
        e_n = fn[0:256, 0:512].copy()
        e_n[..., :2] = e_n[..., :2] * 0.6 + ehn[..., :2]
        e_n /= np.linalg.norm(e_n, axis=-1, keepdims=True)
        nrm[256:512, T:2 * T] = e_n
    except Exception as e:
        print("[gear] decal render failed:", e)

    def save(path, rgb, colorspace):
        img = bpy.data.images.new(os.path.basename(path), S, S, alpha=False, float_buffer=False)
        img.colorspace_settings.name = colorspace
        px = np.ones((S, S, 4), np.float32)
        px[..., :3] = np.clip(rgb, 0, 1)
        img.pixels.foreach_set(px.ravel())
        img.filepath_raw = path
        img.file_format = 'PNG'
        img.save()
        bpy.data.images.remove(img)

    save(paths["albedo"], alb, 'sRGB')
    save(paths["normal"], nrm * 0.5 + 0.5, 'Non-Color')
    save(paths["orm"], np.stack([ao, rough, metal], axis=-1), 'Non-Color')
    with open(stamp, "w") as f:
        f.write(str(ATLAS_VERSION))
    return paths


# --------------------------------------------------------------------------------------------
def _img(path, colorspace):
    name = os.path.basename(path)
    img = bpy.data.images.get(name)
    if img is None or bpy.path.abspath(img.filepath) != path:
        img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace
    return img


def _principled(m):
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    out.location = (400, 0)
    bsdf = nt.nodes.new('ShaderNodeBsdfPrincipled')
    nt.links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return nt, bsdf


def get_materials(tex_dir, cc0_dir, force_atlas=False):
    mats = {}
    paths = build_atlas(tex_dir, cc0_dir, force=force_atlas)
    # M_Gear
    m = bpy.data.materials.get("M_Gear")
    if m is None:
        m = bpy.data.materials.new("M_Gear")
        nt, bsdf = _principled(m)
        a = nt.nodes.new('ShaderNodeTexImage')
        a.image = _img(paths["albedo"], 'sRGB')
        a.location = (-600, 300)
        o = nt.nodes.new('ShaderNodeTexImage')
        o.image = _img(paths["orm"], 'Non-Color')
        o.location = (-600, 0)
        sep = nt.nodes.new('ShaderNodeSeparateColor')
        sep.location = (-300, 0)
        nm = nt.nodes.new('ShaderNodeTexImage')
        nm.image = _img(paths["normal"], 'Non-Color')
        nm.location = (-600, -300)
        nmap = nt.nodes.new('ShaderNodeNormalMap')
        nmap.location = (-300, -300)
        nt.links.new(a.outputs['Color'], bsdf.inputs['Base Color'])
        nt.links.new(o.outputs['Color'], sep.inputs['Color'])
        nt.links.new(sep.outputs['Green'], bsdf.inputs['Roughness'])
        nt.links.new(sep.outputs['Blue'], bsdf.inputs['Metallic'])
        nt.links.new(nm.outputs['Color'], nmap.inputs['Color'])
        nt.links.new(nmap.outputs['Normal'], bsdf.inputs['Normal'])
    mats["gear"] = m
    # M_Gold (reuse if body worker already made it)
    m = bpy.data.materials.get("M_Gold")
    if m is None:
        m = bpy.data.materials.new("M_Gold")
        nt, bsdf = _principled(m)
        g = srgb_to_lin(GOLD_SRGB)
        bsdf.inputs['Base Color'].default_value = (float(g[0]), float(g[1]), float(g[2]), 1.0)
        bsdf.inputs['Metallic'].default_value = 1.0
        bsdf.inputs['Roughness'].default_value = 0.34
    mats["gold"] = m
    # M_Visor
    m = bpy.data.materials.get("M_Visor")
    if m is None:
        m = bpy.data.materials.new("M_Visor")
        nt, bsdf = _principled(m)
        bsdf.inputs['Base Color'].default_value = (0.012, 0.012, 0.016, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.6
        bsdf.inputs['Roughness'].default_value = 0.06
        g = srgb_to_lin(GOLD_SRGB)
        bsdf.inputs['Emission Color'].default_value = (float(g[0]), float(g[1]), float(g[2]), 1.0)
        bsdf.inputs['Emission Strength'].default_value = 0.25
    mats["visor"] = m
    # M_Accent
    m = bpy.data.materials.get("M_Accent")
    if m is None:
        m = bpy.data.materials.new("M_Accent")
        nt, bsdf = _principled(m)
        g = srgb_to_lin(GOLD_SRGB)
        bsdf.inputs['Base Color'].default_value = (float(g[0]), float(g[1]), float(g[2]), 1.0)
        bsdf.inputs['Roughness'].default_value = 0.4
        bsdf.inputs['Emission Color'].default_value = (float(g[0]), float(g[1]), float(g[2]), 1.0)
        bsdf.inputs['Emission Strength'].default_value = 2.5
    mats["accent"] = m
    return mats
