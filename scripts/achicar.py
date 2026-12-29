#!/usr/bin/env python3
"""Achica lo que se descarga: PNG de assets/emoji y assets/img a WebP, y los efectos grabados largos a AAC.

  python3 scripts/achicar.py

Reemplaza cada original por su versión liviana. Correrlo después de agregar imágenes o de scripts/sonidos_app.py; los
efectos nuevos que pasen a .m4a van también en `efectosM4a` (lib/imperio/minijuegos/sonido.dart).
Los efectos cortos se quedan en .wav: el AAC puede sumar unos milisegundos de silencio al inicio.
"""
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent / 'assets'
LARGO = 75_000  # bytes de .wav, cerca de 0,9 s


def webp(f):
    subprocess.run(['cwebp', '-quiet', '-q', '90', '-alpha_q', '100', '-m', '6', '-sharp_yuv', f, '-o', f.with_suffix('.webp')], check=True)
    f.unlink()


def aac(f):
    subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-i', f, '-c:a', 'aac', '-b:a', '96k', '-map_metadata', '-1', '-fflags', '+bitexact',
                    '-flags:a', '+bitexact', '-movflags', '+faststart', f.with_suffix('.m4a')], check=True)
    f.unlink()


def peso():
    return sum(f.stat().st_size for f in ASSETS.rglob('*') if f.is_file()) / 1e6


antes = peso()
with ThreadPoolExecutor(6) as e:
    list(e.map(webp, [*ASSETS.glob('emoji/*.png'), *ASSETS.glob('img/*.png')]))
    list(e.map(aac, [f for f in ASSETS.glob('sonidos/app_*.wav') if f.stat().st_size > LARGO]))
print(f'assets: {antes:.1f} MB -> {peso():.1f} MB')
