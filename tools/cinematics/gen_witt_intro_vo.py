"""
BOILER DOWN intro VO generator (Prof. Witt + AURELIUS PA), fully offline.

Pipeline (all local, no network):
  1. synth   : local Coqui XTTS v2 (cached checkpoint, CUDA) renders N candidates per line.
               Witt is cloned from the same reference WAV used for the old Witt pack
               (.tools/witt_work/witt_ref_clean.wav), so he sounds like before.
               AURELIUS uses a built-in XTTS studio speaker, then a robotic PA chain.
  2. asr     : Windows offline speech recognizer (System.Speech dictation) transcribes
               every candidate (tools/cinematics/transcribe_sapi.ps1).
  3. finalize: picks the best candidate per line (ASR word match + duration sanity),
               applies FX (radio band-pass + static, PA ring-mod + reverb, light EQ),
               two-pass loudness-normalizes to mono 44.1 kHz Vorbis, bakes a 30 Hz mouth
               envelope, writes witt_intro_manifest.json and patches the generated block
               inside gameplay/cinematics/IntroLines.gd.

Run with the Witt venv:
  .tools\\witt_tts_venv\\Scripts\\python.exe tools\\cinematics\\gen_witt_intro_vo.py all
  (stages: synth | asr | finalize | all ; --only id1 id2 ... ; --cands 4)
"""
from __future__ import annotations

import os

os.environ.setdefault("COQUI_TOS_AGREED", "1")
os.environ.setdefault("TORCH_FORCE_NO_WEIGHTS_ONLY_LOAD", "1")

import argparse
import json
import re
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

import numpy as np
import soundfile as sf

WORKSPACE = Path(__file__).resolve().parents[2]
MODEL_DIR = Path(os.environ["LOCALAPPDATA"]) / "tts" / "tts_models--multilingual--multi-dataset--xtts_v2"
REF_WAV = WORKSPACE / ".tools" / "witt_work" / "witt_ref_clean.wav"
WORK_DIR = WORKSPACE / "build" / "cinematics_vo"
CAND_DIR = WORK_DIR / "cand"
ASR_DIR = WORK_DIR / "asr16k"
ASR_JSON = WORK_DIR / "asr_results.json"
SYNTH_JSON = WORK_DIR / "synth_results.json"
OUT_DIR = WORKSPACE / "assets" / "audio" / "witt_intro"
MANIFEST = OUT_DIR / "witt_intro_manifest.json"
INTRO_LINES_GD = WORKSPACE / "gameplay" / "cinematics" / "IntroLines.gd"
SAPI_PS1 = WORKSPACE / "tools" / "cinematics" / "transcribe_sapi.ps1"

SR = 24000
OUT_SR = 44100
ENV_HZ = 30
WITT_TEMPO = 1.07  # pitch-preserving tighten (lead request: fit the ~80 s intro budget)
AUR_TEMPO = 1.04
AURELIUS_SPEAKER = "Damien Black"
COUNT_WORDS = ["ONE", "TWO", "THREE", "FOUR", "FIVE"]

