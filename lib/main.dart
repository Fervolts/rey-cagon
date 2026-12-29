import 'dart:async';
import 'dart:math';

import 'emoji.dart';
import 'genero.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'accesorios.dart';
import 'actualizar.dart';
import 'amigos.dart';
import 'animaciones.dart';
import 'diagnostico.dart';
import 'avisos.dart';
import 'avisos_resumen.dart';
import 'cagadon.dart';
import 'cartas/lado_secreto.dart';
import 'cartas/misiones_trono.dart';
import 'cartas/nube.dart';
import 'efecto_cague.dart';
import 'chat.dart';
import 'cloaca.dart' show abrirCloaca, vistaChat, vistaCloaca, vistaLiga;
import 'comunidad.dart';
import 'fresca.dart';
import 'idioma.dart';
import 'inodoro.dart';
import 'invitar_play.dart';
import 'logros.dart' show ganarLogro;
import 'muro.dart';
import 'config.dart';
import 'novedades.dart';
import 'nuclear.dart';
import 'onboarding.dart';
import 'parte.dart';
import 'perfil.dart';
import 'chat_sin_leer.dart' show chatSinLeer;
import 'privados.dart' show revisarPrivados;
import 'periodos.dart';
import 'placer.dart';
import 'racha.dart';
import 'push.dart';
import 'recuperar.dart';
import 'recordatorio.dart';
import 'teclado_emojis.dart' show panelEmojisAbierto;
import 'imperio/control.dart' show imperioGuardado;
import 'imperio/estilos_mios.dart' show iniciarEstilos;
import 'imperio/pantalla.dart';
import 'imperio/ranking_amigos.dart' show RankingImperio, rankingImperio;
import 'tema.dart';
import 'secreto.dart';
import 'tipos.dart';
import 'trono_vivo.dart';
import 'vivo.dart';
import 'widget.dart';
import 'imperio/minijuegos/sonido.dart';
import 'musica_app.dart';
import 'sonidos_app.dart';
import 'toques.dart';

export 'config.dart' show supabaseKey, supabaseUrl;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Solo vertical: nada de la app está pensado para acostado.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  registrarLicencias();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey, httpClient: ClienteConTope());
  // Errores, teléfono y por qué se cerró la vez anterior, a la telemetría. También prende el modo liviano.
  await Diagnostico.instancia.iniciar();
  try {
    await iniciarRecordatorio();
    await iniciarPush();
    await iniciarWidget();
  } catch (_) {
    // Sin notificaciones la app igual sirve.
  }
  await iniciarIdioma();
  await iniciarTema();
  await iniciarEstilos();
  await iniciarMovimiento();
  await Sonido.leerPreferencia();
  MusicaApp.iniciar();
  Toques().iniciar();
  await cargarGenero();
  await elegirNombreSala();
  // Al cambiar de idioma en Perfil: otro nombre de sala y los avisos en el idioma nuevo.
  idioma.addListener(() {
    elegirNombreSala();
    registrarTelefono().catchError((_) {});
  });
  runApp(const ReyCagonApp());
}

final db = Supabase.instance.client;

/// Toda petición a Supabase con tiempo máximo. Sin esto, con la red mala una consulta o un envío se
/// quedaba colgado minutos (rueda girando, botón de enviar apagado). Al vencer lanza TimeoutException,
/// que esDeRed toma como corte: conReintento la repite y textoError dice "Sin conexión".
class ClienteConTope extends http.BaseClient {
  final _http = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest pedido) {
    // Subir una foto con datos lentos tarda más que una consulta.
    final tope = pedido.url.path.contains('/storage/') ? const Duration(seconds: 60) : const Duration(seconds: 15);
    return _http.send(pedido).timeout(tope);
  }

  @override
  void close() => _http.close();
}

var _canales = 0;

/// Errores de red: el teléfono cortó la conexión (pantalla apagada, app en segundo plano, cambio
/// de wifi a datos). No son fallas de verdad: se reintenta y no se le muestra nada feo a nadie.
bool esDeRed(Object e) {
  if (e is ParallelWaitError) {
    final errores = e.errors;
    if (errores is Iterable) return errores.whereType<Object>().any((x) => esDeRed(x is AsyncError ? x.error : x));
  }
  final t = e.toString();
  return e is TimeoutException ||
      // Falló la renovación de la sesión por red o por el servidor: se puede reintentar.
      e is AuthRetryableFetchException ||
      t.contains('ClientException') ||
      t.contains('SocketException') ||
      t.contains('connection abort') ||
      t.contains('Connection reset') ||
      t.contains('Connection closed') ||
      t.contains('Failed host lookup');
}

/// Mensaje para la gente: nada de trazas técnicas.
String textoError(Object e) {
  if (esDeRed(e)) return tr('Sin conexión. Revisa tu internet e intenta de nuevo.', 'No connection. Check your internet and try again.');
  if (e is PostgrestException) return trServidor(e.message);
  if (e is ParallelWaitError) {
    final errores = e.errors;
    if (errores is Iterable) {
      final pg = errores.whereType<Object>().map((x) => x is AsyncError ? x.error : x).whereType<PostgrestException>().firstOrNull;
      if (pg != null) return trServidor(pg.message);
    }
  }
  return tr('Algo falló. Intenta de nuevo.', 'Something broke. Try again.');
}

/// Corre la consulta y, si la red se cayó un momento, la repite hasta 2 veces.
Future<T> conReintento<T>(Future<T> Function() consulta) async {
  for (var intento = 0;; intento++) {
    try {
      return await consulta();
    } catch (e) {
      if (!esDeRed(e) || intento >= 2) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 700 * (intento + 1)));
    }
  }
}

/// Llama [onCambio] (agrupado en 2 s) cuando alguien registra o borra una cagada o un follow,
/// y cuando la app vuelve a primer plano. Devuelve con qué soltarlo en dispose().
/// Nunca hay dos cargas a la vez: un aviso durante la carga deja una sola repetición para el final.
/// Con [contexto], si la pantalla no se ve (pestaña de atrás o tapada por otra ruta) no carga:
/// queda pendiente y carga cuando vuelve a verse.
VoidCallback escucharCagadas(String nombre, Future<void> Function() onCambio, {BuildContext? contexto}) {
  Timer? espera;
  var vivo = true;
  var enVuelo = false;
  var otraVez = false;
  ValueListenable<TickerModeData>? esperandoVerse;
  Future<void> correr() async {
    if (!vivo) return;
    if (enVuelo) {
      otraVez = true;
      return;
    }
    enVuelo = true;
    try {
      await onCambio();
    } catch (_) {
      // Cada pantalla muestra sus errores; aquí solo no se rompe la cola.
    } finally {
      enVuelo = false;
    }
    if (otraVez && vivo) {
      otraVez = false;
      correr();
    }
  }

  void alVerse() {
    final v = esperandoVerse;
    if (v == null || !v.value.enabled) return;
    v.removeListener(alVerse);
    esperandoVerse = null;
    correr();
  }

  void tocar() {
    final c = contexto;
    if (c != null && c.mounted) {
      final v = TickerMode.getValuesNotifier(c);
      if (!v.value.enabled) {
        esperandoVerse ??= v..addListener(alVerse);
        return;
      }
    }
    correr();
  }

  void avisar() {
    espera?.cancel();
    espera = Timer(const Duration(seconds: 2), tocar);
  }

  // El canal se vuelve a unir solo tras un error o un corte; en ese hueco pudo perderse algo.
  var cortado = false;
  final canal = db
      // Nombre único: puede haber dos pantallas iguales apiladas (perfil → buscar → perfil).
      .channel('$nombre-${_canales++}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'cagadas',
        callback: (_) => avisar(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'follows',
        callback: (_) => avisar(),
      )
      // Cambios de avatar, accesorios o username.
      .onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'profiles',
        callback: (_) => avisar(),
      )
      .subscribe((estado, [_]) {
        if (estado != RealtimeSubscribeStatus.subscribed) {
          cortado = true;
        } else if (cortado) {
          cortado = false;
          avisar();
        }
      });
  final ciclo = AppLifecycleListener(onResume: avisar);
  return () {
    vivo = false;
    espera?.cancel();
    esperandoVerse?.removeListener(alVerse);
    ciclo.dispose();
    db.removeChannel(canal);
  };
}

/// Los últimos [cuantos] mensajes de [sala], siempre al día: consulta, y vuelve a consultar cuando
/// realtime avisa de un cambio, cuando el canal se reconecta tras un corte y al volver a la app.
/// Antes las vistas previas usaban .stream(), que tras un corte de red se quedaba congelado.
/// [columna] cambia el campo que se filtra (soporte usa 'hilo'). Devuelve con qué soltarlo en dispose().
VoidCallback ultimosDeSala(String sala, int cuantos, void Function(List<Map<String, dynamic>>) alLlegar, {String columna = 'sala'}) {
  var vivo = true;
  Timer? espera;
  Future<void> pedir() async {
    try {
      final r = await conReintento(() => db.from('mensajes').select().eq(columna, sala).order('id', ascending: false).limit(cuantos));
      if (vivo) alLlegar(r);
    } catch (_) {
      // Sin red: queda lo que ya se veía; el próximo aviso o la vuelta a la app lo pone al día.
    }
  }

  void avisar() {
    espera?.cancel();
    espera = Timer(const Duration(milliseconds: 300), pedir);
  }

  final filtro = PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: columna, value: sala);
  var cortado = false;
  final canal = db
      .channel('ultimos-$columna-$sala-${_canales++}')
      .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'mensajes', filter: filtro, callback: (_) => avisar())
      .onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'mensajes', filter: filtro, callback: (_) => avisar())
      // Los borrados no se pueden filtrar en realtime; son pocos.
      .onPostgresChanges(event: PostgresChangeEvent.delete, schema: 'public', table: 'mensajes', callback: (_) => avisar())
      .subscribe((estado, [_]) {
        if (estado != RealtimeSubscribeStatus.subscribed) {
          cortado = true;
        } else if (cortado) {
          cortado = false;
          avisar();
        }
      });
  final ciclo = AppLifecycleListener(onResume: avisar);
  pedir();
  return () {
    vivo = false;
    espera?.cancel();
    ciclo.dispose();
    db.removeChannel(canal);
  };
}

