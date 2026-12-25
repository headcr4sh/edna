/// Spanish texts, see `tr`.
const Map<String, String> esSettings = {
  'Orrery anti-aliasing': 'Suavizado del planetario',
  'Automatic': 'Automático',
  "Visited Systems": "Sistemas visitados",
  "Import visited systems": "Importar sistemas visitados",
  "Never imported": "Nunca importado",
  "{count} systems on {date}": "{count} sistemas el {date}",
  "Asks Frontier for the systems the game lists as visited, also those of before the journals on this computer, and adds them to the galaxy map. Frontier may take a few minutes to prepare the list; E.D.N.A. asks again until it is there. Once a day at most.":
      "Pide a Frontier los sistemas que el juego da por visitados, también los de antes de los diarios de este ordenador, y los añade al mapa de la galaxia. Frontier puede tardar unos minutos en preparar la lista; E.D.N.A. vuelve a preguntar hasta que esté lista. Como mucho una vez al día.",
  "{count} of them were not in the journals.":
      "{count} de ellos no estaban en los diarios.",
  "Asked on {date}, last checked on {checked}.":
      "Pedido el {date}, comprobado por última vez el {checked}.",
  "Again from {date}.": "De nuevo a partir del {date}.",
  "Frontier sent a list E.D.N.A. cannot read":
      "Frontier envió una lista que E.D.N.A. no puede leer",
  "Log in at Frontier first": "Inicia sesión primero en Frontier",
  "The Frontier account has no Elite Dangerous":
      "La cuenta de Frontier no tiene Elite Dangerous",
  "Frontier did not hand the list out within an hour":
      "Frontier no entregó la lista en una hora",
  'Logged in as {user}': 'Sesión iniciada como {user}',
  'Log out': 'Cerrar sesión',
  'Waiting for the login at Frontier':
      'Esperando el inicio de sesión en Frontier',
  'Address copied': 'Dirección copiada',
  'No browser could be opened. Copy this address into a browser '
          'on this machine:':
      'No se pudo abrir ningún navegador. Copia esta dirección en un navegador de este equipo:',
  'Log in on the page of Frontier in your browser. If it did '
          'not open, copy this address into a browser on this machine:':
      'Inicia sesión en la página de Frontier en tu navegador. Si no se abrió, copia esta dirección en un navegador de este equipo:',
  'E.D.N.A. never sees your Frontier password. The browser will '
          'warn about the self-signed certificate of E.D.N.A.: accept '
          'it to continue.':
      'E.D.N.A. nunca ve tu contraseña de Frontier. El navegador advertirá del certificado autofirmado de E.D.N.A.: acéptalo para continuar.',
  'Copy address': 'Copiar dirección',
  'Open in browser': 'Abrir en el navegador',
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
  'Overlay': 'Superposición',
  'In-game HUD': 'HUD del juego',
  'Shows a HUD over the Elite Dangerous window.':
      'Muestra un HUD sobre la ventana de Elite Dangerous.',
  'Enable overlay': 'Activar superposición',
  'Horizontal visor curvature': 'Curvatura horizontal del visor',
  'Vertical visor curvature': 'Curvatura vertical del visor',
  'Background opacity': 'Opacidad del fondo',
  'Test panel': 'Panel de prueba',
  'Lorem ipsum dolor sit amet, consectetur adipiscing elit.':
      'Lorem ipsum dolor sit amet, consectetur adipiscing elit.',
  'Estimated time left is {time}, assuming 10 minutes from docking clearance.':
      'Quedan aproximadamente {time}, contando diez minutos desde la autorización de atraque.',
  'Set Elite Dangerous to Borderless mode to use the overlay. Exclusive '
          'fullscreen hides the HUD.':
      'Configura Elite Dangerous en modo sin bordes para usar la '
      'superposición. La pantalla completa exclusiva oculta el HUD.',
  'GUI Focus: {focus}': 'Foco de la interfaz: {focus}',
  'Main Menu': 'Menú principal',
  'Cockpit': 'Cabina',
  'Internal panel': 'Panel interno',
  'Navigation panel': 'Panel de navegación',
  'Navigation': 'Navegación',
  'Cobra Test': 'Prueba de la Cobra',
  'Comms panel': 'Panel de comunicaciones',
  'Role panel': 'Panel de rol',
  'Station services': 'Servicios de la estación',
  'Carrier Management': 'Gestión de portanaves',
  'Detailed Surface Scanner': 'Escáner de superficie detallado',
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
  'After successful conversion, E.D.N.A. moves the BMP to '
          '“originals” or deletes it if this option is off.':
      'Tras una conversión correcta, E.D.N.A. mueve el archivo BMP a la '
      'carpeta «originals» o lo elimina si esta opción está desactivada.',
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
  'Last read in full on {date}.': 'Última lectura completa el {date}.',
  'Read all journals again': 'Volver a leer todos los diarios',
  'Reads every journal again from the first one, for what E.D.N.A. has learned to find in them since. What it has kept stays.':
      'Vuelve a leer cada diario desde el primero, por lo que E.D.N.A. ha aprendido a encontrar en ellos desde entonces. Lo que ya guardó se queda.',
  'Not found': 'No encontrado',
  'Frontier Account': 'Cuenta de Frontier',
  'Frontier Login': 'Inicio de sesión de Frontier',
  'Client Id': 'ID de cliente',
  'Not configured': 'Sin configurar',
  'Needed to log in': 'Necesario para iniciar sesión',
  'This build of E.D.N.A. has no Frontier client id of its own. '
          'Register an application at Frontier with the redirect URIs '
          '{https} and {app}, and enter the client id it was given.':
      'Esta compilación de E.D.N.A. no tiene un ID de cliente de Frontier propio. Registra una aplicación en Frontier con las URI de redirección {https} y {app}, e introduce el ID de cliente que te den.',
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
  'Inara Application': "Aplicación de Inara",
  'Application Key': "Clave de aplicación",
  'This build of E.D.N.A. has no generic Inara key of its own. '
          'Inara hands one out to applications for read-only '
          'questions; it is never used to send anything.':
      "Esta compilación de E.D.N.A. no tiene una clave genérica de Inara propia. Inara da una a las aplicaciones para consultas de solo lectura; nunca se usa para enviar nada.",
  'Inara Application Key': "Clave de aplicación de Inara",
  'Generic key Inara gave the application':
      "Clave genérica que Inara dio a la aplicación",
  'Configured': 'Configurado',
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
  'Hands what the journal tells about your commander over to inara.cz, as far as you choose below, in batches of at most one request per minute. Off until you say otherwise.':
      'Entrega a inara.cz lo que el diario cuenta de tu comandante, en la medida que elijas abajo, en lotes de como máximo una solicitud por minuto. Desactivado hasta que digas lo contrario.',
  'Send all': 'Enviar todo',
  'Jumps and dockings': 'Saltos y atraques',
  'Landings': 'Aterrizajes',
  'Pilot ranks': 'Rangos de piloto',
  'Statistics': 'Estadísticas',
  'Reputation': 'Reputación',
  'Ships and fleet': 'Naves y flota',
  'Ship loadouts': 'Equipamiento de naves',
  'Suit loadouts': 'Equipamientos de traje',
  'Permits': 'Permisos',
  'At the start of a session': 'Al inicio de una sesión',
  'Names the commanders you fought':
      'Nombra a los comandantes con los que luchaste',
  'Inara sends them a friend request':
      'Inara les envía una solicitud de amistad',
  'Look up commander profiles with your Inara API key.':
      'Consulta los perfiles de comandantes con tu clave de API de Inara.',
  'Inara Profile': 'Perfil de Inara',
  'Not asked yet': 'Aún no consultado',
  'Expert': 'Experto',
  'HUD Effects': 'Efectos del HUD',
  'Adds glow to the HUD and animates the backdrop and page transitions.':
      'Hace brillar el HUD y anima el fondo y las transiciones entre páginas.',
  'Scan lines and running light': 'Líneas de escaneo y luz en movimiento',
  'Scan lines over the backdrop, light running along the rules and the planets of the logo moving. Only with HUD Effects on.':
      'Líneas de escaneo sobre el fondo, luz que recorre las líneas y los planetas del logotipo en movimiento. Solo con los efectos del HUD.',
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
  'The Spansh file has changed or cannot be resumed. Start a new download.':
      'El archivo de Spansh ha cambiado o no se puede reanudar la descarga. Inicia una nueva descarga.',
  'Ask Spansh about colonies': 'Preguntar a Spansh por colonias',
  'Offers the Colonies layer of the Galaxy Map and colonies in '
          '"Find nearest…". E.D.N.A. sends Spansh a position and nothing '
          'about you, for the 100 colonies nearest to you and to where '
          'the map rests, at most every 10 seconds; answers are kept for '
          'a day. Off until you switch it on.':
      'Ofrece la capa Colonias del mapa de la galaxia y las colonias en «Buscar el más cercano…». E.D.N.A. envía a Spansh una posición y nada sobre ti, para las 100 colonias más cercanas a ti y al punto donde se detiene el mapa, como mucho cada 10 segundos; las respuestas se guardan un día. Desactivado hasta que lo actives.',
  'Spansh provides system positions and main star types for the '
          'Galaxy Map. The local catalogue lets you search offline.':
      'Spansh proporciona las posiciones de los sistemas y los tipos de '
      'las estrellas principales para el Mapa de la galaxia. El catálogo '
      'local te permite buscar sin conexión.',
  'Importing…': 'Importando…',
  'Updating…': 'Actualizando…',
  '{processed} processed · {added} added':
      '{processed} procesados · {added} añadidos',
  '{n} systems/s': '{n} sistemas/s',
  '{minutes} min': '{minutes} min',
  '{seconds} s': '{seconds} s',
  'Estimated time left at the current import rate':
      'Tiempo restante estimado al ritmo de importación actual',
  'Finalizing catalogue…': 'Finalizando el catálogo…',
  'Pause': 'Pausar',
  'Resume': 'Reanudar',
  '{systems} systems, as of {date}': '{systems} sistemas, a fecha de {date}',
  'Not downloaded': 'No descargado',
  'E.D.N.A. imports the full catalogue as it downloads (about 6.6 '
          'GB), then checks daily for smaller updates.':
      'E.D.N.A. importa el catálogo completo durante la descarga (unos '
      '6,6 GB) y luego busca actualizaciones más pequeñas a diario.',
  'Spansh updates cover up to six months. Download the full catalogue '
          'again to catch up.':
      'Las actualizaciones de Spansh cubren hasta seis meses. Vuelve a '
      'descargar el catálogo completo para ponerte al día.',
  'Failed: {error}': 'Error: {error}',
  'Stop': 'Detener',
  'Download': 'Descargar',
  'Update': 'Actualizar',
  'Delete': 'Eliminar',
  'Linux only': 'Solo en Linux',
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
  // The lights of the X52.
  'Lights, display and ministick': 'Luces, pantalla y ministick',
  'Set up on the drawing': 'Ajustes en el dibujo',
  'Combat mode': 'Modo combate',
  'Analysis mode': 'Modo análisis',
  'Leave the FSS': 'Salir del escáner de sistema',
  'Mode selector': 'Selector de modo',
  'FSS scanner': 'Escáner FSS',
  'Set when the selector rests on this mode, and again on boarding the ship or SRV and on entering supercruise, where the FSS opens. E.D.N.A. presses the toggles of the game only if needed, and leaves what you set with them in between.':
      'Se activa cuando el selector se queda en este modo, y de nuevo al subir a la nave o al VRS y al entrar en supercrucero, donde se abre el escáner de sistema. E.D.N.A. pulsa los conmutadores del juego solo si hace falta y respeta lo que ajustes con ellos entretanto.',
  'E.D.N.A. drives the display, the lights and the mode selector of the X52 while you play.':
      'E.D.N.A. controla la pantalla, la iluminación y el selector de modo del X52 mientras juegas.',
  'Each mode of the stick has its own page. Point at a callout to find its control on the drawing.':
      'Cada modo del stick tiene su propia página. Señala una etiqueta para encontrar su control en el dibujo.',
  'Info': 'Info',
  'The X52 with E.D.N.A.': 'El X52 con E.D.N.A.',
  'The display shows the first of these that applies:':
      'La pantalla muestra lo primero de esto que se cumpla:',
  'Jump in 5s during the FSD countdown, then Jumping: ETA 13s with the estimated flight time remaining. The destination is shown below.':
      'Jump in 5s aparece durante la cuenta atrás del FSD y, después, Jumping: ETA 13s indica el tiempo de vuelo restante estimado. El destino se muestra debajo.',
  '> DOCKING or > AUTODOCK with the estimated landing time remaining in MM:SS. During manual docking, !LANDING GEAR! alternates with the countdown while the gear is up.':
      '> DOCKING o > AUTODOCK con el tiempo estimado restante para aterrizar en formato MM:SS. En el atraque manual, !LANDING GEAR! se alterna con la cuenta atrás mientras el tren esté recogido.',
  'The pad number is always shown. Where the entrance layout is known, [R←→G] means red lights on the left and green on the right when flying in. The next line shows the pad’s clock position and depth, such as 6 o\'clock near, using the EDDI pad table.':
      'Siempre se muestra el número de la plataforma. Si se conoce la disposición de la entrada, [R←→G] indica luces rojas a la izquierda y verdes a la derecha al entrar. La línea siguiente indica la posición horaria y la profundidad de la plataforma según la tabla de EDDI.',
  'The greeting when the stick is connected, and the ships when you switch them.':
      'El saludo al conectar el stick, y las naves cuando las cambias.',
  'The station, while docked.': 'La estación, mientras estás atracado.',
  'The star system, otherwise.': 'Si no, el sistema estelar.',
  'Clock and backlight': 'Reloj y retroiluminación',
  'The clock and the date show the time as E.D.N.A. shows it, the game\'s or this device\'s, the same in every mode. The brightness of the display and how long it stays lit after a change are set per mode.':
      'El reloj y la fecha muestran la hora tal como la muestra E.D.N.A., la del juego o la de este dispositivo, la misma en todos los modos. El brillo de la pantalla y cuánto tiempo sigue encendida tras un cambio se ajustan por modo.',
  'Each mode has its own colours for the buttons. They flash red while the game reports danger, an interdiction, overheating, or low oxygen or health on foot.':
      'Cada modo tiene sus propios colores para los botones. Parpadean en rojo mientras el juego indica peligro, una interdicción, sobrecalentamiento, o a pie poco oxígeno o poca salud.',
  'Each mode of the stick has its own page; the page of the mode selected on the stick opens first. Point at a callout to find its control on the drawing.':
      'Cada modo del stick tiene su propia página; primero se abre la del modo elegido en el stick. Señala una etiqueta para encontrar su control en el dibujo.',
  'In each mode the selector can set combat mode, analysis mode or the FSS. E.D.N.A. presses the toggles of the game only when the cockpit differs, and only in the ship or SRV, with no panel or map open and not in a jump.':
      'En cada modo, el selector puede activar el modo combate, el modo análisis o el FSS. E.D.N.A. pulsa los conmutadores del juego solo si la cabina no coincide, y solo en la nave o el VRS, sin panel ni mapa abiertos y fuera de un salto.',
  'Modes 1 and 3 are set at once. The wheel passes mode 2 between them, so mode 2 is set only once it rests there.':
      'Los modos 1 y 3 se activan al instante. La rueda pasa por el modo 2 entre ellos, así que el modo 2 solo se activa cuando se queda ahí.',
  'It is set again when you board the ship or SRV, enter or leave supercruise, jump, dock or undock. In between, what you set with the keys of the game stands.':
      'Se vuelve a activar al subir a la nave o al VRS, entrar o salir del supercrucero, saltar, atracar o despegar. Entretanto se respeta lo que ajustes con las teclas del juego.',
  'The FSS opens only in supercruise: elsewhere its mode is analysis mode, and the FSS opens on entering supercruise. The SRV has no FSS.':
      'El FSS solo se abre en supercrucero: fuera de él su modo es el modo análisis, y el FSS se abre al entrar en supercrucero. El VRS no tiene FSS.',
  'Ministick and pinkie switch': 'Ministick y botón meñique',
  'Per mode, the ministick can move the pointer, and the pinkie switch can hold Shift, for bindings with Shift in the game, and light SHIFT on the display.':
      'Por modo, el ministick puede mover el puntero, y el botón meñique puede mantener Mayús, para asignaciones con Mayús en el juego, y encender SHIFT en la pantalla.',
  'How the stick is driven: libx52 by Nirenjan Krishnan. Where the landing pads are: EDDI. How long docking is granted: the Elite Dangerous Wiki.':
      'Cómo se controla el stick: libx52 de Nirenjan Krishnan. Dónde están las plataformas: EDDI. Cuánto tiempo se autoriza el atraque: la Elite Dangerous Wiki.',
  'Left wheel: activity':
      'Rueda izquierda: actividad',
  'Right wheel: overlay':
      'Rueda derecha: superposición',
  'Wheels below the display':
      'Ruedas bajo la pantalla',
  'Holds Shift for bindings with Shift in the game, and lights SHIFT on the display.':
      'Mantiene Mayús para asignaciones con Mayús en el juego y enciende SHIFT en la pantalla.',
  'Turn the wheel to switch the activity: down for the next, up for the one before. The display names the new one.':
      'Girar la rueda cambia de actividad: hacia abajo la siguiente, hacia arriba la anterior. La pantalla indica la nueva.',
  'Turn the wheel to change the opacity of the background of the overlay, from 30 to 100 %; click it to switch the debug view of the overlay on or off.':
      'Girar la rueda cambia la opacidad del fondo de la superposición, del 30 al 100 %; un clic activa o desactiva su vista de depuración.',
  'Per mode, the two wheels of the X52 Pro can control E.D.N.A.:':
      'Por modo, las dos ruedas del X52 Pro pueden controlar E.D.N.A.:',
  'Left wheel: turning it down switches to the next activity, up to the one before. Quick notches are counted and the activity changes once, half a second after the last; the display names it for 3 seconds. Its click stays with the stick, which switches between its clock and stopwatch.':
      'Rueda izquierda: girarla hacia abajo pasa a la siguiente actividad, hacia arriba a la anterior. Los pasos rápidos se cuentan y la actividad cambia una sola vez, medio segundo después del último; la pantalla la indica durante 3 segundos. Su clic queda para el stick, que cambia con él entre reloj y cronómetro.',
  'Right wheel: turning it up makes the background of the overlay more opaque, down less, from 30 to 100 %; the display shows the new value for 2 seconds. A click switches the debug view of the overlay on or off.':
      'Rueda derecha: girarla hacia arriba hace el fondo de la superposición más opaco, hacia abajo menos, del 30 al 100 %; la pantalla muestra el nuevo valor durante 2 segundos. Un clic activa o desactiva la vista de depuración de la superposición.',
  'Pinkie switch as Shift': 'Botón meñique como Mayús',
  'Mode {n}': 'Modo {n}',
  'selected on the stick': 'seleccionado en el stick',
  'Backlight always on': 'Luz siempre encendida',
  'Backlight off after {seconds} s': 'Apagado tras {seconds} s',
  'Ministick as mouse': 'Ministick como ratón',
  'Display': 'Pantalla',
  'No access': 'Sin acceso',
  'Ministick not found': 'Ministick no encontrado',
  'Fire button': 'Botón de disparo',
  'Button A': 'Botón A',
  'Button B': 'Botón B',
  'Button D': 'Botón D',
  'Button E': 'Botón E',
  'POV hat 2': 'Seta POV 2',
  'Toggles T1 and T2': 'Interruptores T1 y T2',
  'Toggles T3 and T4': 'Interruptores T3 y T4',
  'Toggles T5 and T6': 'Interruptores T5 y T6',
  'Clutch button (i)': 'Botón de embrague (i)',
  'Amber': 'Ámbar',
  'Red': 'Rojo',
  'Lights of the throttle scale': 'Luces de la escala del acelerador',
  'Drawing of the X52 Pro': 'Dibujo del X52 Pro',
  'Sorry: E.D.N.A. can control the X52 on Linux only.':
      'Lo sentimos: E.D.N.A. solo puede controlar el X52 en Linux.',
  'Connect to Elite Dangerous': 'Conectar con Elite Dangerous',
  'Hardware': 'Hardware',
  'HOTAS & Lighting': 'HOTAS e iluminación',
  'Connect a Logitech X52 Pro or a be quiet! Dark Mount, or set up lighting for Razer devices and QMK keyboards.':
      'Conecta un Logitech X52 Pro o un be quiet! Dark Mount, o configura la iluminación de dispositivos Razer y teclados QMK.',
  'Light Razer devices': 'Iluminar dispositivos Razer',
  'E.D.N.A. lights your Razer devices in the colour of the HUD, flashes them red in danger, as the X52, and lets them breathe in the colours of hyperspace during a jump. Devices without breathing stay in the first of these colours. Their own lighting cannot be read: when this is turned off, they keep the colour of the HUD.':
      'E.D.N.A. ilumina tus dispositivos Razer del color del HUD, los hace parpadear en rojo ante el peligro, como el X52, y los hace respirar en los colores del hiperespacio durante un salto. Los dispositivos sin efecto de respiración se quedan en el primero de esos colores. Su propia iluminación no se puede leer: al desactivar esto, conservan el color del HUD.',
  'Lit through the OpenRazer driver.':
      'Iluminados mediante el controlador OpenRazer.',
  'The OpenRazer driver is not loaded. Install it as openrazer.github.io describes for your distribution; its daemon is not needed.':
      'El controlador OpenRazer no está cargado. Instálalo como describe openrazer.github.io para tu distribución; su demonio no hace falta.',
  'No Razer device with lights found.':
      'No se ha encontrado ningún dispositivo Razer con iluminación.',
  'E.D.N.A. may not write to the Razer devices. Add the user at the computer to the group plugdev, then log in again:':
      'E.D.N.A. no puede escribir en los dispositivos Razer. Añade el usuario del ordenador al grupo plugdev y vuelve a iniciar sesión:',
  'The lights cannot be set: {reason}':
      'No se puede ajustar la iluminación: {reason}',
  'Keyboards': 'Teclados',
  'Mice': 'Ratones',
  'Headsets': 'Auriculares',
  'Mouse mats': 'Alfombrillas',
  'Keypads': 'Keypads',
  'Linux and Windows only': 'Solo en Linux y Windows',
  'Sorry: E.D.N.A. can light Razer devices on Linux, with the OpenRazer driver, and on Windows, with Razer Synapse, only.':
      'Lo sentimos: E.D.N.A. solo puede iluminar dispositivos Razer en Linux, con el controlador OpenRazer, y en Windows, con Razer Synapse.',
  'E.D.N.A. lights your Razer devices in the colour of the HUD, flashes them red in danger, as the X52, and lets them breathe in the colours of hyperspace during a jump, through Razer Synapse. When this is turned off, Synapse lights them as before.':
      'E.D.N.A. ilumina tus dispositivos Razer del color del HUD mediante Razer Synapse, los hace parpadear en rojo ante el peligro, como el X52, y los hace respirar en los colores del hiperespacio durante un salto. Al desactivar esto, Synapse los ilumina como antes.',
  'Kinds of devices': 'Tipos de dispositivos',
  'All kinds Synapse knows': 'Todos los tipos que conoce Synapse',
  'Synapse lights all devices of a kind together and does not tell which are connected: turn off the kinds E.D.N.A. is to leave alone.':
      'Synapse ilumina a la vez todos los dispositivos de un tipo y no dice cuáles están conectados: desactiva los tipos que E.D.N.A. debe dejar en paz.',
  'Razer Synapse does not answer. Install it with Chroma Connect, which brings the Chroma SDK, and keep it running.':
      'Razer Synapse no responde. Instálalo con Chroma Connect, que trae el Chroma SDK, y mantenlo en marcha.',
  'Backlight': 'Retroiluminación',
  'Underglow': 'Iluminación inferior',
  'RGB matrix': 'Matriz RGB',
  'LED matrix': 'Matriz LED',
  'Lights under the keys in one colour: E.D.N.A. sets how bright they are.':
      'Luces bajo las teclas de un solo color: E.D.N.A. ajusta su brillo.',
  'A strip of coloured lights, often under the keyboard.':
      'Una tira de luces de colores, a menudo bajo el teclado.',
  'A coloured light under every key: E.D.N.A. lights them all in one colour.':
      'Una luz de color bajo cada tecla: E.D.N.A. las ilumina todas del mismo color.',
  'A light for every key in one colour: E.D.N.A. sets how bright they are.':
      'Una luz por tecla de un solo color: E.D.N.A. ajusta su brillo.',
  'Lit through Razer Synapse.': 'Iluminado a través de Razer Synapse.',
  'Sorry: E.D.N.A. can light QMK keyboards on Linux only.':
      'Lo sentimos: E.D.N.A. solo puede iluminar teclados QMK en Linux.',
  'Light QMK keyboards': 'Iluminar teclados QMK',
  'E.D.N.A. lights your keyboards with QMK and VIA in the colour of the HUD, flashes them red in danger, as the X52, and lets them breathe in the colours of hyperspace during a jump. Lights in one colour only get brighter and darker. Nothing is saved on the keyboard: when this is turned off, it gets its own lighting back.':
      'E.D.N.A. ilumina tus teclados con QMK y VIA del color del HUD, los hace parpadear en rojo en peligro, como el X52, y los hace respirar con los colores del hiperespacio durante un salto. Las luces de un solo color solo se vuelven más claras y más oscuras. No se guarda nada en el teclado: al desactivar esto, recupera su propia iluminación.',
  'Lit through VIA.': 'Iluminado a través de VIA.',
  'No keyboard with VIA found. E.D.N.A. lights keyboards whose QMK firmware has VIA turned on, as the VIA app does.':
      'No se encontró ningún teclado con VIA. E.D.N.A. ilumina los teclados cuyo firmware QMK tiene VIA activado, como hace la aplicación VIA.',
  'E.D.N.A. may not write to the keyboard. Let the user at the computer write to it with a udev rule:':
      'E.D.N.A. no puede escribir en el teclado. Permíteselo al usuario del ordenador con una regla de udev:',
  'Another program, such as IO Center, has the keyboard. E.D.N.A. takes it once it is closed.':
      'Otro programa, como IO Center, tiene el teclado. E.D.N.A. lo toma en cuanto se cierre.',
  'Keyboard': 'Teclado',
  'Click a display key above the numpad to assign a game action. Icons and key assignments stay on the keyboard when you turn this off or close E.D.N.A.':
      'Haz clic en una tecla con pantalla sobre el teclado numérico para asignarle una acción del juego. El teclado conserva los iconos y las asignaciones al desactivar esta opción o cerrar E.D.N.A.',
  'Waiting for the Elite Dangerous key bindings.':
      'Esperando las asignaciones de teclas de Elite Dangerous.',
  'In Elite Dangerous under Options → Controls, assign a key with or without Shift, Ctrl, Alt or Win.':
      'En Elite Dangerous, en Opciones → Controles, asigna una tecla con o sin Mayús, Ctrl, Alt o Windows.',
  'Physical keyboard layout': 'Distribución física del teclado',
  'US ANSI': 'US ANSI',
  'DE ISO': 'DE ISO',
  'UK ISO': 'UK ISO',
  'FR ISO': 'FR ISO',
  '{keys} keys · {edge} edge LEDs': '{keys} teclas · {edge} LED del borde',
  'No Dark Mount found.': 'No se encontró ningún Dark Mount.',
  'Nothing': 'Nada',
  'Target next system in route': 'Seleccionar el siguiente sistema de la ruta',
  'Full Spectrum System Scanner': 'Escáner de sistema de espectro completo',
  'Toggle orbit lines': 'Alternar líneas orbitales',
  'Switch cockpit mode': 'Cambiar modo de cabina',
  'Target highest threat': 'Seleccionar la mayor amenaza',
  'Preview jump': 'Probar salto',
  'Preview danger': 'Probar alerta de peligro',
  'Stop the preview': 'Detener la vista previa',
  'Display keys · Retrying automatically ({reason})':
      'Teclas con pantalla · Reintento automático ({reason})',
  'The display keys are ready.': 'Las teclas con pantalla están listas.',
  'The numpad with the display keys is not attached.':
      'El teclado numérico con las teclas con pantalla no está conectado.',
  'Key assignments': 'Asignación de teclas',
  'E.D.N.A. supports the Dark Mount on Linux only.':
      'E.D.N.A. solo admite el Dark Mount en Linux.',
  'The edge LEDs pulse blue during hyperspace jumps and red in danger. The keys keep their colours. Your colours return after effects and stay on when E.D.N.A. closes. Close IO Center before connecting.':
      'Los LED del borde pulsan en azul durante los saltos al hiperespacio y en rojo en caso de peligro. Las teclas conservan sus colores. Tus colores se recuperan tras los efectos y se mantienen al cerrar E.D.N.A. Cierra IO Center antes de conectar.',
  'Colour editing is paused during the preview.':
      'La edición de colores se pausa durante la vista previa.',
  'Choose a colour, then click an LED to apply it.':
      'Elige un color y haz clic en un LED para aplicarlo.',
  'Reset LED colours': 'Restablecer colores de los LED',
  'Add colour': 'Añadir color',
  'Remove selected colour from palette':
      'Quitar el color seleccionado de la paleta',
  'be quiet! Dark Mount': 'be quiet! Dark Mount',
  '#RRGGBB': '#RRGGBB',
  'LED {id} · {colour}': 'LED {id} · {colour}',
  'Sent with every export, such as the credentials of the endpoint. Without any, those of OTEL_EXPORTER_OTLP_HEADERS.':
      'Se envían con cada exportación, como las credenciales del punto de conexión. Si no hay ninguna, las de OTEL_EXPORTER_OTLP_HEADERS.',
  'Key': 'Clave',
  'Add header': 'Añadir cabecera',
  'Show values': 'Mostrar valores',
  'Hide values': 'Ocultar valores',
  'Missing': 'Falta',
  'Not allowed': 'No permitido',
  'Used twice': 'Repetido',
};