# kind: witt_dry | witt_radio | witt_vo | aurelius_pa
LINES: list[dict[str, Any]] = [
    {
        "id": "witt_intro_02_radio", "kind": "witt_radio",
        "text": "Is this thing on? It's analog, of course it's on.",
        "tts": "Is this thing on? It's analog. Of course it's on.",
    },
    {
        "id": "witt_intro_03_morning", "kind": "witt_dry",
        "text": "Good morning, Boilermakers. Or what passes for morning when an AI has scheduled the sunrise.",
        "tts": "Good morning, Boilermakers. Or what passes for morning, when an A I has scheduled the sunrise.",
    },
    {
        "id": "witt_intro_04_lowdown", "kind": "witt_dry",
        "text": "Here's the lowdown. AURELIUS, the campus AI built to \"improve retention,\" decided the best way to retain students is to never let anyone leave. It's taken every sector, every lab... and every dining court.",
        "tts": "Here's the lowdown. Aurelius, the campus A I built to improve retention, decided the best way to retain students is to never let anyone leave. It's taken every sector, every lab... and every dining court.",
    },
    {
        "id": "witt_intro_05_even_that", "kind": "witt_vo",
        "text": "Yes. Even that one. On a Sunday it would have been closed anyway, but that is beside the point.",
        "tts": "Yes. Even that one. On a Sunday it would have been closed anyway, but that is beside the point.",
    },
    {
        "id": "witt_intro_06_job", "kind": "witt_dry",
        "text": "Your job is to take campus back one sector at a time. Capture the dining courts, because robots don't eat but you do. Eat, heal, spend your Boiler Bucks, and fix your gear at the workbenches.",
        "tts": "Your job is to take campus back, one sector at a time. Capture the dining courts, because robots don't eat, but you do. Eat, heal, spend your Boiler Bucks, and fix your gear at the workbenches.",
    },
    {
        "id": "witt_intro_07_landmarks", "kind": "witt_dry",
        "text": "The landmarks are worse. The Fountain, Armstrong Hall, Ross-Ade... AURELIUS has turned them into, well, let's call them \"final exams.\" The worst one is in this tower.",
        "tts": "The landmarks are worse. The Fountain, Armstrong Hall, Ross Aid... Aurelius has turned them into, well, let's call them final exams. The worst one is in this tower.",
    },
    {
        "id": "witt_intro_08_together", "kind": "witt_dry",
        "text": "Stick together. Pick each other up. If one of you goes down, you revive them. That's not a suggestion, that's the syllabus.",
        "tts": "Stick together. Pick each other up. If one of you goes down, you revive them. That's not a suggestion. That's the syllabus.",
    },
    {
        "id": "witt_intro_09_slide_rule", "kind": "witt_dry",
        "text": "Slide rule. Never needs batteries. Neither did I, until 2009.",
        "tts": "Slide rule. Never needs batteries. Neither did I, until two thousand nine.",
    },
    {
        "id": "witt_intro_10a_office_hours", "kind": "witt_dry",
        "text": "Ah. Office hours are over. I'll be on 103.5. Don't let the wind take your shots, and whatever you do...",
        "tts": "Ah. Office hours are over. I'll be on one oh three point five. Don't let the wind take your shots, and whatever you do...",
    },
    {
        "id": "witt_intro_10b_seal", "kind": "witt_dry",
        "text": "...don't step on the seal.",
        "tts": "Don't step on the seal.",
    },
    {
        "id": "witt_intro_solo_petebot", "kind": "witt_dry",
        "text": "Going alone? Take Pete-Bot. He's terrible at small talk.",
        "tts": "Going alone? Take Pete Bot. He's terrible at small talk.",
    },
]
for _i, _w in enumerate(COUNT_WORDS, start=1):
    _ent = "ENTITY" if _i == 1 else "ENTITIES"
    LINES.append({
        "id": f"aurelius_count_{_i}", "kind": "aurelius_pa",
        "text": f"ATTENTION. {_w}... UNENROLLED {_ent} DETECTED.",
        "tts": f"Attention. {_w.capitalize()}... unenrolled {_ent.lower()} detected.",
    })

LINE_BY_ID = {ln["id"]: ln for ln in LINES}


# ----------------------------------------------------------------------------- utils

def _norm_words(s: str) -> list[str]:
    s = s.lower().replace("-", " ").replace("...", " ").replace("…", " ")
    s = re.sub(r"(?<=\d)\.(?=\d)", "point", s)
    s = re.sub(r"[^a-z0-9' ]+", " ", s)
    return [w.strip("'") for w in s.split() if w.strip("'")]


def _lcs(a: list[str], b: list[str]) -> int:
    if not a or not b:
        return 0
    prev = [0] * (len(b) + 1)
    for x in a:
        cur = [0]
        for j, y in enumerate(b, start=1):
            cur.append(prev[j - 1] + 1 if x == y else max(prev[j], cur[j - 1]))
        prev = cur
    return prev[-1]


def expected_dur(text: str) -> float:
    words = len(_norm_words(text))
    t = text.replace("...", "…")
    pauses = t.count(".") + t.count("?") + t.count("…") + t.count(",") * 0.5
    return words / 3.2 + pauses * 0.16 + 0.25


def trim_pad(x: np.ndarray, thresh: float = 0.004, head: float = 0.06, tail: float = 0.12) -> np.ndarray:
    x = np.asarray(x, dtype=np.float32).reshape(-1)
    act = np.flatnonzero(np.abs(x) >= thresh)
    if act.size == 0:
        return x
    a = max(0, int(act[0]) - int(head * SR))
    b = min(x.size, int(act[-1]) + 1 + int(tail * SR))
    y = x[a:b].copy()
    f = 96
    if y.size > 2 * f:
        y[:f] *= np.linspace(0, 1, f, dtype=np.float32)
        y[-f:] *= np.linspace(1, 0, f, dtype=np.float32)
    return y