class ReyCagonApp extends StatelessWidget {
  const ReyCagonApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([idioma, temaElegido, estiloTema]),
      builder: (context, _) => MaterialApp(
        // Cambiar de idioma rearma toda la app con los textos nuevos.
        key: ValueKey(idioma.value),
        title: tr('Rey Cagón', 'King of the Throne'),
        debugShowCheckedModeBanner: false,
        theme: tema(Brightness.light),
        darkTheme: tema(Brightness.dark),
        themeMode: modoDeTema(),
        home: StreamBuilder<AuthState>(
          stream: db.auth.onAuthStateChange,
          builder: (context, _) =>
              db.auth.currentSession == null ? const PantallaEntrar() : const PantallaInicio(),
        ),
      ),
    );
  }
}

class PantallaEntrar extends StatefulWidget {
  const PantallaEntrar({super.key});

  @override
  State<PantallaEntrar> createState() => _PantallaEntrarState();
}

class _PantallaEntrarState extends State<PantallaEntrar> {
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  final _usuario = TextEditingController();
  bool _esRegistro = false;
  bool _ocupado = false;

  Future<void> _enviar() async {
    setState(() => _ocupado = true);
    try {
      if (_esRegistro) {
        await db.auth.signUp(
          email: _correo.text.trim(),
          password: _clave.text,
          data: {'username': _usuario.text.trim()},
        );
      } else {
        await db.auth.signInWithPassword(
          email: _correo.text.trim(),
          password: _clave.text,
        );
      }
    } on AuthException catch (e) {
      _mensaje(trServidor(e.message));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _mensaje(String texto) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final p = paleta(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
          children: [
            const Emoji('💩', tamano: 76),
            const SizedBox(height: 16),
            Text(tr('REY\nCAGÓN', 'KING OF\nTHE THRONE'), style: texto.headlineLarge?.copyWith(fontSize: 52, height: 0.95)),
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerLeft, child: Container(height: 4, width: 56, color: acento)),
            const SizedBox(height: 12),
            Text(tr('Compite con tus amigos por la corona.', 'Battle your friends for the crown.'), style: texto.bodyLarge?.copyWith(color: p.textoSuave)),
            const SizedBox(height: 36),
            if (_esRegistro) ...[
              const Rotulo('Username'),
              const SizedBox(height: 6),
              TextField(controller: _usuario),
              const SizedBox(height: 16),
            ],
            const Rotulo('Email'),
            const SizedBox(height: 6),
            TextField(controller: _correo, keyboardType: TextInputType.emailAddress),
            const SizedBox(height: 16),
            Rotulo(tr('Contraseña', 'Password')),
            const SizedBox(height: 6),
            TextField(
              controller: _clave,
              obscureText: true,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _ocupado ? null : _enviar(),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _ocupado ? null : _enviar,
              child: Text(_esRegistro ? tr('CREAR CUENTA', 'CREATE ACCOUNT') : tr('ENTRAR', 'LOG IN')),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => setState(() => _esRegistro = !_esRegistro),
              child: Text(_esRegistro ? tr('YA TENGO CUENTA', 'I HAVE AN ACCOUNT') : tr('CREAR CUENTA NUEVA', 'CREATE NEW ACCOUNT')),
            ),
            if (!_esRegistro)
              TextButton(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => PantallaRecuperar(correo: _correo.text.trim()))),
                child: Text(tr('¿OLVIDASTE TU CONTRASEÑA?', 'FORGOT YOUR PASSWORD?')),
              ),
            const SizedBox(height: 32),
            Text(disclaimer, style: texto.bodySmall?.copyWith(color: p.textoSuave)),
          ],
        ),
      ),
    );
  }
}

/// Pestañas de abajo: trono, ranking, el baño y mi perfil (el calendario se abre desde el perfil).
class PantallaInicio extends StatefulWidget {
  const PantallaInicio({super.key});

  @override
  State<PantallaInicio> createState() => _PantallaInicioState();
}

class _PantallaInicioState extends State<PantallaInicio> {
  static const _tabBano = 3;
  int _tab = 0;

  late final VoidCallback _soltarAvisos;
  // HEXA POOP de otros: se revisa al abrir y al volver a la app (lib/nuclear.dart).
  late final AppLifecycleListener _cicloHexa;

