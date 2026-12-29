import 'dart:async';
import 'dart:math' show max, min, pi, sin;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../animaciones.dart';
import '../emoji.dart';
import '../idioma.dart';
import '../main.dart' show textoError;
import '../tema.dart';
import 'alquilados.dart';
import 'bano.dart';
import 'barra.dart';
import 'bienvenida.dart';
import 'cadena.dart';
import 'cantidades.dart';
import 'cartera.dart';
import 'casas.dart';
import 'cofre.dart';
import 'control.dart';
import 'dedo.dart';
import 'fichas.dart';
import 'fila.dart';
import 'formato.dart';
import 'guia_alquiler.dart';
import 'hallaca.dart';
import 'hoja_racha.dart';
import 'logros.dart' show presumirLogroImperio;
import 'mana.dart';
import 'moneda_app.dart';
import 'motor.dart';
import 'abdicar.dart';
import 'pausa_alquiler.dart';
import 'mudanza.dart';
import 'personalizar.dart';
import 'tarjeta_bano.dart' show presumirBano;
import 'poceta.dart';
import 'que_hago.dart';
import 'hoja_cadena.dart';
import 'hoja_que_hago.dart';
import 'racha_imperio.dart' show diasRacha;
import 'regalos.dart' show ChipRegalos, PedidoRegalos, abrirHojaRegalos, hayRegalos;
import 'ranking_amigos.dart';
import 'sala.dart';
import 'tienda_ciruelas.dart';
import 'tienda_estilo.dart';
import 'version_minima.dart';
import '../musica_app.dart';
import '../sonidos_app.dart';

String _mj(double v) => formatoMj(v, ingles: enIngles);

/// "1:05" o "1:02:05".
String _cuenta(Duration d) {
  final s = d.inSeconds.clamp(0, 1 << 31);
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, ss = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// "2 h 15 min" o "45 min".
String _duracionLarga(double segundos) {
  final min = (segundos / 60).floor();
  final h = min ~/ 60, m = min % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Aviso cuando el flag `imperio_activo` está apagado.
Widget _mantenimiento(BuildContext context) {
  final p = paleta(context);
  return Container(
    margin: const EdgeInsets.all(24),
    padding: const EdgeInsets.all(20),
    decoration: _caja(context, borde: p.bordeFuerte),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Emoji('🚧', tamano: 48),
        const SizedBox(height: 12),
        Text(tr('El Imperio está en mantenimiento', 'The Empire is under maintenance'),
            textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.texto)),
      ],
    ),
  );
}

BoxDecoration _caja(BuildContext context, {Color? borde, Color? fondo}) {
  final p = paleta(context);
  return BoxDecoration(color: fondo ?? p.tarjeta, border: Border.all(color: borde ?? p.borde), borderRadius: BorderRadius.circular(radio));
}

/// Pestaña IMPERIO: el clicker. [activo] = la pestaña se ve (el bucle solo corre así).
class PantallaImperio extends StatefulWidget {
  const PantallaImperio({super.key, required this.activo, this.control});

  final bool activo;

  /// Para pruebas: un control ya armado en vez del que carga de la nube.
  @visibleForTesting
  final ControlImperio? control;

  @override
  State<PantallaImperio> createState() => _PantallaImperioState();
}

class _PantallaImperioState extends State<PantallaImperio> with TickerProviderStateMixin {
  late final ControlImperio _c = widget.control ?? ControlImperio();
  late final AnimationController _pulso = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _dialogoAbierto = false;

  // Cuántos edificios compra cada toque (x1, x10, x100, x1000) y qué botones ya salieron alguna vez.
  int _cantidad = 1;
  var _cantidadesVistas = <int>{};
  bool _vistasCargadas = false;
  static const _claveVistas = 'imperio_cantidades_vistas';

  // Ciruelas que vuelan de la poceta al chip: (id, desde, hasta) en coordenadas de la escena.
  final _llaveEscena = GlobalKey();
  final _llavePoceta = GlobalKey();
  final _llaveCiruelas = GlobalKey();
  // Saldo de la cabecera: adonde vuela la ciruela si la hoja del saldo (con el chip 🫐) está cerrada.
  final _llaveSaldo = GlobalKey();
  final _vuelos = <(int, Offset, Offset)>[];
  int _nVuelo = 0;

  // Cajón de edificios: entra desde la izquierda sobre el baño. 0 = cerrado, 1 = abierto.
  late final AnimationController _cajon = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addStatusListener((_) {
      if (mounted) setState(() {});
    });
  double _anchoCajon = 1; // ancho de la zona, para que el arrastre siga al dedo

  // Desplegables de mejoras abiertos: id del edificio o 'poceta'.
  final _abiertos = <String>{};
  // Con cuántos de ese edificio sale la siguiente mejora (null = no depende de eso). Clave: 'edificio/mejora'.
  final _umbrales = <String, int?>{};

  // (emoji, texto, id del logro para PRESUMIR o null)
  final _cola = <(String, String, String?)>[];
  (String, String, String?)? _aviso;
  (String, String, String?)? _juntos; // el aviso "+N logros" (junta los logros cuando son más de 3)
  int _nJuntos = 0;
  Timer? _timerAviso;
  Object? _doradoSonado; // el mojón dorado que ya sonó al salir (por identidad)
  final Set<Atasco> _atascosAvisados = Set.identity(); // los Atascos que ya se avisaron (por identidad)
  (String, String, String?)? _avisoAtascos; // el aviso "¡N atascos!" lleva un botón que abre los objetos
  int _nAviso = 0; // clave del Dismissible: cada aviso nuevo es otro widget
  // Empujones de la guía de los alquileres (uno a la vez, cada uno una vez) y la ficha resaltada en la tira.
  final _guia = EmpujonesAlquiler();
  Empujon? _empujon;
  Timer? _timerEmpujon;
  String? _resaltado;
  Timer? _timerResaltado;
  // Dedo de la primera vez (dedo.dart): uno a la vez. Si su objetivo no se encontró, se espera unas vueltas para reintentar.
  Dedo? _dedo;
  int _dedoEspera = 0;

  @override
  void initState() {
    super.initState();
    precargarImperio();
    _c.addListener(_alCambiar);
    _c.ciruelaCae.addListener(_alCaerCiruela);
    _c.visible = widget.activo;
    _c.iniciar();
    _cargarVistas();
  }

  @override
  void didUpdateWidget(PantallaImperio vieja) {
    super.didUpdateWidget(vieja);
    if (vieja.activo != widget.activo) {
      _c.visible = widget.activo;
      if (widget.activo) WidgetsBinding.instance.addPostFrameCallback((_) => _alCambiar());
    }
  }

  @override
  void dispose() {
    _timerAviso?.cancel();
    _timerEmpujon?.cancel();
    _timerResaltado?.cancel();
    _c.removeListener(_alCambiar);
    _c.ciruelaCae.removeListener(_alCaerCiruela);
    _c.dispose();
    _pulso.dispose();
    _cajon.dispose();
    super.dispose();
  }

  void _alCambiar() {
    if (!mounted) return;
    if (widget.activo) {
      MusicaApp.fiebre(_c.imperio.enFiebre(_c.ahora));
      // Más de 3 logros en cola se juntan en un solo aviso "+N logros" (si no, la cola tarda medio minuto).
      final enCola = _cola.where((a) => a.$3 != null).length + (_cola.contains(_juntos) ? _nJuntos : 0);
      if (_c.logrosNuevos.length + enCola > 3) {
        _nJuntos = _c.logrosNuevos.length + enCola;
        _c.logrosNuevos.clear();
        _cola.removeWhere((a) => a.$3 != null || a == _juntos);
        _juntos = ('🏆', tr('+$_nJuntos logros', '+$_nJuntos achievements'), null);
        _avisar(_juntos!.$1, _juntos!.$2);
      }
      while (_c.logrosNuevos.isNotEmpty) {
        final l = _c.logrosNuevos.removeAt(0);
        _avisar('🏆', tr('Logro: ${nombreLogro(l)}', 'Achievement: ${nombreLogro(l)}'), logro: l.id);
      }
      // Súper Plomero: 1 h de producción al primer tick del día.
      // Atasco nuevo (o el que quedó guardado): aviso arriba y vibración, para que no pase sin verse.
      // Con 2 o más abiertos (y sin Robot, que los destapa en el tick) avisa cuántos hay y lleva a los objetos.
      final atascos = _c.imperio.atascos;
      final nuevos = atascos.where((a) => !_atascosAvisados.contains(a)).toList();
      if (nuevos.isNotEmpty) {
        if (atascos.length >= 2 && !_c.imperio.robotActivo(_c.ahora)) {
          final n = atascos.length;
          _avisoAtascos = ('🪠', tr('¡$n atascos! El Robot destapa solo', '$n clogs! The Plunger bot unclogs them by itself'), null);
          _avisar(_avisoAtascos!.$1, _avisoAtascos!.$2);
        } else {
          final e = edificioPorId(nuevos.last.edificio);
          final nombre = e == null ? '' : nombreEdificio(e.id, _c.imperio.partida.mudanzas);
          _avisar('🪠', tr('¡Se tapó $nombre! No produce hasta que lo destapes', '$nombre is clogged! It won\'t produce until you unclog it'));
        }
        if (movimiento(context) != Movimiento.nada) HapticFeedback.mediumImpact();
        sonar('atasco', variantes: 3);
      }
      _atascosAvisados
        ..clear()
        ..addAll(atascos);
      final dorado = _c.imperio.partida.dorado;
      if (dorado != null && !identical(dorado, _doradoSonado)) sonar('dorado_sale');
      _doradoSonado = dorado;
      final regalo = _c.imperio.tomarRegaloPlomero();
      if (regalo > 0) {
        final mj = formatoMj(regalo, ingles: enIngles);
        _avisar('🦸', tr('El Súper Plomero te trajo +$mj', 'The Super Plumber brought you +$mj'));
      }
      if (_c.empujonPendiente) {
        _c.empujonPendiente = false;
        _avisar('🎁', tr('Empujón: producción x2 por 30 min', 'Boost: x2 production for 30 min'));
      }
      if (_c.cadenaSincronizadaPendiente) {
        _c.cadenaSincronizadaPendiente = false;
        _avisar('⛓️', tr('Tu cadena se puso al día con la nube', 'Your chain caught up with the cloud'));
      }
      _revisarMudanza();
      _revisarAbdicar();
      _revisarDedo();
      _revisarEmpujon();
      _mostrarDialogos();
    }
    setState(() {});
  }

  /// La primera vez que el botón MUDANZA aparece: aviso de una línea y queda marcado (el botón brilla hasta abrir la hoja).
  void _revisarMudanza() {
    if (_c.cargando || !mudanzaDescubierta(_c) || _c.imperio.partida.guiaVista.contains(claveMudanzaVista)) return;
    // Antes del aviso: marcarGuia avisa a los oyentes y vuelve a entrar aquí.
    _c.marcarGuia(claveMudanzaVista);
    _avisar('🏠', tr('Ya se ve la próxima casa: 🏠 MUDANZA', 'The next house is in sight: 🏠 MOVING'));
  }

