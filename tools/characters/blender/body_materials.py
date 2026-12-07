"""Texture / material helpers for operator bodies (numpy + bpy images). Mesh worker."""
from __future__ import annotations

import os
from typing import Any, Dict, List, Optional, Sequence, Tuple

import bpy
import numpy as np


# ---------------------------------------------------------------------------
# image io (arrays are bottom-up, float32, RGBA, values as stored (sRGB for colour maps))
# ---------------------------------------------------------------------------
def load_np(path: str, size: Optional[Tuple[int, int]] = None) -> np.ndarray:
    img = bpy.data.images.load(os.path.abspath(path), check_existing=False)
    img.colorspace_settings.name = "Non-Color"  # raw values
    if size is not None and (img.size[0] != size[0] or img.size[1] != size[1]):
        img.scale(size[0], size[1])
    w, h = img.size[0], img.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape(h, w, 4)


def resize_np(arr: np.ndarray, w: int, h: int) -> np.ndarray:
    ih, iw = arr.shape[:2]
    if ih == h and iw == w:
        return arr
    img = bpy.data.images.new("__tmp_resize", iw, ih, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.ascontiguousarray(arr, dtype=np.float32).ravel())
    img.scale(w, h)
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape(h, w, 4)


def save_np(arr: np.ndarray, path: str, colorspace: str = "sRGB", fmt: str = "PNG", name: Optional[str] = None) -> Any:
    h, w = arr.shape[:2]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    nm = name or os.path.splitext(os.path.basename(path))[0]
    old = bpy.data.images.get(nm)
    if old is not None:
        bpy.data.images.remove(old)
    img = bpy.data.images.new(nm, w, h, alpha=True, float_buffer=False)
    img.colorspace_settings.name = colorspace
    a = np.clip(arr, 0.0, 1.0).astype(np.float32)
    if a.shape[2] == 3:
        a = np.concatenate([a, np.ones((h, w, 1), np.float32)], axis=2)
    img.pixels.foreach_set(a.ravel())
    img.filepath_raw = path
    img.file_format = fmt
    img.save()
    img.reload()
    img.colorspace_settings.name = colorspace
    return img


def box_blur(a: np.ndarray, r: int) -> np.ndarray:
    if r <= 0:
        return a
    out = a.astype(np.float32)
    for axis in (0, 1):
        for _ in range(2):
            pad = [(0, 0)] * out.ndim
            pad[axis] = (r + 1, r)
            p = np.pad(out, pad, mode="wrap")
            c = np.cumsum(p, axis=axis)
            n = out.shape[axis]
            hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
            lo = np.take(c, np.arange(0, n), axis=axis)
            out = (hi - lo) / float(2 * r + 1)
    return out


def lum(a: np.ndarray) -> np.ndarray:
    return a[..., 0] * 0.2126 + a[..., 1] * 0.7152 + a[..., 2] * 0.0722


def recolor(diffuse: np.ndarray, color: Sequence[float], ao: Optional[np.ndarray] = None,
            detail_gain: float = 0.8, hp_radius: int = 10, keep_lowfreq: float = 0.25) -> np.ndarray:
    """Tint a garment texture to `color` keeping fabric detail (high-pass luminance) + AO folds."""
    L = lum(diffuse) + 1e-3
    alpha = diffuse[..., 3]
    m = alpha > 0.5
    meanL = float(L[m].mean()) if m.any() else float(L.mean())
    low = box_blur(L, hp_radius)
    hp = np.clip(L / np.maximum(low, 1e-3), 0.3, 2.5) ** detail_gain
    lf = np.clip(low / meanL, 0.5, 1.6) ** keep_lowfreq
    shade = hp * lf
    if ao is not None:
        shade = shade * (0.35 + 0.65 * np.clip(lum(ao), 0, 1))
    col = np.array(color, dtype=np.float32)[None, None, :] * shade[..., None]
    out = np.concatenate([np.clip(col, 0, 1), alpha[..., None]], axis=2)
    return out


def flat_normal(w: int, h: int) -> np.ndarray:
    a = np.zeros((h, w, 4), np.float32)
    a[..., 0] = 0.5
    a[..., 1] = 0.5
    a[..., 2] = 1.0
    a[..., 3] = 1.0
    return a