  String get _yo => db.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _soltarAvisos = escucharAvisos(onAnuncio: () {
      esperarExplosion().then((_) {
        if (mounted) mostrarAnuncioNuevo(context);
      });
    });
    irA.addListener(_irA);
    // Después del cuadro: al cambiar de idioma, el dispose de la pantalla vieja (que calla la música) corre luego de esto.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _ponerMusica() : null);
    // La alerta nuclear va primero: arranca aquí, antes que el trono (actualización, permisos),
    // y el anuncio nuevo y los avisos del trono esperan a que se cierre (esperarExplosion).
    // Se registra antes que el AppLifecycleListener del trono, así que al volver también va primero.
    revisarHazanas(context);
    // Cagada fresca (x2 en el Imperio): se lee al abrir y al volver (pudo cagar desde el widget).
    cargarFresca();
    // Puntito del baño: lo sin leer de general, soporte y privados (lib/chat_sin_leer.dart).
    chatSinLeer.iniciar(_yo);
    revisarPrivados();
    _cicloHexa = AppLifecycleListener(onResume: () {
      revisarHazanas(context);
      cargarFresca();
      revisarPrivados();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _irA();
      await esperarExplosion();
      if (mounted) mostrarAnuncioNuevo(context);
    });
  }

  // Un toque en un push o en un aviso: cambiar de pestaña (el baño elige después su sub-pestaña).
  void _irA() {
    final destino = irA.value;
    if (destino == null || destino.inicio || !mounted) return;
    destino.inicio = true;
    Navigator.of(context).popUntil((r) => r.isFirst);
    // La Cloaca vive en su propia zona, que se abre desde YO ('cloaca:<id>' es su chat).
    final cloaca = destino.a == 'cloaca_liga' ? vistaLiga : (destino.a.startsWith('cloaca:') ? vistaChat : (destino.a == 'cloaca' ? vistaCloaca : null));
    setState(() => _tab = switch (destino.a) {
          'inicio' || 'avisos' => 0,
          'ranking' => 1,
          'imperio' => 2,
          _ when cloaca != null => 4,
          _ => _tabBano,
        });
    _ponerMusica();
    if (cloaca != null) abrirCloaca(context, vista: cloaca);
    if (destino.a == 'avisos') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PantallaAvisos()));
      // RAMPAGE / HEXAKILL de un amigo: su perfil encima de los avisos.
      final quien = destino.usuario;
      if (quien != null) Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaPerfil(usuarioId: quien)));
    }
  }

  /// Cada zona con su canción; en el baño baja para leer.
  void _ponerMusica() => MusicaApp.poner(switch (_tab) { 0 => 'trono', 2 => 'imperio', _tabBano => 'bano', _ => 'base' });

  void _irATab(int i) {
    setState(() => _tab = i);
    _ponerMusica();
  }

  @override
  void dispose() {
    MusicaApp.poner(null);
    _soltarAvisos();
    _cicloHexa.dispose();
    irA.removeListener(_irA);
    chatSinLeer.soltar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final yo = _yo;
    final mq = MediaQuery.of(context);
    // Cinco pestañas en cualquier ancho: la letra se achica para que "LEADERBOARD" no salte de línea,
    // y la barra ignora el tamaño de letra del sistema por encima de 1.0.
    final tam = ((mq.size.width / 5 - 10) / 7.2).clamp(7.5, 11.0);
    Widget icono(IconData i) => ListenableBuilder(
          listenable: chatSinLeer,
          builder: (context, _) => Badge(
            isLabelVisible: chatSinLeer.hayNuevo,
            smallSize: 9,
            backgroundColor: const Color(0xFFE5484D),
            child: Icon(i),
          ),
        );
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        // TickerMode: las animaciones de las pestañas que no se ven se paran (IndexedStack no lo hace solo).
        children: [
          for (final (i, hijo) in [
            PantallaRanking(trono: true, onVerRanking: () => _irATab(1)),
            const PantallaRanking(),
            PantallaImperio(activo: _tab == 2),
            const PantallaMuro(),
            PantallaPerfil(usuarioId: yo),
          ].indexed)
            TickerMode(enabled: _tab == i, child: hijo),
        ],
      ),
      // Con el panel de emojis abierto la barra se va, igual que la tapa el teclado.
      bottomNavigationBar: ValueListenableBuilder(
        valueListenable: panelEmojisAbierto,
        builder: (context, abierto, barra) => abierto ? const SizedBox.shrink() : barra!,
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: paleta(context).borde))),
          // Solo limita la letra: copiar `mq` de afuera le devolvía a la barra el margen de arriba (barra de estado)
          // que el Scaffold le quita, y quedaba un hueco encima de los iconos.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.0,
            child: NavigationBarTheme(
              data: NavigationBarTheme.of(context).copyWith(
                labelTextStyle: WidgetStatePropertyAll(
                  TextStyle(fontSize: tam, fontWeight: FontWeight.w700, letterSpacing: tam < 10 ? 0.2 : 0.6),
                ),
              ),
              child: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _irATab,
                destinations: [
                  NavigationDestination(icon: IconoRebota(activo: _tab == 0, child: const Emoji('💩', tamano: 24)), label: tr('TRONO', 'THRONE')),
                  NavigationDestination(icon: IconoRebota(activo: _tab == 1, child: Icon(_tab == 1 ? Icons.emoji_events : Icons.emoji_events_outlined)), label: tr('RANKING', 'LEADERBOARD')),
                  NavigationDestination(icon: IconoRebota(activo: _tab == 2, child: IconoImperio(activo: _tab == 2)), label: tr('IMPERIO', 'EMPIRE')),
                  NavigationDestination(icon: IconoRebota(activo: _tab == 3, child: icono(_tab == 3 ? Icons.wc : Icons.wc_outlined)), label: nombreCorto),
                  NavigationDestination(icon: IconoRebota(activo: _tab == 4, child: Icon(_tab == 4 ? Icons.person : Icons.person_outline)), label: tr('YO', 'ME')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Las dos primeras pestañas comparten datos: con [trono] es la pantalla de cagar (botón, racha
/// del día, Cagadón y tu puesto); sin él, el ranking con podio. Las dos tienen su lado secreto.
class PantallaRanking extends StatefulWidget {
  const PantallaRanking({super.key, this.trono = false, this.onVerRanking});

  final bool trono;

  /// Desde el trono, el toque en "tu puesto" cambia a la pestaña del ranking.
  final VoidCallback? onVerRanking;

  @override
  State<PantallaRanking> createState() => _PantallaRankingState();
}

class _PantallaRankingState extends State<PantallaRanking> {
  String _periodo = 'week';
  bool _soloSiguiendo = true;
  List<Map<String, dynamic>> _filas = [];
  List<Map<String, dynamic>> _hoy = [];
  bool _cargando = true;
  // Total histórico propio, para el número del parte y los hitos.
  int _misCagadas = 0;
  // Ranking secreto: si ya encontró el secreto, si el ranking está en ese modo y qué cuenta.
  bool _secretoAbierto = false;
  bool _modoSecreto = false;
  String _cuenta = 'placenteras';
  List<Map<String, dynamic>> _filasSecretas = [];
  // Cambios de modo: el podio se voltea una vez por cambio, no cada vez que recarga.
  int _vueltas = 0;
  int _vueltasVistas = 0;
  // Deslizar para refrescar con el Imperio a la vista: lo vuelve a pedir.
  int _vueltaImperio = 0;
  late final VoidCallback _soltar;
  late final AppLifecycleListener _ciclo;
  Timer? _relojActualizacion;
  // Número del último pedido de _cargar.
  int _pedido = 0;
  // Contra el doble toque en CAGUÉ y en DESHACER.
  bool _enviando = false;
  bool _deshaciendo = false;
  // Se decide una vez por apertura de la app: aparece o no, y en qué esquina.
  final _secreto = Secreto();
  // TRONO: la cuadrícula, las misiones y el Cagadón. Cada uno se pide aparte; si falla, queda lo que había.
  ({int racha, int semana})? _resumen;
  Misiones? _misiones;
  ({int vivos, bool meRetaron})? _retos;
  bool _cobrando = false;
  // Con el lado secreto encontrado, el TRONO se desliza a la derecha hacia las cartas.
  final _paginas = PageController();
  int _pagina = 0;

  String get _yo => db.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    if (!widget.trono) _irAPeriodo(alNacer: true);
    _cargar();
    secretoAbierto.addListener(_alAbrirSecreto);
    _soltar = escucharCagadas(widget.trono ? 'trono' : 'ranking', () => _cargar(spinner: false), contexto: context);
    // Al volver de Ajustes (permiso de instalar) o de otra app, se vuelve a ofrecer la actualización.
    _ciclo = AppLifecycleListener(onResume: () {
      // Después de la alerta nuclear si PantallaInicio sacó una al volver.
      if (widget.trono) {
        esperarExplosion().then((_) {
          if (mounted) revisarActualizacion(context);
        });
      }
      // La recarga al volver la hace escucharCagadas.
    });
    // Bienvenida, permisos y actualización: una sola vez, desde el trono.
    if (widget.trono) _avisoPrimeraVez();
    // Con la app abierta todo el rato no hay "volver": se revisa al llegar el push de versión y cada 30 min.
    if (widget.trono) {
      versionAnunciada.addListener(_revisarYa);
      _relojActualizacion = Timer.periodic(const Duration(minutes: 30), (_) {
        if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _revisarYa();
      });
    }
    if (!widget.trono) irA.addListener(_irAPeriodo);
    if (!widget.trono) rankingImperio.addListener(_alCambiarJuego);
    if (widget.trono) imperioGuardado.addListener(_cargarTrono);
  }

  void _alCambiarJuego() {
    if (mounted) setState(() {});
  }

  /// Qué ranking se ve: 0 cagadas, 1 Imperio. Las Cloacas tienen su propia zona (desde YO).
  int get _juegoActual => rankingImperio.value ? 1 : 0;

  // Push de ganadores o de cierre: RANKING con ese periodo (si la pestaña aún no existía, lo toma al nacer).
  void _irAPeriodo({bool alNacer = false}) {
    final destino = irA.value;
    final periodo = destino?.periodo;
    if (destino == null || destino.a != 'ranking' || destino.ranking || periodo == null || !periodos.containsKey(periodo)) return;
    destino.ranking = true;
    rankingImperio.value = false; // los push de ganadores y cierres son de cagadas
    if (periodo == _periodo) return;
    if (alNacer) {
      _periodo = periodo;
      return;
    }
    setState(() => _periodo = periodo);
    _cargar();
  }

  @override
  void dispose() {
    irA.removeListener(_irAPeriodo);
    rankingImperio.removeListener(_alCambiarJuego);
    secretoAbierto.removeListener(_alAbrirSecreto);
    imperioGuardado.removeListener(_cargarTrono);
    _paginas.dispose();
    if (widget.trono) MusicaApp.secreto(false);
    _ciclo.dispose();
    _relojActualizacion?.cancel();
    versionAnunciada.removeListener(_revisarYa);
    _soltar();
    super.dispose();
  }

  void _revisarYa() {
    esperarExplosion().then((_) {
      if (mounted) revisarActualizacion(context);
    });
  }

  Future<void> _avisoPrimeraVez() async {
    // Si al abrir hay alerta nuclear, la bienvenida y los permisos van después.
    await esperarExplosion();
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('disclaimer_ok') ?? false) {
      await pedirPermisoNotificaciones().catchError((_) {});
      await registrarTelefono().catchError((_) {});
      if (mounted) await revisarActualizacion(context);
      if (mounted) await invitarAPlay(context);
      if (mounted) await ofrecerComunidad(context);
      if (mounted) await quizasMostrarNovedades(context);
      return;
    }
    // Cuenta nueva (sin cagadas): bienvenida completa. Si ya cagaba (reinstaló), solo el aviso.
    final yo = await db.from('profiles').select('cagadas').eq('id', _yo).maybeSingle().catchError((_) => null);
    if (!mounted) return;
    if (((yo?['cagadas'] as int?) ?? 0) == 0) {
      await Navigator.push(
        context,
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PantallaBienvenida()),
      );
      _cargar(spinner: false);
    } else {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(tr('Antes de empezar 👑', 'Before we start 👑')),
          content: Text(disclaimer),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Entendido, a cagar', "Got it, let's poop")),
            ),
          ],
        ),
      );
    }
    await prefs.setBool('disclaimer_ok', true);
    await pedirPermisoNotificaciones().catchError((_) {});
    await registrarTelefono().catchError((_) {});
    if (mounted) await revisarActualizacion(context);
  }

  Future<void> _cargar({bool spinner = true}) async {
    if (!mounted) return;
    // Cambiar periodo, filtro o modo con una carga en vuelo: solo cuenta la respuesta del último pedido.
    final pedido = ++_pedido;
    if (spinner) setState(() => _cargando = true);
    try {
      // El ranking secreto solo se pide en su modo (al que solo se entra con el secreto); el servidor igual lo niega sin él.
      final conSecretas = _secretoAbierto && _modoSecreto && !widget.trono;
      final (data, hoy, yo, secretas) = await conReintento(() => (
            db.rpc('leaderboard', params: {'period': _periodo, 'solo_siguiendo': _soloSiguiendo}),
            // El aviso del día compara solo contra la gente que sigues.
            db.rpc('leaderboard', params: {'period': 'day', 'solo_siguiendo': true}),
            db.from('profiles').select('placer_desbloqueado, genero, cagadas').eq('id', _yo).maybeSingle(),
            conSecretas
                ? db.rpc('ranking_placer', params: {'period': _periodo, 'solo_siguiendo': _soloSiguiendo}) as Future<dynamic>
                : Future<dynamic>.value(),
          ).wait);
      final abierto = yo?['placer_desbloqueado'] == true;
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _filas = List<Map<String, dynamic>>.from(data);
        _hoy = List<Map<String, dynamic>>.from(hoy);
        _secretoAbierto = abierto;
        if (!abierto) _modoSecreto = false;
        if (secretas != null) _filasSecretas = List<Map<String, dynamic>>.from(secretas);
        _misCagadas = (yo?['cagadas'] as num?)?.toInt() ?? _misCagadas;
        if (yo != null && yo['genero'] != miGenero) guardarGenero(yo['genero']);
      });
      if (abierto) secretoAbierto.value = true;
      if (!widget.trono) return;
      _cargarTrono();
      reprogramarRecordatorio(yaCagoHoy: _miHoy > 0).catchError((_) {});
      reprogramarCierres().catchError((_) {});
      actualizarWidget(_miHoy).catchError((_) {});
      refrescarRanking(db).catchError((_) {});
    } catch (e) {
      // Si fue la red, se queda lo que ya había y se recarga al volver a la app.
      if (pedido == _pedido && (spinner || !esDeRed(e))) _mensaje(textoError(e), error: true);
    } finally {
      if (mounted && pedido == _pedido) setState(() => _cargando = false);
    }
  }

  int get _miHoy => (_miFilaHoy?['total'] ?? 0) as int;

  Map<String, dynamic>? get _miFilaHoy => _hoy.where((r) => r['user_id'] == _yo).firstOrNull;

  int get _miPuesto => _filas.indexWhere((r) => r['user_id'] == _yo);

  /// "#2 de la semana" para la imagen de la racha, según lo que está viendo.
  String? get _miLugar {
    final i = _miPuesto;
    if (i < 0) return null;
    final cual = switch (_periodo) {
      'week' => tr('de la semana', 'this week'),
      'month' => tr('del mes', 'this month'),
      _ => tr('del año', 'this year'),
    };
    return _soloSiguiendo ? tr('#${i + 1} $cual entre amigos', '#${i + 1} $cual among friends') : '#${i + 1} $cual';
  }

  /// [animacion] es la del botón: la racha y las preguntas salen cuando el mojón ya cayó.
  Future<void> _cague(Future<void> animacion) async {
    if (_enviando) return;
    HapticFeedback.mediumImpact();
    setState(() => _enviando = true);
    try {
      final Map<String, dynamic> nueva;
      try {
        nueva = await _insertarCagada();
      } finally {
        if (mounted) setState(() => _enviando = false);
      }
      frescaTrasCagar();
      _mensaje(tr('Registrado 💩', 'Logged 💩'));
      // La racha y el parte salen con la cuenta subida aquí; el ranking se pone al día por detrás.
      final fila = _miFilaHoy;
      if (fila == null) {
        await _cargar(spinner: false);
      } else if (mounted) {
        setState(() {
          fila['total'] = _miHoy + 1;
          _misCagadas++;
        });
        _cargar(spinner: false);
      }
      await animacion;
      if (!mounted) return;
      await mostrarRacha(context, _miHoy, perfil: _miFilaHoy, lugar: _miLugar);
      if (!mounted) return;
      final parte = await pedirParte(context, numero: _misCagadas, secreto: _secretoAbierto);
      if (parte != null) {
        final secreta = _secretoAbierto && (parte.placer != null || parte.etiquetas.isNotEmpty);
        final cambios = {
          'tipo': ?parte.tipo,
          'peso': ?parte.peso,
          if (secreta) ...{'placer': parte.placer, 'etiquetas': parte.etiquetas.toList()},
        };
        if (cambios.isNotEmpty) await conReintento(() => db.from('cagadas').update(cambios).eq('id', nueva['id']));
      }
      // Llegó a un hito o desbloqueó algo: ofrece presumirlo en el chat.
      // El parte puede cumplir una misión.
      _cargarTrono();
      if (mounted) await ofrecerPresumir(context, _misCagadas);
    } on PostgrestException catch (e) {
      // El trigger limitar_cagadas devuelve el mensaje listo para mostrar.
      if (e.hint == 'poceta_tapada') return _pocetaTapada(trServidor(e.message));
      _mensaje(e.hint == 'limite_hora' ? trServidor(e.message) : 'Error: ${trServidor(e.message)}');
    } catch (e) {
      _mensaje(textoError(e), error: true);
    }
  }

  /// Inserta la cagada. Si la red se cae justo después de enviarla, pudo quedar guardada aunque no llegó
  /// la respuesta: si hay una propia de los últimos 2 minutos, cuenta como hecha.
  Future<Map<String, dynamic>> _insertarCagada() async {
    try {
      return await db.from('cagadas').insert({}).select('id').single();
    } catch (e) {
      if (!esDeRed(e)) rethrow;
      final desde = DateTime.now().toUtc().subtract(const Duration(minutes: 2)).toIso8601String();
      final ya = await conReintento(() =>
              db.from('cagadas').select('id').eq('user_id', _yo).gte('created_at', desde).order('created_at', ascending: false).limit(1).maybeSingle())
          .catchError((_) => null);
      if (ya == null) rethrow;
      return ya;
    }
  }

  /// Después de deshacer: el primer deshacer rápido del día es el truquito gratis; desde el segundo, avisa
  /// que la poceta se puede tapar (ver limitar_cagadas en la base).
  Future<String> _textoDeshecho() async {
    try {
      final r = Map<String, dynamic>.from(await db.rpc('poceta_estado') as Map);
      if (r['tapada_hasta'] != null) return tr('Deshecho. Uy... algo se trancó ahí abajo 🪠', 'Undone. Uh oh... something got stuck down there 🪠');
      final n = (r['deshechas_24h'] as num?)?.toInt() ?? 0;
      if (n == 1) return tr('Deshecho. Ese fue tu truquito del día 😏', "Undone. That was your trick of the day 😏");
      if (n >= 2) return tr('Deshecho. Ojo: la poceta ya hace ruidos raros 🪠', 'Undone. Careful: the toilet is making weird noises 🪠');
    } catch (_) {}
    return tr('Deshecho', 'Undone');
  }

  /// Easter egg: de tanto cagar y deshacer se tapó la poceta. La primera vez gana el logro secreto.
  Future<void> _pocetaTapada(String mensaje) async {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    sonar('tapada', variantes: 2);
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('¡SE TAPÓ LA POCETA!', 'THE TOILET IS CLOGGED!')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Emoji('🪠', tamano: 64),
            const SizedBox(height: 12),
            Text(mensaje, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              tr('Un deshacer al día es truquito. Tres ya es plomería.', 'One undo a day is a trick. Three is plumbing.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: paleta(context).textoSuave, fontSize: 13),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Voy a buscar el destapacaños', "I'll go get the plunger")),
          ),
        ],
      ),
    );
    if (mounted) await ganarLogro(context, 'poceta_tapada');
  }

  Future<void> _deshacer() async {
    if (_deshaciendo) return;
    setState(() => _deshaciendo = true);
    try {
      final ultima = await db
          .from('cagadas')
          .select('id')
          .eq('user_id', _yo)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (ultima == null) return _mensaje(tr('No hay nada que deshacer', 'Nothing to undo'));
      await db.from('cagadas').delete().eq('id', ultima['id']);
      sonar('deshecho');
      _mensaje(await _textoDeshecho());
      cargarFresca();
      await _cargar(spinner: false);
    } catch (e) {
      _mensaje(textoError(e), error: true);
    } finally {
      if (mounted) setState(() => _deshaciendo = false);
    }
  }

  void _mensaje(String texto, {bool error = false}) {
    if (!mounted) return;
    if (error) sonar('error');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  /// Texto del aviso del día comparado con la gente que sigues.
  String? get _avisoDelDia {
    if (_hoy.isEmpty) return null;
    final lider = _hoy.first;
    final mio = _miHoy;
    final n = lider['total'] as int;
    if (_hoy.length == 1) return tr('Sigue a tus amigos para competir', 'Follow your friends to compete');
    if (n == 0) return tr('Nadie ha cagado hoy. Sé el primero 💩', "Nobody has pooped today. Be the first 💩");
    if (lider['user_id'] == _yo || mio == n) return tr('Vas ganando hoy 👑', "You're winning today 👑");
    return tr(
      '${lider['username']} cagó $n ${n == 1 ? 'vez' : 'veces'} hoy... vas perdiendo',
      "${lider['username']} pooped $n ${n == 1 ? 'time' : 'times'} today... you're losing",
    );
  }

  void _cargarTrono() {
    tronoResumen().then((r) {
      if (mounted) setState(() => _resumen = r);
    }, onError: (_) {});
    misionesHoy().then((m) {
      if (mounted) setState(() => _misiones = m);
    }, onError: (_) {});
    retosVivosHoy().then((r) {
      if (mounted) setState(() => _retos = r);
    }, onError: (_) {});
  }

  /// Cobra el sobre de las 3 misiones. Con el lado secreto ofrece ir a abrirlo.
  Future<void> _cobrar() async {
    if (_cobrando) return;
    setState(() => _cobrando = true);
    try {
      await cobrarMisiones();
      if (!mounted) return;
      if (_secretoAbierto) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(tr('Sobre cobrado. Está en el lado secreto.', 'Pack claimed. It is on the secret side.')),
            action: SnackBarAction(label: tr('IR', 'GO'), onPressed: _irAlSecreto),
          ));
      } else {
        _mensaje(tr('Cobrado. Algún día sabrás qué era.', "Claimed. Someday you'll know what it was."));
      }
    } on PostgrestException catch (e) {
      _mensaje(trServidor(e.message));
    } catch (e) {
      _mensaje(textoError(e), error: true);
    } finally {
      if (mounted) setState(() => _cobrando = false);
      _cargarTrono();
    }
  }

  void _irAlSecreto() {
    if (!_paginas.hasClients) return;
    if (movimiento(context) == Movimiento.nada) return _paginas.jumpToPage(1);
    _paginas.animateToPage(1, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  void _abrir(Widget pantalla) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => pantalla)).then((_) => _cargar(spinner: false));

  /// Lo encontró en otra pantalla (la esquina de YO): aparece el 🤫 sin esperar a recargar.
  void _alAbrirSecreto() {
    if (mounted && secretoAbierto.value && !_secretoAbierto) setState(() => _secretoAbierto = true);
  }

  void _cambiarModo() {
    HapticFeedback.selectionClick();
    setState(() {
      _modoSecreto = !_modoSecreto;
      _vueltas++;
    });
    if (_modoSecreto) _cargar(spinner: _filasSecretas.isEmpty);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.trono) return _cuerpo(context);
    // El modo secreto pone toda la pestaña en negro y dorado, con un fundido al cambiar.
    return AnimatedSwitcher(
      duration: movimiento(context) == Movimiento.nada ? Duration.zero : const Duration(milliseconds: 280),
      child: _modoSecreto
          ? Theme(
              key: const ValueKey('secreto'),
              data: tema(Brightness.dark),
              child: Builder(builder: (context) => ColoredBox(color: paleta(context).fondo, child: _cuerpo(context))),
            )
          : KeyedSubtree(key: const ValueKey('normal'), child: _cuerpo(context)),
    );
  }

  Widget _cuerpo(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final p = paleta(context);
    // Fuera del podio, su puesto queda fijo abajo con cuánto le falta para el de arriba.
    final puesto = _cargando ? -1 : _miPuesto;
    final barra = !widget.trono && !_modoSecreto && puesto >= 3;
    final conPaginas = widget.trono && _secretoAbierto;

    final lista = RefreshIndicator(
      onRefresh: () {
        if (!widget.trono && _juegoActual != 0) setState(() => _vueltaImperio++);
        return _cargar();
      },
      child: ListView(
        padding: conBordeAbajo(context, EdgeInsets.fromLTRB(16, 12, 16, barra ? 96 : (conPaginas ? 48 : 32))),
        children: [
          Row(
            children: [
              Expanded(
                child: widget.trono
                    ? TituloTrono(texto: tr('Rey Cagón', 'King of the Throne'), estilo: texto.headlineSmall)
                    : Text(tr('Ranking', 'Leaderboard'), style: texto.headlineSmall),
              ),
              IconButton.outlined(
                icon: const Icon(Icons.person_add_alt_1),
                tooltip: tr('Buscar amigos', 'Find friends'),
                onPressed: () => _abrir(const PantallaBuscarAmigos()),
              ),
              if (widget.trono) ...[
                const SizedBox(width: 8),
                const BotonAvisos(),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (widget.trono) ..._trono(texto) else ..._ranking(),
          const SizedBox(height: 28),
          Text(disclaimer, style: texto.bodySmall?.copyWith(color: p.textoSuave)),
        ],
      ),
    );
    final normal = barra
        ? Stack(
            children: [
              lista,
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _BarraTu(puesto: puesto + 1, fila: _filas[puesto], arriba: _filas[puesto - 1]),
              ),
            ],
          )
        : lista;

    return SafeArea(
      child: Stack(
        children: [
          if (conPaginas) ...[
            PageView(
              controller: _paginas,
              onPageChanged: (i) {
                setState(() => _pagina = i);
                MusicaApp.secreto(i == 1);
              },
              children: [_SigueViva(child: normal), const LadoSecreto()],
            ),
            Positioned(left: 0, right: 0, bottom: 12, child: IgnorePointer(child: _Puntitos(actual: _pagina, total: 2))),
          ] else
            normal,
          if (widget.trono) _secreto,
        ],
      ),
    );
  }

  /// La pantalla de cagar: la barra CAGUÉ, la cuadrícula, las misiones del día y tu puesto de la semana.
  List<Widget> _trono(TextTheme texto) {
    final aviso = _avisoDelDia;
    final puesto = _cargando ? -1 : _miPuesto;
    final misiones = _misiones;
    final retos = _retos;
    final p = paleta(context);
    return [
      // La mosca vuela arriba y abajo de la barra (ver trono_vivo.dart); tocarla nunca registra nada.
      _AnchoCompleto(
        alto: _BotonCague.alto + ZonaMosca.franja * 2,
        child: ZonaMosca(
          barra: _BotonCague.alto,
          child: Respira(activo: !_cargando && _miHoy == 0, child: _BotonCague(onTap: _cague, ocupado: _enviando)),
        ),
      ),
      Center(
        child: TextButton.icon(
          onPressed: _deshaciendo ? null : _deshacer,
          icon: const Icon(Icons.undo, size: 18),
          label: Text(tr('DESHACER LA ÚLTIMA', 'UNDO THE LAST ONE')),
        ),
      ),
      const SizedBox(height: 4),
      Aparece(
        child: CuadriculaTrono(
          hoy: _miHoy,
          racha: _resumen?.racha,
          semana: _resumen?.semana,
          puesto: puesto,
          retos: retos?.vivos,
          meRetaron: retos?.meRetaron ?? false,
          alCagadon: () => _abrir(const PantallaCagadon()),
        ),
      ),
      if (aviso != null) ...[
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: aviso.endsWith(tr('vas perdiendo', "you're losing")) ? const Color(0xFFB3261E) : acento),
              const SizedBox(width: 8),
              Expanded(child: TextoConEmojis(aviso, style: texto.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: p.texto))),
            ],
          ),
        ),
      ],
      const SizedBox(height: 8),
      FraseDelTrono(hoy: _miHoy),
      if (misiones != null) ...[
        const SizedBox(height: 20),
        MisionesDeHoy(misiones: misiones),
        const SizedBox(height: 10),
        BotonMisiones(misiones: misiones, cobrando: _cobrando, misterio: !_secretoAbierto, alCobrar: _cobrar),
      ],
      const SizedBox(height: 12),
      const TarjetaOrdenaAvisos(),
      if (puesto >= 0)
        Aparece(
          orden: 3,
          child: Rebote(
            child: _TarjetaPuesto(
              puesto: puesto + 1,
              fila: _filas[puesto],
              arriba: puesto == 0 ? null : _filas[puesto - 1],
              solo: _filas.length <= 1,
              onTap: _filas.length <= 1 ? () => _abrir(const PantallaBuscarAmigos()) : widget.onVerRanking,
            ),
          ),
        ),
    ];
  }

  /// CAGADAS o IMPERIO: qué ranking muestra la pestaña.
  Widget _juego() => SegmentedButton<int>(
        key: const Key('ranking_juego'),
        segments: [
          ButtonSegment(value: 0, icon: const Emoji('💩', tamano: 18), label: _UnaLinea(tr('CAGADAS', 'POOPS'))),
          ButtonSegment(value: 1, icon: const Emoji('🏭', tamano: 18), label: _UnaLinea(tr('IMPERIO', 'EMPIRE'))),
        ],
        selected: {_juegoActual},
        showSelectedIcon: false,
        style: _compacto,
        onSelectionChanged: (s) => rankingImperio.value = s.first == 1,
      );

  /// El ranking: cagadas (periodo, alcance, podio y la tabla) o el Imperio.
  List<Widget> _ranking() {
    final maximo = _filas.isEmpty ? 0 : _filas.first['total'] as int;
    if (rankingImperio.value) {
      return [
        _juego(),
        const SizedBox(height: 8),
        _alcance(),
        const SizedBox(height: 10),
        RankingImperio(soloAmigos: _soloSiguiendo, vuelta: _vueltaImperio, alTocar: (id) => _abrir(PantallaPerfil(usuarioId: id))),
      ];
    }
    return [
      _juego(),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(child: _periodos()),
          // Solo lo ve quien tiene el secreto.
          if (_secretoAbierto) ...[
            const SizedBox(width: 8),
            _BotonSecreto(activo: _modoSecreto, onTap: _cambiarModo),
          ],
        ],
      ),
      const SizedBox(height: 8),
      _alcance(),
      const SizedBox(height: 10),
      ContadorCierre(periodo: _periodo),
      if (_modoSecreto) ...[
        const SizedBox(height: 10),
        _cuentas(),
      ],
      if (_cargando)
        const Padding(padding: EdgeInsets.all(32), child: Cargando())
      else if (_modoSecreto)
        ..._rankingSecreto()
      else ...[
        // Al cambiar de periodo o de alcance, el podio y la tabla se funden en vez de saltar.
        AnimatedSwitcher(
          duration: movimiento(context) == Movimiento.nada ? Duration.zero : const Duration(milliseconds: 260),
          child: Column(
            key: ValueKey('$_periodo$_soloSiguiendo'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _volteo(_Podio(
                filas: _filas.take(3).toList(),
                yo: _yo,
                onTap: (id) => _abrir(PantallaPerfil(usuarioId: id)),
              )),
              if (_filas.length > 3)
                _Tabla(
                  filas: _filas.skip(3).toList(),
                  desde: 4,
                  yo: _yo,
                  maximo: maximo,
                  onTap: (id) => _abrir(PantallaPerfil(usuarioId: id)),
                ),
            ],
          ),
        ),
        if (_soloSiguiendo && _filas.length <= 1) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: Emoji('🚽', tamano: 64)),
                  const SizedBox(height: 8),
                  Text(tr('Estás cagando solo. Sigue a tus amigos para competir.',
                      "You're pooping alone. Follow your friends to compete."), textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ],
      ],
    ];
  }

  Widget _periodos() => SegmentedButton<String>(
        segments: [
          for (final e in periodos.entries)
            ButtonSegment(value: e.key, label: _UnaLinea(e.value.toUpperCase())),
        ],
        selected: {_periodo},
        showSelectedIcon: false,
        style: _compacto,
        onSelectionChanged: (s) {
          setState(() => _periodo = s.first);
          _cargar();
        },
      );

  /// SOLO MIS AMIGOS o TODOS.
  Widget _alcance() {
    Widget chip(bool solo, String texto) => ChoiceChip(
          label: Text(texto),
          labelStyle: TextStyle(color: _soloSiguiendo == solo ? acentoTexto : null, fontWeight: FontWeight.w800, letterSpacing: 1),
          selected: _soloSiguiendo == solo,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (_) {
            if (_soloSiguiendo == solo) return;
            setState(() => _soloSiguiendo = solo);
            _cargar();
          },
        );
    return Row(
      children: [
        chip(true, tr('SOLO MIS AMIGOS', 'FRIENDS ONLY')),
        const SizedBox(width: 8),
        chip(false, tr('TODOS', 'EVERYONE')),
      ],
    );
  }

  /// PLACENTERAS o DESTRUCTIVAS: lo que cuenta el ranking secreto.
  Widget _cuentas() => SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'placenteras', icon: iconoPlacer(7, tamano: 20), label: _UnaLinea(tr('PLACENTERAS', 'PLEASURABLE'))),
          ButtonSegment(value: 'destructivas', icon: iconoPlacer(1, tamano: 20), label: _UnaLinea(tr('DESTRUCTIVAS', 'DESTRUCTIVE'))),
        ],
        selected: {_cuenta},
        showSelectedIcon: false,
        style: _compacto,
        onSelectionChanged: (s) => setState(() {
          _cuenta = s.first;
          _vueltas++;
        }),
      );

  /// El mismo podio y la misma tabla, ordenados por cagadas calificadas, con el chisme del líder.
  List<Widget> _rankingSecreto() {
    final filas = [
      for (final f in _filasSecretas) {...f, 'total': ((f[_cuenta] as num?) ?? 0).toInt()},
    ]..sort((a, b) {
        final orden = (b['total'] as int).compareTo(a['total'] as int);
        return orden != 0 ? orden : ((b['calificadas'] as num?) ?? 0).compareTo((a['calificadas'] as num?) ?? 0);
      });
    final maximo = filas.isEmpty ? 0 : filas.first['total'] as int;
    final lider = filas.firstOrNull;
    return [
      if (lider != null && (lider['total'] as int) > 0) ...[
        const SizedBox(height: 12),
        _Chisme(fila: lider, cuenta: _cuenta, esMio: lider['user_id'] == _yo),
      ],
      _volteo(_Podio(
        filas: filas.take(3).toList(),
        yo: _yo,
        onTap: (id) => _abrir(PantallaPerfil(usuarioId: id)),
      )),
      if (filas.length > 3)
        _Tabla(
          filas: filas.skip(3).toList(),
          desde: 4,
          yo: _yo,
          maximo: maximo,
          onTap: (id) => _abrir(PantallaPerfil(usuarioId: id)),
        ),
      if (filas.length <= 1) ...[
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr('Aquí solo salen los que también saben el secreto. No lo cuentes por ahí.',
                  "Only people who know the secret show up here. Don't spread it."),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    ];
  }

  /// Después de cambiar de modo (o de cuenta) el podio entra dando media vuelta, una sola vez.
  Widget _volteo(Widget podio) {
    final voltear = _vueltas != _vueltasVistas;
    if (voltear) WidgetsBinding.instance.addPostFrameCallback((_) => _vueltasVistas = _vueltas);
    if (movimiento(context) != Movimiento.completo) return podio;
    return TweenAnimationBuilder<double>(
      key: ValueKey('podio-$_modoSecreto-$_cuenta'),
      tween: Tween(begin: voltear ? pi / 2 : 0, end: 0),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutBack,
      child: podio,
      builder: (context, angulo, child) => Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, .0012)
          ..rotateX(angulo),
        child: child,
      ),
    );
  }
}