  /// La primera vez que el botón ABDICAR aparece: queda marcado y avisa (el botón brilla hasta abrir la hoja).
  void _revisarAbdicar() {
    if (_c.cargando || !abdicarDescubierta(_c) || _c.imperio.partida.guiaVista.contains(claveAbdicarVista)) return;
    // Antes del aviso: marcarGuia avisa a los oyentes y vuelve a entrar aquí.
    _c.marcarGuia(claveAbdicarVista);
    _avisar('👑', tr('Ni el Palacio te alcanza: 👑 ABDICAR', 'Not even the Palace is enough: 👑 ABDICATE'));
  }

  /// ¿Se puede poner (o dejar) un dedo? Nunca encima de un diálogo, una hoja, un aviso, un empujón ni el cajón moviéndose.
  bool get _dedoPuede =>
      widget.activo &&
      !_c.cargando &&
      !_dialogoAbierto &&
      !_c.bienvenidaPendiente &&
      _c.offlinePendiente == null &&
      _c.descargaPendiente == null &&
      !_c.rachaPendiente &&
      (ModalRoute.isCurrentOf(context) ?? true) &&
      _aviso == null &&
      _empujon == null &&
      !_cajon.isAnimating;

  /// El dedo que toque ahora (dedo.dart), si su objetivo está en la pantalla.
  void _revisarDedo() {
    if (_dedo != null) {
      // Se abrió algo encima: se quita sin marcarse más (ya salió y quedó marcado al verse).
      if (!_dedoPuede) _dedo = null;
      return;
    }
    if (!_dedoPuede || (_cajon.value != 0 && _cajon.value != 1)) return;
    final d = siguienteDedo(_c.imperio, _c.ahora,
        cajonAbierto: _cajon.value == 1,
        abiertos: _abiertos,
        jalarVisible: botonJalar(_c.imperio, _c.cadena).visible,
        mudanza: mudanzaDescubierta(_c) && mudanzaResaltada(_c),
        abdicar: abdicarDescubierta(_c) && abdicarResaltada(_c),
        cantidad: _cantidad);
    if (d == null || (_dedoEspera > 0 && --_dedoEspera > 0)) return;
    final raiz = _llaveEscena.currentContext;
    if (raiz == null || cajaDe(raiz, d.objetivo) == null) {
      _dedoEspera = 5;
      return;
    }
    _dedo = d;
  }

  void _verDedo(Dedo d) {
    _c.marcarGuia(claveDedo(d.paso));
    _c.anotar('imperio_dedo', {'paso': d.paso, 'accion': 'ver'});
  }

  void _quitarDedo(Dedo d, {required bool tocado}) {
    if (tocado) _c.anotar('imperio_dedo', {'paso': d.paso, 'accion': 'toque'});
    if (!tocado) _dedoEspera = 5;
    if (mounted && _dedo == d) setState(() => _dedo = null);
  }

  void _queHago(BuildContext context) => abrirQueHago(context, _c,
      cadenaLista: () => botonJalar(_c.imperio, _c.cadena).encendido,
      alIr: (s) => switch (s.ir) {
            DestinoQueHago.edificios => _abrirCajon(true),
            DestinoQueHago.tienda => _abrirObjetos(context),
            DestinoQueHago.jalar => _abrirCadena(context),
            DestinoQueHago.mudanza => abrirMudanza(context, _c, _avisar),
            DestinoQueHago.abdicar => abrirAbdicar(context, _c, _avisar),
            DestinoQueHago.cerrar => null,
          });