def height_to_normal(hgt: np.ndarray, strength: float = 2.0) -> np.ndarray:
    gx = (np.roll(hgt, -1, axis=1) - np.roll(hgt, 1, axis=1)) * strength
    gy = (np.roll(hgt, -1, axis=0) - np.roll(hgt, 1, axis=0)) * strength
    n = np.stack([-gx, -gy, np.ones_like(hgt)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    out = np.ones(hgt.shape + (4,), np.float32)
    out[..., :3] = n * 0.5 + 0.5
    return out


def skin_detail_normal(size: int = 1024, seed: int = 3) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n1 = box_blur(rng.random((size, size)).astype(np.float32), 1)
    n2 = box_blur(rng.random((size, size)).astype(np.float32), 4)
    pores = np.clip((n1 - 0.5) * 3.0, -1, 1)
    h = pores * 0.6 + (n2 - 0.5) * 2.0
    return height_to_normal(h, strength=0.9)


# ---------------------------------------------------------------------------
# atlas
# ---------------------------------------------------------------------------
class Atlas:
    def __init__(self, w: int, h: int, has_alpha: bool = False):
        self.w, self.h = w, h
        self.alb = np.zeros((h, w, 4), np.float32)
        self.alb[..., 3] = 0.0 if has_alpha else 1.0
        self.nrm = flat_normal(w, h)
        self.orm = np.zeros((h, w, 4), np.float32)
        self.orm[..., 0] = 1.0
        self.orm[..., 1] = 0.8
        self.orm[..., 3] = 1.0

    def put(self, rect: Tuple[int, int, int, int], alb: np.ndarray, nrm: Optional[np.ndarray], rough: float,
            metal: float = 0.0, rough_map: Optional[np.ndarray] = None) -> None:
        x, y, w, h = rect  # pixel rect, y from bottom
        self.alb[y:y + h, x:x + w] = resize_np(alb, w, h)
        if nrm is not None:
            self.nrm[y:y + h, x:x + w] = resize_np(nrm, w, h)
        if rough_map is not None:
            self.orm[y:y + h, x:x + w, 1] = resize_np(np.repeat(rough_map[..., None], 4, axis=2), w, h)[..., 0]
        else:
            self.orm[y:y + h, x:x + w, 1] = rough
        self.orm[y:y + h, x:x + w, 2] = metal

    def uv_rect(self, rect: Tuple[int, int, int, int]) -> Tuple[float, float, float, float]:
        x, y, w, h = rect
        return x / self.w, y / self.h, w / self.w, h / self.h


def remap_uvs(obj: Any, uvr: Tuple[float, float, float, float], inset: float = 0.004) -> Tuple[float, float]:
    me = obj.data
    if not me.uv_layers:
        return (0.0, 0.0)
    uvl = me.uv_layers.active
    n = len(uvl.data)
    a = np.empty(n * 2, np.float32)
    uvl.data.foreach_get("uv", a)
    a = a.reshape(-1, 2)
    rng = (float(a.min()), float(a.max()))
    a = np.clip(a, 0.0, 1.0)
    x, y, w, h = uvr
    a[:, 0] = x + (inset + a[:, 0] * (1 - 2 * inset)) * w
    a[:, 1] = y + (inset + a[:, 1] * (1 - 2 * inset)) * h
    uvl.data.foreach_set("uv", a.ravel())
    # drop extra uv layers
    for l in list(me.uv_layers):
        if l != uvl:
            me.uv_layers.remove(l)
    return rng


# ---------------------------------------------------------------------------
# materials
# ---------------------------------------------------------------------------
def make_material(name: str, albedo_img: Any = None, normal_img: Any = None, orm_img: Any = None,
                  base_color: Sequence[float] = (0.8, 0.8, 0.8), rough: float = 0.6, metal: float = 0.0,
                  alpha_clip: bool = False, emission: Optional[Sequence[float]] = None, emission_strength: float = 1.0,
                  normal_strength: float = 1.0, double_sided: bool = False) -> Any:
    old = bpy.data.materials.get(name)
    if old is not None:
        old.name = name + "_old"
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (400, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (100, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Base Color"].default_value = (*base_color[:3], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if albedo_img is not None:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = albedo_img
        t.location = (-400, 200)
        nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha_clip:
            # glTF exporter (4.2) maps a Round math node on alpha to alphaMode MASK, cutoff 0.5
            rnd = nt.nodes.new("ShaderNodeMath")
            rnd.operation = "ROUND"
            rnd.location = (-150, 250)
            nt.links.new(t.outputs["Alpha"], rnd.inputs[0])
            nt.links.new(rnd.outputs[0], bsdf.inputs["Alpha"])
    if orm_img is not None:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = orm_img
        t.image.colorspace_settings.name = "Non-Color"
        t.location = (-600, -100)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        sep.location = (-250, -100)
        nt.links.new(t.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    if normal_img is not None:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = normal_img
        t.image.colorspace_settings.name = "Non-Color"
        t.location = (-600, -400)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = normal_strength
        nm.location = (-250, -400)
        nt.links.new(t.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission[:3], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha_clip:
        mat.blend_method = "CLIP"
        mat.alpha_threshold = 0.5
        try:
            mat.surface_render_method = "DITHERED"
        except Exception:
            pass
    mat.use_backface_culling = not double_sided
    return mat


def srgb_to_lin(c: Sequence[float]) -> Tuple[float, ...]:
    out = []
    for v in c[:3]:
        out.append(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
    return tuple(out)