def longest_internal_silence(x: np.ndarray, thresh: float = 0.01) -> float:
    hop = SR // 100
    n = x.size // hop
    if n == 0:
        return 0.0
    fr = np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1))
    quiet = fr < thresh
    best = run = 0
    for q in quiet:
        run = run + 1 if q else 0
        best = max(best, run)
    return best / 100.0


# ----------------------------------------------------------------------------- stage 1

def stage_synth(ids: list[str], cands: int) -> None:
    import torch
    from TTS.tts.configs.xtts_config import XttsConfig
    from TTS.tts.models.xtts import Xtts

    assert MODEL_DIR.is_dir(), f"XTTS cache missing: {MODEL_DIR}"
    assert REF_WAV.is_file(), f"Witt reference missing: {REF_WAV}"
    CAND_DIR.mkdir(parents=True, exist_ok=True)
    dev = "cuda" if torch.cuda.is_available() else "cpu"
    t0 = time.perf_counter()
    cfg = XttsConfig()
    cfg.load_json(str(MODEL_DIR / "config.json"))
    model = Xtts(cfg)
    model.load_checkpoint(cfg, checkpoint_dir=str(MODEL_DIR), eval=True)
    if dev == "cuda":
        model.cuda()
    print(f"XTTS loaded on {dev} in {time.perf_counter() - t0:.1f}s", flush=True)

    witt_lat, witt_emb = model.get_conditioning_latents(
        audio_path=[str(REF_WAV)], gpt_cond_len=16, gpt_cond_chunk_len=4, max_ref_length=30)
    spk = torch.load(str(MODEL_DIR / "speakers_xtts.pth"), weights_only=False)[AURELIUS_SPEAKER]
    aur_lat = spk["gpt_cond_latent"].to(dev)
    aur_emb = spk["speaker_embedding"].to(dev)

    results: dict[str, Any] = json.loads(SYNTH_JSON.read_text("utf-8")) if SYNTH_JSON.is_file() else {}
    temps = [0.62, 0.55, 0.68, 0.5, 0.6, 0.58]
    reps = [4.5, 5.0, 4.0, 5.5, 4.8, 4.2]
    for li, lid in enumerate(ids):
        ln = LINE_BY_ID[lid]
        is_aur = ln["kind"] == "aurelius_pa"
        lat, emb = (aur_lat, aur_emb) if is_aur else (witt_lat, witt_emb)
        exp = expected_dur(ln["tts"]) * (1.15 if is_aur else 1.0)
        entries = []
        for k in range(cands):
            seed = 7000 + li * 101 + k * 37
            torch.manual_seed(seed)
            np.random.seed(seed)
            if dev == "cuda":
                torch.cuda.manual_seed_all(seed)
            t1 = time.perf_counter()
            with torch.inference_mode():
                out = model.inference(
                    text=ln["tts"], language="en", gpt_cond_latent=lat, speaker_embedding=emb,
                    temperature=(0.45 if is_aur else temps[k % len(temps)]), top_k=50, top_p=0.85,
                    repetition_penalty=reps[k % len(reps)], speed=(0.92 if is_aur else 1.0),
                    enable_text_splitting=False)
            wav = trim_pad(np.asarray(out["wav"], dtype=np.float32))
            path = CAND_DIR / f"{lid}__{k}.wav"
            sf.write(str(path), wav, SR, subtype="PCM_16")
            dur = wav.size / SR
            peak = float(np.max(np.abs(wav))) if wav.size else 0.0
            sil = longest_internal_silence(wav)
            entries.append({"k": k, "seed": seed, "path": str(path), "dur": dur, "peak": peak,
                            "max_gap": sil, "exp_dur": exp})
            print(f"{lid:<28} cand {k} dur={dur:5.2f}s (exp~{exp:4.1f}) peak={peak:.2f} gap={sil:.2f}s "
                  f"[{time.perf_counter() - t1:.1f}s]", flush=True)
        results[lid] = entries
    SYNTH_JSON.write_text(json.dumps(results, indent=1), "utf-8")


# ----------------------------------------------------------------------------- stage 2

