/// German texts, see `tr`.
const Map<String, String> deDebug = {
  'Debug': 'Debug',
  'Logs': 'Protokolle',
  'Errors': 'Fehler',
  'Messages & requests': 'Meldungen & Anfragen',
  'Since launch': 'Seit dem Start',
  'mDNS': 'mDNS',
  'Servers on the network': 'Server im Netzwerk',
  'The E.D.N.A. servers found on the local network by mDNS, this one included, with what each announces about itself.':
      'Die E.D.N.A.-Server, die mDNS im lokalen Netzwerk findet, dieser eingeschlossen, mit dem, was jeder über sich ankündigt.',
  'No E.D.N.A. servers found on the network.':
      'Keine E.D.N.A.-Server im Netzwerk gefunden.',
  'Searching': 'Sucht',
  'Not searching': 'Sucht nicht',
  'Announced on port {port}': 'Angekündigt auf Port {port}',
  'Not announced': 'Nicht angekündigt',
  '{n} found': '{n} gefunden',
  'Search again': 'Erneut suchen',
  'Instance': 'Instanz',
  'Host name': 'Hostname',
  'Addresses': 'Adressen',
  'Operating system': 'Betriebssystem',
  'E.D.N.A. version': 'E.D.N.A.-Version',
  'Game version': 'Spielversion',
  'Server id': 'Server-ID',
  'TXT record': 'TXT-Eintrag',
  'No address yet': 'Noch keine Adresse',
  'This device': 'Dieses Gerät',
  'Unresolved': 'Nicht aufgelöst',
  'What E.D.N.A. says, and every request to the services it talks to '
          'with the answer. API keys and tokens are never shown. The log is '
          'kept for a while, but never takes more than 100 MB. A client talks '
          'to its server alone and shows the log of its server too.':
      'Was E.D.N.A. meldet, und jede Anfrage an die Dienste, mit denen es spricht, samt Antwort. API-Schlüssel und Tokens werden nie angezeigt. Das Protokoll wird eine Weile aufbewahrt, belegt aber nie mehr als 100 MB. Ein Client spricht nur mit seinem Server und zeigt auch dessen Protokoll.',
  'The errors since E.D.N.A. was started, the latest first. An error which happened more than once is listed once, with how often.':
      'Die Fehler seit dem Start von E.D.N.A., die neuesten zuerst. Ein Fehler, der mehrmals auftrat, wird einmal aufgeführt, mit seiner Anzahl.',
  'Search the log': 'Protokoll durchsuchen',
  'Nothing logged yet.': 'Noch nichts protokolliert.',
  'No entry matches the search.': 'Kein Eintrag passt zur Suche.',
  'No errors since the start. o7': 'Keine Fehler seit dem Start. o7',
  '{source} · {time}': '{source} · {time}',
  '{source} · first {first}, last {last}':
      '{source} · zuerst {first}, zuletzt {last}',
  'App logs': 'App-Protokoll',
  'Inara API': 'Inara-API',
  'EDSM API': 'EDSM-API',
  'Spansh API': 'Spansh-API',
  'Frontier API': 'Frontier-API',
  'I.N.T.R.A. API': 'I.N.T.R.A.-API',
  'Rescue groups': 'Rettungsgruppen',
  'Other requests': 'Andere Anfragen',
  // The licences, see lib/help/license_view.dart.
  'Licenses': 'Lizenzen',
  'SPDX: {id}': 'SPDX: {id}',
  "E.D.N.A.'s licence": 'Die Lizenz von E.D.N.A.',
  'E.D.N.A. is free and open source software under the MIT License: anyone may use, copy, change, merge, publish, distribute, sublicense and sell it, as long as the copyright and permission notice go with it. It comes without any warranty.':
      'E.D.N.A. ist freie, quelloffene Software unter der MIT-Lizenz: Jeder darf sie nutzen, kopieren, ändern, zusammenführen, veröffentlichen, verbreiten, unterlizenzieren und verkaufen, solange der Urheberrechts- und Erlaubnisvermerk mitgegeben wird. Sie kommt ohne jede Gewährleistung.',
  // The size of the log, see lib/settings/settings_page.dart.
  'Diagnostics': 'Diagnose',
  'Log size': 'Protokollgröße',
  'How large the log of the debug page (Info > Debug) may grow on disk. Once it is close to full, the oldest entries make room.':
      'Wie groß das Protokoll der Debug-Seite (Info > Debug) auf der Festplatte werden darf. Ist es fast voll, machen die ältesten Einträge Platz.',
  '{n} MB': '{n} MB',
  '{n} GB': '{n} GB',
  'Oldest first - show the newest first':
      'Älteste zuerst - die neuesten zuerst zeigen',
  'Newest first - show the oldest first':
      'Neueste zuerst - die ältesten zuerst zeigen',
  'The newest {n} entries.': 'Die neuesten {n} Einträge.',
  'The E.D.N.A. server': 'Der E.D.N.A.-Server',
  'Read the log of the server again': 'Protokoll des Servers neu lesen',
  'The log of the E.D.N.A. server, as it sends it.':
      'Das Protokoll des E.D.N.A.-Servers, wie er es sendet.',
  'The log of the server cannot be read: {error}':
      'Das Protokoll des Servers kann nicht gelesen werden: {error}',
  // The start of E.D.N.A.
  'Reading the identity of this device':
      'Die Identität dieses Geräts wird gelesen',
  'Loading the preferences': 'Die Einstellungen werden geladen',
  'Opening the log': 'Das Protokoll wird geöffnet',
  'Checking the galaxy database': 'Die Galaxiedatenbank wird geprüft',
  'The galaxy database uses schema version {found}. This version of '
          'E.D.N.A. supports up to {supported}. Start a newer version of E.D.N.A.':
      'Die Galaxiedatenbank verwendet Schemaversion {found}. Diese E.D.N.A.-Version unterstützt bis zu {supported}. Starte eine neuere Version von E.D.N.A.',
  'Checking whether this version may run':
      'Es wird geprüft, ob diese Version laufen darf',
  'Preparing the pages': 'Die Seiten werden vorbereitet',
  'Importing journals': 'Journale werden importiert',
  '{n} MB/s': '{n} MB/s',
  'This takes longer than it should.': 'Das dauert länger als es sollte.',
  'E.D.N.A. could not start.': 'E.D.N.A. konnte nicht starten.',
  'Failed while: {step}': 'Fehlgeschlagen bei: {step}',
  'The startup log tells what happened. Please send it along when you report the problem:':
      'Das Startprotokoll sagt, was passiert ist. Bitte schicke es mit, wenn du das Problem meldest:',
  'Copy details': 'Details kopieren',
  'Copied.': 'Kopiert.',
  // The databases, see lib/debug/sql/.
  'Databases': 'Datenbanken',
  'Browse & query': 'Ansehen & abfragen',
  'The SQLite databases E.D.N.A. keeps on this device, to look at and to query. They are opened for reading only: nothing can be changed here.':
      'Die SQLite-Datenbanken, die E.D.N.A. auf diesem Gerät führt, zum Ansehen und Abfragen. Sie werden nur zum Lesen geöffnet: Hier kann nichts geändert werden.',
  'No databases on this device yet.':
      'Noch keine Datenbanken auf diesem Gerät.',
  'Browse': 'Ansehen',
  'Add a filter': 'Filter hinzufügen',
  'Read again': 'Neu lesen',
  'contains': 'enthält',
  'is empty (NULL)': 'ist leer (NULL)',
  'is not empty': 'ist nicht leer',
  'Run (Ctrl+Enter)': 'Ausführen (Strg+Enter)',
  'Query history': 'Abfrageverlauf',
  'No query run yet.': 'Noch keine Abfrage ausgeführt.',
  'Clear history': 'Verlauf löschen',
  'Only SELECT statements can be run here.':
      'Hier können nur SELECT-Anweisungen ausgeführt werden.',
  'Only one statement at a time.': 'Nur eine Anweisung auf einmal.',
  'Running for {n} s': 'Läuft seit {n} s',
  'Stopping ... {n} s': 'Wird abgebrochen ... {n} s',
  'Cancelled after {n} s.': 'Nach {n} s abgebrochen.',
  'Rows {from} to {to} in {n} s': 'Zeilen {from} bis {to} in {n} s',
  '{n} s': '{n} s',
  'No rows.': 'Keine Zeilen.',
  'Row': 'Zeile',
  'The beginning of {n} bytes': 'Der Anfang von {n} Bytes',
  'The beginning of {n} characters': 'Der Anfang von {n} Zeichen',
  'Apply': 'Anwenden',
  'Caches': 'Caches',
  'Size & clearing': 'Größe & Leeren',
  'What E.D.N.A. fetched and keeps on this device, so that it need not ask again. Once cleared, it is fetched anew when it is next needed. Your own data stays: the galaxy, bookmarks, met commanders, settings and logins. A pause a service asked for lasts until it is over.':
      'Was E.D.N.A. abgerufen hat und auf diesem Gerät behält, um nicht erneut fragen zu müssen. Nach dem Leeren wird es neu abgerufen, sobald es wieder gebraucht wird. Deine eigenen Daten bleiben: die Galaxie, Lesezeichen, getroffene Kommandanten, Einstellungen und Anmeldungen. Eine Pause, um die ein Dienst gebeten hat, gilt, bis sie vorbei ist.',
  'Internet data': 'Internetdaten',
  'News, commanders, stations, routes':
      'Nachrichten, Kommandanten, Stationen, Routen',
  'Systems, bodies, stations, markets':
      'Systeme, Himmelskörper, Stationen, Märkte',
  'Answers about API keys and profiles':
      'Antworten auf API-Schlüssel und Profile',
  'Answers of the Companion API': 'Antworten der Companion API',
  'Images': 'Bilder',
  'News pictures, logos, profile pictures':
      'Nachrichtenbilder, Logos, Profilbilder',
  'Total': 'Gesamt',
  'Entries: {n}': 'Einträge: {n}',
  'Clear all caches': 'Alle Caches leeren',
  'Clear all caches?': 'Alle Caches leeren?',
  'This deletes {size}. It is fetched anew when needed.':
      '{size} werden gelöscht und bei Bedarf neu abgerufen.',
};