/// El 🤫 junto al periodo: cuadrado, borde fino, negro y dorado cuando está prendido.
class _BotonSecreto extends StatelessWidget {
  const _BotonSecreto({required this.activo, required this.onTap});

  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    return Tooltip(
      message: tr('Ranking secreto', 'Secret leaderboard'),
      child: Semantics(
        button: true,
        toggled: activo,
        label: tr('Ranking secreto', 'Secret leaderboard'),
        child: Material(
          color: activo ? acentoTexto : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radio),
            side: BorderSide(color: activo ? acento : p.bordeFuerte),
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
            child: const SizedBox.square(dimension: 40, child: Center(child: Emoji('🤫', tamano: 20))),
          ),
        ),
      ),
    );
  }
}

/// Lo que se dice del primero del ranking secreto: su mojón, cuántas lleva y su promedio.
class _Chisme extends StatelessWidget {
  const _Chisme({required this.fila, required this.cuenta, required this.esMio});

  final Map<String, dynamic> fila;
  final String cuenta;
  final bool esMio;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final texto = Theme.of(context).textTheme;
    final n = fila['total'] as int;
    final promedio = fila['promedio'];
    final buenas = cuenta == 'placenteras';
    final cosa = buenas
        ? tr(n == 1 ? 'placentera' : 'placenteras', n == 1 ? 'pleasurable one' : 'pleasurable ones')
        : tr(n == 1 ? 'destructiva' : 'destructivas', n == 1 ? 'destructive one' : 'destructive ones');
    final dicho = esMio
        ? tr('Dicen que vas punteando con $n $cosa', "Word is you're leading with $n $cosa")
        : tr('Dicen que ${fila['username']} va punteando con $n $cosa', "Word is ${fila['username']} is leading with $n $cosa");
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: p.tarjeta, border: Border.all(color: acento)),
      child: Row(
        children: [
          // La cara va con lo que se cuenta, no con el promedio general: si no, el mismo líder sale
          // igual en PLACENTERAS y en DESTRUCTIVAS.
          MojonDelMomento(
            placer: buenas ? 6 : 2,
            etiquetas: buenas ? const {'placentera', 'virtuosa'} : const {'ardiente', 'dolorosa'},
            tamano: 56,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Rotulo(tr('El chisme', 'The gossip')),
                const SizedBox(height: 4),
                Text(dicho, style: texto.bodyLarge?.copyWith(fontWeight: FontWeight.w700, color: p.texto)),
                if (promedio != null) ...[
                  const SizedBox(height: 2),
                  Text(tr('Nota general $promedio: ${etiquetaPromedio(promedio)}', 'Overall score $promedio: ${etiquetaPromedio(promedio)}'),
                      style: numeros(context, tamano: 13, weight: FontWeight.w700, color: acento)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// La barra amarilla CAGUÉ; al apretarla se aplasta y cambia de color. Según el teléfono el
/// mojón vuela a un inodoro, da un brinco dentro de la barra o no se mueve (ver animaciones.dart).
class _BotonCague extends StatefulWidget {
  const _BotonCague({required this.onTap, this.ocupado = false});

  /// Recibe la animación para esperarla antes de abrir lo que sigue.
  final void Function(Future<void> animacion) onTap;

  /// Hay una cagada enviándose: otro toque no hace nada.
  final bool ocupado;

  static const alto = 114.0;

  @override
  State<_BotonCague> createState() => _BotonCagueState();
}

class _BotonCagueState extends State<_BotonCague> with SingleTickerProviderStateMixin {
  bool _apretado = false;
  // Completo: el mojón se esconde mientras vuela y vuelve con rebote. Simple: brinca en su sitio.
  bool _volando = false;
  bool _vuelve = false;
  // Pujo eterno (mantener apretado, trono_vivo.dart): ese toque no registra la cagada.
  bool _pujo = false;
  // El mojón: de ahí salen el efecto de la tienda y el vuelo al inodoro.
  final _llave = GlobalKey();
  late final _brinco = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void dispose() {
    _brinco.dispose();
    super.dispose();
  }

  Future<void> _rebotar() => _brinco.forward(from: 0).orCancel.catchError((_) {});

  void _tocar() {
    if (_pujo) {
      _pujo = false;
      return;
    }
    if (widget.ocupado) return;
    final caja = _llave.currentContext?.findRenderObject() as RenderBox?;
    final nivel = movimiento(context);
    // El efecto de la tienda de estilo va primero: queda debajo del inodoro y no lo espera nadie.
    if (caja != null && caja.hasSize) lanzarEfectoCague(context, boton: caja.localToGlobal(Offset.zero) & caja.size);
    final Future<void> animacion;
    if (nivel == Movimiento.nada) {
      sonar('cague', variantes: 3);
      animacion = Future.value();
    } else if (nivel == Movimiento.completo && caja != null && caja.hasSize && !_volando) {
      animacion = _alInodoro(caja.localToGlobal(Offset.zero) & caja.size);
    } else {
      _vuelve = false;
      sonar('cague', variantes: 3);
      animacion = _rebotar();
    }
    widget.onTap(animacion);
  }

  Future<void> _alInodoro(Rect boton) async {
    setState(() => _volando = true);
    await tirarAlInodoro(context, boton: boton, secreto: false, alSalpicar: () {
      if (!mounted) return;
      setState(() {
        _volando = false;
        _vuelve = true;
      });
      _rebotar();
    });
  }

  /// El mojón del botón con lo que le toque: escondido, volviendo o brincando.
  Widget _mojon(Widget mojon) {
    if (_volando) return Opacity(opacity: 0, child: mojon);
    return AnimatedBuilder(
      animation: _brinco,
      child: mojon,
      builder: (context, child) {
        final t = _brinco.value;
        if (_vuelve) return Transform.scale(scale: Curves.elasticOut.transform(t), child: child);
        final arco = sin(pi * t);
        // Sube, se estira en el aire y se aplasta un poco al caer.
        return Transform.translate(
          offset: Offset(0, -34 * arco),
          child: Transform.scale(scaleX: 1 - .08 * arco, scaleY: 1 + .1 * arco, child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final nivel = movimiento(context);
    // Al apretar se invierte: amarillo pasa a color del texto y las letras al del fondo.
    final barra = AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      height: _BotonCague.alto,
      width: double.infinity,
      color: _apretado ? p.texto : acento,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 4, top: -18, child: KeyedSubtree(key: _llave, child: _mojon(const Emoji('💩', tamano: 120)))),
          Positioned.fill(
            left: 136,
            right: 12,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(tr('CAGUÉ', 'I POOPED'),
                      style: TextStyle(color: _apretado ? p.fondo : acentoTexto, fontSize: 46, fontWeight: FontWeight.w900, height: 1, letterSpacing: 1)),
                ),
                const SizedBox(height: 6),
                Text(tr('mantén para pujar', 'hold to push'),
                    style: numeros(context, tamano: 12, color: (_apretado ? p.fondo : acentoTexto).withValues(alpha: .75))),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      label: tr('Cagué', 'I pooped'),
      child: GestureDetector(
        onTapDown: (_) {
          HapticFeedback.selectionClick();
          setState(() {
            _apretado = true;
            _pujo = false;
          });
        },
        onTapUp: (_) => setState(() => _apretado = false),
        onTapCancel: () => setState(() => _apretado = false),
        onTap: _tocar,
        child: Pujo(
          alPujar: () => _pujo = true,
          child: nivel == Movimiento.nada
              ? AnimatedScale(scale: _apretado ? 0.97 : 1, duration: const Duration(milliseconds: 100), child: barra)
              // Se aplasta al apretar y al soltar vuelve; en completo, gelatina.
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: _apretado ? 1 : 0),
                  duration: Duration(milliseconds: _apretado ? 90 : (nivel == Movimiento.completo ? 650 : 160)),
                  curve: _apretado || nivel != Movimiento.completo ? Curves.easeOut : Curves.elasticOut,
                  child: barra,
                  builder: (context, t, child) =>
                      Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(1 + .01 * t, 1 - .08 * t, 1), child: child),
                ),
        ),
      ),
    );
  }
}

/// Ranking como tabla, del 4 para abajo. Cada fila tiene una barra relativa al líder.
class _Tabla extends StatelessWidget {
  const _Tabla({required this.filas, this.desde = 1, required this.yo, required this.maximo, required this.onTap});

  final List<Map<String, dynamic>> filas;
  // Puesto de la primera fila: las de arriba van en el podio.
  final int desde;
  final String yo;
  final int maximo;
  final void Function(String usuarioId) onTap;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    return Container(
      decoration: BoxDecoration(color: p.tarjeta, border: Border.all(color: p.borde)),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const SizedBox(width: 44, child: Rotulo('#')),
                Expanded(child: Rotulo(tr('Amigo', 'Friend'))),
                const Rotulo('Total'),
              ],
            ),
          ),
          for (final (i, f) in filas.indexed) ...[
            Divider(color: i == 0 ? p.bordeFuerte : p.borde),
            _Entrada(
              key: ValueKey(f['user_id']),
              orden: i,
              child: Rebote(escala: .98, child: _FilaTabla(puesto: desde + i, fila: f, esMio: f['user_id'] == yo, maximo: maximo, onTap: () => onTap(f['user_id']))),
            ),
          ],
        ],
      ),
    );
  }
}

