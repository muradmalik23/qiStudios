"""Quick environment probe for the Witt intro VO pipeline (offline)."""
import importlib
import os
import shutil
from pathlib import Path

for mod in ("torch", "TTS", "soundfile", "numpy", "whisper", "faster_whisper", "vosk", "speech_recognition", "librosa", "scipy"):
    try:
        m = importlib.import_module(mod)
        print(f"{mod}: OK {getattr(m, '__version__', '')}")
    except Exception as exc:  # noqa: BLE001
        print(f"{mod}: MISSING ({type(exc).__name__})")

try:
    import torch
    print("cuda:", torch.cuda.is_available(), torch.cuda.get_device_name(0) if torch.cuda.is_available() else "")
except Exception as exc:  # noqa: BLE001
    print("torch err", exc)

md = Path(os.environ["LOCALAPPDATA"]) / "tts" / "tts_models--multilingual--multi-dataset--xtts_v2"
print("xtts dir:", md, md.is_dir(), [p.name for p in md.iterdir()] if md.is_dir() else None)
print("ffmpeg:", shutil.which("ffmpeg"), "ffprobe:", shutil.which("ffprobe"))
hf = Path.home() / ".cache" / "huggingface" / "hub"
print("hf cache:", [p.name for p in hf.iterdir()] if hf.is_dir() else None)
wc = Path.home() / ".cache" / "whisper"
print("whisper cache:", [p.name for p in wc.iterdir()] if wc.is_dir() else None)