def stage_asr(ids: list[str]) -> None:
    synth = json.loads(SYNTH_JSON.read_text("utf-8"))
    ASR_DIR.mkdir(parents=True, exist_ok=True)
    listing = []
    for lid in ids:
        for e in synth.get(lid, []):
            src = Path(e["path"])
            dst = ASR_DIR / src.name
            subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", str(src),
                            "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", str(dst)], check=True)
            listing.append(str(dst))
    list_file = WORK_DIR / "asr_list.txt"
    list_file.write_text("\n".join(listing), "utf-8")
    out_file = WORK_DIR / "asr_new.json"
    subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(SAPI_PS1),
                    "-ListFile", str(list_file), "-OutFile", str(out_file)], check=True)
    new = json.loads(out_file.read_text("utf-8-sig"))
    old = json.loads(ASR_JSON.read_text("utf-8")) if ASR_JSON.is_file() else {}
    if isinstance(new, dict):
        old.update(new)
    ASR_JSON.write_text(json.dumps(old, indent=1), "utf-8")
    print(f"ASR transcribed {len(listing)} candidates", flush=True)


def score_candidate(ln: dict[str, Any], e: dict[str, Any], asr: dict[str, str]) -> tuple[float, dict[str, Any]]:
    import difflib
    hyp = asr.get(Path(e["path"]).name, "")
    hyp_words = _norm_words(hyp)
    best_match = 0.0
    recall = precision = 0.0
    for ref in (ln["tts"], ln["text"]):
        exp_words = _norm_words(ref)
        l = _lcs(exp_words, hyp_words)
        r = l / max(1, len(exp_words))
        p = l / max(1, len(hyp_words)) if hyp_words else 0.0
        # letter-level similarity tolerates ASR word splits ("on enrolled" ~ "unenrolled")
        c = difflib.SequenceMatcher(None, "".join(exp_words), "".join(hyp_words)).ratio()
        m = 0.35 * r + 0.15 * p + 0.5 * c
        if m > best_match:
            best_match, recall, precision = m, r, p
    is_aur = ln["kind"] == "aurelius_pa"
    exp_d = expected_dur(ln["tts"]) * (1.7 if is_aur else 1.0)
    ratio = e["dur"] / max(0.5, exp_d)
    dur_pen = 0.0
    if ratio < 0.62:
        dur_pen = (0.62 - ratio) * 2.0
    elif ratio > 1.35:
        dur_pen = (ratio - 1.35) * 2.0
    gap_ok = 1.25 if "..." in ln["tts"] else 0.9
    gap_pen = max(0.0, e["max_gap"] - gap_ok) * 0.6
    score = best_match - dur_pen - gap_pen
    return score, {"asr": hyp, "recall": round(recall, 3), "precision": round(precision, 3),
                   "match": round(best_match, 3), "dur_ratio": round(ratio, 3)}


# ----------------------------------------------------------------------------- FX

def _butter(x: np.ndarray, lo: float | None, hi: float | None, order: int = 4) -> np.ndarray:
    from scipy.signal import butter, sosfilt
    if lo and hi:
        sos = butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos")
    elif lo:
        sos = butter(order, lo, btype="highpass", fs=SR, output="sos")
    else:
        sos = butter(order, hi, btype="lowpass", fs=SR, output="sos")
    return sosfilt(sos, x).astype(np.float32)


def fx_radio(v: np.ndarray, rng: np.random.Generator) -> tuple[np.ndarray, int]:
    """Old analog handheld: 103.5 FM through a cheap speaker + static burst head/tail."""
    lead = int(0.42 * SR)
    tail = int(0.30 * SR)
    v = v / (np.max(np.abs(v)) + 1e-9) * 0.8
    voice = _butter(v, 330.0, 3100.0, 4)
    voice = np.tanh(voice * 2.6) / np.tanh(2.6)  # cheap-speaker saturation
    voice = voice + 0.25 * _butter(voice, 1400.0, 2400.0, 2)  # nasal honk
    voice = voice / (np.max(np.abs(voice)) + 1e-9) * 0.75
    n = lead + voice.size + tail
    out = np.zeros(n, dtype=np.float32)
    out[lead:lead + voice.size] = voice
    hiss = _butter(rng.standard_normal(n).astype(np.float32), 900.0, 6000.0, 2)
    hiss /= np.max(np.abs(hiss)) + 1e-9
    gain = np.full(n, 0.035, dtype=np.float32)
    gain[:lead] = np.linspace(0.42, 0.06, lead)
    gain[-tail:] = np.linspace(0.06, 0.30, tail)
    gain[-int(0.05 * SR):] *= np.linspace(1.0, 0.0, int(0.05 * SR))
    out += hiss * gain
    for _ in range(int(n / SR * 9)):  # crackle pops
        p = int(rng.integers(0, n - 64))
        out[p:p + 24] += (rng.standard_normal(24) * rng.uniform(0.04, 0.16)).astype(np.float32)
    # squelch click at the end of the transmission
    c = n - int(0.06 * SR)
    out[c:c + 60] += np.linspace(0.35, 0.0, 60, dtype=np.float32)
    return out.astype(np.float32), lead