/// Los tres primeros en escalones: el 2 a la izquierda, el 1 en el medio y el 3 a la derecha.
class _Podio extends StatelessWidget {
  const _Podio({required this.filas, required this.yo, required this.onTap});

  // Hasta tres, en orden.
  final List<Map<String, dynamic>> filas;
  final String yo;
  final void Function(String usuarioId) onTap;

  static const _alturas = [150.0, 116.0, 88.0];

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final quieto = movimiento(context) == Movimiento.nada;
    Widget columna(int i) {
      if (i >= filas.length) return const Expanded(child: SizedBox());
      final f = filas[i];
      final uno = i == 0;
      final mio = f['user_id'] == yo;
      final colorTexto = uno ? acentoTexto : p.texto;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(f['user_id']),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // La corona cae cuando el escalón del 1º ya casi llegó arriba.
              if (uno) ...[const Cae(retraso: Duration(milliseconds: 550), child: Emoji('👑', tamano: 26)), const SizedBox(height: 2)],
              Avatar(f, tamano: uno ? 64 : 50),
              const SizedBox(height: 6),
              Text(
                mio ? tr('TÚ', 'YOU') : f['username'],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.texto),
              ),
              const SizedBox(height: 6),
              // El escalón crece desde el piso.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: _alturas[i]),
                duration: quieto ? Duration.zero : Duration(milliseconds: 500 + 120 * (2 - i)),
                curve: Curves.easeOutCubic,
                builder: (context, alto, child) => Container(
                  height: alto,
                  clipBehavior: Clip.hardEdge,
                  decoration: BoxDecoration(
                    color: uno ? acento : p.tarjeta,
                    border: Border(
                      top: BorderSide(color: p.bordeFuerte, width: uno ? 2 : 1),
                      left: BorderSide(color: p.bordeFuerte),
                      right: BorderSide(color: p.bordeFuerte),
                    ),
                  ),
                  child: child,
                ),
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('#${i + 1}', style: numeros(context, tamano: 13, weight: FontWeight.w900, color: uno ? acentoTexto : p.textoSuave)),
                        Contador(f['total'] as int, estilo: numeros(context, tamano: 30, weight: FontWeight.w900, color: colorTexto)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.bordeFuerte, width: 2))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [columna(1), const SizedBox(width: 8), columna(0), const SizedBox(width: 8), columna(2)],
        ),
      ),
    );
  }
}

