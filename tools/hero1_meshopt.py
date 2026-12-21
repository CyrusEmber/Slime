"""Use the same meshoptimizer sources as the Slime Godot build, offline."""
import ctypes as ct
from functools import lru_cache
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
BUILD = Path(os.environ.get('SLIME_ENGINE_BUILD', ROOT/'engine/.build'))
SOURCE = BUILD/'godot-4.7.2-stable/thirdparty/meshoptimizer'
FUNCTIONS = ('meshopt_optimizeVertexCache', 'meshopt_optimizeOverdraw', 'meshopt_optimizeVertexFetchRemap')


def _build():
    files = [SOURCE/(name+'.cpp') for name in ('vcacheoptimizer', 'overdrawoptimizer', 'vfetchoptimizer', 'simplifier')]
    if not (SOURCE/'meshoptimizer.h').is_file():
        raise RuntimeError('Hero1 exports require the Godot source tree from engine/build.ps1')
    digest = hashlib.sha256()
    for file in [SOURCE/'meshoptimizer.h', *files]:
        digest.update(file.read_bytes())
    target = BUILD/('hero1-meshopt-'+digest.hexdigest()[:16]+'.dll')
    if target.is_file():
        return target
    env = os.environ.copy()
    if not shutil.which('cl.exe'):
        vswhere = Path(os.environ['ProgramFiles(x86)'])/'Microsoft Visual Studio/Installer/vswhere.exe'
        vs = subprocess.check_output([vswhere, '-latest', '-products', '*', '-requires',
                                      'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
                                      '-property', 'installationPath', '-utf8'], encoding='utf-8').strip()
        setup = Path(vs)/'VC/Auxiliary/Build/vcvars64.bat'
        if not vs or not setup.is_file():
            raise RuntimeError('Install the Visual Studio x64 C++ build tools for Hero1 exports')
        values = subprocess.check_output(f'call "{setup}" >nul && set', shell=True, text=True,
                                         errors='replace')
        env = {k.upper(): v for k, _, v in (line.partition('=') for line in values.splitlines()) if k}
    with tempfile.TemporaryDirectory(dir=ROOT/'temp') as temp:
        dll = Path(temp)/target.name
        env.update(TEMP=temp, TMP=temp)
        compiler = shutil.which('cl.exe', path=env['PATH'])
        result = subprocess.run([compiler, '/nologo', '/O2', '/DNDEBUG', '/EHsc', '/LD', '/MT', *files,
                        '/link', f'/OUT:{dll}', '/EXPORT:meshopt_simplifyWithAttributes',
                        *('/EXPORT:'+name for name in FUNCTIONS)],
                       cwd=temp, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if result.returncode:
            raise RuntimeError(result.stdout.decode(errors='replace'))
        try:
            dll.rename(target)
        except FileExistsError:  # simultaneous exports built the same library
            pass
    return target


@lru_cache(maxsize=1)
def _library():
    lib = ct.CDLL(str(_build()) if os.name == 'nt' else 'libmeshoptimizer.so')
    ptr, size = ct.c_void_p, ct.c_size_t
    for name, tail, result in zip(FUNCTIONS, ([size], [ptr, size, size, ct.c_float], [size]),
                                  (None, None, size)):
        fn = getattr(lib, name)
        fn.argtypes = [ptr, ptr, size, *tail]
        fn.restype = result
    return lib


def simplify(indices, positions, normals, ratio, max_error, *, locked=None, uv=None, curvature=None,
             lock_border=True):
    """Lock borders by default. Joined relief may supply its own attachment locks."""
    xyz = np.ascontiguousarray(positions, dtype='<f4')
    normal = np.ascontiguousarray(normals, dtype='<f4')
    src = np.ascontiguousarray(indices, dtype='<u4').reshape(-1)
    if (xyz.shape != (len(xyz), 3) or normal.shape != xyz.shape or not src.size
            or src.size % 3 or src.max() >= len(xyz) or not 0 < ratio <= 1
            or not 0 <= max_error <= 1 or not np.isfinite(xyz).all() or not np.isfinite(normal).all()):
        raise ValueError('Invalid positions, normals, indices or simplification limits')
    dst = np.empty_like(src)
    locks = None
    if locked is not None:
        locks = np.zeros(len(xyz), dtype=np.uint8)
        locks[locked] = 1
    weights = np.full(3, 0.1, dtype='<f4')
    if uv is not None:
        if uv.shape != (len(xyz), 2) or not np.isfinite(uv).all():
            raise ValueError('Invalid UV coordinates')
        normal = np.ascontiguousarray(np.column_stack((normal, uv)), dtype='<f4')
        weights = np.array([0.1, 0.1, 0.1, 1, 1], dtype='<f4')
    if curvature is not None:
        if uv is None or curvature.shape != (len(xyz),) or not np.isfinite(curvature).all():
            raise ValueError('Expected one curvature per textured vertex')
        normal = np.ascontiguousarray(np.column_stack((normal, curvature)), dtype='<f4')
        # With baked normals, prioritize the atlas and ridge transitions.
        weights = np.array([0.035, 0.035, 0.035, 2, 2, 0.006], dtype='<f4')
    error = ct.c_float()
    ptr, size = ct.c_void_p, ct.c_size_t
    fn = _library().meshopt_simplifyWithAttributes
    fn.argtypes = [ptr, ptr, size, ptr, size, size, ptr, size, ptr, size, ptr,
                   size, ct.c_float, ct.c_uint, ct.POINTER(ct.c_float)]
    fn.restype = size
    target = max(1, round(src.size / 3 * ratio)) * 3
    count = fn(dst.ctypes.data, src.ctypes.data, src.size, xyz.ctypes.data, len(xyz), 12,
               normal.ctypes.data, normal.strides[0], weights.ctypes.data, weights.size,
               locks.ctypes.data if locks is not None else None, target,
               max_error, int(lock_border), ct.byref(error))  # meshopt_SimplifyLockBorder
    if not 0 < count <= src.size or count % 3 or dst[:count].max() >= len(xyz):
        raise ValueError('Invalid simplification output')
    return dst[:count], error.value


def reorder(indices, streams):
    """Reorder whole oriented triangles and apply a bijection to every stream."""
    lib = _library()
    positions = streams['POSITION']
    count = len(positions)
    order = np.empty_like(indices)
    lib.meshopt_optimizeVertexCache(order.ctypes.data, indices.ctypes.data, indices.size, count)
    # Only unquantized float3 positions are valid for meshopt's overdraw pass.
    if positions.dtype == np.float32 and positions.shape == (count, 3):
        xyz = np.ascontiguousarray(positions)
        lib.meshopt_optimizeOverdraw(order.ctypes.data, order.ctypes.data, order.size,
                                    xyz.ctypes.data, count, 12, 1.02)
    remap = np.empty(count, dtype='<u4')
    used = lib.meshopt_optimizeVertexFetchRemap(remap.ctypes.data, order.ctypes.data, order.size, count)
    # Keep any unreferenced seam vertices in the source, too.
    if used < count:
        remap[remap == 0xffffffff] = np.arange(used, count, dtype='<u4')
    inverse = np.empty_like(remap)
    inverse[remap] = np.arange(count, dtype='<u4')
    return remap[order], {key: values[inverse] for key, values in streams.items()}