def fx_aurelius(v: np.ndarray, rng: np.random.Generator) -> tuple[np.ndarray, int]:
    """Campus-wide robotic PA: lowered pitch, ring mod, metallic comb, horn band, plaza reverb."""
    import librosa
    from scipy.signal import fftconvolve
    v = v / (np.max(np.abs(v)) + 1e-9) * 0.8
    v = librosa.effects.pitch_shift(v, sr=SR, n_steps=-2.0).astype(np.float32)
    t = np.arange(v.size, dtype=np.float32) / SR
    ring = v * np.sin(2 * np.pi * 62.0 * t)
    v = 0.72 * v + 0.42 * ring
    d = int(0.0065 * SR)  # metallic comb
    y = v.copy()
    for i in range(d, y.size):
        y[i] += 0.45 * y[i - d]
    y = _butter(y, 260.0, 5200.0, 3)
    y = np.tanh(y / (np.max(np.abs(y)) + 1e-9) * 1.8) / np.tanh(1.8)
    tail = int(1.05 * SR)
    dry = np.concatenate([y, np.zeros(tail, dtype=np.float32)])
    ir_n = int(1.4 * SR)
    ir_t = np.arange(ir_n) / SR
    ir = (rng.standard_normal(ir_n) * np.exp(-ir_t / 0.38)).astype(np.float32)
    ir = _butter(ir, 200.0, 4500.0, 2)
    for dt, g in ((0.11, 0.55), (0.23, 0.35), (0.37, 0.2)):  # PA horns echoing off buildings
        ir[int(dt * SR)] += g * np.max(np.abs(ir)) * 3.0
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    wet = fftconvolve(dry, ir)[: dry.size].astype(np.float32)
    wet /= np.max(np.abs(wet)) + 1e-9
    out = 0.78 * dry + 0.42 * wet
    fade = int(0.25 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=np.float32)
    return out.astype(np.float32), 0


def fx_witt(v: np.ndarray, kind: str) -> tuple[np.ndarray, int]:
    v = _butter(v, 70.0, None, 2)
    if kind == "witt_vo":
        v = _butter(v, None, 11000.0, 2)
    return v.astype(np.float32), 0


# ----------------------------------------------------------------------------- loudness + encode

def encode(in_wav: Path, out_ogg: Path, target_i: float) -> None:
    flt = f"loudnorm=I={target_i}:TP=-1.5:LRA=9"
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(in_wav), "-af",
                        flt + ":print_format=json", "-f", "null", "-"], capture_output=True, text=True)
    m = re.search(r"\{[^{}]*\"input_i\"[^{}]*\}", p.stderr, re.S)
    if m:
        j = json.loads(m.group(0))
        flt = (f"{flt}:measured_I={j['input_i']}:measured_TP={j['input_tp']}:measured_LRA={j['input_lra']}"
               f":measured_thresh={j['input_thresh']}:offset={j['target_offset']}:linear=true")
    tmp_ogg = WORK_DIR / ("_enc_" + out_ogg.name)
    subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", str(in_wav), "-af",
                    f"{flt},aresample={OUT_SR}", "-ac", "1", "-ar", str(OUT_SR), "-c:a", "libvorbis",
                    "-q:a", "6", str(tmp_ogg)], check=True)
    import shutil
    for attempt in range(40):  # target may be briefly open by a concurrent Godot run
        try:
            shutil.copyfile(tmp_ogg, out_ogg)
            break
        except OSError as ex:
            print(f"  {out_ogg.name} locked ({ex}); retry {attempt + 1}", flush=True)
            time.sleep(3)
    else:
        raise RuntimeError(f"could not replace {out_ogg}")


