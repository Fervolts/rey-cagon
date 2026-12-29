package com.ahimismito.rey_cagon

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Process
import android.util.Log
import io.flutter.FlutterInjector
import java.io.BufferedOutputStream
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteOrder
import java.nio.ShortBuffer
import java.nio.channels.FileChannel
import kotlin.concurrent.thread

/// Música de fondo: decodifica las canciones una vez a la caché y las toca con MezcladorMusica en un hilo aparte, para que
/// una pantalla pesada no la corte. No pide el foco de audio: convive con lo que suene.
class Musica(private val contexto: Context) {
    private val mezcla = MezcladorMusica()
    private val turno = Object()
    @Volatile private var volumen = 0f

    init {
        thread(name = "musica-carga", priority = Thread.MIN_PRIORITY) {
            for (nombre in COMPASES.keys) {
                try {
                    val d = datos(nombre)
                    synchronized(turno) {
                        mezcla.cargar(nombre, d)
                        turno.notifyAll()
                    }
                } catch (e: Exception) {
                    Log.w("Musica", "no cargó $nombre", e)
                }
            }
        }
        thread(name = "musica") { tocar() }
    }

    fun ir(nombre: String?, fuerza: Float, ms: Int) = synchronized(turno) {
        mezcla.ir(nombre, fuerza, ms)
        turno.notifyAll()
    }

    fun volumen(v: Float) {
        volumen = v
    }

    private fun salida(): AudioTrack {
        val minimo = AudioTrack.getMinBufferSize(HERCIOS, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        return AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
            .setAudioFormat(AudioFormat.Builder().setSampleRate(HERCIOS).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
            // Unos 200 ms de colchón: aguanta tirones sin que el cambio de zona se sienta tarde.
            .setBufferSizeInBytes(maxOf(minimo, HERCIOS * 2 / 5)).build()
    }

    private fun tocar() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
        val trozo = ShortArray(1024)
        var t: AudioTrack? = null
        while (true) {
            synchronized(turno) { while (mezcla.callada) turno.wait() }
            try {
                val s = t ?: salida().also { t = it }
                s.play()
                while (!mezcla.callada) {
                    s.setVolume(volumen)
                    mezcla.llenar(trozo)
                    check(s.write(trozo, 0, trozo.size) >= 0) { "salida perdida" }
                }
                // Lo que queda en el colchón se oye; después no gasta nada.
                s.stop()
            } catch (e: Exception) {
                Log.w("Musica", "se rearma la salida", e)
                t?.release()
                t = null
                Thread.sleep(500)
            }
        }
    }

    /** La canción decodificada, mapeada desde la caché: no ocupa memoria de la app. */
    private fun datos(nombre: String): ShortBuffer {
        val clave = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("assets/sonidos/app_musica_$nombre.m4a")
        contexto.assets.openFd(clave).use { fd ->
            val archivo = File(contexto.cacheDir, "musica_${nombre}_${fd.length}.pcm")
            val bytes = COMPASES.getValue(nombre) * COMPAS * 2L
            if (archivo.length() < bytes) {
                contexto.cacheDir.listFiles { f -> f.name.startsWith("musica_${nombre}_") }?.forEach { it.delete() }
                val tmp = File(contexto.cacheDir, "musica_${nombre}_tmp")
                val ex = MediaExtractor()
                try {
                    ex.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
                    BufferedOutputStream(tmp.outputStream(), 1 shl 16).use { decodificar(ex, it) }
                } finally {
                    ex.release()
                }
                check(tmp.length() >= bytes) { "quedó corta: ${tmp.length()} de $bytes" }
                check(tmp.renameTo(archivo))
            }
            RandomAccessFile(archivo, "r").use {
                return it.channel.map(FileChannel.MapMode.READ_ONLY, 0, bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            }
        }
    }

    private fun decodificar(ex: MediaExtractor, sale: BufferedOutputStream) {
        val formato = ex.getTrackFormat(0)
        ex.selectTrack(0)
        val codec = MediaCodec.createDecoderByType(formato.getString(MediaFormat.KEY_MIME)!!)
        try {
            codec.configure(formato, null, null, 0)
            codec.start()
            val info = MediaCodec.BufferInfo()
            var canales = 1
            var todo = false
            while (true) {
                if (!todo) {
                    val i = codec.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val n = ex.readSampleData(codec.getInputBuffer(i)!!, 0)
                        todo = n < 0
                        codec.queueInputBuffer(i, 0, maxOf(n, 0), maxOf(ex.sampleTime, 0), if (todo) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                        ex.advance()
                    }
                }
                val o = codec.dequeueOutputBuffer(info, 10_000)
                if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) canales = codec.outputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                if (o < 0) continue
                val b = codec.getOutputBuffer(o)!!
                val trozo = ByteArray(info.size)
                b.position(info.offset)
                b.get(trozo)
                // Algunos teléfonos entregan el mono repetido en dos canales: se guarda uno.
                if (canales == 1) sale.write(trozo) else for (k in trozo.indices step canales * 2) sale.write(trozo, k, 2)
                codec.releaseOutputBuffer(o, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
            }
        } finally {
            codec.release()
        }
    }
}