/// La cuadrícula 2x2 del trono: RACHA, SEMANA, HOY y CAGADÓN. Pura: recibe los datos (null = cargando).
class CuadriculaTrono extends StatelessWidget {
  const CuadriculaTrono({
    super.key,
    required this.hoy,
    required this.racha,
    required this.semana,
    required this.puesto,
    required this.retos,
    required this.meRetaron,
    required this.alCagadon,
  });

  static const _rampage = 5;

  final int hoy;
  final int? racha;
  final int? semana;

  /// Puesto de la semana empezando en 0; -1 si no se sabe.
  final int puesto;
  final int? retos;
  final bool meRetaron;
  final VoidCallback alCagadon;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    // Con 6 o más el cuadro HOY entra en modo nuclear (HEXA POOP, lib/nuclear.dart).
    final nuclear = hoy >= rachaHexa;
    final grande = numeros(context, tamano: 40, weight: FontWeight.w900, color: p.texto);
    final hoyCuadro = _Cuadro(
      rotulo: tr('HOY', 'TODAY'),
      emoji: nuclear ? '☢️' : '💩',
      borde: nuclear ? verdeNuclear : null,
      valor: Pop(valor: hoy, alineacion: Alignment.centerLeft, child: Contador(hoy, estilo: grande)),
      pie: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Cinco barras hasta RAMPAGE y una sexta, la nuclear, con borde verde aunque esté vacía.
          Row(
            children: [
              for (var i = 0; i < rachaHexa; i++) ...[
                if (i > 0) SizedBox(width: i == _rampage ? 5 : 3),
                Expanded(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: i < hoy ? 1 : 0),
                    duration: movimiento(context) == Movimiento.nada ? Duration.zero : Duration(milliseconds: 300 + 90 * i),
                    curve: Curves.easeOut,
                    builder: (context, t, _) => Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: nuclear ? (i == _rampage ? verdeNuclear : amarilloNuclear) : Color.lerp(p.suave, acento, t),
                        border: Border.all(color: nuclear || i == _rampage ? verdeNuclear : Color.lerp(p.borde, acentoTexto, t)!),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            nuclear
                ? 'HEXA POOP!'
                : nombreRacha(hoy) ??
                    (hoy >= _rampage
                        ? tr('HEXA A ${rachaHexa - hoy}', 'HEXA IN ${rachaHexa - hoy}')
                        : tr('RAMPAGE A ${_rampage - hoy}', 'RAMPAGE IN ${_rampage - hoy}')),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: numeros(context, tamano: 11, weight: FontWeight.w800, color: nuclear ? verdeNuclear : p.textoSuave),
          ),
        ],
      ),
    );
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: _Cuadro(
                rotulo: tr('RACHA', 'STREAK'),
                emoji: '🔥',
                valor: Text(racha == null ? '·' : '$racha', style: grande),
                pie: _pie(context, tr('días seguidos', 'days in a row')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Cuadro(
                rotulo: tr('SEMANA', 'WEEK'),
                emoji: switch (puesto) { 0 => '🥇', 1 => '🥈', 2 => '🥉', _ => '📅' },
                valor: Text(semana == null ? '·' : '$semana', style: grande),
                pie: _pie(context, tr('últimos 7 días', 'last 7 days')),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: hoyCuadro),
            const SizedBox(width: 10),
            Expanded(
              child: _Cuadro(
                rotulo: tr('CAGADÓN', 'POOPOFF'),
                emoji: '⚔️',
                borde: meRetaron ? acento : null,
                onTap: alCagadon,
                valor: Text(retos == null ? '·' : '$retos', style: grande),
                pie: _pie(
                  context,
                  meRetaron
                      ? tr('te retaron', 'you got challenged')
                      : (retos ?? 0) > 0
                          ? tr('en vivo', 'live')
                          : tr('reta a un amigo', 'challenge a friend'),
                  color: meRetaron ? p.acento : null,
                ),
              ),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _pie(BuildContext context, String texto, {Color? color}) => Text(texto,
      maxLines: 1, overflow: TextOverflow.ellipsis, style: numeros(context, tamano: 11, weight: FontWeight.w700, color: color ?? paleta(context).textoSuave));
}

/// Una tarjeta de la cuadrícula: rótulo, número grande, pie y el emoji grande recortado en la esquina.
class _Cuadro extends StatelessWidget {
  const _Cuadro({required this.rotulo, required this.emoji, required this.valor, required this.pie, this.borde, this.onTap});

  final String rotulo;
  final String emoji;
  final Widget valor;
  final Widget pie;
  final Color? borde;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    return Material(
      color: p.tarjeta,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radio),
        side: BorderSide(color: borde ?? p.bordeFuerte, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 128),
          child: Stack(
            children: [
              Positioned(right: -14, bottom: -18, child: ExcludeSemantics(child: Opacity(opacity: .9, child: Emoji(emoji, tamano: 72)))),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Rotulo(rotulo),
                    const SizedBox(height: 2),
                    valor,
                    const SizedBox(height: 4),
                    // El pie no pisa el emoji de la esquina.
                    Padding(padding: const EdgeInsets.only(right: 40), child: pie),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Saca a la barra CAGUÉ del margen de 16 de la lista: ocupa todo el ancho de la pantalla.
class _AnchoCompleto extends StatelessWidget {
  const _AnchoCompleto({required this.alto, required this.child});

  final double alto;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: alto,
        child: LayoutBuilder(
          builder: (context, c) => OverflowBox(minWidth: c.maxWidth + 32, maxWidth: c.maxWidth + 32, child: child),
        ),
      );
}

/// Mantiene viva la página del trono mientras se mira el lado secreto (no pierde el scroll).
class _SigueViva extends StatefulWidget {
  const _SigueViva({required this.child});

  final Widget child;

  @override
  State<_SigueViva> createState() => _SigueVivaState();
}

class _SigueVivaState extends State<_SigueViva> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Puntitos de página: el actual es una rayita del color de acento.
class _Puntitos extends StatelessWidget {
  const _Puntitos({required this.actual, required this.total});

  final int actual;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < total; i++)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == actual ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == actual ? p.acento : p.borde, borderRadius: BorderRadius.circular(radio)),
          ),
      ],
    );
  }
}