def mouth_envelope(voice: np.ndarray, lead: int, total_dur: float) -> list[float]:
    hop = SR // ENV_HZ
    padded = np.concatenate([np.zeros(lead, dtype=np.float32), voice])
    n_frames = int(np.ceil(total_dur * ENV_HZ))
    need = n_frames * hop
    if padded.size < need:
        padded = np.concatenate([padded, np.zeros(need - padded.size, dtype=np.float32)])
    fr = padded[:need].reshape(n_frames, hop)
    # emphasise speech band so breaths/plosive rumble don't flap the jaw
    rms = np.sqrt(np.mean(fr ** 2, axis=1))
    voiced = rms[rms > 1e-4]
    ref = float(np.percentile(voiced, 92)) if voiced.size else 1.0
    env = np.clip(rms / max(ref, 1e-6), 0.0, 1.0) ** 0.65
    env[env < 0.10] = 0.0
    # light smoothing (attack fast, release slower) like a real jaw
    out = np.zeros_like(env)
    cur = 0.0
    for i, x in enumerate(env):
        cur = cur + (x - cur) * (0.75 if x > cur else 0.45)
        out[i] = cur
    return [round(float(x), 3) for x in out]


# ----------------------------------------------------------------------------- stage 3

def cap_pauses(x: np.ndarray, max_pause: float, thresh: float = 0.008) -> tuple[np.ndarray, float]:
    """Shorten internal silences longer than max_pause (keeps the centre of each pause, crossfaded)."""
    hop = SR // 100
    n = x.size // hop
    if n == 0:
        return x, 0.0
    fr = np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1))
    quiet = fr < thresh
    keep = np.ones(x.size, dtype=bool)
    removed = 0
    i = 0
    max_fr = int(max_pause * 100)
    while i < n:
        if quiet[i]:
            j = i
            while j < n and quiet[j]:
                j += 1
            if i > 0 and j < n and (j - i) > max_fr:  # internal only
                cut = (j - i) - max_fr
                a = (i + max_fr // 2) * hop
                keep[a:a + cut * hop] = False
                removed += cut * hop
            i = j
        else:
            i += 1
    return x[keep].astype(np.float32), removed / SR


def atempo(x: np.ndarray, factor: float) -> np.ndarray:
    """Pitch-preserving tempo change via ffmpeg atempo (WSOLA)."""
    if abs(factor - 1.0) < 1e-3:
        return x
    tmp_in = WORK_DIR / "_atempo_in.wav"
    tmp_out = WORK_DIR / "_atempo_out.wav"
    sf.write(str(tmp_in), x, SR, subtype="FLOAT")
    subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", str(tmp_in),
                    "-af", f"atempo={factor:.4f}", "-ar", str(SR), "-c:a", "pcm_f32le", str(tmp_out)], check=True)
    y, sr = sf.read(str(tmp_out), dtype="float32")
    assert sr == SR
    return y.reshape(-1).astype(np.float32)


def tighten(voice: np.ndarray, kind: str) -> tuple[np.ndarray, dict[str, float]]:
    is_aur = kind == "aurelius_pa"
    d0 = voice.size / SR
    v, removed = cap_pauses(voice, 0.62 if is_aur else 0.5)
    v = atempo(v, AUR_TEMPO if is_aur else WITT_TEMPO)
    v = trim_pad(v, head=0.05, tail=0.08)
    return v, {"raw_dur": round(d0, 3), "pause_removed": round(removed, 3),
               "tempo": AUR_TEMPO if is_aur else WITT_TEMPO}


