package com.ahimismito.rey_cagon

import java.nio.ShortBuffer
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/// Muestras por compás de todas las canciones (114 BPM a 44100 Hz), lo mismo que en scripts/sonidos_app.py.
const val COMPAS = 92842
const val HERCIOS = 44100

/// Compases del loop de cada canción (los mismos de scripts/sonidos_app.py).
val COMPASES = mapOf("base" to 80, "imperio" to 66, "secreto" to 77)

/// Por cada 4 compases de la primera canción, en qué compás de la segunda entrar: donde los acordes de lo que sigue se
/// parecen más (medido sobre las grabaciones; si cambia una canción, hay que volver a medir).
private val EMPALMES = mapOf(
    "base>imperio" to listOf(48, 42, 46, 26, 44, 48, 42, 46, 40, 44, 24, 42, 46, 40, 44, 48, 42, 46, 40, 44),
    "base>secreto" to listOf(4, 8, 28, 32, 28, 8, 8, 8, 32, 4, 4, 8, 8, 32, 28, 8, 8, 8, 32, 28),
    "imperio>base" to listOf(50, 50, 52, 56, 62, 66, 70, 34, 78, 58, 22, 26, 70, 34, 38, 48, 48),
    "imperio>secreto" to listOf(52, 52, 32, 52, 32, 28, 8, 8, 24, 28, 32, 28, 8, 8, 64, 8, 28),
    "secreto>base" to listOf(2, 2, 6, 2, 56, 32, 2, 2, 2, 6, 44, 48, 52, 6, 2, 6, 2, 2, 2, 56),
    "secreto>imperio" to listOf(38, 40, 42, 40, 42, 26, 40, 44, 40, 30, 42, 46, 8, 4, 26, 56, 56, 54, 8, 44),
)

/**
 * Mezcla las canciones de fondo en un solo chorro. Todas van al mismo tempo, así que la que entra arranca en el compás
 * que corresponde al de la que suena, exacto a la muestra, y se cruzan sin parar. Sin nada de Android, para probarlo suelto.
 */
class MezcladorMusica {
    private class Pista(val datos: ShortBuffer, val largo: Int) {
        var pos = 0
        var x = 0f // avance del fundido, 0 a 1: se oye el seno, para que dos que se cruzan sumen parejo
        var meta = 0f
        var paso = 0f
    }

    private val pistas = HashMap<String, Pista>()
    private var quiere: String? = null
    private var fuerza = 0f
    private var ms = 0

    /** Nada suena ni va a sonar por ahora. */
    val callada: Boolean
        @Synchronized get() = pistas.values.all { it.x == 0f && it.meta == 0f }

    @Synchronized
    fun cargar(nombre: String, datos: ShortBuffer) {
        pistas[nombre] = Pista(datos, COMPASES.getValue(nombre) * COMPAS)
        // Pudo pedirse antes de estar lista; mientras, sigue la que sonaba.
        if (quiere == nombre) ir(nombre, fuerza, ms)
    }

    /** Lleva la mezcla a [nombre] (null: silencio) con [f] de 0 a 1, en [milis]. */
    @Synchronized
    fun ir(nombre: String?, f: Float, milis: Int) {
        quiere = nombre
        fuerza = f
        ms = milis
        val nueva = pistas[nombre]
        if (nombre != null && nueva == null) return
        if (nueva != null && nueva.x == 0f) {
            pistas.entries.filter { it.value.x > 0f }.maxByOrNull { it.value.x }?.let { (de, vieja) ->
                nueva.pos = empalme(de, nombre!!, vieja.pos, nueva.largo)
            }
        }
        for (p in pistas.values) {
            p.meta = if (p === nueva) asin(f.coerceIn(0f, 1f)) * 2 / PI.toFloat() else 0f
            p.paso = max(1e-7f, abs(p.meta - p.x) / (milis * (HERCIOS / 1000f)))
        }
    }

    private fun empalme(a: String, b: String, pos: Int, largo: Int): Int {
        val bloque = pos / (4 * COMPAS)
        val entra = EMPALMES["$a>$b"]?.getOrNull(bloque) ?: 0
        return ((entra.toLong() * COMPAS + pos - bloque * 4L * COMPAS) % largo).toInt()
    }

    /** Llena [sale] con las siguientes muestras. */
    @Synchronized
    fun llenar(sale: ShortArray) {
        val suma = FloatArray(sale.size)
        for (p in pistas.values) {
            if (p.x == 0f && p.meta == 0f) continue
            var g = sin(p.x * PI.toFloat() / 2)
            for (i in sale.indices) {
                if (p.x != p.meta) {
                    p.x = if (p.x < p.meta) min(p.meta, p.x + p.paso) else max(p.meta, p.x - p.paso)
                    g = sin(p.x * PI.toFloat() / 2)
                }
                suma[i] += p.datos.get(p.pos) * g
                if (++p.pos == p.largo) p.pos = 0
            }
        }
        for (i in sale.indices) sale[i] = suma[i].roundToInt().coerceIn(-32768, 32767).toShort()
    }
}
