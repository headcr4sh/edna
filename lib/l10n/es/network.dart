/// Spanish texts, see `tr`.
const Map<String, String> esNetwork = {
  'The connection to the server is lost. The view opens again as '
          'soon as it is back.':
      'Se ha perdido la conexión con el servidor. La vista se abrirá de '
      'nuevo en cuanto vuelva.',
  'Elite Dangerous is not running. The view opens again as soon as '
          'it is.':
      'Elite Dangerous no se está ejecutando. La vista se abrirá de nuevo en '
      'cuanto lo haga.',
  'The view is available again.': 'La vista vuelve a estar disponible.',
  'No connection to the server': 'Sin conexión con el servidor',
  'DEVELOPER BUILD': 'VERSIÓN DE DESARROLLO',
  'Not answering: {services}': 'No responden: {services}',
  'See Status & information': 'Consulta Estado e información',
  'Frontier Companion API': 'Frontier Companion API',
  'Frontier login': 'Inicio de sesión de Frontier',
  'Elite Dangerous server status':
      'Estado de los servidores de Elite Dangerous',
  'Maintenance (HTTP 418)': 'Mantenimiento (HTTP 418)',
  // Pairing dialogs.
  'No device is paired yet. Only paired devices can connect to this '
          'E.D.N.A. server.':
      'Aún no hay ningún dispositivo emparejado. Solo los dispositivos '
      'emparejados pueden conectarse a este servidor de E.D.N.A.',
  'Web browser': 'Navegador web',
  'Server stopped': 'Servidor detenido',
  'Connected': 'Conectado',
  'Not connected': 'No conectado',
  'Unpair': 'Desemparejar',
  '{count} browser(s) connecting…': '{count} navegador(es) conectándose…',
  'Pair new device': 'Emparejar un dispositivo nuevo',
  'Server not running': 'El servidor no se está ejecutando',
  'Pairing needs the E.D.N.A. server, which only runs while the game '
          'does and E.D.N.A. is in server mode.':
      'Para emparejar hace falta el servidor de E.D.N.A., que solo se '
      'ejecuta mientras el juego está en marcha y E.D.N.A. está en modo '
      'servidor.',
  'Close': 'Cerrar',
  'Pair a new device': 'Emparejar un dispositivo nuevo',
  'Scan this QR code with E.D.N.A. on the other device, or enter the '
          'code there.':
      'Escanea este código QR con E.D.N.A. en el otro dispositivo, o '
      'introduce allí el código.',
  'Valid for another {time} minutes.': 'Válido durante {time} minutos más.',
  'Or pair by address:': 'O empareja por dirección:',
  'Or open in a browser and enter the code:':
      'O ábrelo en un navegador e introduce el código:',
  'Cancel': 'Cancelar',
  'In network': 'En la red',
  'Not selected': 'No seleccionado',
  'Connecting…': 'Conectando…',
  'Connection failed': 'Error de conexión',
  'No server is paired yet. Put the server into pairing mode in its '
          'preferences, then scan its QR code or enter its address and code.':
      'Aún no hay ningún servidor emparejado. Pon el servidor en modo de '
      'emparejamiento en sus preferencias y luego escanea su código QR o '
      'introduce su dirección y su código.',
  'Forget this server': 'Olvidar este servidor',
  'Found in your network, not paired yet. Tap one and enter the code '
          'its server shows:':
      'Encontrados en tu red, aún sin emparejar. Toca uno e introduce el '
      'código que muestra su servidor:',
  'Pair with code…': 'Emparejar con código…',
  'Scan QR code': 'Escanear código QR',
  'Enter the address and the six digit code.':
      'Introduce la dirección y el código de seis dígitos.',
  'Pair with a server': 'Emparejar con un servidor',
  'Pair with {server}': 'Emparejar con {server}',
  'Enter the 6-digit code the server shows in its preferences '
          '(Paired Devices, Pair new device).':
      'Introduce el código de 6 dígitos que muestra el servidor en sus '
      'preferencias (Dispositivos emparejados, Emparejar un dispositivo '
      'nuevo).',
  'Server address': 'Dirección del servidor',
  'hostname, ip, hostname:port or [ipv6]:port':
      'nombre de host, IP, nombre de host:puerto o [IPv6]:puerto',
  'Pairing code': 'Código de emparejamiento',
  'Pair': 'Emparejar',
  'Scan the QR code of the server': 'Escanea el código QR del servidor',
  // Pairing errors.
  'The server presented a different certificate than the one this '
          'device was paired with. Forget the server in the preferences and '
          'pair again, if you trust it.':
      'El servidor presentó un certificado distinto del que tenía cuando se '
      'emparejó este dispositivo. Si confías en él, olvida el servidor en '
      'las preferencias y vuelve a emparejarlo.',
  'The server refused this device. It may have unpaired it. Pair '
          'again: put the server into pairing mode (preferences, Paired '
          'Devices), then forget the server here and pair with it anew.':
      'El servidor rechazó este dispositivo. Puede que lo haya '
      'desemparejado. Vuelve a emparejarlo: pon el servidor en modo de '
      'emparejamiento (preferencias, Dispositivos emparejados), olvida aquí '
      'el servidor y empareja de nuevo.',
  'The server did not present a certificate.':
      'El servidor no presentó ningún certificado.',
  'The server refused the pairing code. Is the server in pairing '
          'mode, and is the code still current?':
      'El servidor rechazó el código de emparejamiento. ¿Está el servidor en '
      'modo de emparejamiento y sigue siendo válido el código?',
  'The server answered {status} to the pairing request.':
      'El servidor respondió {status} a la solicitud de emparejamiento.',
  'The server sent something unexpected.': 'El servidor envió algo inesperado.',
  'Could not reach the server: {error}':
      'No se pudo contactar con el servidor: {error}',
  'The server could not prove it knows the pairing code. Somebody '
          'might be listening in, pairing was cancelled.':
      'El servidor no pudo demostrar que conoce el código de emparejamiento. '
      'Puede que alguien esté escuchando; se canceló el emparejamiento.',
  // Web client.
  'The server sent no token.': 'El servidor no envió ningún token.',
  'The server is not in pairing mode. Open the preferences of '
          'E.D.N.A. on the server and choose "Pair new device".':
      'El servidor no está en modo de emparejamiento. Abre las preferencias '
      'de E.D.N.A. en el servidor y elige «Emparejar un dispositivo nuevo».',
  'Wrong code. Pairing mode ended: start it again on the server.':
      'Código incorrecto. El modo de emparejamiento ha terminado: vuelve a '
      'iniciarlo en el servidor.',
  'Wrong code. {count} attempts left.':
      'Código incorrecto. Quedan {count} intentos.',
  'The server refused this page.': 'El servidor rechazó esta página.',
  'The server answered {status}.': 'El servidor respondió {status}.',
  'The connection to the server was lost.':
      'Se perdió la conexión con el servidor.',
  'This browser is not paired with the server (any more). Pair it '
          'again.':
      'Este navegador no está emparejado con el servidor (o ha dejado de '
      'estarlo). Vuelve a emparejarlo.',
  'The server cannot be reached. Trying again…':
      'No se puede contactar con el servidor. Reintentando…',
  'No connection to the server.': 'Sin conexión con el servidor.',
  'the route request': 'la solicitud de ruta',
  'the bookmark request': 'la solicitud de marcador',
  'the login': 'el inicio de sesión',
  'the logout': 'el cierre de sesión',
  'No connection to the E.D.N.A. server.':
      'Sin conexión con el servidor de E.D.N.A.',
  'Could not send {what} to the E.D.N.A. server: {error}':
      'No se pudo enviar {what} al servidor de E.D.N.A.: {error}',
  'Pair this browser': 'Emparejar este navegador',
  'On the computer which runs Elite Dangerous, open the preferences '
          'of E.D.N.A., choose "Pair new device" and enter the six digits it '
          'shows.':
      'En el ordenador en el que se ejecuta Elite Dangerous, abre las '
      'preferencias de E.D.N.A., elige «Emparejar un dispositivo nuevo» e '
      'introduce los seis dígitos que muestra.',
  'Name of this browser': 'Nombre de este navegador',
  'Pairing…': 'Emparejando…',
  'The server uses a certificate it made itself, which is why your '
          'browser warned you. Only enter the code if this address is the '
          'one of your own computer.':
      'El servidor usa un certificado creado por él mismo; por eso te ha '
      'avisado el navegador. Introduce el código solo si esta dirección es '
      'la de tu propio ordenador.',
  'On Foot': 'A pie',
  'SRV': 'VRS',
  'Ship Controls': 'Controles de la nave',
  'Ship Status': 'Estado de la nave',
  'System Map': 'Mapa del sistema',
  'Galaxy Map': 'Mapa de la galaxia',
  'Wing': 'Ala',
  'Camera Suite': 'Cámara',
  'Comms': 'Comunicaciones',
  'Pilot Information': 'Información del piloto',
  'Status & information': 'Estado e información',
  'Forget this pairing': 'Olvidar este emparejamiento',
  'This Browser': 'Este navegador',
  'How this browser is shown on the E.D.N.A. server.':
      'Cómo se muestra este navegador en el servidor de E.D.N.A.',
  'Asks for a pairing code again. The server lists this browser until it is unpaired there.':
      'Vuelve a pedir un código de emparejamiento. El servidor muestra este navegador hasta que se desempareje allí.',
  'Connecting to the server…': 'Conectando con el servidor…',
  'Elite Dangerous is not running.': 'Elite Dangerous no se está ejecutando.',
  'Waiting for the server…': 'Esperando al servidor…',
  // Web client page served by the server.
  'E.D.N.A. server': 'Servidor de E.D.N.A.',
  'This server is running, but it has no web client to deliver.':
      'Este servidor está en marcha, pero no tiene ningún cliente web que '
      'servir.',
  'Build it with {make} and put the result in the {dir} directory '
          'next to the E.D.N.A. executable (or point {env} to it).':
      'Compílalo con {make} y pon el resultado en el directorio {dir}, junto '
      'al ejecutable de E.D.N.A. (o haz que {env} apunte a él).',
  'This E.D.N.A. instance does not log into Frontier.':
      'Esta instancia de E.D.N.A. no inicia sesión en Frontier.',
  'The login did not work: {error}':
      'El inicio de sesión no ha funcionado: {error}',
  // Frontier.
  'This login does not match the one this E.D.N.A. instance started. '
          'Ask the player to start the login again.':
      'Este inicio de sesión no corresponde al que inició esta instancia de '
      'E.D.N.A. Pide al jugador que vuelva a iniciar sesión.',
  'Frontier did not log the player in: {reason}':
      'Frontier no ha iniciado la sesión del jugador: {reason}',
  'The response from Frontier carries no authorization code.':
      'La respuesta de Frontier no contiene ningún código de autorización.',
  'The login at Frontier has expired and cannot be renewed. Ask the '
          'player to log in again.':
      'La sesión de Frontier ha caducado y no se puede renovar. Pide al '
      'jugador que vuelva a iniciar sesión.',
  'Frontier answered the token request with something that is not '
          'JSON (HTTP {status}).':
      'Frontier respondió a la solicitud de token con algo que no es JSON '
      '(HTTP {status}).',
  'Frontier answered the token request without a JSON object.':
      'Frontier respondió a la solicitud de token sin un objeto JSON.',
  'Frontier did not hand out an access token.':
      'Frontier no entregó ningún token de acceso.',
  'Frontier answered with HTTP {status}.':
      'Frontier respondió con HTTP {status}.',
  'This E.D.N.A. instance cannot log into Frontier. Start the '
          'E.D.N.A. server on the machine Elite Dangerous runs on and log in '
          'there or from a client.':
      'Esta instancia de E.D.N.A. no puede iniciar sesión en Frontier. '
      'Inicia el servidor de E.D.N.A. en el equipo en el que se ejecuta '
      'Elite Dangerous e inicia sesión allí o desde un cliente.',
  'The login kept was made with another Frontier client id. Log in '
          'again.':
      'El inicio de sesión guardado se hizo con otro ID de cliente de Frontier. Vuelve a iniciar sesión.',
  'This build of E.D.N.A. has no Frontier client id. Enter one in '
          'the Frontier preferences of the E.D.N.A. server.':
      'Esta compilación de E.D.N.A. no tiene un ID de cliente de '
      'Frontier. Introduce uno en las preferencias de Frontier del '
      'servidor de E.D.N.A.',
  'Logged in as {user} - you can close this tab and start using '
          'E.D.N.A.':
      'Sesión iniciada como {user}: puedes cerrar esta pestaña y empezar a '
      'usar E.D.N.A.',
  '<unknown>': '<desconocido>',
  'That did not work: {reason}': 'No ha funcionado: {reason}',
  'The E.D.N.A. server is not running, so it cannot receive the '
          'login at Frontier. Most likely other programs use ports {ports}, '
          'which E.D.N.A. needs: close one of them and restart E.D.N.A.':
      'El servidor de E.D.N.A. no está en marcha, así que no puede recibir el inicio de sesión en Frontier. Probablemente otros programas usan los puertos {ports}, que E.D.N.A. necesita: cierra uno de ellos y reinicia E.D.N.A.',
  'The login did not work.': 'El inicio de sesión no ha funcionado.',
  'Frontier is busy and asked E.D.N.A. to wait. Try again in a few '
          'minutes.':
      'Frontier está ocupado y ha pedido a E.D.N.A. que espere. Vuelve a '
      'intentarlo dentro de unos minutos.',
  'This Frontier account has no Elite Dangerous game account. Log in '
          'with the account the game is played with.':
      'Esta cuenta de Frontier no tiene cuenta de juego de Elite Dangerous. '
      'Inicia sesión con la cuenta con la que se juega.',
  // Input.
  'The key bindings in {path} cannot be read: {error}':
      'No se pueden leer las asignaciones de teclas de {path}: {error}',
  'The key bindings in {path} have not been read, yet.':
      'Aún no se han leído las asignaciones de teclas de {path}.',
  'The key bindings of Elite Dangerous are not in {path}.':
      'Las asignaciones de teclas de Elite Dangerous no están en {path}.',
  'Could not press the key "{key}" of {action}: {error}':
      'No se pudo pulsar la tecla «{key}» de {action}: {error}',
  '{action} is not part of the key bindings in {path}.':
      '{action} no forma parte de las asignaciones de teclas de {path}.',
  '{action} has no key binding. Bind it in Elite Dangerous under '
          'Options - Controls.':
      '{action} no tiene ninguna tecla asignada. Asígnala en Elite Dangerous '
      'en Opciones - Controles.',
  '{action} is bound to "{key}" on {device}, which E.D.N.A. cannot '
          'press.':
      '{action} está asignado a «{key}» en {device}, que E.D.N.A. no puede '
      'pulsar.',
  'This E.D.N.A. instance is not connected to {server}, which emits '
          'the key presses.':
      'Esta instancia de E.D.N.A. no está conectada a {server}, que es quien '
      'pulsa las teclas.',
  'Could not send {action} to {server}: {error}':
      'No se pudo enviar {action} a {server}: {error}',
  'This E.D.N.A. instance is in client mode but has no connection to '
          'a server, which would emit the key presses.':
      'Esta instancia de E.D.N.A. está en modo cliente, pero no tiene '
      'conexión con un servidor que pulse las teclas.',
  'E.D.N.A. does not know where Elite Dangerous keeps its key '
          'bindings on this platform.':
      'E.D.N.A. no sabe dónde guarda Elite Dangerous sus asignaciones de '
      'teclas en esta plataforma.',
  'Key presses cannot be emitted on this platform':
      'En esta plataforma no se pueden simular pulsaciones de teclas',
  'the uinput kernel module is not available, load it with `sudo '
          'modprobe uinput`':
      'el módulo del kernel uinput no está disponible; cárgalo con `sudo '
      'modprobe uinput`',
  '{path} is not writable, add a udev rule like `KERNEL=="uinput", '
          'GROUP="input", MODE="0660"` and add the user to the `input` group':
      '{path} no tiene permiso de escritura; añade una regla de udev como '
      '`KERNEL=="uinput", GROUP="input", MODE="0660"` y añade el usuario al '
      'grupo `input`',
  'the device is busy, key codes can only be registered before the '
          'device is created':
      'el dispositivo está ocupado; los códigos de tecla solo se pueden '
      'registrar antes de crear el dispositivo',
  // The kill switch, see `ClientVersions`.
  'E.D.N.A. {version} has been switched off.':
      'E.D.N.A. {version} ha sido desactivado.',
  'Its developers found a fault in this version and switched it off. '
          'It sends nothing to any service any more. Please install a newer '
          'version.':
      'Sus desarrolladores encontraron un fallo en esta versión y la '
      'desactivaron. Ya no envía nada a ningún servicio. Instala una '
      'versión más reciente.',
  'Download E.D.N.A.': 'Descargar E.D.N.A.',
  // A newer version, see `UpdateBanner`.
  'E.D.N.A. {latest} is available; this is {version}.':
      'E.D.N.A. {latest} está disponible; esta es la {version}.',
  'Dismiss': 'Descartar',
  // What a paired client shows.
  'What this device shows': 'Lo que muestra este dispositivo',
  'Whole app': 'Toda la aplicación',
  '{section}: all pages': '{section}: todas las páginas',
  'Shows': 'Muestra',
  'Pinned to a section, the device shows only its pages; pinned to a page, it shows no navigation at all. Its preferences and its information stay reachable.':
      'Fijado a una sección, el dispositivo solo muestra sus páginas; fijado a una página, no muestra ninguna navegación. Sus preferencias y su información siguen accesibles.',
  'The device follows this choice and can choose otherwise in its own preferences.':
      'El dispositivo sigue esta elección y puede elegir otra cosa en sus propias preferencias.',
  'The server may suggest another choice; this device follows it when the suggestion changes.':
      'El servidor puede sugerir otra elección; este dispositivo la sigue cuando la sugerencia cambia.',
  // Why the server does not run.
  'Ports {ports} are used by other programs, most likely other '
          'E.D.N.A.s that are still running. Quit one and start E.D.N.A. '
          'again.':
      'Los puertos {ports} están en uso por otros programas, probablemente otras instancias de E.D.N.A. que siguen abiertas. Cierra una y vuelve a iniciar E.D.N.A.',
  'The server cannot listen at port {port}: {error}':
      'El servidor no puede escuchar en el puerto {port}: {error}',
};
