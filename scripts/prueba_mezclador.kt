// Prueba del mezclador de música, sin teléfono, y demo de los cambios de zona con las canciones de verdad.
// kotlinc MezcladorMusica.kt scripts/prueba_mezclador.kt -include-runtime -d x.jar && java -jar x.jar base.raw imperio.raw secreto.raw demo.raw
// (los .raw: ffmpeg -i app_musica_X.m4a -f s16le -ar 44100 -ac 1)
import com.ahimismito.rey_cagon.*
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.ShortBuffer
import kotlin.math.abs

fun main(args: Array<String>) {
    val zonas = COMPASES.keys.toList()
    // Un golpe al empezar cada compás: cruce lo que cruce, solo puede sonar justo en los compases.
    for (a in zonas) for (b in zonas) if (a != b) {
        for (lleno in listOf(false, true)) {
            val m = MezcladorMusica()
            for (z in zonas) m.cargar(z, ShortBuffer.wrap(ShortArray(COMPASES.getValue(z) * COMPAS) { if (lleno || it % COMPAS == 0) 10000 else 0 }))
            m.ir(a, 1f, 1)
            val sale = ShortArray(1024)
            var n = 0L
            var zona = a
            val fin = (COMPASES.getValue(a) + 90L) * COMPAS
            var cambio = 7L * COMPAS + 30011
            while (n < fin) {
                if (n >= cambio) {
                    zona = if (zona == a) b else a
                    m.ir(zona, 1f, 2100)
                    cambio += 13L * COMPAS + 41017
                }
                m.llenar(sale)
                for (v in sale) {
                    if (lleno) check(n < 100 || v >= 9990) { "$a>$b baja a $v en $n" }
                    else check((v.toInt() != 0) == (n % COMPAS == 0L) || n < 100) { "$a>$b fuera de tiempo en $n: $v" }
                    n++
                }
            }
            m.ir(null, 0f, 400)
            repeat(20) { m.llenar(sale) }
            check(m.callada && sale.all { it.toInt() == 0 }) { "no se calla" }
        }
    }
    println("bien: a tiempo y sin huecos")
    if (args.size < 4) return
    val m = MezcladorMusica()
    zonas.forEachIndexed { i, z -> m.cargar(z, ByteBuffer.wrap(File(args[i]).readBytes()).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()) }
    val sale = ShortArray(1024)
    File(args[3]).outputStream().buffered().use { o ->
        // Trono, Imperio, trono, lado secreto, trono, Imperio.
        for ((z, s) in listOf("base" to 9, "imperio" to 11, "base" to 11, "secreto" to 13, "base" to 11, "imperio" to 9)) {
            m.ir(z, 1f, 2100)
            repeat(s * HERCIOS / 1024) {
                m.llenar(sale)
                for (v in sale) { o.write(v.toInt() and 255); o.write(v.toInt() shr 8) }
            }
        }
    }
}