  /// Un empujón de la guía de los alquileres si toca: nunca encima de un aviso, de otro empujón ni con una hoja abierta.
  void _revisarEmpujon() {
    if (_empujon != null || _dedo != null || _aviso != null || _c.cargando || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    final e = _guia.siguiente(_c.imperio, _c.ahora);
    if (e == null) return;
    _timerEmpujon?.cancel();
    _timerEmpujon = Timer(duracionEmpujonGuia, _cerrarEmpujon);
    if (!e.tienda) {
      _timerResaltado?.cancel();
      _timerResaltado = Timer(duracionResaltado, () => mounted ? setState(() => _resaltado = null) : null);
    }
    // Primero el estado (marcarGuia avisa a los oyentes y vuelve a entrar aquí: así no salen dos).
    setState(() {
      _empujon = e;
      if (!e.tienda) _resaltado = e.id;
    });
    _c.marcarGuia(e.clave);
    _c.anotarGuia(e.id, 'empujon');
  }

  void _cerrarEmpujon() {
    _timerEmpujon?.cancel();
    if (mounted && _empujon != null) setState(() => _empujon = null);
  }

  // ---------- Ciruelas 🫐 ----------

  void _alCaerCiruela() {
    if (!mounted) return;
    _avisar('🫐', tr('¡Cayó una Ciruela! Gástala en la tienda 🫐', 'A Plum dropped! Spend it in the shop 🫐'));
    if (movimiento(context) == Movimiento.nada) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final escena = _llaveEscena.currentContext?.findRenderObject() as RenderBox?;
      final poceta = _llavePoceta.currentContext?.findRenderObject() as RenderBox?;
      final chip = (_llaveCiruelas.currentContext ?? _llaveSaldo.currentContext)?.findRenderObject() as RenderBox?;
      if (!mounted || escena == null || poceta == null || chip == null || !escena.hasSize) return;
      Offset centro(RenderBox b) => escena.globalToLocal(b.localToGlobal(b.size.center(Offset.zero)));
      setState(() => _vuelos.add((_nVuelo++, centro(poceta), centro(chip))));
    });
  }

  Widget _ciruelaVolando((int, Offset, Offset) v) => Positioned.fill(
        key: ValueKey('vuelo_${v.$1}'),
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeInOutCubic,
            onEnd: () => setState(() => _vuelos.remove(v)),
            builder: (context, t, _) {
              // Sube en arco y se achica al llegar al chip.
              final pos = Offset.lerp(v.$2, v.$3, t)! + Offset(0, -70 * sin(pi * t));
              return Stack(children: [
                Positioned(
                  left: pos.dx - 18,
                  top: pos.dy - 18,
                  child: Transform.scale(scale: 1.5 - 0.9 * t, child: const Emoji('🫐', tamano: 36)),
                ),
              ]);
            },
          ),
        ),
      );

  // ---------- Cantidad de compra ----------

  Future<void> _cargarVistas() async {
    try {
      final guardadas = (await SharedPreferences.getInstance()).getStringList(_claveVistas) ?? const [];
      if (!mounted) return;
      setState(() => _cantidadesVistas = {..._cantidadesVistas, ...guardadas.map(int.tryParse).whereType<int>()});
    } catch (_) {
      // Sin preferencias: los botones salen igual cuando toque.
    }
    _vistasCargadas = true;
  }

  Set<int> _cantidadesVisibles() {
    final v = cantidadesDe(_c.imperio, _c.ahora, vistas: _cantidadesVistas);
    if (!_cantidadesVistas.containsAll(v)) {
      _cantidadesVistas = {..._cantidadesVistas, ...v};
      if (_vistasCargadas) {
        final lista = [for (final n in _cantidadesVistas) '$n'];
        SharedPreferences.getInstance().then((p) => p.setStringList(_claveVistas, lista)).ignore();
      }
    }
    return v;
  }

  // ---------- Avisos de arriba ----------

  void _avisar(String emoji, String texto, {String? logro}) {
    _cola.add((emoji, texto, logro));
    if (_aviso == null) _siguienteAviso();
  }

  void _siguienteAviso() {
    _timerAviso?.cancel();
    if (!mounted) return;
    setState(() {
      _aviso = _cola.isEmpty ? null : _cola.removeAt(0);
      _nAviso++;
    });
    if (_aviso != null) _timerAviso = Timer(Duration(milliseconds: _aviso!.$3 == null ? 2400 : 4500), _siguienteAviso);
  }

  // ---------- Diálogos al cargar (en orden, una vez cada uno) ----------

  Future<void> _mostrarDialogos() async {
    if (_dialogoAbierto || _c.cargando || !widget.activo) return;
    _dialogoAbierto = true;
    try {
      if (_c.bienvenidaPendiente) {
        _c.bienvenidaPendiente = false;
        final b = _c.imperio.bienvenida();
        await mostrarBienvenidaVeterano(context, cagadas: b.cagadas, multiplicador: b.multiplicador, fichas: b.fichas, fundador: _c.fundador);
      }
      final off = _c.offlinePendiente;
      if (off != null && mounted) {
        _c.offlinePendiente = null;
        await _dialogo('🌙', tr('MIENTRAS NO ESTABAS', 'WHILE YOU WERE AWAY'), [
          '+${_mj(off.ganado)} ${monedaActual().abreviatura}',
          tr('Fuera ${_duracionLarga(off.segundosAusente)}. Contó ${_duracionLarga(off.segundosContados)}.',
              'Away ${_duracionLarga(off.segundosAusente)}. Counted ${_duracionLarga(off.segundosContados)}.'),
          if (off.conBonus)
            off.fuerzaBonus < 1
                ? tr('x1,25 por tu cagada tipo 6 (cansado: mitad).', 'x1.25 from your type 6 poop (tired: half).')
                : tr('x1,5 por tu cagada tipo 6.', 'x1.5 from your type 6 poop.'),
          if (off.tanqueLleno) tr('Se llenó el tanque, compra uno más grande.', 'The tank filled up, buy a bigger one.'),
          if (off.regalo > 0) tr('Incluye +${_mj(off.regalo)} de regalo por volver.', 'Includes a +${_mj(off.regalo)} welcome back gift.'),
          if (off.atascoEdificio != null) _lineaAtascoOffline(off),
          if (off.atascos.length > 1)
            tr('Fueron ${off.atascos.length} atascos en total (${off.atascosTapados} siguen tapados).',
                '${off.atascos.length} clogs in total (${off.atascosTapados} still clogged).'),
          ...lineasCorridos(off.corridos),
        ]);
      }
      if (_c.alquileresCortadosPendientes.isNotEmpty && mounted) {
        final aviso = avisoAlquilerCortado(List.of(_c.alquileresCortadosPendientes));
        _c.alquileresCortadosPendientes.clear();
        await _dialogo('⏹️', aviso.titulo, aviso.lineas);
      }
      final d = _c.descargaPendiente;
      if (d != null && mounted) {
        _c.descargaPendiente = null;
        final b = d.tipoBuff == null ? null : buffsTipo[d.tipoBuff];
        await _dialogo('💥', tr('¡DESCARGA!', 'DISCHARGE!'), [
          tr('+${_mj(d.ganado)} y Fiebre de Trono ${duracionFiebre.inSeconds} s', '+${_mj(d.ganado)} and Throne Fever ${duracionFiebre.inSeconds} s'),
          if (d.cantidad > 1) tr('${d.cantidad} cagadas nuevas.', '${d.cantidad} new poops.'),
          if (b != null)
            d.fuerza <= 0
                ? tr('${b.nombreEs}: cansado, sin efecto. Cambia de tipo.', '${b.nombreEn}: tired, no effect. Switch types.')
                : '${tr(b.nombreEs, b.nombreEn)}: ${tr(b.efectoEs, b.efectoEn)}${d.fuerza < 1 ? tr(' (cansado: mitad)', ' (tired: half)') : ''}',
        ]);
      }
      if (_c.rachaPendiente && mounted) {
        _c.rachaPendiente = false;
        await mostrarHojaRacha(context, _c, _avisar);
      }
    } finally {
      _dialogoAbierto = false;
    }
    if (mounted && (_c.offlinePendiente != null || _c.descargaPendiente != null || _c.bienvenidaPendiente || _c.rachaPendiente || _c.alquileresCortadosPendientes.isNotEmpty)) _mostrarDialogos();
  }

  /// Línea del Atasco offline en "Mientras no estabas": qué se atascó, a qué hora y cuánto se dejó de ganar.
  String _lineaAtascoOffline(ResultadoOffline off) {
    final e = edificioPorId(off.atascoEdificio!);
    final nombre = e == null ? '' : nombreEdificio(e.id, _c.imperio.partida.mudanzas);
    final h = DateTime.fromMillisecondsSinceEpoch(off.atascoEn);
    final hora = '${h.hour.toString().padLeft(2, '0')}:${h.minute.toString().padLeft(2, '0')}';
    if (off.atascoCubierto) return tr('🤖 A las $hora se atascó tu $nombre y se destapó solo.', '🤖 Your $nombre clogged at $hora and unclogged itself.');
    return tr('🪠 Tu $nombre se atascó a las $hora: dejaste de ganar ~${_mj(off.mjPerdidos)}. Un Robot destapador lo destapa solo; el Destapacaños, al instante.',
        '🪠 Your $nombre clogged at $hora: you missed ~${_mj(off.mjPerdidos)}. A Plunger bot unclogs it by itself; Drain cleaner, instantly.');
  }

  Future<void> _dialogo(String emoji, String titulo, List<String> lineas) => showDialog<void>(
        context: context,
        builder: (context) {
          final p = paleta(context);
          return Dialog(
            insetPadding: const EdgeInsets.all(20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio), side: BorderSide(color: p.bordeFuerte)),
            backgroundColor: p.tarjeta,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Emoji(emoji, tamano: 64),
                  const SizedBox(height: 12),
                  Text(titulo, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, letterSpacing: 0.6, color: p.texto)),
                  const SizedBox(height: 12),
                  for (final (i, l) in lineas.indexed)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: TextoConEmojis(l, textAlign: TextAlign.center, style: i == 0 ? numeros(context, tamano: 22, weight: FontWeight.w900) : TextStyle(fontSize: 15, height: 1.4, color: p.texto)),
                    ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(tr('¡A PUJAR!', 'LET\'S PUSH!'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 0.8)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  // ---------- Acciones ----------

  ToquePoceta _pujar() {
    final r = _c.pujar();
    if (!r.contado) return (texto: '', epico: false, contado: false); // pasó del tope de pujos por segundo
    _guia.pujo(_c.ahora);
    final texto = r.epico ? tr('¡ÉPICO! +${_mj(r.ganado)}', 'EPIC! +${_mj(r.ganado)}') : '+${_mj(r.ganado)}';
    return (texto: texto, epico: r.epico, contado: true);
  }

  void _tocarDorado() {
    final r = _c.tocarDorado();
    if (r == null) return;
    sonar('dorado_toca');
    final doble = r.doble ? tr(' (doble)', ' (double)') : '';
    final texto = switch (r.efecto) {
      EfectoDorado.fiebre => tr('Fiebre dorada x${multiplicadorFiebre.toInt()} por ${r.duracion.inSeconds} s', 'Golden fever x${multiplicadorFiebre.toInt()} for ${r.duracion.inSeconds} s'),
      EfectoDorado.lluvia => tr('Lluvia de mojones +${_mj(r.cantidad)}', 'Poop rain +${_mj(r.cantidad)}'),
      EfectoDorado.pujoLoco => tr('Pujo loco por ${r.duracion.inSeconds} s', 'Crazy push for ${r.duracion.inSeconds} s'),
      EfectoDorado.constructor => tr('Constructor: cagadores -50% por ${r.duracion.inSeconds} s', 'Builder: poopers -50% for ${r.duracion.inSeconds} s'),
    };
    final hallaca = _c.imperio.enTemporada(temporadaNavidad, _c.ahora);
    _avisar('🟡', hallaca ? tr('Hallaca dorada: $texto$doble', 'Golden hallaca: $texto$doble') : '$texto$doble');
  }

  void _tocarAtasco() {
    final r = _c.tocarAtasco();
    if (r == null) return;
    HapticFeedback.selectionClick();
    sonar(r.destapado ? 'destapar_2' : 'destapar_1');
    if (!r.destapado) return;
    HapticFeedback.heavyImpact();
    _avisar('🪠', r.perfecto ? tr('¡Destape perfecto! +${_mj(r.premio)}', 'Perfect unclog! +${_mj(r.premio)}') : tr('¡Destapado!', 'Unclogged!'));
  }

  // ---------- Pantalla ----------

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    if (_c.cargando) return Scaffold(backgroundColor: p.fondo, body: const Center(child: CircularProgressIndicator()));
    if (_c.apagado) return Scaffold(backgroundColor: p.fondo, body: Center(child: _mantenimiento(context)));
    if (_c.versionVieja) return Scaffold(backgroundColor: p.fondo, body: const Center(child: TarjetaVersionMinima()));
    final ahora = _c.ahora;
    final dorado = _c.imperio.dorado(ahora);
    final mov = movimiento(context);
    if (dorado != null && mov != Movimiento.nada) {
      if (!_pulso.isAnimating) _pulso.repeat(reverse: true);
    } else if (_pulso.isAnimating) {
      _pulso.stop();
    }
    final abierto = _cajon.value > 0 || _cajon.isAnimating;
    return PopScope(
      // Atrás cierra el cajón antes de salir (solo si la pestaña se ve).
      canPop: !(abierto && widget.activo),
      onPopInvokedWithResult: (hecho, _) {
        if (!hecho) _abrirCajon(false);
      },
      child: Scaffold(
      backgroundColor: p.fondo,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, caja) => Stack(
            key: _llaveEscena,
            children: [
              Column(
                children: [
                  _cabecera(context, ahora),
                  if (_c.sinConexion) _sinConexion(context),
                  if (_c.imperio.enTemporada(temporadaDiaRetrete, ahora)) _avisoTemporada(context, ahora),
                  Expanded(child: _zona(context, ahora)),
                  _botonesAbajo(context, ahora),
                ],
              ),
              if (dorado != null)
                Positioned(
                  left: dorado.x * (caja.maxWidth - 72),
                  top: dorado.y * (caja.maxHeight - 72),
                  child: GestureDetector(
                    key: const Key('mojon_dorado'),
                    onTap: _tocarDorado,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.9, end: 1.1).animate(CurvedAnimation(parent: _pulso, curve: Curves.easeInOut)),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: Center(
                          // En Navidad el mojón dorado sale como hallaca dorada (mismo efecto, otro aspecto).
                          child: _c.imperio.enTemporada(temporadaNavidad, ahora)
                              ? const HallacaDorada(tamano: 60)
                              : const Emoji('🟡', tamano: 60),
                        ),
                      ),
                    ),
                  ),
                ),
              for (final v in _vuelos) _ciruelaVolando(v),
              if (_aviso != null) Positioned(top: 8, left: 16, right: 16, child: _banner(context, _aviso!)),
              if (_aviso == null && _empujon != null)
                Positioned(
                  top: 8,
                  left: 16,
                  right: 16,
                  child: TarjetaEmpujon(
                    _empujon!,
                    alCerrar: _cerrarEmpujon,
                    alVer: _empujon!.tienda
                        ? () {
                            _cerrarEmpujon();
                            _abrirObjetos(context);
                          }
                        : null,
                  ),
                ),
              if (_dedo case final d?)
                DedoImperio(
                  key: ValueKey(d.paso),
                  dedo: d,
                  escena: _llaveEscena,
                  alVer: () => _verDedo(d),
                  alTocar: () => _quitarDedo(d, tocado: true),
                  alPerder: () => _quitarDedo(d, tocado: false),
                ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  // ---------- Cajón de edificios ----------

  void _abrirCajon(bool abrir) {
    if (movimiento(context) == Movimiento.nada) {
      _cajon.value = abrir ? 1 : 0;
    } else if (abrir) {
      _cajon.forward();
    } else {
      _cajon.reverse();
    }
  }

  void _arrastrarCajon(DragUpdateDetails d) => _cajon.value += (d.primaryDelta ?? 0) / _anchoCajon;

  // Se suelta: con impulso va hacia donde iba; si no, abre si pasó la mitad.
  void _soltarCajon(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    _abrirCajon(v.abs() > 300 ? v > 0 : _cajon.value > .5);
  }

  /// Cuántas cosas del cajón se pueden comprar ya (lo mismo que resaltan las filas y las ▼).
  int _comprables(int ahora) {
    final im = _c.imperio;
    var n = _alcanzan(im.mejorasPoceta());
    for (final e in edificios) {
      if (!im.edificioVisible(e.id) || !im.edificioAbierto(e.id) || im.atascado(e.id)) continue;
      if (im.precioEdificioVarios(e.id, _cantidad, ahora) <= im.saldo) n++;
      if (!im.edificioMisterioso(e.id)) n += _alcanzan(im.mejorasDeEdificio(e.id));
    }
    return n;
  }

  // El baño a todo el alto y el cajón encima. El cajón se abre con EDIFICIOS en la barra de abajo o arrastrando desde el borde.
  Widget _zona(BuildContext context, int ahora) {
    return LayoutBuilder(builder: (context, zona) {
      _anchoCajon = max(zona.maxWidth, 1);
      return Stack(
        children: [
          Positioned.fill(child: KeyedSubtree(key: const Key('dedo_poceta'), child: KeyedSubtree(key: _llavePoceta, child: _poceta(ahora)))),
          // Atasco: la tarjeta para destaparlo también sale en el baño, no solo en el cajón de edificios.
          if (_c.imperio.atasco case final a?) Positioned(
              key: const Key('tarjeta_atasco'), left: 32, right: 12, bottom: 12, child: _tarjetaAtasco(context, a)),
          // Franja del borde: solo los arrastres que empiezan aquí abren el cajón (el resto es pujar).
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 24,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: _arrastrarCajon,
              onHorizontalDragEnd: _soltarCajon,
            ),
          ),
          AnimatedBuilder(
            animation: _cajon,
            builder: (context, hijo) => Positioned.fill(
              child: Offstage(
                offstage: _cajon.value == 0,
                child: FractionalTranslation(translation: Offset(_cajon.value - 1, 0), child: hijo),
              ),
            ),
            // Cerrado no se construye: el panel con su lista costaba en cada tick.
            child: _cajon.value > 0 || _cajon.isAnimating ? _panelCajon(context, ahora) : const SizedBox.shrink(),
          ),
        ],
      );
    });
  }

  Widget _panelCajon(BuildContext context, int ahora) {
    final p = paleta(context);
    return GestureDetector(
      // Opaco: con el cajón abierto no se puja por detrás. Arrastrar a la izquierda lo cierra.
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: _arrastrarCajon,
      onHorizontalDragEnd: _soltarCajon,
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.fondo, border: Border(right: BorderSide(color: p.primario))),
        child: Column(
          children: [
            _pestanas(context, alCerrar: () => _abrirCajon(false)),
            _barraEfectos(context, ahora),
            Expanded(child: _listaEdificios(context, ahora)),
          ],
        ),
      ),
    );
  }

  Widget _banner(BuildContext context, (String, String, String?) a) {
    final p = paleta(context);
    // Se quita tocándolo o deslizándolo hacia cualquier lado.
    return Dismissible(
      key: ValueKey(_nAviso),
      onDismissed: (_) => _siguienteAviso(),
      child: GestureDetector(
        onTap: _siguienteAviso,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: _caja(context, borde: p.primario),
          child: Row(
            children: [
              Emoji(a.$1, tamano: 22),
              const SizedBox(width: 10),
              Expanded(child: TextoConEmojis(a.$2, style: TextStyle(fontWeight: FontWeight.w800, color: p.texto))),
              if (a.$3 == null && a == _avisoAtascos)
                TextButton(
                  onPressed: () {
                    _siguienteAviso();
                    _abrirObjetos(context);
                  },
                  child: Text(tr('VER', 'SEE')),
                ),
              if (a.$3 != null)
                TextButton(
                  onPressed: () {
                    _siguienteAviso();
                    presumirLogroImperio(context, a.$3!, guardar: _c.guardarTodo);
                  },
                  child: Text(tr('PRESUMIR', 'SHOW OFF')),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sinConexion(BuildContext context) {
    final p = paleta(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: _caja(context, fondo: p.suave),
      child: Text(tr('Sin conexión: se guarda en el teléfono', 'Offline: saving on this phone'),
          style: TextStyle(fontSize: 12, color: p.textoSuave)),
    );
  }

  /// Franja mientras dura el Día Mundial del Retrete (temporada del servidor): toda la producción va por su x.
  Widget _avisoTemporada(BuildContext context, int ahora) {
    final p = paleta(context);
    final x = _c.imperio.multiplicadorTemporadaAhora(ahora);
    final n = x == x.roundToDouble() ? x.toInt().toString() : x.toStringAsFixed(1);
    return Container(
      key: const Key('aviso_temporada'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: _caja(context, borde: acento, fondo: p.suave),
      child: Row(
        children: [
          const Emoji('🚽', tamano: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(tr('Día Mundial del Retrete: todo x$n', 'World Toilet Day: everything x$n'),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.texto)),
          ),
        ],
      ),
    );
  }

  Widget _cabecera(BuildContext context, int ahora) {
    final p = paleta(context);
    final im = _c.imperio;
    final racha = _c.racha;
    // Algo por abrir en la hoja del saldo: el Cofre o Rollos de regalo.
    final punto = _c.cofre != null || hayRegalos(_c);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: PedidoRegalos(
                  control: _c,
                  avisar: _avisar,
                  child: GestureDetector(
                    key: const Key('boton_saldo'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _abrirHojaSaldo(context),
                    child: Row(
                      children: [
                        Flexible(
                          child: Column(
                            key: _llaveSaldo,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Alto fijo: el saldo se encoge al no caber y, si el alto siguiera a la escala, la pantalla entera
                              // saltaría cada vez que cambian los dígitos.
                              SizedBox(
                                height: 40,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  // La flecha va pegada al monto: se encoge con él y se lee como parte del saldo.
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      montoMj(_mj(im.saldo), numeros(context, tamano: 32, weight: FontWeight.w900)),
                                      const SizedBox(width: 8),
                                      _flechaSaldo(context, punto),
                                    ],
                                  ),
                                ),
                              ),
                              // MJ/s y MJ por toque en una sola línea: si no caben, se encogen (nunca se parten).
                              SizedBox(
                                height: 18,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                      tr('${_mj(im.mps(ahora))} por seg  ·  ${_mj(im.valorPujo(ahora))} por toque',
                                          '${_mj(im.mps(ahora))} per sec  ·  ${_mj(im.valorPujo(ahora))} per tap'),
                                      maxLines: 1,
                                      softWrap: false,
                                      style: numeros(context, tamano: 13, color: p.textoSuave)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Alineados con la línea del saldo (40 de alto, botones de 34).
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
              if (racha != null) ...[
                GestureDetector(
                  key: const Key('chip_racha'),
                  onTap: () => mostrarHojaRacha(context, _c, _avisar),
                  child: SizedBox(width: 64, child: _chip(context, '🔥', '${racha.dia}/$diasRacha', borde: racha.reclamado ? null : acento)),
                ),
                const SizedBox(width: 6),
              ],
              BotonQueHago(alTocar: () => _queHago(context)),
              const SizedBox(width: 6),
              Tooltip(
                message: tr('Más', 'More'),
                child: InkWell(
                  key: const Key('boton_mas'),
                  onTap: () => _abrirHojaMas(context),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: _caja(context),
                    child: Icon(Icons.more_horiz, size: 18, color: p.texto),
                  ),
                ),
              ),
                  ],
                ),
              ),
            ],
          ),
          if (im.manaAbierto) ...[
            const SizedBox(height: 6),
            BarraMana(control: _c, avisar: (e, t) => _avisar(e, t), ahora: ahora),
          ],
        ],
      ),
    );
  }

  /// Hoja cuadrada de la cabecera: título y filas. Se reconstruye con el control (las cifras siguen vivas).
  Future<void> _hojaCabecera(BuildContext context, {required Key llave, required String titulo, required List<Widget> Function(BuildContext hoja) filas}) {
    final p = paleta(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.fondo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
      builder: (hoja) => ListenableBuilder(
        listenable: _c,
        builder: (hoja, _) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(hoja).height * 0.85),
            child: SingleChildScrollView(
              key: llave,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(titulo, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: p.texto)),
                  const SizedBox(height: 12),
                  for (final f in filas(hoja)) ...[f, const SizedBox(height: 8)],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Una fila de la hoja del saldo: el chip a la izquierda y qué es a la derecha.
  Widget _filaSaldo(BuildContext hoja, {Key? llave, required Widget chip, required String texto, VoidCallback? alTocar}) {
    final fila = Row(
      children: [
        SizedBox(width: 104, child: chip),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: TextStyle(fontSize: 13, color: paleta(hoja).textoSuave))),
      ],
    );
    if (alTocar == null) return KeyedSubtree(key: llave, child: fila);
    return GestureDetector(key: llave, behavior: HitTestBehavior.opaque, onTap: alTocar, child: fila);
  }

  /// Tocar el saldo: Fichas, Ciruelas, el multiplicador 💩, el Cofre, los regalos y los Rollos de Oro.
  Future<void> _abrirHojaSaldo(BuildContext context) => _hojaCabecera(context,
      llave: const Key('hoja_saldo'),
      titulo: monedaActual().nombre,
      filas: (hoja) {
        final im = _c.imperio;
        final rollos = im.partida.rollos;
        final mult = _mj(im.multiplicadorCagadas);
        void cerrarY(void Function() accion) {
          Navigator.pop(hoja);
          accion();
        }

        return [
          _filaSaldo(hoja,
              llave: const Key('chip_fichas'),
              chip: _chip(hoja, '🎟️', '${im.fichas}'),
              texto: tr('Fichas: x2 por 1 h o sin espera. Salen en la racha y en el Cofre.', 'Tokens: x2 for 1 h or no wait. They come from the streak and the Chest.'),
              alTocar: () => cerrarY(() => abrirHojaFichas(context, _c, _avisar))),
          // La llave es el destino de la ciruela que vuela (con la hoja cerrada vuela al saldo).
          _filaSaldo(hoja,
              llave: const Key('chip_ciruelas'),
              chip: KeyedSubtree(key: _llaveCiruelas, child: _chip(hoja, '🫐', '${im.ciruelas}', borde: acento)),
              texto: tr('Ciruelas: se gastan en la tienda.', 'Plums: spend them in the shop.'),
              alTocar: () => cerrarY(() => _abrirObjetos(context))),
          _filaSaldo(hoja,
              llave: const Key('chip_cagadas'),
              chip: _chip(hoja, '💩', 'x$mult'),
              texto: tr('x$mult por tus ${im.cagadas} cagadas reales.', 'x$mult from your ${im.cagadas} real poops.')),
          if (_c.cofre != null)
            _filaSaldo(hoja,
                chip: ChipCofre(control: _c, avisar: _avisar),
                texto: tr('Cofre del Trono: toca para ver qué pide y qué trae.', 'Throne Chest: tap to see what it asks and what it brings.'),
                alTocar: () => abrirHojaCofre(hoja, _c, _avisar)),
          if (hayRegalos(_c))
            _filaSaldo(hoja,
                chip: ChipRegalos(control: _c, avisar: _avisar),
                texto: tr('Regalos de amigos por abrir.', 'Gifts from friends to open.'),
                alTocar: () => abrirHojaRegalos(hoja, _c, _avisar)),
          if (rollos > 0)
            _filaSaldo(hoja,
                llave: const Key('chip_rollos'),
                chip: _chip(hoja, '🧻', '${_mj(rollos.toDouble())} · ${_pctRollos(im)}'),
                texto: tr('Rollos de Oro: todo produce ${_pctRollos(im)} hasta la mudanza.', 'Golden Rolls: everything makes ${_pctRollos(im)} until you move.')),
        ];
      });

  /// ⋯: estilo, ranking, foto del baño y cartera. Cada fila cierra la hoja y sigue desde la pantalla.
  Future<void> _abrirHojaMas(BuildContext context) => _hojaCabecera(context,
      llave: const Key('hoja_mas'),
      titulo: tr('Más', 'More'),
      filas: (hoja) {
        Widget fila(String llave, IconData icono, String texto, void Function() accion) => InkWell(
              key: Key(llave),
              onTap: () {
                Navigator.pop(hoja);
                accion();
              },
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: _caja(hoja),
                child: Row(children: [
                  Icon(icono, size: 18, color: paleta(hoja).texto),
                  const SizedBox(width: 12),
                  Expanded(child: Text(texto, style: TextStyle(fontWeight: FontWeight.w800, color: paleta(hoja).texto))),
                ]),
              ),
            );
        return [
          // Tienda de estilo: temas, efectos de CAGUÉ y movimientos del avatar.
          fila('boton_estilo', Icons.palette_outlined, tr('Tienda de estilo', 'Style shop'), () => abrirTiendaEstilo(context, _c)),
          // Ranking del Imperio: vive en la pestaña RANKING, este botón lleva ahí.
          fila('boton_ranking_imperio', Icons.emoji_events_outlined, tr('Ranking del Imperio', 'Empire leaderboard'), verRankingImperio),
          // Mandar la foto del baño (como lo tengas personalizado) al chat.
          fila('boton_foto_bano', Icons.photo_camera_outlined, tr('Compartir mi baño', 'Share my bathroom'), () => presumirBano(context, _c)),
          // Presumir la cartera: en el chat o como imagen para historias.
          fila('boton_cartera', Icons.ios_share, tr('Presumir cartera', 'Show off your wallet'), () => compartirCartera(context, _c)),
        ];
      });

  String _pctRollos(Imperio im) => porcentajeRollos(im.partida.rollos, im.ajustes.rolloPct);

  /// Flecha de la hoja del saldo en su cajita; el punto amarillo (algo por abrir) va dentro de la esquina, sin salirse.
  Widget _flechaSaldo(BuildContext context, bool punto) {
    final p = paleta(context);
    return Container(
      width: 26,
      height: 26,
      decoration: _caja(context),
      child: Stack(
        children: [
          Center(child: Icon(Icons.expand_more, size: 20, color: p.textoSuave)),
          if (punto)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                key: const Key('punto_saldo'),
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: acento, borderRadius: BorderRadius.circular(radio)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String emoji, String texto, {Color? borde}) => Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: _caja(context, borde: borde),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [Emoji(emoji, tamano: 16), const SizedBox(width: 5), Text(texto, style: numeros(context, tamano: 13, weight: FontWeight.w800))],
          ),
        ),
      );

  Widget _poceta(int ahora) {
    final im = _c.imperio;
    final efectos = im.efectosActivos(ahora);
    const conDibujo = {'fiebre_dorada', 'fiebre_trono', 'pujo_loco'};
    // Lo alquilado no va en la fila de efectos: lo dibuja la poceta (y su tira "trabajando ahora"). El bono del plomero
    // tampoco mientras el plomero está, que ya lleva su "x3".
    final plomero = im.alquiladoActivo('plomero_horas', ahora);
    final plomeroBono = efectos.any((e) => e.id == 'plomero_bono');
    final otros = <String>[];
    for (final e in efectos) {
      if (conDibujo.contains(e.id) || otros.contains(e.emoji)) continue;
      if (objetoPorId(e.id)?.tipo == TipoObjeto.alquilable || (plomero && e.id == 'plomero_bono')) continue;
      otros.add(e.emoji);
    }
    final jalar = botonJalar(im, _c.cadena);
    return Poceta(
      alTocar: _pujar,
      // Tocar una cosa del baño (bidet, cucaracha, camión...) también puja; además cuenta para los logros escondidos.
      alTocarObjeto: _c.tocarObjeto,
      mps: im.mps(ahora),
      fiebre: im.enFiebre(ahora),
      pujoLoco: efectos.any((e) => e.id == 'pujo_loco'),
      efectos: otros,
      // Lo que se ve en el baño sale de lo comprado: adornos, mejoras de la poceta y de cada edificio.
      // Personalizar (Templo) oculta cosas, elige ambiente y cuántos dedos se ven: solo visual.
      bano: EstadoBano.desde(comprada: im.mejoraComprada, cantidad: im.cantidad, esteticas: im.esteticas, vista: im.partida.vista, alquiler: (
        // Lo alquilado activo también se ve: los primos pujando, la cuadrilla, el plomero, el robot y el guardia.
        primos: im.alquiladoActivo('primo', ahora) ? im.primosActivos() : 0,
        cuadrilla: im.alquiladoActivo('cuadrilla', ahora),
        plomero: plomero,
        robot: im.alquiladoActivo('robot_turbo', ahora) ? 2 : (im.alquiladoActivo('robot', ahora) ? 1 : 0),
        guardia: im.alquiladoActivo('guardia', ahora),
      )),
      // Cada primo puja de verdad pujosPrimo veces por segundo; la poceta lo enseña en menos toques que lo juntan.
      pujoPrimo: im.valorPujo(ahora) * pujosPrimo,
      destapes: im.partida.destapes,
      comprasCuadrilla: im.comprasCuadrilla,
      ultimaCuadrilla: edificioPorId(im.ultimaCuadrilla ?? '')?.emoji,
      plomeroBono: plomeroBono,
      alquileres: fichasAlquiler(im, ahora),
      alTocarAlquiler: (f) => alquileresSoloAbierta.contains(f.id)
          ? unawaited(abrirPausaAlquiler(context, _c, f.id, (e, t) => _avisar(e, t)))
          : _avisar(f.emoji, avisoAlquiler(f)),
      alquilerResaltado: _resaltado,
      dedos: min(im.cantidad('dedo'), (im.partida.vista['dedos'] as int?) ?? im.cantidad('dedo')),
      activo: widget.activo,
      // Cuánto más rápido va que lo normal (fiebre, pujo loco...): acelera la escena.
      apuro: im.mps(ahora) / max(im.mpsSinEfectos(), 1e-9),
      alPersonalizar: im.cantidad('templo') >= 1
          ? () => abrirPersonalizar(context, _c).then((_) => mounted ? setState(() {}) : null)
          : null,
      jalar: im.cadenaDesbloqueada ? jalar.encendido : null,
      alJalar: () => _abrirCadena(context),
      // El cartelito solo la primera vez que la cadena queda lista.
      cartelJalar: jalar.encendido && im.partida.jaladas == 0,
      // El baño ocupa todo el alto de la zona: más pared y piso, la poceta igual.
      llenar: true,
    );
  }

  // Botón JALAR y palanca de la poceta abren la hoja de la Cadena (decisión, JALAR y Plomería).
  void _abrirCadena(BuildContext context) => abrirHojaCadena(context, _c, _avisar);

  Widget _barraEfectos(BuildContext context, int ahora) {
    final efectos = _c.imperio.efectosActivos(ahora);
    if (efectos.isEmpty) return const SizedBox(height: 8);
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          for (final e in efectos)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () => _avisar(e.emoji, '${tr(e.nombreEs, e.nombreEn)}: ${tr(e.efectoEs, e.efectoEn)}'),
                child: _chip(context, e.emoji, e.restante == null ? tr(e.nombreEs, e.nombreEn) : _cuenta(e.restante!),
                    borde: paleta(context).primario),
              ),
            ),
        ],
      ),
    );
  }

  Widget _opcion(BuildContext context, String texto, bool elegida, VoidCallback alTocar) {
    final p = paleta(context);
    return GestureDetector(
      onTap: alTocar,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: _caja(context, borde: elegida ? p.primario : p.borde, fondo: elegida ? p.primario : p.tarjeta),
        child: Text(texto, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 0.8, color: elegida ? p.sobrePrimario : p.texto)),
      ),
    );
  }

  Widget _pestanas(BuildContext context, {VoidCallback? alCerrar}) {
    final p = paleta(context);
    final visibles = _cantidadesVisibles();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
      child: Row(
        children: [
          Rotulo(tr('CAGADORES', 'POOPERS')),
          const Spacer(),
          for (final n in cantidadesCompra)
            if (visibles.contains(n)) ...[
              if (n != cantidadesCompra.first) const SizedBox(width: 4),
              _opcion(context, 'x$n', _cantidad == n, () => setState(() => _cantidad = n)),
            ],
          if (alCerrar != null) ...[
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: tr('Cerrar cagadores', 'Close poopers'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: alCerrar,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: _caja(context),
                  child: Icon(Icons.close, size: 18, color: p.texto),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _listaEdificios(BuildContext context, int ahora) {
    final im = _c.imperio;
    final lista = [for (final e in edificios) if (im.edificioVisible(e.id)) e];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      itemCount: lista.length + 1,
      itemBuilder: (context, i) => i == 0 ? _filaPoceta(context) : _filaEdificio(context, lista[i - 1], ahora),
    );
  }

  /// El edificio atascado con el desatascador: cada toque salta un poco y llena la barra; a los [toquesAtasco] se destapa.
  Widget _tarjetaAtasco(BuildContext context, Atasco atasco) {
    final p = paleta(context);
    final e = edificioPorId(atasco.edificio);
    final nombre = e == null ? '' : nombreEdificio(e.id, _c.imperio.partida.mudanzas);
    final quieto = movimiento(context) == Movimiento.nada;
    return GestureDetector(
      key: const Key('tarjeta_atasco'),
      behavior: HitTestBehavior.opaque,
      onTap: _tocarAtasco,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: _caja(context, borde: p.primario),
        child: Row(
          children: [
            if (e != null) ...[Emoji(e.emoji, tamano: 28), const SizedBox(width: 6)],
            TweenAnimationBuilder<double>(
              key: ValueKey(atasco.toques),
              tween: Tween(begin: quieto ? 0 : 1, end: 0),
              duration: const Duration(milliseconds: 220),
              builder: (context, v, hijo) => Transform.translate(offset: Offset(0, 8 * v), child: hijo),
              child: const Emoji('🪠', tamano: 32),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('¡SE TAPÓ $nombre!', '$nombre CLOGGED!').toUpperCase(), style: TextStyle(fontWeight: FontWeight.w900, color: p.texto)),
                  Text(tr('Toca ${toquesAtasco - atasco.toques} veces para destapar', 'Tap ${toquesAtasco - atasco.toques} times to unclog'),
                      style: TextStyle(fontSize: 12, color: p.texto)),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: atasco.toques / toquesAtasco, minHeight: 6, color: p.primario, backgroundColor: p.suave),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filaEdificio(BuildContext context, Edificio e, int ahora) {
    final im = _c.imperio;
    final atasco = im.atasco;
    if (!im.edificioAbierto(e.id)) {
      final faltan = im.faltanCandado(e.candado);
      if (im.candadoPagable(e.candado)) {
        final precio = im.precioCandado(e.candado);
        final alcanza = precio <= im.saldo;
        return GestureDetector(
          onTap: alcanza ? () => _c.pagarCandado(e.candado) : null,
          child: _fila(context,
              emoji: '🔒',
              titulo: _faltanCagadas(faltan),
              detalle: tr('Toca para abrirlo con MJ', 'Tap to unlock it with MJ'),
              derecha: _mj(precio),
              resaltada: alcanza,
              apagada: !alcanza),
        );
      }
      return _fila(context, emoji: '🔒', titulo: faltan > 0 ? _faltanCagadas(faltan) : _cagaVeces(e.candado), apagada: true);
    }
    if (atasco != null && atasco.edificio == e.id) {
      return Padding(padding: const EdgeInsets.only(bottom: 6), child: _tarjetaAtasco(context, atasco));
    }
    // Los demás atascados salen parados: se destapan cuando les toque ser el primero (o con el Robot).
    if (im.atascado(e.id)) {
      return _fila(context,
          emoji: '🪠',
          titulo: nombreEdificio(e.id, im.partida.mudanzas),
          detalle: tr('Atascado: no produce hasta que lo destapes', 'Clogged: no output until you unclog it'),
          contador: im.cantidad(e.id),
          apagada: true);
    }
    final n = _cantidad;
    final precio = im.precioEdificioVarios(e.id, n, ahora);
    final alcanza = precio <= im.saldo;
    final misterio = im.edificioMisterioso(e.id);
    // El Dedo no produce por segundo: suma a cada pujo. Los millonarios con mejoras de pujo muestran las dos cosas.
    final pujo = im.pujoEdificio(e.id, ahora);
    final porSegundo = '${_mj(im.mpsEdificio(e.id, ahora))} /s';
    final porToque = tr('+${_mj(pujo)} por toque', '+${_mj(pujo)} per tap');
    final detalle = e.pujoBase > 0 ? porToque : (pujo > 0 ? '$porSegundo · $porToque' : porSegundo);
    final abierto = _abiertos.contains(e.id);
    final ofertas = misterio ? const <Mejora>[] : im.mejorasDeEdificio(e.id);
    final siguiente = misterio ? null : im.siguienteMejora(e.id);
    final fila = GestureDetector(
      key: Key('fila_${e.id}'),
      onTap: () => alcanza && _c.comprarEdificio(e.id, n) ? sonar('compra', variantes: 3) : sonar('no_alcanza', variantes: 2),
      child: _fila(
        context,
        emoji: misterio ? '❓' : e.emoji,
        titulo: misterio ? '???' : nombreEdificio(e.id, im.partida.mudanzas),
        detalle: detalle,
        derecha: _mj(precio),
        contador: im.cantidad(e.id),
        resaltada: alcanza,
        extra: misterio || (ofertas.isEmpty && siguiente == null) ? null : _flecha(context, e.id, ofertas),
      ),
    );
    if (!abierto || misterio) return fila;
    return Column(children: [fila, _desplegable(context, ofertas, siguiente: siguiente, edificio: e)]);
  }

  // ---------- Desplegables de mejoras ----------

  /// Cuántas de estas mejoras alcanzan con el saldo de ahora.
  int _alcanzan(List<Mejora> ms) => ms.where((m) => _c.imperio.precioMejora(m) <= _c.imperio.saldo).length;

  void _alternar(String clave) {
    setState(() {
      if (!_abiertos.remove(clave)) {
        _abiertos.add(clave);
        _c.anotar('mejoras_abre', {'edificio': clave});
      }
    });
  }

  /// La ▼ de la derecha de una fila. Con borde de acento y número si hay mejoras que alcanzan.
  Widget _flecha(BuildContext context, String clave, List<Mejora> ofertas) {
    final p = paleta(context);
    final listas = _alcanzan(ofertas);
    return GestureDetector(
      key: Key('flecha_$clave'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _alternar(clave),
      child: Container(
        width: 40,
        height: 40,
        margin: const EdgeInsets.only(left: 8),
        decoration: _caja(context, borde: listas > 0 ? p.primario : p.borde, fondo: listas > 0 ? p.primario : null),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedRotation(
              turns: _abiertos.contains(clave) ? .5 : 0,
              duration: movimiento(context) == Movimiento.nada ? Duration.zero : const Duration(milliseconds: 150),
              child: Icon(Icons.keyboard_arrow_down, size: 20, color: listas > 0 ? p.sobrePrimario : p.texto),
            ),
            if (listas > 0) Text('$listas', style: numeros(context, tamano: 10, weight: FontWeight.w900, color: p.sobrePrimario)),
          ],
        ),
      ),
    );
  }

  /// Primera fila de la lista: las mejoras del baño (adornos, tanque, válvula, imán, brillo, incienso...).
  Widget _filaPoceta(BuildContext context) {
    final im = _c.imperio;
    final ofertas = im.mejorasPoceta();
    final listas = _alcanzan(ofertas);
    final fila = GestureDetector(
      onTap: () => _alternar('poceta'),
      child: _fila(
        context,
        emoji: '🚽',
        titulo: tr('TU BAÑO', 'YOUR BATHROOM'),
        detalle: ofertas.isEmpty
            ? tr('Sin mejoras por ahora', 'No upgrades for now')
            : tr('${ofertas.length} ${ofertas.length == 1 ? 'mejora' : 'mejoras'}', '${ofertas.length} ${ofertas.length == 1 ? 'upgrade' : 'upgrades'}'),
        resaltada: listas > 0,
        extra: _flecha(context, 'poceta', ofertas),
      ),
    );
    if (!_abiertos.contains('poceta')) return fila;
    return Column(children: [fila, _desplegable(context, ofertas)]);
  }

  Widget _desplegable(BuildContext context, List<Mejora> ofertas, {Mejora? siguiente, Edificio? edificio}) {
    final p = paleta(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 0, 0, 6),
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      decoration: _caja(context, fondo: p.suave),
      child: Column(
        children: [
          if (ofertas.isEmpty && siguiente == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(tr('Nada por ahora. Sigue pujando.', 'Nothing yet. Keep pushing.'), style: TextStyle(fontSize: 12, color: p.textoSuave)),
            ),
          for (final m in ofertas) _filaMejora(context, m),
          if (siguiente != null && edificio != null) _filaSiguiente(context, siguiente, edificio),
        ],
      ),
    );
  }

  Widget _filaMejora(BuildContext context, Mejora m) {
    final p = paleta(context);
    final im = _c.imperio;
    final precio = im.precioMejora(m);
    final alcanza = precio <= im.saldo;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Emoji(m.emoji, tamano: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(m.nombreEs, m.nombreEn), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: p.texto)),
                Text(tr(m.efectoEs, m.efectoEn), style: TextStyle(fontSize: 11, color: p.textoSuave)),
                montoMj(_mj(precio), numeros(context, tamano: 12, weight: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: Key('comprar_mejora_${m.id}'),
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: alcanza
                ? () async {
                    // La cadena borra la corrida al jalar: antes de comprarla se explica.
                    if (m.id == 'cadena_trono' && (!await confirmarComprarCadena(context, _c) || !mounted)) return;
                    if (_c.comprarMejora(m.id)) sonar('mejora', variantes: 2);
                  }
                : null,
            child: Text(tr('COMPRAR', 'BUY')),
          ),
        ],
      ),
    );
  }

  /// La que viene después, con candado y cuándo sale.
  Widget _filaSiguiente(BuildContext context, Mejora m, Edificio e) {
    final p = paleta(context);
    final im = _c.imperio;
    final hoy = im.cantidad(e.id);
    final n = _umbrales.putIfAbsent('${e.id}/${m.id}/$hoy', () => _umbral(m, e.id));
    final (nEs, nEn) = nombresEdificio(e.id, im.partida.mudanzas);
    final cuando = n == null
        ? tr('Sigue jugando para que salga', 'Keep playing to unlock it')
        : tr('Sale con $n $nEs (tienes $hoy)', 'Unlocks at $n $nEn (you have $hoy)');
    return Opacity(
      opacity: .6,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            const Emoji('🔒', tamano: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(m.nombreEs, m.nombreEn), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: p.texto)),
                  Text(cuando, style: TextStyle(fontSize: 11, color: p.textoSuave)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Con cuántos de ese edificio se cumple la condición de la mejora, probando sobre una copia de la partida.
  /// null si no depende de la cantidad (o ya se cumple y falta otra cosa).
  int? _umbral(Mejora m, String id) {
    final copia = Partida.desdeJson(_c.imperio.partida.toJson());
    bool sale(int n) {
      copia.edificios[id] = n;
      return m.condicion(copia);
    }

    var bajo = copia.edificios[id] ?? 0, alto = 1000;
    if (sale(bajo) || !sale(alto)) return null;
    while (alto - bajo > 1) {
      final medio = (bajo + alto) ~/ 2;
      if (sale(medio)) {
        alto = medio;
      } else {
        bajo = medio;
      }
    }
    return alto;
  }

  Widget _fila(BuildContext context,
      {required String emoji,
      required String titulo,
      String? detalle,
      String? derecha,
      int? contador,
      Widget? extra,
      bool resaltada = false,
      bool apagada = false}) =>
      FilaImperio(
        emoji: emoji,
        titulo: titulo,
        detalle: detalle,
        derecha: derecha,
        contador: contador,
        extra: extra,
        resaltada: resaltada,
        apagada: apagada,
      );

  Widget _botonesAbajo(BuildContext context, int ahora) {
    final jalar = botonJalar(_c.imperio, _c.cadena);
    final moneda = monedaActual().abreviatura;
    final atascos = _c.imperio.atascos.length;
    final atasco = atascos > 0;
    final n = _comprables(ahora);
    return BarraImperio(
      // Abre o cierra el cajón.
      alEdificios: () => _abrirCajon(_cajon.value < 0.5),
      // Con atasco, el desatascador avisa que hay que entrar a destapar.
      atasco: atasco,
      avisoEdificios: atasco ? (atascos >= 2 ? tr('x$atascos', 'x$atascos') : '!') : (n > 0 ? (n > 99 ? '99+' : '$n') : null),
      jalar: jalar,
      moneda: moneda,
      alObjetos: () => _abrirObjetos(context),
      alJalar: () => _abrirCadena(context),
      mudanza: mudanzaDescubierta(_c),
      mudanzaResaltada: mudanzaResaltada(_c),
      alMudanza: () => abrirMudanza(context, _c, _avisar),
      abdicar: abdicarDescubierta(_c),
      abdicarResaltada: abdicarResaltada(_c),
      alAbdicar: () => abrirAbdicar(context, _c, _avisar),
      alSala: () {
        _c.anotar('sala_abre');
        Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaSala(control: _c)));
      },
    );
  }

  void _abrirObjetos(BuildContext context) =>
      abrirTiendaCiruelas(context, _c, arriba: (_, avisar) => _HojaObjetos(control: _c, avisar: avisar));
}

/// Objetos que se están pagando con Ciruelas (evita el doble toque mientras responde el servidor).
final Set<String> _pagandoCiruelas = {};

/// Cuántos periodos va a alquilar cada alquilable (1, 2, 5 o 10; 0 = Indefinido). Vive mientras la app esté abierta.
final Map<String, int> _vecesElegidas = {};

/// Multiplicador corto para la UI: x1,6 en español, x1.6 en inglés (sin ",0" de sobra).
/// Lo que dura un alquiler en el selector, corto: "15 min", "1 h", "2,5 h", "1h15".
String _largoCorto(Duration d) {
  final m = d.inMinutes;
  if (m < 60) return '$m min';
  final h = m ~/ 60, r = m % 60;
  if (r == 0) return '$h h';
  if (r == 30) return tr('$h,5 h', '$h.5 h');
  return '${h}h${r.toString().padLeft(2, '0')}';
}

/// La línea bajo el selector: qué pasa con lo elegido ([veces] periodos, 0 = Indefinido).
String _explicaPeriodo(Objeto o, int veces) {
  final uno = _largoCorto(o.duracion!);
  if (veces == 0) {
    return tr('∞ Se renueva solo cada $uno y te cobra cada vez. Si un día no te alcanza, se apaga solo. Lo apagas cuando quieras.',
        '∞ Renews itself every $uno and charges you each time. If you ever can\'t afford it, it turns off. Turn it off any time.');
  }
  final total = _largoCorto(o.duracion! * veces);
  return tr('Pagas $total de una vez. Cada $uno seguido sale un poco más caro; si lo dejas descansar unas horas vuelve a su precio.',
      'You pay for $total at once. Each $uno in a row costs a bit more; let it rest a few hours and it goes back to its price.');
}

String _xCorto(double v) {
  var s = v >= 10 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return 'x${tr(s.replaceAll('.', ','), s)}';
}

/// Secciones OBJETOS y ALQUILER de la tienda: cada uno se paga con MJ o con Ciruelas (la Plomería vive en la hoja de la Cadena).
class _HojaObjetos extends StatelessWidget {
  const _HojaObjetos({required this.control, required this.avisar});
  final ControlImperio control;
  final void Function(String emoji, String texto) avisar;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final im = control.imperio;
    final ahora = control.ahora;
    final alquiler = [for (final o in objetos) if (o.tipo == TipoObjeto.alquilable) o];
    final a = im.ajustes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Rotulo(tr('Objetos', 'Items')),
        const SizedBox(height: 8),
        for (final o in objetos) if (o.tipo != TipoObjeto.alquilable) _fila(context, p, im, o, ahora),
        if (alquiler.isNotEmpty) ...[
          const SizedBox(height: 8),
          Rotulo(tr('Alquiler', 'Rentals')),
          const SizedBox(height: 4),
          Text(
              tr('Cada periodo que alquilas sube el próximo ${_xCorto(a.calorFactor)} (tope ${_xCorto(a.calorTope)}). '
                      'Se enfría a la mitad cada ${a.calorVidaMediaH.round()} h.',
                  'Each period you rent makes the next one ${_xCorto(a.calorFactor)} (max ${_xCorto(a.calorTope)}). '
                      'It cools down by half every ${a.calorVidaMediaH.round()} h.'),
              style: TextStyle(fontSize: 12, color: p.textoSuave)),
          const SizedBox(height: 8),
          for (final o in alquiler) _fila(context, p, im, o, ahora),
        ],
      ],
    );
  }

  /// Hoja para elegir dónde va la Pintura marrón.
  Future<void> _elegirPintura(BuildContext context) {
    final im = control.imperio;
    final o = objetoPorId('pintura')!;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: paleta(context).fondo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
      builder: (hoja) {
        final p = paleta(hoja);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Rotulo(tr('¿Qué cagador pintas?', 'Which pooper do you paint?')),
                const SizedBox(height: 8),
                for (final id in im.edificiosParaPintura())
                  if (edificioPorId(id) case final e?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: OutlinedButton(
                        key: Key('pintar_$id'),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), alignment: Alignment.centerLeft),
                        onPressed: () {
                          Navigator.pop(hoja);
                          if (control.usarPintura(id)) {
                            avisar(o.emoji, tr('${nombreEdificio(e.id, control.imperio.partida.mudanzas)} pintado: +10% hasta jalar',
                                '${nombreEdificio(e.id, control.imperio.partida.mudanzas)} painted: +10% until you flush'));
                          }
                        },
                        child: Row(
                          children: [
                            Emoji(e.emoji, tamano: 24),
                            const SizedBox(width: 10),
                            Expanded(child: Text(nombreEdificio(e.id, control.imperio.partida.mudanzas), style: TextStyle(color: p.texto))),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Por qué no se puede comprar o alquilar [o] ahora, con su emoji. null = sí se puede.
  /// Alquilable: [veces] periodos (0 = Indefinido).
  (String, String)? _porQueNo(Imperio im, Objeto o, int ahora, {bool conCiruelas = false, int veces = 1}) {
    if (!im.objetoAbierto(o.id)) {
      return ('🔒', im.faltanCandado(o.candado) > 0 ? _faltanCagadas(im.faltanCandado(o.candado)) : tr('Sale con tu primer Atasco', 'Unlocks with your first Clog'));
    }
    final n = o.maxInventario;
    if (o.tipo == TipoObjeto.consumible && im.enInventario(o.id) >= n) {
      return (o.emoji, tr('Ya tienes $n/$n: usa uno primero', 'You have $n/$n: use one first'));
    }
    final alquilable = o.tipo == TipoObjeto.alquilable;
    if (alquilable) {
      final queda = _cuenta(Duration(milliseconds: max(0, (im.partida.alquilados[o.id] ?? 0) - ahora)));
      if (o.duracion == null) {
        if (im.alquiladoActivo(o.id, ahora)) return (o.emoji, tr('Ya está activo hasta que cierres la app y vuelvas', 'Already active until you close the app and come back'));
      } else if (veces == 0) {
        if (conCiruelas) return ('🫐', tr('Con Ciruelas se alquila solo x1', 'Plums rent x1 only'));
        if (im.alquilerIndefinido(o.id)) {
          return (o.emoji, tr('Ya se renueva solo. Para cortarlo toca APAGAR', 'It already renews itself. Tap TURN OFF to stop it'));
        }
        if (im.alquiladoActivo(o.id, ahora)) return null;
      } else {
        if (conCiruelas && veces != 1) return ('🫐', tr('Con Ciruelas se alquila solo x1', 'Plums rent x1 only'));
        final caben = im.periodosQueCaben(o.id, ahora);
        if (caben == 0) return (o.emoji, tr('Ya está al máximo: $queda', 'Already maxed: $queda'));
        if (caben < veces) {
          return (o.emoji, tr('Solo caben x$caben más (va por $queda, tope x$vecesAlquilerMax)', 'Only x$caben more fits ($queda left, max x$vecesAlquilerMax)'));
        }
      }
    }
    if (conCiruelas) {
      final faltan = o.ciruelas - im.ciruelas;
      if (faltan > 0) return ('🫐', tr('Te faltan $faltan Ciruelas', 'You need $faltan more Plums'));
    } else {
      final precio = alquilable ? im.precioAlquiler(o.id, ahora, max(veces, 1)) : im.precioObjeto(o.id, ahora);
      final faltan = precio - im.saldo;
      if (faltan > 0) return ('💸', tr('Te faltan ${_mj(faltan)} ${monedaActual().abreviatura}', 'You need ${_mj(faltan)} more ${monedaActual().abreviatura}'));
    }
    return null;
  }

  /// Lo que dice el aviso después de comprar o alquilar [o].
  String _hechoTexto(Objeto o, {bool indefinido = false}) {
    final im = control.imperio;
    final nombre = tr(o.nombreEs, o.nombreEn);
    if (o.tipo == TipoObjeto.consumible) {
      return tr('$nombre: tienes ${im.enInventario(o.id)}/${o.maxInventario}. Toca USAR', '$nombre: you have ${im.enInventario(o.id)}/${o.maxInventario}. Tap USE');
    }
    if (o.duracion == null) return tr('¡$nombre alquilado! Cuida tu próxima ausencia: cierra la app tranquilo', '$nombre rented! It covers your next time away: close the app');
    if (indefinido) {
      return tr('$nombre en Indefinido: se renueva solo mientras puedas pagarlo', '$nombre on Indefinite: it renews itself while you can pay');
    }
    final queda = _cuenta(Duration(milliseconds: (im.partida.alquilados[o.id] ?? 0) - control.ahora));
    return tr('¡$nombre alquilado! Activo: $queda', '$nombre rented! Active: $queda');
  }

  /// Periodos elegidos para [o] (0 = Indefinido). El Guardia y los que no son alquilables van de a uno.
  int _veces(Objeto o) => o.tipo == TipoObjeto.alquilable && o.duracion != null ? (_vecesElegidas[o.id] ?? 1) : 1;

  void _conMj(BuildContext context, Objeto o) {
    final veces = _veces(o);
    if (_porQueNo(control.imperio, o, control.ahora, veces: veces) case (final emoji, final texto)) {
      sonar('no_alcanza', variantes: 2);
      return avisar(emoji, texto);
    }
    if (control.comprarObjeto(o.id, veces: max(veces, 1), indefinido: veces == 0)) {
      sonar('compra', variantes: 3);
      HapticFeedback.mediumImpact();
      avisar(o.emoji, _hechoTexto(o, indefinido: veces == 0));
      unawaited(avisarSoloAbierta(context, control, o));
    }
  }

  void _pausa(Objeto o) {
    if (alternarPausa(control, o.id) case (final emoji, final texto)) avisar(emoji, texto);
  }

  void _apagar(Objeto o) {
    if (!control.apagarIndefinido(o.id)) return;
    HapticFeedback.selectionClick();
    final queda = _cuenta(Duration(milliseconds: max(0, (control.imperio.partida.alquilados[o.id] ?? 0) - control.ahora)));
    avisar(o.emoji, tr('Indefinido apagado: le queda $queda y no se renueva', 'Indefinite off: $queda left, it will not renew'));
  }

  void _usar(BuildContext context, Objeto o, bool puedeUsar) {
    final im = control.imperio;
    final nombre = tr(o.nombreEs, o.nombreEn);
    if (!im.objetoAbierto(o.id)) return;
    if (im.enInventario(o.id) <= 0) return avisar(o.emoji, tr('No tienes $nombre: cómpralo primero', 'You have no $nombre: buy one first'));
    if (im.esperaRestante(o.id, control.ahora) case final espera?) {
      return avisar('⏳', tr('Lo puedes usar otra vez en ${_cuenta(espera)}', 'You can use it again in ${_cuenta(espera)}'));
    }
    if (!puedeUsar) {
      return avisar(o.emoji, o.id == 'destapacanos'
          ? tr('No hay ningún Atasco ahora', 'There is no Clog right now')
          : tr('No te queda ningún cagador sin pintar', 'No unpainted pooper left'));
    }
    if (o.id == 'pintura') return unawaited(_elegirPintura(context));
    if (!control.usarObjeto(o.id)) return;
    HapticFeedback.mediumImpact();
    if (o.id == 'destapacanos') sonar('destapar_2');
    avisar(o.emoji, switch (o.id) {
      'destapacanos' => tr('¡Destapado!', 'Unclogged!'),
      'papel' => tr('Listo: el próximo mojón dorado da el doble', 'Done: your next golden poop gives double'),
      _ => o.duracion == null
          ? tr('$nombre: usado', '$nombre: used')
          : tr('$nombre activo: ${_cuenta(o.duracion!)}', '$nombre active: ${_cuenta(o.duracion!)}'),
    });
  }

  Future<void> _conCiruelas(BuildContext context, Objeto o) async {
    if (_porQueNo(control.imperio, o, control.ahora, conCiruelas: true, veces: _veces(o)) case (final emoji, final texto)) {
      sonar('no_alcanza', variantes: 2);
      return avisar(emoji, texto);
    }
    if (!_pagandoCiruelas.add(o.id)) return;
    try {
      final ok = await control.gastarCiruelas('obj_${o.id}');
      if (ok) HapticFeedback.mediumImpact();
      ok ? sonar('compra', variantes: 3) : sonar('no_alcanza', variantes: 2);
      avisar(ok ? o.emoji : '🫐', ok ? _hechoTexto(o) : tr('No te alcanzan las Ciruelas.', 'Not enough Plums.'));
      if (ok && context.mounted) unawaited(avisarSoloAbierta(context, control, o));
    } catch (e) {
      avisar('💩', textoError(e));
    } finally {
      _pagandoCiruelas.remove(o.id);
    }
  }

  /// Fila de un objeto. El selector x1/x2/x5/x10/∞ redibuja solo esta fila al tocarlo.
  Widget _fila(BuildContext context, Paleta p, Imperio im, Objeto o, int ahora) =>
      StatefulBuilder(builder: (context, refrescar) => _filaDentro(context, p, im, o, ahora, refrescar));

  Widget _filaDentro(BuildContext context, Paleta p, Imperio im, Objeto o, int ahora, StateSetter refrescar) {
    final abierto = im.objetoAbierto(o.id);
    final espera = im.esperaRestante(o.id, ahora);
    final precio = im.precioObjeto(o.id, ahora);
    // La Cagada fresca no se compra: sale sola 1 h después de cada cagada real.
    final esFicha = o.tipo == TipoObjeto.ficha;
    final fresca = esFicha ? im.efectosActivos(ahora).where((e) => e.id == o.id).firstOrNull?.restante : null;
    final candado = im.faltanCandado(o.candado) > 0 ? _faltanCagadas(im.faltanCandado(o.candado)) : tr('Sale con tu primer Atasco', 'Unlocks with your first Clog');
    final consumible = o.tipo == TipoObjeto.consumible;
    // Pintura: hace falta un edificio sin pintar. Destapacaños: hace falta un Atasco.
    final puedeUsar = switch (o.id) {
      'pintura' => im.edificiosParaPintura().isNotEmpty,
      'destapacanos' => im.partida.atasco != null,
      _ => true,
    };
    final alquilado = o.tipo == TipoObjeto.alquilable && im.alquiladoActivo(o.id, ahora);
    final finAlquiler = im.partida.alquilados[o.id] ?? 0;
    final estiloPrecio = numeros(context, tamano: 13, weight: FontWeight.w900);
    final alquilable = o.tipo == TipoObjeto.alquilable;
    // Alquilable con duración: se eligen los periodos (0 = Indefinido). El Guardia va de a uno.
    final elige = alquilable && o.duracion != null;
    final veces = _veces(o);
    final indef = alquilable && im.alquilerIndefinido(o.id);
    final pausable = alquileresSoloAbierta.contains(o.id);
    final pausa = im.enPausa(o.id);
    final precioPagar = alquilable ? im.precioAlquiler(o.id, ahora, max(veces, 1)) : precio;
    final puedeMj = abierto && (veces == 0 ? im.puedeIndefinido(o.id, ahora) : im.puedeComprarObjeto(o.id, ahora, veces: veces));
    final calorX = alquilable ? im.multiplicadorCalor(o.id, ahora) : 1.0;
    final estiloInfo = numeros(context, tamano: 11, color: p.textoSuave);
    final infoAlquiler = [
      if (calorX >= 1.05) Text(tr('Sale ${_xCorto(calorX)} más caro por usarlo seguido', '${_xCorto(calorX)} pricier from recent use'), key: Key('calor_${o.id}'), style: estiloInfo),
      if (o.id == 'primo')
        Text(im.primosActivos() == 1 ? tr('1 primo', '1 cousin') : tr('${im.primosActivos()} primos', '${im.primosActivos()} cousins'),
            key: const Key('primos_cuenta'), style: estiloInfo),
    ];
    Widget opcion(int n) {
      final sel = veces == n;
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(right: n == 0 ? 0 : 4),
          child: OutlinedButton(
            key: Key('veces_${o.id}_${n == 0 ? 'inf' : n}'),
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 36),
              backgroundColor: sel ? acento : null,
              foregroundColor: sel ? acentoTexto : p.texto,
              side: BorderSide(color: sel ? acento : p.borde),
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              refrescar(() => _vecesElegidas[o.id] = n);
            },
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(n == 0 ? '∞' : _largoCorto(o.duracion! * n),
                  style: numeros(context, tamano: 13, weight: FontWeight.w900, color: sel ? acentoTexto : p.texto)),
            ),
          ),
        ),
      );
    }
    // Sin poder pagar igual se toca: el aviso dice por qué (falta plata, espera, ya está al máximo).
    Widget pagar({required Widget precio, required bool puede, required VoidCallback alTocar, Key? key}) => Expanded(
          child: OutlinedButton(
            key: key,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 44),
              foregroundColor: puede ? null : p.textoSuave,
              side: puede ? null : BorderSide(color: p.borde),
            ),
            onPressed: alTocar,
            child: Opacity(opacity: puede ? 1 : 0.45, child: precio),
          ),
        );
    // El emoji salta cuando cambia lo que tienes (compraste, alquilaste o usaste).
    final quieto = movimiento(context) == Movimiento.nada;
    final emoji = TweenAnimationBuilder<double>(
      key: ValueKey('${o.id}_${im.enInventario(o.id)}_${finAlquiler}_$alquilado'),
      tween: Tween(begin: quieto ? 0 : 1, end: 0),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOut,
      builder: (context, v, hijo) => Transform.scale(scale: 1 + 0.45 * v, child: hijo),
      child: Emoji(abierto ? o.emoji : '🔒', tamano: 30),
    );
    return Opacity(
      opacity: abierto ? 1 : 0.5,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: _caja(context, borde: alquilado ? acento : null),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // Alquilable: tocar el emoji abre su ficha (lo mismo que el ?).
                if (alquilable && abierto) GestureDetector(onTap: () => alternarGuia(control, o.id), child: emoji) else emoji,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr(o.nombreEs, o.nombreEn), style: TextStyle(fontWeight: FontWeight.w800, color: p.texto)),
                      Text(abierto ? tr(o.descEs, o.descEn) : candado, style: TextStyle(fontSize: 12, color: p.textoSuave)),
                      if (abierto && infoAlquiler.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Wrap(spacing: 10, children: infoAlquiler),
                      ],
                    ],
                  ),
                ),
                if (consumible) Text('${im.enInventario(o.id)}/${o.maxInventario}', style: numeros(context, tamano: 13, color: p.textoSuave)),
                if (espera != null) ...[
                  const SizedBox(width: 8),
                  const Emoji('⏳', tamano: 14),
                  const SizedBox(width: 3),
                  Text(_cuenta(espera), style: numeros(context, tamano: 12, color: p.textoSuave)),
                ],
                if (alquilable && abierto) ...[
                  const SizedBox(width: 8),
                  BotonGuiaAlquiler(control: control, id: o.id),
                ],
              ],
            ),
            if (alquilable)
              GuiaAlquiler(
                control: control,
                objeto: o,
                ahora: ahora,
                alIr: puedeMj ? () => _conMj(context, o) : null,
                precioIr: '${_mj(precioPagar)} ${monedaActual().abreviatura}',
              ),
            if (esFicha)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    fresca != null
                        ? tr('Activa: ${_cuenta(fresca)}', 'Active: ${_cuenta(fresca)}')
                        : tr('Gratis 1 h después de cada cagada real', 'Free for 1 h after each real poop'),
                    style: numeros(context, tamano: 12, color: p.textoSuave)),
              )
            else ...[
              const SizedBox(height: 8),
              if (abierto && pausable) ...[
                Text(tr('Solo trabaja con la app abierta y su tiempo corre aunque la cierres: páusalo antes de salir.',
                        'It only works with the app open and its time runs even when closed: pause it before leaving.'),
                    key: Key('solo_abierta_${o.id}'), style: TextStyle(fontSize: 12, color: p.textoSuave)),
                const SizedBox(height: 6),
              ],
              if (alquilado || pausa != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                          pausa != null
                              ? tr('En pausa: le quedan ${_cuenta(pausa)}', 'Paused: ${_cuenta(pausa)} left')
                              : o.duracion == null
                                  ? tr('Activo: cuida tu próxima ausencia', 'Active: covers your next time away')
                                  : tr('Activo: ${_cuenta(Duration(milliseconds: finAlquiler - ahora))}',
                                      'Active: ${_cuenta(Duration(milliseconds: finAlquiler - ahora))}'),
                          style: numeros(context, tamano: 12, color: pausa != null ? p.texto : acento)),
                    ),
                    if (pausable) ...[
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        key: Key('${pausa != null ? 'seguir' : 'pausar'}_${o.id}'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 36)),
                        onPressed: () => _pausa(o),
                        icon: Icon(pausa != null ? Icons.play_arrow : Icons.pause, size: 16),
                        label: Text(pausa != null ? tr('SEGUIR', 'RESUME') : tr('PAUSAR', 'PAUSE')),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
              ],
              if (indef) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                          tr('∞ Se renueva solo. Próximo: ~${_mj(im.precioAlquiler(o.id, ahora, 1))} ${monedaActual().abreviatura}',
                              '∞ Renews itself. Next: ~${_mj(im.precioAlquiler(o.id, ahora, 1))} ${monedaActual().abreviatura}'),
                          style: numeros(context, tamano: 12, color: p.texto)),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      key: Key('apagar_indef_${o.id}'),
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 36)),
                      onPressed: () => _apagar(o),
                      child: Text(tr('APAGAR', 'TURN OFF')),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              if (elige && abierto) ...[
                Text(tr('¿CUÁNTO TIEMPO?', 'HOW LONG?'),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1, color: p.textoSuave)),
                const SizedBox(height: 4),
                Row(children: [for (final n in opcionesAlquiler) opcion(n), opcion(0)]),
                const SizedBox(height: 4),
                Text(_explicaPeriodo(o, veces), key: Key('explica_periodo_${o.id}'), style: TextStyle(fontSize: 12, color: p.textoSuave)),
                const SizedBox(height: 6),
              ],
              Text(consumible ? tr('COMPRAR CON', 'BUY WITH') : tr('ALQUILAR CON', 'RENT WITH'),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1, color: p.textoSuave)),
              const SizedBox(height: 4),
              Row(
                children: [
                  pagar(
                    key: Key('pagar_mj_${o.id}'),
                    precio: veces == 0 && (alquilado || pausa != null)
                        ? Text(tr('ACTIVAR ∞', 'TURN ON ∞'), style: estiloPrecio)
                        : montoMj(_mj(precioPagar), estiloPrecio, alineacion: Alignment.center),
                    puede: puedeMj,
                    alTocar: () => _conMj(context, o),
                  ),
                  if (o.ciruelas > 0) ...[
                    const SizedBox(width: 6),
                    pagar(
                      key: Key('pagar_ciruelas_${o.id}'),
                      precio: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [Text('${o.ciruelas} ', style: estiloPrecio), const Emoji('🫐', tamano: 18)],
                      ),
                      puede: abierto && veces == 1 && !_pagandoCiruelas.contains(o.id) && im.puedeComprarObjeto(o.id, ahora, conCiruelas: true),
                      alTocar: () => _conCiruelas(context, o),
                    ),
                  ],
                  if (consumible) ...[
                    const SizedBox(width: 6),
                    Opacity(
                      opacity: abierto && im.enInventario(o.id) > 0 && espera == null && puedeUsar ? 1 : 0.4,
                      child: FilledButton(
                        key: Key('usar_${o.id}'),
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                        onPressed: abierto ? () => _usar(context, o, puedeUsar) : null,
                        child: Text(tr('USAR', 'USE')),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _cagaVeces(int n) => n == 1 ? tr('Caga 1 vez', 'Poop once') : tr('Caga $n veces', 'Poop $n times');
String _faltanCagadas(int n) => n == 1 ? tr('Te falta 1 cagada', '1 more poop to go') : tr('Te faltan $n cagadas', '$n more poops to go');
