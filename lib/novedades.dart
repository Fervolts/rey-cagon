import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'animaciones.dart';
import 'emoji.dart';
import 'idioma.dart';
import 'tema.dart';

/// Una línea de novedad: emoji, texto en español y texto en inglés.
typedef Novedad = (String, String, String);

/// Una versión publicada: número, fecha (AAAA-MM-DD) y sus novedades. Solo cosas que se ven jugando.
class VersionNovedades {
  const VersionNovedades(this.version, this.fecha, this.novedades);

  final String version;
  final String fecha;
  final List<Novedad> novedades;
}

/// El historial público, de la más nueva a la más vieja. Al sacar una versión nueva se agrega arriba.
const historialNovedades = <VersionNovedades>[
  VersionNovedades('2.24.1', '2026-12-29', [
    ('🪶', 'La app pesa menos: se descarga más rápido y ocupa menos espacio.', 'The app is lighter: it downloads faster and takes up less space.'),
  ]),
  VersionNovedades('2.24.0', '2026-12-29', [
    ('👑', 'La app ahora se llama Poop King, igual que en Google Play.', 'The app is now called Poop King, just like on Google Play.'),
    ('🎵', 'Ahora hay música: cambia según dónde estés, y el Imperio tiene su propia canción.',
        'There is music now: it changes depending on where you are, and the Empire has its own song.'),
    ('🔊', 'CAGUÉ, las rachas, el Imperio y los botones ahora suenan. Sube, baja o apaga todo en YO, ajustes, Sonido y música.',
        'I POOPED, streaks, the Empire and buttons now have sound. Turn it up, down or off in ME, settings, Sound and music.'),
    ('🎯', 'Las misiones del Imperio ya cuentan tus pujos apenas sales de su pestaña.',
        'Empire missions now count your pushes as soon as you leave its tab.'),
  ]),
  VersionNovedades('2.23.0', '2026-11-14', [
    ('🚽', 'El TRONO es nuevo: CAGUÉ es una barra grande, y arriba ves tu racha de días, tu semana, lo de hoy y tus Cagadones.',
        'The THRONE is new: I POOPED is a big bar, and you see your day streak, your week, today and your Poop-Offs up top.'),
    ('🎯', 'Misiones del día: 3 retos distintos cada día, de cagar, del Baño y del Imperio. Cumple las 3 y te llevas un premio misterioso.',
        'Daily missions: 3 different challenges every day, about pooping, the Bathroom and the Empire. Finish all 3 for a mystery prize.'),
    ('🎮', 'Si haces récord en un minijuego, pégalo en el Baño: sale tu puntaje y tu puesto entre amigos, y los demás pueden tocar JUGAR para ganarte.',
        'Set a record in a minigame and pin it in the Bathroom: it shows your score and your rank among friends, and others can tap PLAY to beat you.'),
    ('🕳️', 'Pega tu Cloaca en el Baño con su puesto en la liga y sus miembros. Quien no tenga Cloaca puede tocar UNIRME y entrar sin pedir el código.',
        'Pin your Cloaca in the Bathroom with its league rank and members. Anyone without a Cloaca can tap JOIN and get in without asking for the code.'),
  ]),
  VersionNovedades('2.21.0', '2026-11-14', [
    ('👑', 'El Baño tiene cara nueva: pestaña MI CLOACA, el TRONO DE HOY con el dibujo con más 💩 del día, y cada autor muestra su título y su racha 🔥.',
        'The Bathroom got a new look: a MY CLOACA tab, TODAY\'S THRONE with the drawing with most 💩 of the day, and every author shows their title and streak 🔥.'),
    ('🎨', 'Pinta mejor: spray, plumón, sello 💩, cuentagotas, rehacer y cualquier color que quieras. Las paletas ORO y CLOACA se ganan jugando.',
        'Paint better: spray, marker, 💩 stamp, eyedropper, redo and any color you want. The GOLD and CLOACA palettes are earned by playing.'),
    ('📌', 'Las rachas, retos de Cagadón y presumidas ahora se pegan en la pared del Baño, y los chats se abren en un panel al lado con sus avisos.',
        'Streaks, Cagadón challenges and brags now get pinned to the Bathroom wall, and chats open in a side panel with their own alerts.'),
  ]),
  VersionNovedades('2.20.0', '2026-11-14', [
    ('🚽', 'El Baño ahora tiene pared: publica lo que quieras con un dibujo hecho con el dedo, dale 💩 a lo que te guste y comenta. Puedes ver todos o solo tus amigos.',
        'The Bathroom now has a wall: post whatever you want with a finger drawing, give 💩 to what you like and comment. See everyone or just your friends.'),
    ('🧻', 'Los chats siguen ahí mismo: están en el botón de arriba a la derecha del Baño.',
        'Chats are still there: they are behind the top right button in the Bathroom.'),
  ]),
  VersionNovedades('2.19.4', '2026-11-13', [
    ('📶', 'Con internet lento la app va mucho mejor: el chat muestra tu mensaje al toque y no se repite, el botón CAGUÉ responde enseguida y las pantallas ya no recargan de más.',
        'The app works much better on slow internet: chat shows your message right away without duplicates, the CAGUÉ button responds instantly and screens no longer reload for nothing.'),
    ('🏰', 'En el Imperio ya no se pierde lo jugado si se cae la señal, y jalar la cadena, mudarte o abdicar ya no fallan por un guardado atrasado.',
        'In the Empire your progress is no longer lost when the signal drops, and pulling the chain, moving or abdicating no longer fail because of a late save.'),
  ]),
  VersionNovedades('2.19.3', '2026-11-05', [
    ('👑', 'Fusión real ya no tiene tope de puntos: juegas hasta que se desborde. Con dos Reyes en la poceta, la poceta crece y los Reyes se buscan solos para la descarga real.',
        'Royal Fusion has no score cap anymore: play until it overflows. With two Kings in the bowl, the bowl grows and the Kings pull together for the royal flush.'),
    ('🧲', 'Nuevo evento en Fusión real: el imán de mojones junta a los iguales por 5 segundos. Y cada descarga real de la partida paga más que la anterior.',
        'New Royal Fusion event: the poo magnet pulls matches together for 5 seconds. And every royal flush in a game pays more than the last one.'),
  ]),
  VersionNovedades('2.19.2', '2026-11-05', [
    ('🪶', 'Los minijuegos gastan mucha menos memoria en teléfonos sencillos (Android Go o con poca RAM): el sonido va más liviano y la música se apaga ahí para que no se cierre el juego.',
        'Minigames use much less memory on basic phones (Android Go or low RAM): sound is lighter and music is turned off there so the game does not close.'),
    ('🔧', 'Si la app se cierra sola, ahora nos enteramos de por qué y lo arreglamos más rápido.',
        'If the app closes by itself, we now find out why and fix it faster.'),
  ]),
  VersionNovedades('2.19.1', '2026-11-05', [
    ('🧩', 'Fusión real ya no tiene reloj: juegas hasta que la poceta se desborda. Cada partida arranca con algunos mojones al azar y el fondo se queda quieto.',
        'Royal Fusion has no timer anymore: you play until the toilet overflows. Every game starts with a few random poops and the background stays still.'),
    ('🪳', 'En Tubería Express, si vas embalado las cucarachas se aplastan solas, sin tener que apretar.',
        'In Pipe Express, if you go fast enough the cockroaches get squashed on their own, no need to hold.'),
    ('📣', 'En el chat de tu Cloaca solo puedes mencionar con @ a los de tu Cloaca, y ellos reciben el aviso.',
        'In your Sewer chat you can only @mention people in your Sewer, and they get notified.'),
    ('⚡', 'La app va más fluida en teléfonos lentos: las animaciones de las pestañas que no ves se paran y los emojis gastan menos memoria.',
        'The app runs smoother on slow phones: animations on tabs you are not looking at stop and emojis use less memory.'),
  ]),
  VersionNovedades('2.19.0', '2026-11-05', [
    ('🎮', 'SALA DE JUEGOS nueva: Tubería Express ahora es surf de barro con el Atasco persiguiéndote, Destapa pasa al baño del estadio con hasta 4 inodoros y Fusión real junta mojones en la poceta hasta llegar al Rey.',
        'New GAME ROOM: Pipe Express is now mud surfing with the Clog chasing you, Unclog moves to the stadium bathroom with up to 4 toilets and Royal Fusion merges poops in the toilet until you reach the King.'),
    ('🎵', 'Los minijuegos ahora tienen sonido y música propia. Si molesta, la bocina de arriba los calla.',
        'Mini games now have their own sounds and music. If it bothers you, the speaker up top mutes them.'),
    ('✉️', 'MENSAJES PRIVADOS: escríbele a alguien desde su perfil con el botón MENSAJE. En Ajustes eliges quién te puede escribir: todos, tus amigos o nadie.',
        'PRIVATE MESSAGES: write to someone from their profile with the MESSAGE button. In Settings you choose who can write to you: everyone, your friends or nobody.'),
    ('💬', 'En la zona de tu Cloaca ves los últimos mensajes y contestas ahí mismo, y en el Baño la General muestra lo último que se dijo.',
        'In your Sewer area you see the latest messages and reply right there, and in the Bathroom the General chat shows the latest messages.'),
  ]),
  VersionNovedades('2.18.0', '2026-11-04', [
    ('🚽', 'CLOACAS: arma tu Cloaca de hasta 25 cagones o únete con un código. Cada semana compiten en una liga: cada cagada de verdad suma 10 puntos (hasta 3 al día) y el Imperio suma hasta 10 más. La Cloaca ganadora se lleva Rollos de Oro y un ícono nuevo para la app.',
        'SEWERS: build your Sewer of up to 25 poopers or join with a code. Every week they compete in a league: every real poop adds 10 points (up to 3 a day) and the Empire adds up to 10 more. The winning Sewer gets Golden Rolls and a new app icon.'),
    ('💪', 'Tu Cloaca te ayuda en el Imperio: produces 5% más por cada compañero que cagó hoy, hasta 50% más. Y tiene su propio chat en el Baño.',
        'Your Sewer helps you in the Empire: you produce 5% more for every teammate who pooped today, up to 50% more. And it has its own chat in the Bathroom.'),
    ('🎮', 'SALA DE JUEGOS: ya se puede jugar Tubería Express, Destapa y Memoria del rollo. Cada partida te da minutos de producción, hasta un tope por día, y hay ranking semanal con tus amigos.',
        'GAME ROOM: you can now play Pipe Express, Unclog and Roll Memory. Every game gives you minutes of production, up to a daily limit, and there is a weekly leaderboard with your friends.'),
    ('🎨', 'Cambia el ícono de la app en Ajustes: Dorado con 100 cagadas, Corona al abdicar, Noche con 7 días seguidos y Cloaca al ganar la liga.',
        'Change the app icon in Settings: Golden at 100 poops, Crown when you abdicate, Night with 7 days in a row and Sewer when you win the league.'),
    ('🔔', 'Si un alquiler Indefinido se corta porque no te alcanzaron los MJ, ahora te avisamos y te decimos cómo volver a prenderlo.',
        'If an Indefinite rental stops because you ran out of MJ, we now tell you and explain how to turn it back on.'),
    ('⏳', 'El Primo pujador, la Cuadrilla del barrio y el Plomero por horas solo trabajan con la app abierta, pero su tiempo corre aunque la cierres. Ahora los puedes pausar antes de salir y seguirlos al volver, sin perder nada: toca su ficha junto a la poceta o el botón en la tienda.',
        'The Pushing cousin, the Neighborhood crew and the Hourly plumber only work with the app open, but their time runs even when you close it. Now you can pause them before leaving and resume them when you are back, losing nothing: tap their chip by the toilet or the button in the shop.'),
  ]),
  VersionNovedades('2.17.0', '2026-11-03', [
    ('👑', 'ABDICAR: cuando ni el Palacio te alcanza, abdica. Vuelves al Rancho, pero ganas Coronas y empiezas una dinastía nueva. Cada Corona sin gastar te da +50% de producción.',
        'ABDICATE: when not even the Palace is enough, abdicate. You go back to the Shack, but you earn Crowns and start a new dynasty. Every unspent Crown gives you +50% production.'),
    ('🏰', 'LA CORTE: gasta tus Coronas en el Bufón, el Heraldo, el Tesorero, el Maestro de obras, el Catador y el Mayordomo real. Lo que compras se queda para siempre.',
        'THE COURT: spend your Crowns on the Jester, the Herald, the Treasurer, the Master builder, the Taster and the Royal butler. What you buy stays forever.'),
    ('🔨', 'El Maestro de obras hace que cada mudanza pida menos jaladas y menos cagadas, así cada reinado va más rápido.',
        'The Master builder makes every move ask for fewer flushes and fewer poops, so every reign goes faster.'),
    ('❓', 'Explicaciones más claras: el ? de cada alquiler dice qué hace con tus números, eliges cuánto tiempo alquilar en horas y no en x2 o x5, y los dedos de la primera vez dicen para qué sirve cada cosa.',
        'Clearer help: the ? on every rental explains what it does with your numbers, you pick how long to rent in hours instead of x2 or x5, and the first-time fingers say what each thing is for.'),
  ]),
  VersionNovedades('2.16.0', '2026-11-03', [
    ('✨', 'Pantalla más limpia: arriba quedan tu saldo, el ? y el ⋯. Toca el saldo para ver tus Fichas, Ciruelas, el Cofre y los Rollos; en ⋯ están el estilo, el ranking, la foto del baño y la cartera.',
        'A cleaner screen: up top you only see your balance, the ? and the ⋯. Tap the balance to see your Tokens, Plums, the Chest and your Rolls; ⋯ holds style, the leaderboard, the bathroom photo and your wallet.'),
    ('⛓️', 'JALAR abre la Cadena con su Plomería, y la MUDANZA sale cuando ya no cabes en tu casa, con el Llavero adentro.',
        'FLUSH opens the Chain with its Plumbing, and MOVING shows up when you no longer fit in your house, with the Keyring inside.'),
    ('👆', 'Un dedo te enseña dónde tocar la primera vez: la poceta, los cagadores, la primera mejora, JALAR y la MUDANZA.',
        'A finger shows you where to tap the first time: the toilet, the poopers, the first upgrade, FLUSH and MOVING.'),
  ]),
  VersionNovedades('2.15.0', '2026-11-02', [
    ('🏠', 'MUDANZA: cuando ya jalaste bastante la cadena, múdate a una casa más grande. Se reinicia todo, pero ganas Llaves y cada casa produce mucho más que la anterior. Rancho, Casa, Quinta, Mansión y Palacio, y en cada casa tus cagadores cambian de nombre.',
        'MOVING: once you have flushed enough, move to a bigger house. Everything resets, but you earn Keys and every house produces way more than the last one. Shack, House, Villa, Mansion and Palace, and your poopers get new names in every house.'),
    ('🔧', 'PLOMERÍA: lo que compras con Rollos de Oro ahora sube de nivel y se queda entre jaladas hasta que te mudas.',
        'PLUMBING: what you buy with Golden Rolls now levels up and stays between flushes until you move.'),
    ('🔑', 'LLAVERO: gasta tus Llaves en mejoras para todas las casas, como el Mayordomo que compra solo.',
        'KEYRING: spend your Keys on upgrades for every house, like the Butler who buys for you.'),
    ('💩', 'Los edificios ahora se llaman cagadores.', 'Buildings are now called poopers.'),
    ('🎁', 'Regálale un Rollo a tus amigos desde su perfil, uno por día a cada uno: al abrirlo le da 30 minutos de su producción.',
        'Gift your friends a Roll from their profile, one per day each: opening it gives them 30 minutes of their production.'),
    ('⚔️', 'Cagadón con apuesta: al retar puedes apostar 15, 30 o 60 minutos de producción. El que gana cobra el doble; si empatan, cada uno recupera lo suyo.',
        'Poop-Off with a bet: when you challenge someone you can bet 15, 30 or 60 minutes of production. The winner takes double; on a tie, each one gets theirs back.'),
    ('📱', 'Menos avisos: las cagadas de tus amigos llegan juntas, como mucho una cada 90 minutos, y en ajustes ves cuántos avisos te llegaron de cada tipo. El aviso de atasco ahora sale a cualquier hora.',
        'Fewer notifications: your friends\' poops come bundled, at most one every 90 minutes, and settings show how many of each kind you got. The clog alert now comes at any hour.'),
    ('🎓', 'Recorrido por el Imperio: te enseña la poceta, los cagadores, las mejoras, los atascos y la cadena con tus propios números. Sale una vez, también si ya vas avanzado.',
        'Empire tour: it walks you through the toilet, poopers, upgrades, clogs and the chain with your own numbers. It shows up once, even if you are far along.'),
    ('❓', 'Botón "?" arriba: "¿Qué hago ahora?" te dice la mejor jugada del momento y te lleva directo.',
        '"?" button at the top: "What now?" tells you the best move right now and takes you there.'),
    ('🪠', 'Se pueden tapar hasta 3 cagadores a la vez, y mientras más rápido produces, más seguido se tapan. El Robot y el Destapacaños los destapan todos.',
        'Up to 3 poopers can clog at once, and the faster you produce, the more often they clog. The Plunger bot and Drain cleaner unclog all of them.'),
    ('💡', 'Cada alquilable tiene su "?" con lo que hace y cuánto te rinde, y el juego te avisa cuando uno te vendría bien.',
        'Every rental has a "?" showing what it does and how much it gives you, and the game tells you when one would help.'),
    ('📱', 'Arreglado el texto con espacios gigantes en "Mientras no estabas" en algunos Samsung.',
        'Fixed the text with huge gaps in "While you were away" on some Samsung phones.'),
  ]),
  VersionNovedades('2.14.1', '2026-11-02', [
    ('👦', 'Los Primos se ven pujando de verdad: 10 toques por segundo, y cada uno tira su mojón a la taza.',
        'Cousins really push now: 10 taps per second, and each one drops its poop into the bowl.'),
    ('🏆', 'El ranking del Imperio ahora está en la pestaña RANKING: escoge CAGADAS o IMPERIO arriba.',
        'The Empire leaderboard now lives in the LEADERBOARD tab: pick POOPS or EMPIRE at the top.'),
    ('🥵', 'Si pujas más de 20 veces por segundo sale "¡CALMA!": esos toques de más no cuentan.',
        'Push more than 20 times per second and you get "EASY!": those extra taps do not count.'),
    ('🔔', 'El aviso de versión nueva sale aunque tengas la app abierta.', 'The new version notice shows up even with the app open.'),
  ]),
  VersionNovedades('2.14.0', '2026-11-02', [
    ('💬', 'En el Baño ves quién está escribiendo: su avatar se mueve con los puntitos.',
        'In the Bathroom you can see who is typing: their avatar moves with the little dots.'),
    ('📣', 'Las menciones con @ se resaltan. Tócala para ver un resumen de esa persona y toca el resumen para abrir su perfil.',
        'Mentions with @ are highlighted. Tap one to see a quick summary of that person and tap the summary to open their profile.'),
    ('👦', 'Lo que alquilas trabaja a la vista: los Primos pujan, el robot destapa, la cuadrilla compra y una tira te dice cuánto le queda a cada uno.',
        'What you rent works in plain sight: Cousins push, the robot unclogs, the crew buys and a strip shows how long each one has left.'),
    ('🚽', 'La poceta también se puede tapar mientras tienes la app cerrada. Vuelve a destaparla.',
        'The toilet can also clog while the app is closed. Come back and unclog it.'),
    ('✋', 'Los pujos con el dedo cuentan hasta 20 por segundo. Los Primos no entran en ese tope.',
        'Finger pushes count up to 20 per second. Cousins are not part of that limit.'),
    ('📱', 'La app se queda siempre en vertical y la barra de abajo ya no deja un hueco encima de los iconos.',
        'The app always stays upright and the bottom bar no longer leaves a gap above the icons.'),
  ]),
  VersionNovedades('2.13.1', '2026-11-02', [
    ('💸', 'Los alquilables del Imperio tienen su propia sección, Alquiler, y salen más baratos mientras más grande es tu imperio.',
        'Empire rentals have their own section, Rentals, and get cheaper the bigger your empire is.'),
    ('⏳', 'Alquila por x1, x2, x5 o x10 de una vez, o en Indefinido: se renueva solo mientras te alcance y lo apagas cuando quieras.',
        'Rent for x1, x2, x5 or x10 at once, or Indefinite: it renews by itself while you can afford it and you can turn it off anytime.'),
    ('🔥', 'Alquilar lo mismo seguido lo encarece (lo ves en la fila: x1,6 por uso) y se enfría solo con las horas.',
        'Renting the same thing again and again makes it pricier (the row shows it: x1.6 from use) and it cools down over the hours.'),
    ('👦', 'Puedes tener varios Primos pujadores a la vez, y lo que alquilas se ve en tu baño.',
        'You can have several Pushing cousins at once, and what you rent shows up in your bathroom.'),
    ('🌀', 'El efecto de tu tipo de cagada se cansa: el mismo tipo dos veces seguidas rinde la mitad y desde la tercera no da nada. Cambia de tipo o deja pasar 24 horas.',
        'Your poop type effect gets tired: the same type twice in a row gives half and from the third time on it gives nothing. Switch types or let 24 hours pass.'),
  ]),
  VersionNovedades('2.13.0', '2026-11-02', [
    ('🎨', 'Tienda de estilo en el Imperio: temas para toda la app, efectos al apretar CAGUÉ y movimientos para tu avatar. Lo que compras se queda aunque jales la cadena.',
        'Style shop in the Empire: themes for the whole app, effects when you press CAGUÉ and moves for your avatar. What you buy stays even when you pull the chain.'),
    ('🏆', 'Ranking del Imperio global y entre amigos, por mojonólares o por Rollos de Oro. Desliza hacia abajo para actualizarlo.',
        'Global and friends Empire ranking, by Poopbucks or by Golden Rolls. Pull down to refresh it.'),
    ('👤', 'Tu Imperio sale en tu perfil: mojonólares, rollos y jaladas.', 'Your Empire shows on your profile: Poopbucks, rolls and pulls.'),
    ('🚽', '19 de noviembre, Día Mundial del Retrete: todo x3 en el Imperio y un logro que solo sale ese día.',
        'November 19, World Toilet Day: everything x3 in the Empire and an achievement you can only get that day.'),
    ('🎄', 'En diciembre: hallaca dorada en el Imperio y gorro de Santa para quien cague en Navidad.',
        'In December: golden hallaca in the Empire and a Santa hat for whoever poops at Christmas.'),
  ]),
  VersionNovedades('2.12.3', '2026-11-02', [
    ('💰', 'Precios del Imperio rebalanceados: el juego dura más y ya no te quedas trancado esperando.',
        'Imperio prices rebalanced: the game lasts longer and you no longer get stuck waiting.'),
    ('🔒', 'Candados más justos: cada día que reclamas tu racha suma media cagada, puedes pagar con MJ hasta la mitad de lo que pide, y cuentan hasta 3 cagadas por día.',
        'Fairer locks: every day you claim your streak adds half a poop, you can pay up to half of what a lock asks with MJ, and up to 3 poops a day count.'),
    ('🎁', 'Regalos para cuando vuelves después de unos días y un empujón si te quedaste atrás.',
        'Gifts for when you come back after a few days, and a boost if you fell behind.'),
    ('🚽', 'Avisos nuevos: poceta llena, cadena lista para jalar, mejora que ya te alcanza.',
        'New alerts: full toilet, chain ready to pull, upgrade you can now afford.'),
    ('🏆', 'Ranking del Imperio con la gente que sigues y tres logros ocultos nuevos.',
        'Imperio ranking with the people you follow and three new hidden achievements.'),
    ('🚛', 'El camión ya no tapa las arepas del baño.', 'The truck no longer covers the arepas in the bathroom.'),
    ('💡', 'Esta pantalla de Novedades.', 'This What\'s new screen.'),
  ]),
  VersionNovedades('2.12.2', '2026-11-01', [
    ('🚽', 'Los atascos ahora se ven en todos los cagadores del Imperio.', 'Clogs now show up in every Imperio pooper.'),
    ('💰', 'El saldo en las tiendas se queda fijo y ya no salta mientras compras.', 'Your balance in the shops stays put instead of jumping while you buy.'),
    ('🏆', 'Premios exclusivos para quienes juegan el Imperio.', 'Exclusive prizes for people playing the Imperio.'),
    ('🏭', 'Cagadores animados en el baño y dos logros bien escondidos.', 'Animated poopers in the bathroom and two well-hidden achievements.'),
  ]),
  VersionNovedades('2.12.1', '2026-11-01', [
    ('🚽', 'Poceta tapada: si abusas de cagar y deshacer, la poceta se tapa un rato.', 'Clogged toilet: if you abuse poop and undo, the toilet clogs for a while.'),
    ('🔥', 'Avisos de racha para que no se te pierda ni un día.', 'Streak alerts so you never lose a day.'),
    ('🎁', 'El Cofre del Trono se entiende mucho mejor.', 'The Throne Chest is much easier to understand.'),
  ]),
  VersionNovedades('2.12.0', '2026-11-01', [
    ('👑', 'La pantalla TRONO cobra vida y trae cinco logros secretos.', 'The THRONE screen comes alive and brings five secret achievements.'),
    ('🛁', 'El baño del Imperio quedó reacomodado, con bidet de piso y objetos que reaccionan.', 'The Imperio bathroom was rearranged, with a floor bidet and objects that react.'),
    ('🏆', 'Seis logros ocultos nuevos en el Imperio.', 'Six new hidden achievements in the Imperio.'),
    ('💨', 'Avisos para ganadores y cierres de periodo, y más ajustes en las notificaciones.', 'Alerts for winners and period closings, plus more notification settings.'),
  ]),
  VersionNovedades('2.1.3', '2026-11-01', [
    ('🛁', 'El baño del Imperio ahora ocupa toda la pantalla.', 'The Imperio bathroom now fills the whole screen.'),
    ('🏗️', 'Cajón de cagadores para ver y comprar todo desde un solo lugar.', 'A poopers drawer to see and buy everything in one place.'),
    ('💩', 'Puedes mandar la foto de tu baño al chat para presumir.', 'You can send a photo of your bathroom to the chat to show off.'),
    ('🪙', 'Maná, Rollos, Fichas, Cofre y Congelador de racha: objetos y monedas nuevas.', 'Mana, Rolls, Chips, Chest and Streak Freezer: new items and coins.'),
  ]),
  VersionNovedades('2.1.2', '2026-10-31', [
    ('🛁', 'TU BAÑO: la poceta vive en un baño viejo que vas arreglando.', 'YOUR BATHROOM: the toilet lives in an old bathroom you slowly fix up.'),
    ('🫐', 'Ciruelas, racha de 30 días y una tarjeta de racha épica.', 'Plums, a 30-day streak and an epic streak card.'),
    ('🧻', 'Tienda unificada y objetos que se compran con Ciruelas.', 'One unified shop and items you buy with Plums.'),
    ('🚽', 'El inodoro extra pasa a ser el bidet.', 'The extra toilet is now the bidet.'),
    ('✨', 'Presumir tiene una cara distinta cada vez y se comparte más liviano.', 'Showing off has a different look every time and shares lighter.'),
  ]),
  VersionNovedades('2.1.1', '2026-10-31', [
    ('🏆', 'Vitrina de premios con repisas, y los logros del Imperio viven dentro.', 'Prize cabinet with shelves, and the Imperio achievements live inside.'),
    ('🚽', 'Jala la cadena de la poceta cuando quieras.', 'Pull the toilet chain whenever you want.'),
    ('💰', 'Icono de billete para la moneda y precios de mejoras más separados.', 'A banknote icon for the currency and upgrade prices spaced further apart.'),
    ('🔧', 'Ya no se pisa tu partida si juegas en dos teléfonos.', 'Your save no longer gets overwritten if you play on two phones.'),
  ]),
  VersionNovedades('2.0.0', '2026-10-31', [
    ('🕹️', 'Llega el Imperio Cagón: un juego de clics para construir tu imperio de mojones.', 'The Imperio Cagón arrives: a clicker game to build your poop empire.'),
    ('💰', 'Gana mojonólares (MJ) y compra cagadores y mejoras.', 'Earn mojonólares (MJ) and buy poopers and upgrades.'),
    ('🚽', 'Poceta mascota y mejoras por cagador.', 'A pet toilet and upgrades per pooper.'),
    ('💩', 'Nueva pestaña IMPERIO en la barra de abajo.', 'New IMPERIO tab in the bottom bar.'),
    ('🔥', 'Reconexión del chat al volver a la app y ver quién reaccionó.', 'The chat reconnects when you return to the app, and you can see who reacted.'),
  ]),
  VersionNovedades('1.14.2', '2026-10-30', [
    ('🎨', 'Teclado de emojis propio en el chat, en la sala y en los hilos.', 'Our own emoji keyboard in the chat, the room and threads.'),
    ('💩', 'Avisos de respuestas en hilos y avisos por día.', 'Alerts for thread replies and alerts per day.'),
  ]),
  VersionNovedades('1.14.0', '2026-10-30', [
    ('💩', 'Burbujas estilo WhatsApp en el chat, con reacciones y respuestas en hilo.', 'WhatsApp-style bubbles in the chat, with reactions and thread replies.'),
    ('🔥', 'HEXA POOP: seis cagadas en un día y alerta nuclear para todos.', 'HEXA POOP: six poops in one day and a nuclear alert for everyone.'),
    ('🏆', 'Trece logros nuevos, logros secretos y vitrina por grupos.', 'Thirteen new achievements, secret achievements and a cabinet by groups.'),
    ('🌙', 'Ranking secreto como modo del ranking y esquina doblada en YO.', 'Secret ranking as a ranking mode and a folded corner in YO.'),
    ('✨', 'Widgets con vida: aparecen, cuentan y rebotan en trono, ranking, perfil y calendario.', 'Lively widgets: they appear, count up and bounce in throne, ranking, profile and calendar.'),
  ]),
  VersionNovedades('1.12.0', '2026-10-28', [
    ('🚽', 'Animación del mojón al inodoro cada vez que cagas.', 'Animation of the poop going into the toilet every time you go.'),
    ('📱', 'Tema claro y oscuro.', 'Light and dark theme.'),
    ('🥈', 'Podio en el ranking y contador de cierre del periodo.', 'Podium in the ranking and a countdown to the period close.'),
    ('💩', 'Parte de cagada: cuéntanos tipo y peso del mojón.', 'Poop report: tell us the type and weight of your poop.'),
    ('👑', 'Pestaña YO con tu perfil y racha que puedes compartir.', 'YO tab with your profile and a streak you can share.'),
  ]),
];

