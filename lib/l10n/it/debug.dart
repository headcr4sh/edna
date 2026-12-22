/// Italian texts, see `tr`.
const Map<String, String> itDebug = {
  'Debug': 'Debug',
  'Logs': 'Log',
  'Errors': 'Errori',
  'Messages & requests': 'Messaggi e richieste',
  'Since launch': "Dall'avvio",
  'mDNS': 'mDNS',
  'Servers on the network': 'Server in rete',
  'The E.D.N.A. servers found on the local network by mDNS, this one '
          'included, with what each announces about itself.':
      'I server E.D.N.A. trovati via mDNS nella rete locale, compreso questo, '
      'con ciò che ciascuno annuncia di sé.',
  'No E.D.N.A. servers found on the network.':
      'Nessun server E.D.N.A. trovato in rete.',
  'Searching': 'Ricerca in corso',
  'Not searching': 'Ricerca ferma',
  'Announced on port {port}': 'Annunciato sulla porta {port}',
  'Not announced': 'Non annunciato',
  '{n} found': '{n} trovati',
  'Search again': 'Cerca di nuovo',
  'Instance': 'Istanza',
  'Host name': 'Nome host',
  'Addresses': 'Indirizzi',
  'Operating system': 'Sistema operativo',
  'E.D.N.A. version': 'Versione di E.D.N.A.',
  'Game version': 'Versione del gioco',
  'Server id': 'ID del server',
  'TXT record': 'Record TXT',
  'No address yet': 'Ancora nessun indirizzo',
  'This device': 'Questo dispositivo',
  'Unresolved': 'Non risolto',
  'What E.D.N.A. says, and every request to the services it talks to '
          'with the answer. API keys and tokens are never shown. The log is '
          'kept for a while, but never takes more than 100 MB. A client talks '
          'to its server alone and shows the log of its server too.':
      'Ciò che E.D.N.A. segnala, e ogni richiesta ai servizi con cui '
      'comunica, con la risposta. Chiavi API e token non vengono mai '
      "mostrati. Il log viene conservato per un po', ma non occupa mai più di "
      '100 MB. Un client comunica solo con il suo server e mostra anche il log del server.',
  'The errors since E.D.N.A. was started, the latest first. An error which '
          'happened more than once is listed once, with how often.':
      "Gli errori dall'avvio di E.D.N.A., i più recenti per primi. Un errore "
      'avvenuto più volte è elencato una sola volta, con quante volte è '
      'successo.',
  'Search the log': 'Cerca nel log',
  'Nothing logged yet.': 'Ancora niente nel log.',
  'No entry matches the search.': 'Nessuna voce corrisponde alla ricerca.',
  'No errors since the start. o7': "Nessun errore dall'avvio. o7",
  '{source} · {time}': '{source} · {time}',
  '{source} · first {first}, last {last}':
      '{source} · primo {first}, ultimo {last}',
  'App logs': "Log dell'app",
  'Inara API': 'API di Inara',
  'EDSM API': 'API di EDSM',
  'Spansh API': 'API di Spansh',
  'Frontier API': 'API di Frontier',
  'I.N.T.R.A. API': 'API di I.N.T.R.A.',
  'Rescue groups': 'Gruppi di soccorso',
  'Other requests': 'Altre richieste',
  'Licenses': 'Licenze',
  'SPDX: {id}': 'SPDX: {id}',
  "E.D.N.A.'s licence": 'La licenza di E.D.N.A.',
  'E.D.N.A. is free and open source software under the MIT License: anyone '
          'may use, copy, change, merge, publish, distribute, sublicense and '
          'sell it, as long as the copyright and permission notice go with '
          'it. It comes without any warranty.':
      'E.D.N.A. è software libero e open source sotto licenza MIT: chiunque '
      'può usarlo, copiarlo, modificarlo, unirlo, pubblicarlo, distribuirlo, '
      'concederlo in sublicenza e venderlo, purché la nota di copyright e di '
      'permesso lo accompagni. Viene fornito senza alcuna garanzia.',
  'Diagnostics': 'Diagnostica',
  'Log size': 'Dimensione del log',
  'How large the log of the debug page (Info > Debug) may grow on disk. Once it is close to full, the oldest entries make room.':
      'Quanto può crescere su disco il log della pagina di debug (Info > Debug). Quando è quasi pieno, le voci più vecchie fanno posto.',
  '{n} MB': '{n} MB',
  '{n} GB': '{n} GB',
  'Oldest first - show the newest first':
      'Prima i più vecchi - mostra prima i più recenti',
  'Newest first - show the oldest first':
      'Prima i più recenti - mostra prima i più vecchi',
  'The newest {n} entries.': 'Le {n} voci più recenti.',
  'The E.D.N.A. server': 'Il server E.D.N.A.',
  'Read the log of the server again': 'Rileggi il log del server',
  'The log of the E.D.N.A. server, as it sends it.':
      'Il log del server E.D.N.A., così come lo invia.',
  'The log of the server cannot be read: {error}':
      'Il log del server non può essere letto: {error}',
  // The start of E.D.N.A.
  'Reading the identity of this device':
      'Lettura dell\'identità di questo dispositivo',
  'Loading the preferences': 'Caricamento delle preferenze',
  'Opening the log': 'Apertura del registro',
  'Checking the galaxy database': 'Verifica del database della galassia',
  'The galaxy database uses schema version {found}. This version of '
          'E.D.N.A. supports up to {supported}. Start a newer version of E.D.N.A.':
      'Il database della galassia usa la versione dello schema {found}. Questa versione di E.D.N.A. supporta fino alla versione {supported}. Avvia una versione più recente di E.D.N.A.',
  'Checking whether this version may run':
      'Verifica che questa versione possa essere eseguita',
  'Preparing the pages': 'Preparazione delle pagine',
  'Importing journals': 'Importazione dei diari',
  '{n} MB/s': '{n} MB/s',
  'This takes longer than it should.': 'Ci sta mettendo più del dovuto.',
  'E.D.N.A. could not start.': 'E.D.N.A. non è riuscito ad avviarsi.',
  'Failed while: {step}': 'Non riuscito durante: {step}',
  'The startup log tells what happened. Please send it along when you report the problem:':
      'Il registro di avvio dice cosa è successo. Invialo quando segnali il problema:',
  'Copy details': 'Copia i dettagli',
  'Copied.': 'Copiato.',
  // The databases, see lib/debug/sql/.
  'Databases': 'Database',
  'Browse & query': 'Sfoglia e interroga',
  'The SQLite databases E.D.N.A. keeps on this device, to look at and to query. They are opened for reading only: nothing can be changed here.':
      'I database SQLite che E.D.N.A. conserva su questo dispositivo, da sfogliare e interrogare. Sono aperti in sola lettura: qui non si può modificare nulla.',
  'No databases on this device yet.':
      'Ancora nessun database su questo dispositivo.',
  'Browse': 'Sfoglia',
  'Add a filter': 'Aggiungi un filtro',
  'Read again': 'Rileggi',
  'contains': 'contiene',
  'is empty (NULL)': 'è vuoto (NULL)',
  'is not empty': 'non è vuoto',
  'Run (Ctrl+Enter)': 'Esegui (Ctrl+Invio)',
  'Query history': 'Cronologia delle query',
  'No query run yet.': 'Nessuna query eseguita finora.',
  'Clear history': 'Cancella cronologia',
  'Only SELECT statements can be run here.':
      'Qui si possono eseguire solo istruzioni SELECT.',
  'Only one statement at a time.': 'Una sola istruzione alla volta.',
  'Running for {n} s': 'In esecuzione da {n} s',
  'Stopping ... {n} s': 'Interruzione... {n} s',
  'Cancelled after {n} s.': 'Annullato dopo {n} s.',
  'Rows {from} to {to} in {n} s': 'Righe da {from} a {to} in {n} s',
  '{n} s': '{n} s',
  'No rows.': 'Nessuna riga.',
  'Row': 'Riga',
  'The beginning of {n} bytes': 'L’inizio di {n} byte',
  'The beginning of {n} characters': 'L’inizio di {n} caratteri',
  'Apply': 'Applica',
  'Caches': 'Cache',
  'Size & clearing': 'Dimensione e svuotamento',
  'What E.D.N.A. fetched and keeps on this device, so that it need not ask again. Once cleared, it is fetched anew when it is next needed. Your own data stays: the galaxy, bookmarks, met commanders, settings and logins. A pause a service asked for lasts until it is over.':
      'Ciò che E.D.N.A. ha scaricato e conserva su questo dispositivo per non doverlo chiedere di nuovo. Una volta svuotato, viene scaricato di nuovo quando serve. I tuoi dati restano: la galassia, i segnalibri, i comandanti incontrati, le impostazioni e gli accessi. Una pausa chiesta da un servizio dura fino alla fine.',
  'Internet data': 'Dati da Internet',
  'News, commanders, stations, routes':
      'Notizie, comandanti, stazioni, rotte',
  'Systems, bodies, stations, markets':
      'Sistemi, corpi celesti, stazioni, mercati',
  'Answers about API keys and profiles':
      'Risposte su chiavi API e profili',
  'Answers of the Companion API': 'Risposte della Companion API',
  'Images': 'Immagini',
  'News pictures, logos, profile pictures':
      'Immagini delle notizie, loghi, foto profilo',
  'Total': 'Totale',
  'Entries: {n}': 'Voci: {n}',
  'Clear all caches': 'Svuota tutte le cache',
  'Clear all caches?': 'Svuotare tutte le cache?',
  'This deletes {size}. It is fetched anew when needed.':
      '{size} verranno eliminati e scaricati di nuovo quando servono.',
};
