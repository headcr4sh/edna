/// Spanish texts, see `tr`.
const Map<String, String> esSettings = {
  'Logged in as {user}': 'Sesión iniciada como {user}',
  'Log out': 'Cerrar sesión',
  'Waiting for the login at Frontier':
      'Esperando el inicio de sesión en Frontier',
  'Open this address in a browser on the machine the E.D.N.A. server '
          'runs on:\n{url}\nThe login is performed by the server, so this '
          'device never sees your Frontier password. The browser will warn '
          'about the self-signed certificate of the server: accept it to '
          'continue.':
      'Abre esta dirección en un navegador en el equipo en el que se ejecuta '
      'el servidor de E.D.N.A.:\n{url}\nEl inicio de sesión lo realiza el '
      'servidor, así que este dispositivo nunca ve tu contraseña de '
      'Frontier. El navegador avisará del certificado autofirmado del '
      'servidor: acéptalo para continuar.',
  'Do it later': 'Más tarde',
  'The login at Frontier did not work':
      'El inicio de sesión en Frontier no ha funcionado',
  'Try again': 'Reintentar',
  'Not logged in': 'Sesión no iniciada',
  'E.D.N.A. needs to know which player it is reading the journal of '
          'and may ask Frontier for information about the galaxy.':
      'E.D.N.A. necesita saber de qué jugador lee el diario y puede pedir a '
      'Frontier información sobre la galaxia.',
  'Log in with Frontier': 'Iniciar sesión con Frontier',
  'Screenshot conversion': 'Conversión de capturas de pantalla',
  'E.D.N.A. names converted screenshots using the capture date, time and '
          'body or system name. It skips files that already exist.':
      'E.D.N.A. nombra las capturas convertidas con la fecha y hora de la '
      'captura y el nombre del cuerpo celeste o del sistema. Si el archivo '
      'de destino ya existe, omite la conversión.',
  'Screenshots': 'Capturas de pantalla',
  'Automatically convert new screenshots':
      'Convertir automáticamente las nuevas capturas de pantalla',
  'Output format': 'Formato de salida',
  'Shared files may reveal your commander name and location. '
          'Use Copy in the gallery to share only the image.':
      'El archivo puede revelar tu nombre de comandante y tu ubicación. '
      'Usa «Copiar» en la galería para compartir solo la imagen.',
  'Lossless WebP': 'WebP sin pérdida',
  'JPEG quality': 'Calidad JPEG',
  'WebP quality': 'Calidad WebP',
  'Archive original BMP files': 'Archivar archivos BMP originales',
  'Moves each BMP to the “originals” subfolder after successful '
          'conversion.':
      'Mueve cada BMP a la subcarpeta «originals» tras convertirlo '
      'correctamente.',
  'Checks your journals and converts only BMP files with a matching '
          'Screenshot event.':
      'Revisa tus diarios y solo convierte los archivos BMP que '
      'corresponden a un evento Screenshot.',
  'Existing screenshots': 'Capturas de pantalla existentes',
  'Convert now': 'Convertir ahora',
  'Could not read the screenshots folder.':
      'No se pudo leer la carpeta de capturas de pantalla.',
  'Could not read the journal folder.':
      'No se pudo leer la carpeta del diario.',
  'Looking up screenshots in journals…':
      'Buscando capturas de pantalla en los diarios…',
  '{done} of {total} processed': '{done} de {total} procesados',
  'No matching BMP files found.':
      'No se encontraron archivos BMP que coincidan.',
  '{converted} converted, {skipped} skipped, {failed} failed':
      '{converted} convertidos, {skipped} omitidos, {failed} fallidos',
  'Dates and times': 'Fechas y horas',
  "Local time, or the game's: UTC, in the year of the game (3312 for "
          '2026).':
      'Hora local o la del juego: UTC, en el año del juego (3312 para 2026).',
  'Local time': 'Hora local',
  'Game time': 'Hora del juego',
  'Reads the journal and presses keys in Elite Dangerous':
      'Lee el diario y pulsa teclas en Elite Dangerous',
  'Shows the journal of the server and sends key presses to it':
      'Muestra el diario del servidor y le envía pulsaciones de teclas',
  'Preferences': 'Preferencias',
  'Reset and restart event source':
      'Restablecer y reiniciar la fuente de eventos',
  'Appearance': 'Apariencia',
  'Language': 'Idioma',
  'Choose the app display language': 'Elige el idioma de la aplicación',
  'Device settings ({language})': 'Ajuste del dispositivo ({language})',
  'Behavior': 'Comportamiento',
  'Device Name': 'Nombre del dispositivo',
  ' (default)': ' (predeterminado)',
  'How this device is shown on the devices it is paired with. Leave '
          'empty to use the name of the device.':
      'Cómo aparece este dispositivo en los dispositivos con los que está '
      'emparejado. Déjalo vacío para usar el nombre del dispositivo.',
  'Name of this device': 'Nombre de este dispositivo',
  'Operation Mode': 'Modo de funcionamiento',
  'E.D.N.A Servers': 'Servidores de E.D.N.A',
  'Servers are paired once and then trusted by their certificate. '
          'Tap a server to use it.':
      'Los servidores se emparejan una vez y después se confía en ellos por '
      'su certificado. Toca un servidor para usarlo.',
  'Paired Devices': 'Dispositivos emparejados',
  'Only paired devices can connect to this server.':
      'Solo los dispositivos emparejados pueden conectarse a este servidor.',
  'Player Journal Location': 'Ubicación del diario del jugador',
  'Not found': 'No encontrado',
  'Frontier Account': 'Cuenta de Frontier',
  'Frontier Login': 'Inicio de sesión de Frontier',
  'Client Id': 'ID de cliente',
  'Not configured': 'Sin configurar',
  'Needed to log in': 'Necesario para iniciar sesión',
  'This build of E.D.N.A. has no Frontier client id of its own. '
          'Register an application at Frontier with the redirect URI '
          'below and enter the client id it was given.':
      'Esta compilación de E.D.N.A. no tiene un ID de cliente de '
      'Frontier propio. Registra una aplicación en Frontier con la '
      'URI de redirección de abajo e introduce el ID de cliente que '
      'te den.',
  'Register at Frontier': 'Registrarse en Frontier',
  'A client id is a UUID: 32 hex digits in groups of 8-4-4-4-12.':
      'Un ID de cliente es un UUID: 32 dígitos hexadecimales en '
      'grupos de 8-4-4-4-12.',
  'No Frontier client id': 'Sin ID de cliente de Frontier',
  'This build of E.D.N.A. has no client id of its own. Enter one '
          'under Frontier Login to log in.':
      'Esta compilación de E.D.N.A. no tiene un ID de cliente propio. '
      'Introduce uno en Inicio de sesión de Frontier para iniciar '
      'sesión.',
  'Frontier Client Id': 'ID de cliente de Frontier',
  'Client Secret': 'Secreto de cliente',
  'None, E.D.N.A. logs in without one':
      'Ninguno, E.D.N.A. inicia sesión sin él',
  'Configured': 'Configurado',
  'Only needed for client ids which require one. It never leaves '
          'this machine.':
      'Solo hace falta para los ID de cliente que lo exigen. Nunca sale de '
      'este equipo.',
  'Frontier Client Secret': 'Secreto de cliente de Frontier',
  'Leave empty to log in without a secret':
      'Déjalo vacío para iniciar sesión sin secreto',
  'Redirect URI': 'URI de redirección',
  'Not reachable until the server runs':
      'No accesible hasta que se ejecute el servidor',
  'Where Frontier sends the player back to: HTTPS with the '
          'self-signed certificate of E.D.N.A. Register this address for '
          'your client id there. Change it only if you registered another '
          'HTTPS address.':
      'Adónde devuelve Frontier al jugador: HTTPS con el certificado '
      'autofirmado de E.D.N.A. Registra allí esta dirección para tu ID de '
      'cliente. Cámbiala solo si registraste otra dirección HTTPS.',
  'Frontier Redirect URI': 'URI de redirección de Frontier',
  'Empty to use the address of this server on localhost':
      'Vacío para usar la dirección de este servidor en localhost',
  'API Key': 'Clave de API',
  'inara.cz hands out an API key on the account page there. E.D.N.A. '
          'asks and reports with that key - it has nothing to do with the '
          'Frontier login. Without a key nothing is fetched and nothing is '
          'sent.':
      'inara.cz proporciona una clave de API en su página de cuenta. '
      'E.D.N.A. consulta e informa con esa clave; no tiene nada que ver con '
      'el inicio de sesión de Frontier. Sin clave no se obtiene ni se envía '
      'nada.',
  'Inara API Key': 'Clave de API de Inara',
  'The account the key belongs to. Its commander has to be the one '
          'of the journal, or nothing is sent. Inara is asked while '
          'sending is on, or when tapped here; an answer is kept for '
          'eight hours.':
      'La cuenta a la que pertenece la clave. Su comandante tiene que ser el '
      'del diario; si no, no se envía nada. Se consulta a Inara mientras '
      'el envío está activado, o al tocar aquí; la respuesta se guarda '
      'ocho horas.',
  'edsm.net hands out an API key on its settings page. E.D.N.A. uses '
          'it only once EDSM confirmed it belongs to the commander of the '
          'journal. System data of EDSM is shown without a key, too.':
      'edsm.net proporciona una clave de API en su página de ajustes. '
      'E.D.N.A. solo la usa cuando EDSM ha confirmado que pertenece al '
      'comandante del diario. Los datos de sistemas de EDSM se muestran '
      'también sin clave.',
  'EDSM API Key': 'Clave de API de EDSM',
  'Key from www.edsm.net/en/settings/api':
      'Clave de www.edsm.net/en/settings/api',
  'EDSM Commander': 'Comandante de EDSM',
  'Whether the key belongs to the commander of the journal. Tap to '
          'ask EDSM again.':
      'Si la clave pertenece al comandante del diario. Toca para volver a '
      'consultar a EDSM.',
  'No API key configured.': 'No hay ninguna clave de API configurada.',
  'Waiting for the journal to name the commander.':
      'Esperando a que el diario indique el comandante.',
  'Checking the API key…': 'Comprobando la clave de API…',
  'The key belongs to CMDR {name}.': 'La clave pertenece a CMDR {name}.',
  'The key does not belong to CMDR {name}. Nothing is shared with '
          '{service}.':
      'La clave no pertenece a CMDR {name}. No se comparte nada con '
      '{service}.',
  'The key belongs to CMDR {account}, the journal to CMDR {name}. '
          'Nothing is shared with {service}.':
      'La clave pertenece a CMDR {account} y el diario a CMDR {name}. No se '
      'comparte nada con {service}.',
  'No commander name is set in your {service} account, so E.D.N.A. '
          'cannot tell whether the key is yours. Set the name of your '
          'commander in the settings of your account at {service}. Until '
          'then nothing is shared with {service}.':
      'Tu cuenta de {service} no tiene ningún nombre de comandante, así que '
      'E.D.N.A. no puede saber si la clave es tuya. Indica el nombre de tu '
      'comandante en los ajustes de tu cuenta de {service}. Hasta entonces '
      'no se comparte nada con {service}.',
  '{service} cannot be reached to check the key. Nothing is shared '
          'until it can.':
      'No se puede contactar con {service} para comprobar la clave. No se '
      'comparte nada hasta que se pueda.',
  'Key from your account page at inara.cz':
      'Clave de tu página de cuenta en inara.cz',
  'Send Data to Inara': 'Enviar datos a Inara',
  'Hands the jumps, dockings, ranks and statistics of the journal '
          'over to inara.cz, in batches of at most one request per minute. '
          'Off until you say otherwise.':
      'Entrega los saltos, atraques, rangos y estadísticas del diario a '
      'inara.cz, en lotes de como máximo una solicitud por minuto. '
      'Desactivado hasta que digas lo contrario.',
  'Inara Profile': 'Perfil de Inara',
  'Not asked yet': 'Aún no consultado',
  'Expert': 'Experto',
  'HUD Effects': 'Efectos del HUD',
  'Adds glow to the HUD and animates the backdrop and page transitions.':
      'Hace brillar el HUD y anima el fondo y las transiciones entre páginas.',
  'Player Journal is Online': 'El diario del jugador está en línea',
  'Player Journal is Offline': 'El diario del jugador está fuera de línea',
  'Save': 'Guardar',
  'Override Journal Directory': 'Sustituir el directorio del diario',
  'Leave empty for defaults':
      'Déjalo vacío para usar los valores predeterminados',
  'Provided by {author} - thank you!': 'Proporcionado por {author}. ¡Gracias!',
  'Account': 'Cuenta',
  'Account & Companion API': 'Cuenta y Companion API',
  'Devices': 'Dispositivos',
  'E.D.N.A. runs next to the game and shows it on your other '
          'devices: phones, tablets, browsers. Devices are paired once and '
          'then trust each other by their certificates - nothing unknown '
          'gets in.':
      'E.D.N.A. funciona junto al juego y lo muestra en tus otros '
      'dispositivos: móviles, tabletas, navegadores. Los dispositivos se '
      'emparejan una vez y después confían entre sí por sus certificados: no '
      'entra nada desconocido.',
  'Frontier': 'Frontier',
  'General': 'General',
  'How E.D.N.A. looks, which language it speaks, what it does on '
          'this device and where it finds the journal of the game.':
      'El aspecto de E.D.N.A., qué idioma habla, qué hace en este '
      'dispositivo y dónde encuentra el diario del juego.',
  'Inara is the companion website of many commanders: profiles, '
          'squadrons, engineers and markets. With your API key E.D.N.A. '
          'shows your profile and can keep your log there up to date.':
      'Inara es la web complementaria de muchos comandantes: perfiles, '
      'escuadrones, ingenieros y mercados. Con tu clave de API, E.D.N.A. '
      'muestra tu perfil y puede mantener al día allí tu registro.',
  'Language, Mode & Display': 'Idioma, modo y visualización',
  'Pairing & Trust': 'Emparejamiento y confianza',
  'Profile & Commander Log': 'Perfil y registro del comandante',
  'Share With the Community': 'Compartir con la comunidad',
  'Sharing': 'Compartir',
  'Star Map & Travel Log': 'Mapa estelar y diario de viaje',
  'The Elite Dangerous Data Network passes what commanders find on '
          'to the tools of the community. Sharing is anonymous and keeps '
          'markets, systems and routes up to date for everyone.':
      'La Elite Dangerous Data Network pasa lo que encuentran los '
      'comandantes a las herramientas de la comunidad. Compartir es anónimo '
      'y mantiene al día los mercados, sistemas y rutas para todos.',
  'The Elite Dangerous Star Map knows the systems commanders have '
          'visited. E.D.N.A. shows its data without a key; with yours it can '
          'keep your travel log there.':
      'El Elite Dangerous Star Map conoce los sistemas que han visitado los '
      'comandantes. E.D.N.A. muestra sus datos sin clave; con la tuya puede '
      'llevar allí tu diario de viaje.',
  'The login at Frontier tells E.D.N.A. who you are and lets it ask '
          'the Companion API for your fleet, your carrier and the market you '
          'are docked at. You log in on the website of Frontier; E.D.N.A. '
          'never sees your password.':
      'El inicio de sesión en Frontier le dice a E.D.N.A. quién eres y le '
      'permite pedir a la Companion API tu flota, tu portanaves y el mercado '
      'en el que estás atracado. Inicias sesión en la web de Frontier; '
      'E.D.N.A. nunca ve tu contraseña.',
  'This Device': 'Este dispositivo',
  'Volunteers who come to your aid: the Fuel Rats bring fuel when '
          'your tank runs dry, the Hull Seals repair hulls. Set up your '
          'accounts here to call them quickly.':
      'Voluntarios que acuden en tu ayuda: los Fuel Rats llevan combustible '
      'cuando se te vacía el depósito, los Hull Seals reparan cascos. '
      'Configura aquí tus cuentas para llamarlos rápidamente.',
  'AI': 'IA',
  'Model Context Protocol': 'Model Context Protocol',
  'Lets an AI assistant on this computer, such as Claude, read what '
          'E.D.N.A. knows about your game through the Model Context Protocol '
          '(MCP). It can only read: it presses no keys and changes nothing. '
          'Off until you switch it on.':
      'Permite que un asistente de IA en este ordenador, como Claude, lea lo '
      'que E.D.N.A. sabe de tu partida a través del Model Context Protocol '
      '(MCP). Solo puede leer: no pulsa teclas ni cambia nada. Desactivado '
      'hasta que lo actives.',
  'MCP Server': 'Servidor MCP',
  'Allow AI assistants': 'Permitir asistentes de IA',
  'Could not start: {error}': 'No se pudo iniciar: {error}',
  'Only programs on this computer can connect, and only with the '
          'token below. Web pages cannot. What the assistant reads goes to '
          'the AI service it uses.':
      'Solo pueden conectarse programas de este ordenador, y solo con el '
      'token de abajo. Las páginas web no pueden. Lo que lee el asistente va '
      'al servicio de IA que utiliza.',
  'Token': 'Token',
  'The assistant sends it as a bearer token in the Authorization '
          'header. A new token shuts out every assistant which has the old '
          'one.':
      'El asistente lo envía como token bearer en la cabecera Authorization. '
      'Un token nuevo deja fuera a todos los asistentes que tengan el '
      'antiguo.',
  'New token': 'Nuevo token',
  'Claude Code': 'Claude Code',
  'Copies the command which adds E.D.N.A. to Claude Code, token '
          'included. Other assistants take the same address and header.':
      'Copia el comando que añade E.D.N.A. a Claude Code, con el token '
      'incluido. Otros asistentes usan la misma dirección y cabecera.',
  'Colours': 'Colores',
  'The colours of the HUD as set in the game, or one of your own. '
          'Your other devices show the same.':
      'Los colores del HUD tal como están configurados en el juego, u otros '
      'a tu gusto. Tus otros dispositivos muestran los mismos.',
  'Chosen on the E.D.N.A. server this device is paired with.':
      'Elegido en el servidor de E.D.N.A. con el que está emparejado este '
      'dispositivo.',
  'As in the game': 'Como en el juego',
  'Elite orange': 'Naranja Elite',
  'Green': 'Verde',
  'Cyan': 'Cian',
  'Magenta': 'Magenta',
  'Purple': 'Morado',
  'Brown': 'Marrón',
  'Blue': 'Azul',
  'White': 'Blanco',
  'Paused: game {version} is newer than this version of E.D.N.A. '
          'knows':
      'En pausa: el juego {version} es más reciente de lo que conoce esta '
      'versión de E.D.N.A.',
  'No credential store of the system can be reached (on Linux: a '
          'keyring such as GNOME Keyring, KWallet or KeePassXC). Logins, API '
          'keys and tokens are kept until E.D.N.A. closes, never in plain '
          'text.':
      'No se puede acceder a ningún almacén de credenciales del sistema (en '
      'Linux: un llavero como GNOME Keyring, KWallet o KeePassXC). Los '
      'inicios de sesión, las claves de API y los tokens se guardan hasta '
      'que se cierra E.D.N.A., nunca en texto plano.',
  'Star catalogue': 'Catálogo estelar',
  'Downloading…': 'Descargando…',
  'Importing…': 'Importando…',
  'Updating…': 'Actualizando…',
  '{systems} systems, as of {date}': '{systems} sistemas, a fecha de {date}',
  'Not downloaded': 'No descargado',
  'All systems of EDSM': 'Todos los sistemas de EDSM',
  'Imports system positions from the nightly EDSM dump into the galaxy '
          'database for local searches. The download is about 4 GB. After import,'
          ' EDNA checks daily for systems updated in the last seven days.':
      'Importa las posiciones del volcado nocturno de EDSM en la base de '
      'datos galáctica para búsquedas locales. La descarga ocupa unos 4 '
      'GB. Tras la importación, EDNA comprueba a diario qué sistemas se '
      'han actualizado en los últimos siete días.',
  'Failed: {error}': 'Error: {error}',
  'Stop': 'Detener',
  'Download': 'Descargar',
  'Update': 'Actualizar',
  'Delete': 'Eliminar',
  'Not brought up to date for more than seven days: the systems EDSM '
          'learned since {date} and more than seven days ago are missing until it'
          ' is downloaded again.':
      'Sin actualizar desde hace más de siete días: los sistemas que EDSM'
      ' conoció desde el {date} y hace más de siete días faltan hasta que'
      ' se descargue de nuevo.',
  'Input': 'Entrada',
  'Joysticks & HOTAS': 'Joysticks y HOTAS',
  'Devices on this computer which E.D.N.A. uses besides the '
          'screen, such as the display of a Logitech X52 Pro.':
      'Dispositivos de este ordenador que E.D.N.A. usa además de la '
      'pantalla, como la pantalla de un Logitech X52 Pro.',
  'Linux only': 'Solo en Linux',
  'Sorry: E.D.N.A. can write to the display of the X52 on Linux only.':
      'Lo sentimos: E.D.N.A. solo puede escribir en la pantalla del X52 en '
      'Linux.',
  'Show on the display': 'Mostrar en la pantalla',
  'E.D.N.A. controls the text on the display and the lights of the buttons.':
      'E.D.N.A. controla el texto de la pantalla y la iluminación de los botones.',
  'Connected: {name}': 'Conectado: {name}',
  'An X52 is connected, but E.D.N.A. may not write to it. Give the '
          'user at the computer access with a udev rule:':
      'Hay un X52 conectado, pero E.D.N.A. no puede escribir en él. Da '
      'acceso al usuario del ordenador con una regla de udev:',
  'The display cannot be written: {reason}':
      'No se puede escribir en la pantalla: {reason}',
  'No X52 found. Connect it. If it is connected, E.D.N.A. may not '
          'see or use it: give the user at the computer access with a udev '
          'rule:':
      'No se encontró ningún X52. Conéctalo. Si está conectado, puede que '
      'E.D.N.A. no lo vea o no pueda usarlo: da acceso al usuario del '
      'ordenador con una regla de udev:',
  'Then unplug the X52 and plug it in again. The .deb and .rpm '
          'packages of E.D.N.A. bring this rule along; the Flatpak cannot.':
      'Después desconecta el X52 y vuelve a conectarlo. Los paquetes .deb y '
      '.rpm de E.D.N.A. traen esta regla; el Flatpak no puede.',
  // Preferences > Telemetry.
  'For those who watch their computers with OpenTelemetry: E.D.N.A. sends '
          'its log and its state to your collector, next to everything else you '
          'watch there. Nothing goes to the developers of E.D.N.A. or to anyone '
          'else. Off until you switch it on.':
      'Para quienes vigilan sus ordenadores con OpenTelemetry: E.D.N.A. '
      'envía su registro y su estado a tu colector, junto a todo lo demás'
      ' que vigilas allí. Nada va a los desarrolladores de E.D.N.A. ni a '
      'nadie más. Desactivado hasta que lo actives.',
  'Send telemetry': 'Enviar telemetría',
  'Sent at {time}': 'Enviado a las {time}',
  'Not sent yet': 'Nada enviado todavía',
  'Sends to an OpenTelemetry endpoint of yours, such as a collector, with '
          'OTLP over HTTP, as JSON.':
      'Envía a un endpoint de OpenTelemetry tuyo, como un colector, con '
      'OTLP sobre HTTP, en JSON.',
  'Endpoint': 'Endpoint',
  'The base address: logs go to /v1/logs, metrics to /v1/metrics. Left '
          'empty, OTEL_EXPORTER_OTLP_ENDPOINT or {endpoint}.':
      'La dirección base: los registros van a /v1/logs, las métricas a '
      '/v1/metrics. Vacío: OTEL_EXPORTER_OTLP_ENDPOINT o {endpoint}.',
  'Not an http or https address: {url}':
      'No es una dirección http o https: {url}',
  'Headers': 'Cabeceras',
  'Sent with every export, such as the credentials of the endpoint: '
          'key=value pairs separated by commas, as in '
          'OTEL_EXPORTER_OTLP_HEADERS. Left empty, that variable.':
      'Se envían con cada exportación, como las credenciales del '
      'endpoint: pares clave=valor separados por comas, como en '
      'OTEL_EXPORTER_OTLP_HEADERS. Vacío: esa variable.',
  'Signals': 'Señales',
  'Every entry of the log from the moment telemetry is switched on: what '
          'E.D.N.A. says and its requests to other services, as the debug page '
          'shows them, keys and tokens blanked out.':
      'Cada entrada del registro desde que se activa la telemetría: lo '
      'que dice E.D.N.A. y sus peticiones a otros servicios, como los '
      'muestra la página de depuración, con claves y tokens ocultos.',
  'Metrics': 'Métricas',
  'edna.info, once a minute: the version and installation of E.D.N.A., the '
          'operating system, and the version, build, language and mode of the '
          'running game. Nothing about your commander.':
      'edna.info, una vez por minuto: la versión y la instalación de '
      'E.D.N.A., el sistema operativo, y la versión, la build, el idioma '
      'y el modo del juego en marcha. Nada sobre tu comandante.',
};