/// Tu puesto de la semana en el trono. El toque lleva al ranking, o a buscar amigos si estás solo.
class _TarjetaPuesto extends StatelessWidget {
  const _TarjetaPuesto({required this.puesto, required this.fila, required this.arriba, required this.solo, required this.onTap});

  final int puesto;
  final Map<String, dynamic> fila;
  final Map<String, dynamic>? arriba;
  final bool solo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final String detalle;
    if (solo) {
      detalle = tr('Estás cagando solo · busca amigos', "You're pooping alone · find friends");
    } else if (arriba == null) {
      detalle = tr('Vas ganando la semana', "You're winning the week");
    } else {
      final falta = (arriba!['total'] as int) - (fila['total'] as int);
      final quien = arriba!['username'];
      detalle = falta == 0 ? tr('Empatado con $quien', 'Tied with $quien') : tr('A $falta de $quien', '$falta behind $quien');
    }
    return Material(
      color: p.tarjeta,
      shape: Border.all(color: p.borde),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Emoji('👑', tamano: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('#$puesto de la semana', '#$puesto this week'),
                        style: numeros(context, tamano: 15, weight: FontWeight.w900, color: p.texto)),
                    Text(detalle,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textoSuave, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: p.textoSuave),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarraTu extends StatelessWidget {
  const _BarraTu({required this.puesto, required this.fila, required this.arriba});

  final int puesto;
  final Map<String, dynamic> fila;
  final Map<String, dynamic> arriba;

  @override
  Widget build(BuildContext context) {
    final falta = (arriba['total'] as int) - (fila['total'] as int);
    final quien = arriba['username'];
    return Container(
      decoration: BoxDecoration(
        color: acento,
        border: Border(top: BorderSide(color: acentoTexto, width: 2)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(puesto.toString().padLeft(2, '0'), style: numeros(context, tamano: 16, weight: FontWeight.w900, color: acentoTexto)),
          ),
          const SizedBox(width: 6),
          Avatar(fila, tamano: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${tr('TÚ', 'YOU')} · ${fila['username']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: acentoTexto, fontWeight: FontWeight.w900, fontSize: 15)),
                Text(
                  falta == 0 ? tr('Empatado con $quien', 'Tied with $quien') : tr('A $falta de $quien', '$falta behind $quien'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: acentoTexto, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${fila['total']}', style: numeros(context, tamano: 20, weight: FontWeight.w900, color: acentoTexto)),
        ],
      ),
    );
  }
}

class _FilaTabla extends StatelessWidget {
  const _FilaTabla({required this.puesto, required this.fila, required this.esMio, required this.maximo, required this.onTap});

  final int puesto;
  final Map<String, dynamic> fila;
  final bool esMio;
  final int maximo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final total = fila['total'] as int;
    final lider = puesto == 1 && total > 0;
    return Material(
      color: esMio ? p.suave : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                color: lider ? acento : null,
                child: Text(puesto.toString().padLeft(2, '0'),
                    style: numeros(context, tamano: 13, weight: FontWeight.w800, color: lider ? acentoTexto : p.textoSuave)),
              ),
              const SizedBox(width: 12),
              Avatar(fila, tamano: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            fila['username'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, fontWeight: esMio ? FontWeight.w800 : FontWeight.w600, color: p.texto),
                          ),
                        ),
                        if (lider) ...[const SizedBox(width: 6), const Emoji('👑', tamano: 18)],
                      ],
                    ),
                    const SizedBox(height: 6),
                    LayoutBuilder(
                      builder: (context, c) => Align(
                        alignment: Alignment.centerLeft,
                        // La barra crece desde cero y se estira o encoge al cambiar de periodo.
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: maximo == 0 ? 0 : c.maxWidth * total / maximo),
                          duration: movimiento(context) == Movimiento.nada ? Duration.zero : const Duration(milliseconds: 600),
                          curve: Curves.easeOutCubic,
                          builder: (context, ancho, _) => Container(height: 3, width: ancho, color: lider ? acento : p.texto),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Contador(total, estilo: numeros(context, tamano: 20, weight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Con animaciones completas, las filas del ranking entran deslizándose una tras otra.
class _Entrada extends StatefulWidget {
  const _Entrada({super.key, required this.orden, required this.child});

  final int orden;
  final Widget child;

  @override
  State<_Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<_Entrada> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  late final _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  Timer? _espera;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted || _espera != null) return;
    if (movimiento(context) != Movimiento.completo) {
      _c.value = 1;
      return;
    }
    // Las primeras diez escalonadas; las de abajo ya no se ven al abrir.
    _espera = Timer(Duration(milliseconds: 45 * min(widget.orden, 10)), () => _c.forward());
  }

  @override
  void dispose() {
    _espera?.cancel();
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _t,
      child: SlideTransition(position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(_t), child: widget.child),
    );
  }
}

final _compacto = SegmentedButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 4),
);

/// Etiqueta de una sola línea que se encoge si no cabe.
class _UnaLinea extends StatelessWidget {
  const _UnaLinea(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(texto, maxLines: 1, softWrap: false),
      );
}