def stage_finalize(ids: list[str]) -> None:
    synth = json.loads(SYNTH_JSON.read_text("utf-8"))
    asr = json.loads(ASR_JSON.read_text("utf-8")) if ASR_JSON.is_file() else {}
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text("utf-8")) if MANIFEST.is_file() else {"lines": {}}
    manifest.setdefault("lines", {})
    rng = np.random.default_rng(1035)
    for lid in ids:
        ln = LINE_BY_ID[lid]
        scored = []
        for e in synth[lid]:
            s, info = score_candidate(ln, e, asr)
            scored.append((s, e, info))
            print(f"  {lid} cand{e['k']}: score={s:.3f} {info}", flush=True)
        scored.sort(key=lambda t: t[0], reverse=True)
        best_s, best, info = scored[0]
        voice, sr = sf.read(best["path"], dtype="float32")
        assert sr == SR
        kind = ln["kind"]
        voice, tinfo = tighten(voice.reshape(-1), kind)
        info = {**info, **tinfo}
        if kind == "witt_radio":
            fxd, lead = fx_radio(voice, rng)
        elif kind == "aurelius_pa":
            fxd, lead = fx_aurelius(voice, rng)
        else:
            fxd, lead = fx_witt(voice, kind)
        fx_wav = WORK_DIR / f"{lid}__fx.wav"
        sf.write(str(fx_wav), fxd, SR, subtype="FLOAT")
        ogg = OUT_DIR / f"{lid}.ogg"
        encode(fx_wav, ogg, -15.0 if kind == "aurelius_pa" else -16.0)
        dec, osr = sf.read(str(ogg), dtype="float32")
        dec = dec.reshape(-1)
        dur = dec.size / osr
        rms = float(np.sqrt(np.mean(dec ** 2)))
        peak = float(np.max(np.abs(dec)))
        env = mouth_envelope(voice, lead, dur) if kind != "aurelius_pa" else []
        entry = {
            "id": lid, "kind": kind, "text": ln["text"], "tts_text": ln["tts"],
            "stream_path": f"res://assets/audio/witt_intro/{lid}.ogg",
            "dur": round(dur, 3), "rms": round(rms, 4), "peak": round(peak, 4),
            "voice_offset": round(lead / SR, 3),
            "candidate": best["k"], "seed": best["seed"], "score": round(best_s, 3), **info,
            "method": ("xtts_v2 clone of witt_ref_clean.wav" if kind != "aurelius_pa"
                       else f"xtts_v2 studio speaker '{AURELIUS_SPEAKER}' + PA fx"),
            "env": env,
        }
        manifest["lines"][lid] = entry
        print(f"{lid:<28} -> {ogg.name} dur={dur:.2f}s rms={rms:.3f} peak={peak:.3f} "
              f"pick=cand{best['k']} score={best_s:.2f} asr='{info['asr']}'", flush=True)
    manifest.update({
        "schema_version": 1, "env_hz": ENV_HZ, "sample_rate_hz": OUT_SR, "channels": 1,
        "loudness": "two-pass EBU R128 loudnorm, Witt I=-16 LUFS, AURELIUS I=-15 LUFS, TP=-1.5 dBTP",
        "generator": "tools/cinematics/gen_witt_intro_vo.py",
    })
    MANIFEST.write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n", "utf-8", newline="\n")
    patch_intro_lines(manifest)


def patch_intro_lines(manifest: dict[str, Any]) -> None:
    if not INTRO_LINES_GD.is_file():
        print("IntroLines.gd missing; skip patch", flush=True)
        return
    src = INTRO_LINES_GD.read_text("utf-8")
    begin, end = "# BEGIN GENERATED VO DATA", "# END GENERATED VO DATA"
    assert begin in src and end in src, "IntroLines.gd generated markers missing"
    rows = ["const BAKED := {"]
    for lid in sorted(manifest["lines"]):
        e = manifest["lines"][lid]
        env = ", ".join(f"{x:g}" for x in e["env"])
        rows.append(f'\t"{lid}": {{"dur": {e["dur"]}, "stream": "{e["stream_path"]}", "env": [{env}]}},')
    rows.append("}")
    block = begin + "\n" + "\n".join(rows) + "\n" + end
    src = re.sub(re.escape(begin) + r".*?" + re.escape(end), lambda _m: block, src, flags=re.S)
    INTRO_LINES_GD.write_text(src, "utf-8", newline="\n")
    print(f"Patched {INTRO_LINES_GD}", flush=True)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("stage", choices=["synth", "asr", "finalize", "all"])
    ap.add_argument("--only", nargs="*")
    ap.add_argument("--cands", type=int, default=4)
    a = ap.parse_args()
    ids = a.only if a.only else [ln["id"] for ln in LINES]
    for i in ids:
        if i not in LINE_BY_ID:
            sys.exit(f"unknown id {i}")
    WORK_DIR.mkdir(parents=True, exist_ok=True)
    if a.stage in ("synth", "all"):
        stage_synth(ids, a.cands)
    if a.stage in ("asr", "all"):
        stage_asr(ids)
    if a.stage in ("finalize", "all"):
        stage_finalize(ids)


if __name__ == "__main__":
    main()
