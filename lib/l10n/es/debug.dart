/// Spanish texts, see `tr`.
const Map<String, String> esDebug = {
  'Debug': 'Depuración',
  'Logs': 'Registros',
  'Errors': 'Errores',
  'Messages & requests': 'Mensajes y solicitudes',
  'Since launch': 'Desde el inicio',
  'mDNS': 'mDNS',
  'Servers on the network': 'Servidores en la red',
  'The E.D.N.A. servers found on the local network by mDNS, this one '
          'included, with what each announces about itself.':
      'Los servidores de E.D.N.A. que mDNS encuentra en la red local, '
      'incluido este, con lo que cada uno anuncia de sí mismo.',
  'No E.D.N.A. servers found on the network.':
      'No se han encontrado servidores de E.D.N.A. en la red.',
  'Searching': 'Buscando',
  'Not searching': 'Sin buscar',
  'Announced on port {port}': 'Anunciado en el puerto {port}',
  'Not announced': 'No anunciado',
  '{n} found': '{n} encontrados',
  'Search again': 'Buscar de nuevo',
  'Instance': 'Instancia',
  'Host name': 'Nombre de host',
  'Addresses': 'Direcciones',
  'Operating system': 'Sistema operativo',
  'E.D.N.A. version': 'Versión de E.D.N.A.',
  'Game version': 'Versión del juego',
  'Server id': 'ID del servidor',
  'TXT record': 'Registro TXT',
  'No address yet': 'Aún sin dirección',
  'This device': 'Este dispositivo',
  'Unresolved': 'Sin resolver',
  'What E.D.N.A. says, and every request to the services it talks to '
          'with the answer. API keys and tokens are never shown. The log is '
          'kept for a while, but never takes more than 100 MB. A client talks '
          'to its server alone and shows the log of its server too.':
      'Lo que dice E.D.N.A., y cada solicitud a los servicios con los que '
      'habla, con la respuesta. Las claves de API y los tokens nunca se '
      'muestran. El registro se guarda durante un tiempo, pero nunca ocupa '
      'más de 100 MB. Un cliente solo habla con su servidor y muestra también el registro de este.',
  'The errors since E.D.N.A. was started, the latest first. An error '
          'which happened more than once is listed once, with how often.':
      'Los errores desde que se inició E.D.N.A., los más recientes primero. '
      'Un error que ocurrió más de una vez aparece una sola vez, con cuántas '
      'veces ocurrió.',
  'Search the log': 'Buscar en el registro',
  'Nothing logged yet.': 'Aún no hay nada registrado.',
  'No entry matches the search.': 'Ninguna entrada coincide con la búsqueda.',
  'No errors since the start. o7': 'Ningún error desde el inicio. o7',
  '{source} · {time}': '{source} · {time}',
  '{source} · first {first}, last {last}':
      '{source} · primero {first}, último {last}',
  'App logs': 'Registros de la app',
  'Inara API': 'API de Inara',
  'EDSM API': 'API de EDSM',
  'Spansh API': 'API de Spansh',
  'Frontier API': 'API de Frontier',
  'I.N.T.R.A. API': 'API de I.N.T.R.A.',
  'Rescue groups': 'Grupos de rescate',
  'Other requests': 'Otras solicitudes',
  // The licences, see lib/help/license_view.dart.
  'Licenses': 'Licencias',
  'SPDX: {id}': 'SPDX: {id}',
  "E.D.N.A.'s licence": 'La licencia de E.D.N.A.',
  'E.D.N.A. is free and open source software under the MIT License: '
          'anyone may use, copy, change, merge, publish, distribute, '
          'sublicense and sell it, as long as the copyright and permission '
          'notice go with it. It comes without any warranty.':
      'E.D.N.A. es software libre y de código abierto bajo la licencia MIT: '
      'cualquiera puede usarlo, copiarlo, modificarlo, fusionarlo, '
      'publicarlo, distribuirlo, sublicenciarlo y venderlo, siempre que lo '
      'acompañen el aviso de copyright y el de permiso. Se ofrece sin '
      'ninguna garantía.',
  // The size of the log, see lib/settings/settings_page.dart.
  'Diagnostics': 'Diagnóstico',
  'Log size': 'Tamaño del registro',
  'How large the log of the debug page (Info > Debug) may grow on disk. Once it is close to full, the oldest entries make room.':
      'Cuánto puede crecer en disco el registro de la página de depuración (Info > Depuración). Cuando está casi lleno, las entradas más antiguas dejan sitio.',
  '{n} MB': '{n} MB',
  '{n} GB': '{n} GB',
  'Oldest first - show the newest first':
      'Más antiguos primero - mostrar los más recientes primero',
  'Newest first - show the oldest first':
      'Más recientes primero - mostrar los más antiguos primero',
  'The newest {n} entries.': 'Las {n} entradas más recientes.',
  'The E.D.N.A. server': 'El servidor E.D.N.A.',
  'Read the log of the server again': 'Volver a leer el registro del servidor',
  'The log of the E.D.N.A. server, as it sends it.':
      'El registro del servidor E.D.N.A., tal como lo envía.',
  'The log of the server cannot be read: {error}':
      'No se puede leer el registro del servidor: {error}',
  // The start of E.D.N.A.
  'Reading the identity of this device':
      'Leyendo la identidad de este dispositivo',
  'Loading the preferences': 'Cargando las preferencias',
  'Opening the log': 'Abriendo el registro',
  'Checking the galaxy database': 'Comprobando la base de datos de la galaxia',
  'The galaxy database uses schema version {found}. This version of '
          'E.D.N.A. supports up to {supported}. Start a newer version of E.D.N.A.':
      'La base de datos de la galaxia usa la versión de esquema {found}. Esta versión de E.D.N.A. admite hasta la versión {supported}. Inicia una versión más reciente de E.D.N.A.',
  'Checking whether this version may run':
      'Comprobando si esta versión puede ejecutarse',
  'Preparing the pages': 'Preparando las páginas',
  'Importing journals': 'Importando diarios',
  '{n} MB/s': '{n} MB/s',
  'This takes longer than it should.': 'Esto tarda más de lo que debería.',
  'E.D.N.A. could not start.': 'E.D.N.A. no pudo iniciarse.',
  'Failed while: {step}': 'Falló durante: {step}',
  'The startup log tells what happened. Please send it along when you report the problem:':
      'El registro de inicio indica lo que pasó. Envíalo cuando informes del problema:',
  'Copy details': 'Copiar detalles',
  'Copied.': 'Copiado.',
  // The databases, see lib/debug/sql/.
  'Databases': 'Bases de datos',
  'Browse & query': 'Explorar y consultar',
  'The SQLite databases E.D.N.A. keeps on this device, to look at and to query. They are opened for reading only: nothing can be changed here.':
      'Las bases de datos SQLite que E.D.N.A. guarda en este dispositivo, para explorarlas y consultarlas. Se abren solo para lectura: aquí no se puede cambiar nada.',
  'No databases on this device yet.':
      'Aún no hay bases de datos en este dispositivo.',
  'Browse': 'Explorar',
  'Add a filter': 'Añadir un filtro',
  'Read again': 'Volver a leer',
  'contains': 'contiene',
  'is empty (NULL)': 'está vacío (NULL)',
  'is not empty': 'no está vacío',
  'Run (Ctrl+Enter)': 'Ejecutar (Ctrl+Intro)',
  'Query history': 'Historial de consultas',
  'No query run yet.': 'Aún no se ha ejecutado ninguna consulta.',
  'Clear history': 'Borrar historial',
  'Only SELECT statements can be run here.':
      'Aquí solo se pueden ejecutar sentencias SELECT.',
  'Only one statement at a time.': 'Solo una sentencia a la vez.',
  'Running for {n} s': 'En ejecución desde hace {n} s',
  'Stopping ... {n} s': 'Deteniendo... {n} s',
  'Cancelled after {n} s.': 'Cancelado tras {n} s.',
  'Rows {from} to {to} in {n} s': 'Filas {from} a {to} en {n} s',
  '{n} s': '{n} s',
  'No rows.': 'Sin filas.',
  'Row': 'Fila',
  'The beginning of {n} bytes': 'El principio de {n} bytes',
  'The beginning of {n} characters': 'El principio de {n} caracteres',
  'Apply': 'Aplicar',
  'Caches': 'Cachés',
  'Size & clearing': 'Tamaño y vaciado',
  'What E.D.N.A. fetched and keeps on this device, so that it need not ask again. Once cleared, it is fetched anew when it is next needed. Your own data stays: the galaxy, bookmarks, met commanders, settings and logins. A pause a service asked for lasts until it is over.':
      'Lo que E.D.N.A. ha obtenido y guarda en este dispositivo para no tener que volver a preguntar. Una vez vaciado, se obtiene de nuevo cuando haga falta. Tus propios datos se conservan: la galaxia, los marcadores, los comandantes encontrados, los ajustes y los inicios de sesión. Una pausa pedida por un servicio dura hasta que termina.',
  'Internet data': 'Datos de Internet',
  'News, commanders, stations, routes':
      'Noticias, comandantes, estaciones, rutas',
  'Systems, bodies, stations, markets':
      'Sistemas, cuerpos, estaciones, mercados',
  'Answers about API keys and profiles':
      'Respuestas sobre claves API y perfiles',
  'Answers of the Companion API': 'Respuestas de la Companion API',
  'Images': 'Imágenes',
  'News pictures, logos, profile pictures':
      'Imágenes de noticias, logotipos, fotos de perfil',
  'Total': 'Total',
  'Entries: {n}': 'Entradas: {n}',
  'Clear all caches': 'Vaciar todas las cachés',
  'Clear all caches?': '¿Vaciar todas las cachés?',
  'This deletes {size}. It is fetched anew when needed.':
      'Se borrarán {size} y se obtendrán de nuevo cuando hagan falta.',
};