/// Compara "2.12.3" con "2.1.3" número a número. Negativo si a < b.
int compararVersiones(String a, String b) {
  final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final pb = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// Después de una actualización, muestra un aviso corto con lo nuevo. En la primera instalación no muestra nada.
Future<void> quizasMostrarNovedades(BuildContext context) async {
  try {
    final actual = (await PackageInfo.fromPlatform()).version;
    final prefs = await SharedPreferences.getInstance();
    final guardada = prefs.getString('novedades_vistas');
    await prefs.setString('novedades_vistas', actual);
    if (guardada == null || compararVersiones(actual, guardada) <= 0) return;
    final entrada = historialNovedades.where((v) => v.version == actual).firstOrNull;
    if (entrada == null) return;
    // Un respiro para no pegarse a otros avisos que acaban de cerrarse.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!context.mounted) return;
    final verTodo = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = paleta(ctx);
        return AlertDialog(
          backgroundColor: p.tarjeta,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio), side: BorderSide(color: p.bordeFuerte)),
          title: Text(tr('Novedades de la ${entrada.version}', "What's new in ${entrada.version}")),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final n in entrada.novedades.take(3)) _FilaNovedad(n)],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Ver todo', 'See all'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Listo', 'Done'))),
          ],
        );
      },
    );
    if (verTodo == true && context.mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const PantallaNovedades()));
    }
  } catch (_) {}
}

