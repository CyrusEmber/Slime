"""Transparent NTFS storage for historical WAVs. No conversion or deletion."""
import ctypes
import re
import shutil
import stat
import subprocess
import sys

from .shared import digest


def allocated(path):
    if sys.platform != "win32":
        return path.stat().st_blocks * 512
    size = ctypes.WinDLL("kernel32", use_last_error=True).GetCompressedFileSizeW
    size.argtypes = (ctypes.c_wchar_p, ctypes.POINTER(ctypes.c_uint32))
    size.restype = ctypes.c_uint32
    high = ctypes.c_uint32()
    low = size(str(path), ctypes.byref(high))
    if low == 0xffffffff and ctypes.get_last_error():
        raise ctypes.WinError(ctypes.get_last_error())
    return (high.value << 32) + low


def history(source):
    # Historical studies only. Exclude current masters, runtime assets and caches.
    for directory in sorted(source.iterdir()):
        if not directory.is_dir() or directory.is_symlink() or directory.is_junction():
            continue
        if re.fullmatch(r"fire-(13-arrange|13-melody|14|14-landing|15|15-middle|clarinet-01)"
                        r"|water-ocarina-(0[1-9]|1[0-6])", directory.name):
            for path in sorted(directory.glob("*.wav")):
                if path.is_file() and not path.is_symlink() and path.stat().st_nlink == 1:
                    yield path


def compact(path):
    subprocess.run(["compact.exe", "/C", "/Q", str(path)], check=True,
                   stdout=subprocess.DEVNULL)


def optimize(paths, scratch, apply):
    if sys.platform != "win32":
        raise RuntimeError("This operation requires Windows NTFS compression")
    trial = scratch / "trial.wav"
    count = saved = 0
    for path in paths:
        before = allocated(path)
        if path.stat().st_file_attributes & stat.FILE_ATTRIBUTE_COMPRESSED:
            continue
        original = digest(path)
        with path.open("rb") as src, trial.open("xb") as dst:
            shutil.copyfileobj(src, dst)
        compact(trial)
        if digest(trial) != original:
            raise ValueError(f"Trial differs from {path}")
        benefit = before - allocated(trial)
        trial.unlink()
        if benefit <= 0:
            continue
        if apply:
            if digest(path) != original:
                raise ValueError(f"File changed during trial: {path}")
            compact(path)
            if digest(path) != original:
                raise ValueError(f"Content changed: {path}")
            benefit = before - allocated(path)
        print(path.parent.name, path.name, benefit, flush=True)
        saved += benefit
        count += 1
    print("saved" if apply else "potential", count, "files", saved, "bytes")
