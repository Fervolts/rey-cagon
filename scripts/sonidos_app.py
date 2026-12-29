#!/usr/bin/env python3
"""Prepara los efectos grabados de la app para assets/sonidos/app_*.wav.

  python3 scripts/sonidos_app.py CARPETA [CARPETA...]

Busca cada original por nombre (la primera carpeta que lo tenga gana), le quita el silencio de las puntas, lo pasa a
mono 16 bits y lo lleva al volumen de su grupo sin pasar de -1.5 dB de pico. Las músicas salen como loops .m4a.
Avisa de los que faltan. Después, correr scripts/achicar.py: pasa los largos a .m4a.
"""
import array, re, subprocess, sys, tempfile
from pathlib import Path

SALIDA = Path(__file__).resolve().parent.parent / 'assets/sonidos'
# nombre en la app: (original sin extensión, volumen LUFS)
MAPA = {
    **{f'cague_{i}': (f'Sfx_cague_0{i}', -20) for i in (1, 2, 3)},
    'doble': ('Doble_Poop', -17), 'triple': ('Triple_poop', -17), 'hexa': ('Hexa_Poop', -16),
    **{f'explosion_{i}': (f'Explosion_Nuclear_{i}', -19) for i in (1, 2, 3)},
    'secreto': ('Logro_Secreto_J4', -19), 'deshecho': ('Deshecho', -23),
    'tapada_1': ('Poceta_tapada_!', -20), 'tapada_2': ('Poceta_tapada_2', -20),
    **{f'pujo_{i}': (f'Pujo_{i}', -28) for i in range(1, 8)},
    **{f'mojon_{i}': (f'Mojon_Cayendo_{i}', -31) for i in range(1, 5)},
    **{f'compra_{i}': (f'Comprar_Edificio_{i}', -24) for i in (1, 2, 3)},
    'mejora_1': ('Mejora_1', -24), 'mejora_2': ('Mejora_2', -24),
    'no_alcanza_1': ('No_Alcanza_1', -27), 'no_alcanza_2': ('No_Alcanza_2', -27),
    'dorado_sale': ('Aparece_Mojon_dorado', -26), 'dorado_toca': ('Tocar_Monjon_Doradp', -23),
    **{f'atasco_{i}': (f'Atasco_{i}', -25) for i in (1, 2, 3)},
    'destapar_1': ('Destapar_1', -25), 'destapar_2': ('Destapar_2', -22),
    'cadena': ('Jalar_la_Cadena', -19),
    'guardar': ('Boton_Guardar', -25), 'cancelar': ('Boton_Cancelar', -25),
    'guardado': ('Guardado', -24), 'error': ('Error_conexion', -24),
}
# música en la app: (original, BPM medido, compases enteros del loop)
MUSICAS = {'base': ('RC', 109.98, 80), 'imperio': ('RC M2', 116.66, 66), 'secreto': ('RC M3', 118.67, 77)}
TEMPO, COMPAS, COLA = 114, round(44100 * 240 / 114), 8192  # muestras por compás: lo mismo en MezcladorMusica.kt
RECORTE = 'silenceremove=start_periods=1:start_threshold=-55dB'
LIMPIO = f'aformat=channel_layouts=mono,{RECORTE},areverse,{RECORTE},afade=t=in:d=0.02,areverse'


def ff(*a):
    return subprocess.run(['ffmpeg', '-hide_banner', '-nostdin', '-y', *map(str, a)], capture_output=True, text=True, check=True).stderr


def buscar(original):
    f = next((x for c in sys.argv[1:] for x in sorted(Path(c).iterdir()) if x.stem == original and x.suffix in ('.wav', '.ogg')), None)
    if f is None:
        faltan.append(original)
    return f