class _FilaNovedad extends StatelessWidget {
  const _FilaNovedad(this.n);

  final Novedad n;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Emoji(n.$1, tamano: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(tr(n.$2, n.$3), style: const TextStyle(height: 1.3))),
          ],
        ),
      );
}

/// Pantalla pública con todo el historial de versiones.
class PantallaNovedades extends StatelessWidget {
  const PantallaNovedades({super.key});

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final anima = movimiento(context) == Movimiento.completo;
    return Scaffold(
      appBar: AppBar(title: Text(tr('NOVEDADES', "WHAT'S NEW"))),
      body: ListView.builder(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + MediaQuery.paddingOf(context).bottom),
        itemCount: historialNovedades.length,
        itemBuilder: (context, i) {
          final v = historialNovedades[i];
          final tarjeta = Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.tarjeta,
              borderRadius: BorderRadius.circular(radio),
              border: Border.all(color: i == 0 ? acento : p.borde),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('v${v.version}', style: numeros(context, tamano: 20, weight: FontWeight.w800)),
                    if (i == 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: acento, borderRadius: BorderRadius.circular(radio)),
                        child: Text(tr('NUEVO', 'NEW'),
                            style: numeros(context, tamano: 10, weight: FontWeight.w800, color: acentoTexto)),
                      ),
                    ],
                    const Spacer(),
                    Rotulo(v.fecha),
                  ],
                ),
                const SizedBox(height: 6),
                for (final n in v.novedades) _FilaNovedad(n),
              ],
            ),
          );
          if (!anima || i > 5) return tarjeta;
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 250 + i * 60),
            curve: Curves.easeOut,
            builder: (_, t, hijo) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: hijo)),
            child: tarjeta,
          );
        },
      ),
    );
  }
}