faltan = []
for nombre, (original, lufs) in MAPA.items():
    if (f := buscar(original)) is None:
        continue
    # Los cortos no llenan la ventana de 400 ms de LUFS: se miden con silencio pegado al final, igual para todos.
    r = ff('-i', f, '-af', f'{LIMPIO},apad=pad_dur=1,ebur128=peak=true', '-f', 'null', '-').split('Summary:')[1]
    i, pico = float(re.search(r'I:\s+(-?[\d.]+)', r)[1]), float(re.search(r'Peak:\s+(-?[\d.]+)', r)[1])
    db = min(lufs - i, -1.5 - pico)
    ff('-i', f, '-af', f'{LIMPIO},volume={db:.2f}dB', '-ar', 44100, '-c:a', 'pcm_s16le', '-map_metadata', -1, '-fflags', '+bitexact', '-flags:a', '+bitexact',
       SALIDA / f'app_{nombre}.wav')
    print(f'{nombre:14} {i:6.1f} LUFS  {db:+5.1f} dB -> {i + db:6.1f}')
# El toque de cualquier botón: solo el golpe de Guardar, más bajito y en 4 tonos para que no canse.
for n, tono in enumerate((.92, 1, 1.07, 1.15), 1):
    ff('-i', SALIDA / 'app_guardar.wav', '-af', f'asetrate={44100 * tono:.0f},aresample=44100,atrim=0:0.13,afade=t=out:st=0.06:d=0.07,volume=-6dB',
       '-c:a', 'pcm_s16le', '-map_metadata', -1, '-fflags', '+bitexact', '-flags:a', '+bitexact', SALIDA / f'app_toque_{n}.wav')
for nombre, (original, bpm, compases) in MUSICAS.items():
    if (f := buscar(original)) is None:
        continue
    # Compases exactos; lo que queda resonando después se mezcla con el principio para que la vuelta no se note.
    largo = compases * 240 / bpm
    corte = (f'aresample=44100,aformat=channel_layouts=mono,asplit[a][b];[a]atrim=0:{largo:.4f},asetpts=N/SR/TB[c];'
             f'[b]atrim={largo:.4f}:{largo + 2.5:.4f},asetpts=N/SR/TB[d];[c][d]amix=2:normalize=0:duration=first')
    i = float(re.search(r'I:\s+(-?[\d.]+)', ff('-i', f, '-filter_complex', f'{corte},ebur128', '-f', 'null', '-').split('Summary:')[1])[1])
    with tempfile.TemporaryDirectory() as tmp:
        # Todas al mismo tempo, sin cambiar el tono, para que el mezclador las cruce a tiempo. Se estira el loop repetido
        # tres veces y se toma la vuelta del medio, así las dos puntas vienen de música que sigue.
        ff('-i', f, '-filter_complex', f'{corte},volume={-20 - i:.2f}dB,alimiter=limit=0.84:level=false,asplit=3[x][y][z];[x][y][z]concat=n=3:v=0:a=1,atempo={TEMPO / bpm:.8f}',
           '-ar', 44100, '-f', 's16le', f'{tmp}/x.raw')
        x = array.array('h', Path(f'{tmp}/x.raw').read_bytes())
        n = compases * COMPAS
        v = x[n:2 * n]
        for k in range(FUNDE := 1764):
            v[k] = round((x[2 * n + k] * (FUNDE - k) + v[k] * k) / FUNDE)
        # Cola de más: el decodificador puede comerse el principio, y así el loop se corta igual desde cualquier punto de ella.
        Path(f'{tmp}/y.raw').write_bytes((v + v[:COLA]).tobytes())
        ff('-f', 's16le', '-ar', 44100, '-ac', 1, '-i', f'{tmp}/y.raw', '-c:a', 'aac', '-b:a', '80k',
           '-map_metadata', -1, '-fflags', '+bitexact', '-flags:a', '+bitexact', '-movflags', '+faststart', SALIDA / f'app_musica_{nombre}.m4a')
    print(f'musica {nombre:9} {n / 44100:.2f} s  {i:6.1f} LUFS -> -20')
print('FALTAN:', ', '.join(faltan) or 'ninguno')
