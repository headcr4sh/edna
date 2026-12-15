/// German texts, see `tr`.
const Map<String, String> deSettings = {
  'Logged in as {user}': 'Angemeldet als {user}',
  'Log out': 'Abmelden',
  'Waiting for the login at Frontier': 'Warten auf die Anmeldung bei Frontier',
  'Open this address in a browser on the machine the E.D.N.A. server runs'
          ' on:\n{url}\nThe login is performed by the server, so this device '
          'never sees your Frontier password. The browser will warn about the '
          'self-signed certificate of the server: accept it to continue.':
      'Diese Adresse in einem Browser auf dem Rechner öffnen, auf dem der'
      ' E.D.N.A.-Server läuft:\n{url}\nDie Anmeldung wird vom Server '
      'durchgeführt, dieses Gerät sieht daher nie das Frontier-Passwort. '
      'Der Browser warnt vor dem selbstsignierten Zertifikat des Servers:'
      ' Zum Fortfahren akzeptieren.',
  'Do it later': 'Später',
  'The login at Frontier did not work':
      'Die Anmeldung bei Frontier hat nicht funktioniert',
  'Try again': 'Erneut versuchen',
  'Not logged in': 'Nicht angemeldet',
  'E.D.N.A. needs to know which player it is reading the journal of and '
          'may ask Frontier for information about the galaxy.':
      'E.D.N.A. muss wissen, von welchem Spieler es das Journal liest, '
      'und kann Frontier nach Informationen über die Galaxie fragen.',
  'Log in with Frontier': 'Mit Frontier anmelden',
  'Screenshot conversion': 'Screenshot-Konvertierung',
  'E.D.N.A. names converted screenshots using the capture date, time and '
          'body or system name. It skips files that already exist.':
      'E.D.N.A. benennt konvertierte Screenshots nach Aufnahmedatum, '
      'Uhrzeit und dem Namen des Himmelskörpers oder Systems. Ist die '
      'Zieldatei schon vorhanden, überspringt E.D.N.A. die Konvertierung.',
  'Screenshots': 'Screenshots',
  'Automatically convert new screenshots':
      'Neue Screenshots automatisch konvertieren',
  'Output format': 'Zielformat',
  'Shared files may reveal your commander name and location. '
          'Use Copy in the gallery to share only the image.':
      'Die Datei kann deinen Commander-Namen und Standort enthalten. '
      'Mit „Kopieren“ in der Galerie teilst du nur das Bild.',
  'Lossless WebP': 'Verlustfreies WebP',
  'JPEG quality': 'JPEG-Qualität',
  'WebP quality': 'WebP-Qualität',
  'Archive original BMP files': 'BMP-Originale archivieren',
  'Moves each BMP to the “originals” subfolder after successful '
          'conversion.':
      'Verschiebt jede BMP-Datei nach erfolgreicher Konvertierung in den '
      'Unterordner „originals“.',
  'Checks your journals and converts only BMP files with a matching '
          'Screenshot event.':
      'Durchsucht deine Journals und konvertiert nur BMP-Dateien mit einem '
      'passenden Screenshot-Eintrag.',
  'Existing screenshots': 'Vorhandene Screenshots',
  'Convert now': 'Jetzt konvertieren',
  'Could not read the screenshots folder.':
      'Der Screenshot-Ordner konnte nicht gelesen werden.',
  'Could not read the journal folder.':
      'Der Journal-Ordner konnte nicht gelesen werden.',
  'Looking up screenshots in journals…':
      'Suche nach Screenshots in den Journals…',
  '{done} of {total} processed': '{done} von {total} verarbeitet',
  'No matching BMP files found.': 'Keine passenden BMP-Dateien gefunden.',
  '{converted} converted, {skipped} skipped, {failed} failed':
      '{converted} konvertiert, {skipped} übersprungen, {failed} '
      'fehlgeschlagen',
  'Dates and times': 'Datum und Uhrzeit',
  "Local time, or the game's: UTC, in the year of the game (3312 for 2026).":
      'Ortszeit oder die des Spiels: UTC, im Jahr des Spiels (3312 für 2026).',
  'Local time': 'Ortszeit',
  'Game time': 'Spielzeit',
  'Reads the journal and presses keys in Elite Dangerous':
      'Liest das Journal und drückt Tasten in Elite Dangerous',
  'Shows the journal of the server and sends key presses to it':
      'Zeigt das Journal des Servers und sendet Tastendrücke an ihn',
  'Preferences': 'Einstellungen',
  'Reset and restart event source':
      'Ereignisquelle zurücksetzen und neu starten',
  'Appearance': 'Darstellung',
  'Language': 'Sprache',
  'Choose the app display language': 'Anzeigesprache der App auswählen',
  'Device settings ({language})': 'Geräteeinstellung ({language})',
  'Behavior': 'Verhalten',
  'Device Name': 'Gerätename',
  ' (default)': ' (Standard)',
  'How this device is shown on the devices it is paired with. Leave empty'
          ' to use the name of the device.':
      'Wie dieses Gerät auf den gekoppelten Geräten angezeigt wird. Leer '
      'lassen, um den Namen des Geräts zu verwenden.',
  'Name of this device': 'Name dieses Geräts',
  'Operation Mode': 'Betriebsmodus',
  'E.D.N.A Servers': 'E.D.N.A-Server',
  'Servers are paired once and then trusted by their certificate. Tap a '
          'server to use it.':
      'Server werden einmal gekoppelt und danach anhand ihres Zertifikats'
      ' als vertrauenswürdig behandelt. Zum Verwenden einen Server '
      'antippen.',
  'Paired Devices': 'Gekoppelte Geräte',
  'Only paired devices can connect to this server.':
      'Nur gekoppelte Geräte können sich mit diesem Server verbinden.',
  'Player Journal Location': 'Speicherort des Spieler-Journals',
  'Not found': 'Nicht gefunden',
  'Frontier Account': 'Frontier-Konto',
  'Frontier Login': 'Frontier-Anmeldung',
  'Client Id': 'Client-ID',
  'Not configured': 'Nicht konfiguriert',
  'Needed to log in': 'Zum Anmelden nötig',
  'This build of E.D.N.A. has no Frontier client id of its own. '
          'Register an application at Frontier with the redirect URI '
          'below and enter the client id it was given.':
      'Dieser Build von E.D.N.A. hat keine eigene Frontier-Client-ID. '
      'Eine Anwendung bei Frontier mit der Redirect-URI unten '
      'registrieren und die erhaltene Client-ID hier eintragen.',
  'Register at Frontier': 'Bei Frontier registrieren',
  'A client id is a UUID: 32 hex digits in groups of 8-4-4-4-12.':
      'Eine Client-ID ist eine UUID: 32 Hex-Ziffern in Gruppen zu '
      '8-4-4-4-12.',
  'No Frontier client id': 'Keine Frontier-Client-ID',
  'This build of E.D.N.A. has no client id of its own. Enter one '
          'under Frontier Login to log in.':
      'Dieser Build von E.D.N.A. hat keine eigene Client-ID. Zum '
      'Anmelden eine unter Frontier-Anmeldung eintragen.',
  'Frontier Client Id': 'Frontier-Client-ID',
  'Client Secret': 'Client-Secret',
  'None, E.D.N.A. logs in without one': 'Keins, E.D.N.A. meldet sich ohne an',
  'Configured': 'Konfiguriert',
  'Only needed for client ids which require one. It never leaves this machine.':
      'Nur für Client-IDs nötig, die eines verlangen. Es verlässt nie '
      'diesen Rechner.',
  'Frontier Client Secret': 'Frontier-Client-Secret',
  'Leave empty to log in without a secret':
      'Leer lassen, um sich ohne Secret anzumelden',
  'Redirect URI': 'Redirect-URI',
  'Not reachable until the server runs':
      'Nicht erreichbar, solange der Server nicht läuft',
  'Where Frontier sends the player back to: HTTPS with the self-signed '
          'certificate of E.D.N.A. Register this address for your client id '
          'there. Change it only if you registered another HTTPS address.':
      'Wohin Frontier den Spieler zurückschickt: HTTPS mit dem '
      'selbstsignierten Zertifikat von E.D.N.A. Diese Adresse dort für '
      'die eigene Client-ID registrieren. Nur ändern, wenn eine andere '
      'HTTPS-Adresse registriert wurde.',
  'Frontier Redirect URI': 'Frontier-Redirect-URI',
  'Empty to use the address of this server on localhost':
      'Leer lassen, um die Adresse dieses Servers auf localhost zu verwenden',
  'API Key': 'API-Schlüssel',
  'inara.cz hands out an API key on the account page there. E.D.N.A. asks'
          ' and reports with that key - it has nothing to do with the Frontier '
          'login. Without a key nothing is fetched and nothing is sent.':
      'inara.cz stellt auf der dortigen Kontoseite einen API-Schlüssel '
      'aus. E.D.N.A. fragt und meldet mit diesem Schlüssel - er hat '
      'nichts mit der Frontier-Anmeldung zu tun. Ohne Schlüssel wird '
      'nichts abgerufen und nichts gesendet.',
  'Inara API Key': 'Inara-API-Schlüssel',
  'The account the key belongs to. Its commander has to be the one of the'
          ' journal, or nothing is sent. Inara is asked while sending is on, or '
          'when tapped here; an answer is kept for eight hours.':
      'Das Konto, zu dem der Schlüssel gehört. Sein Commander muss der '
      'des Journals sein, sonst wird nichts gesendet. Inara wird gefragt,'
      ' solange das Senden an ist, oder wenn hier getippt wird; eine '
      'Antwort gilt acht Stunden.',
  'edsm.net hands out an API key on its settings page. E.D.N.A. uses it '
          'only once EDSM confirmed it belongs to the commander of the journal. '
          'System data of EDSM is shown without a key, too.':
      'edsm.net vergibt einen API-Schlüssel auf seiner Einstellungsseite.'
      ' E.D.N.A. verwendet ihn erst, wenn EDSM bestätigt hat, dass er zum'
      ' Commander des Journals gehört. Systemdaten von EDSM werden auch '
      'ohne Schlüssel angezeigt.',
  'EDSM API Key': 'EDSM-API-Schlüssel',
  'Key from www.edsm.net/en/settings/api':
      'Schlüssel von www.edsm.net/en/settings/api',
  'EDSM Commander': 'EDSM-Commander',
  'Whether the key belongs to the commander of the journal. Tap to ask '
          'EDSM again.':
      'Ob der Schlüssel zum Commander des Journals gehört. Tippen, um '
      'EDSM erneut zu fragen.',
  'No API key configured.': 'Kein API-Schlüssel eingerichtet.',
  'Waiting for the journal to name the commander.':
      'Warte darauf, dass das Journal den Commander nennt.',
  'Checking the API key…': 'Prüfe den API-Schlüssel…',
  'The key belongs to CMDR {name}.': 'Der Schlüssel gehört CMDR {name}.',
  'The key does not belong to CMDR {name}. Nothing is shared with {service}.':
      'Der Schlüssel gehört nicht CMDR {name}. Mit {service} wird nichts '
      'geteilt.',
  'The key belongs to CMDR {account}, the journal to CMDR {name}. Nothing'
          ' is shared with {service}.':
      'Der Schlüssel gehört CMDR {account}, das Journal CMDR {name}. Mit '
      '{service} wird nichts geteilt.',
  'No commander name is set in your {service} account, so E.D.N.A. cannot'
          ' tell whether the key is yours. Set the name of your commander in the '
          'settings of your account at {service}. Until then nothing is shared '
          'with {service}.':
      'In deinem {service}-Konto ist kein Commander-Name eingetragen, '
      'daher kann E.D.N.A. nicht prüfen, ob der Schlüssel dir gehört. '
      'Trage den Namen deines Commanders in den Einstellungen deines '
      'Kontos bei {service} ein. Bis dahin wird nichts mit {service} '
      'geteilt.',
  '{service} cannot be reached to check the key. Nothing is shared until '
          'it can.':
      '{service} ist zum Prüfen des Schlüssels nicht erreichbar. Bis '
      'dahin wird nichts geteilt.',
  'Key from your account page at inara.cz':
      'Schlüssel von der eigenen Kontoseite bei inara.cz',
  'Send Data to Inara': 'Daten an Inara senden',
  'Hands the jumps, dockings, ranks and statistics of the journal over to'
          ' inara.cz, in batches of at most one request per minute. Off until you'
          ' say otherwise.':
      'Übergibt die Sprünge, Andockvorgänge, Ränge und Statistiken des '
      'Journals an inara.cz, gebündelt mit höchstens einer Anfrage pro '
      'Minute. Aus, bis es eingeschaltet wird.',
  'Inara Profile': 'Inara-Profil',
  'Not asked yet': 'Noch nicht abgefragt',
  'Expert': 'Experte',
  'HUD Effects': 'HUD-Effekte',
  'Adds glow to the HUD and animates the backdrop and page transitions.':
      'Lässt das HUD leuchten und animiert den Hintergrund und die '
      'Seitenübergänge.',
  'Player Journal is Online': 'Spieler-Journal ist online',
  'Player Journal is Offline': 'Spieler-Journal ist offline',
  'Save': 'Speichern',
  'Override Journal Directory': 'Journal-Verzeichnis überschreiben',
  'Leave empty for defaults': 'Leer lassen für Standardwerte',
  'Provided by {author} - thank you!':
      'Bereitgestellt von {author} - vielen Dank!',
  'Account': 'Konto',
  'Account & Companion API': 'Konto & Companion-API',
  'Devices': 'Geräte',
  'E.D.N.A. runs next to the game and shows it on your other devices: '
          'phones, tablets, browsers. Devices are paired once and then trust each'
          ' other by their certificates - nothing unknown gets in.':
      'E.D.N.A. läuft neben dem Spiel und zeigt es auf deinen anderen '
      'Geräten: Handys, Tablets, Browsern. Geräte werden einmal gekoppelt'
      ' und vertrauen sich danach über ihre Zertifikate - nichts '
      'Unbekanntes kommt herein.',
  'Frontier': 'Frontier',
  'General': 'Allgemein',
  'How E.D.N.A. looks, which language it speaks, what it does on this '
          'device and where it finds the journal of the game.':
      'Wie E.D.N.A. aussieht, welche Sprache es spricht, was es auf '
      'diesem Gerät tut und wo es das Journal des Spiels findet.',
  'Inara is the companion website of many commanders: profiles, '
          'squadrons, engineers and markets. With your API key E.D.N.A. shows '
          'your profile and can keep your log there up to date.':
      'Inara ist die Begleit-Website vieler Kommandanten: Profile, '
      'Staffeln, Ingenieure und Märkte. Mit deinem API-Schlüssel zeigt '
      'E.D.N.A. dein Profil und kann dein Logbuch dort aktuell halten.',
  'Language, Mode & Display': 'Sprache, Modus & Anzeige',
  'Pairing & Trust': 'Kopplung & Vertrauen',
  'Profile & Commander Log': 'Profil & Kommandanten-Logbuch',
  'Share With the Community': 'Mit der Community teilen',
  'Sharing': 'Teilen',
  'Star Map & Travel Log': 'Sternenkarte & Reiselog',
  'The Elite Dangerous Data Network passes what commanders find on to the'
          ' tools of the community. Sharing is anonymous and keeps markets, '
          'systems and routes up to date for everyone.':
      'Das Elite Dangerous Data Network gibt weiter, was Kommandanten '
      'finden, an die Werkzeuge der Community. Das Teilen ist anonym und '
      'hält Märkte, Systeme und Routen für alle aktuell.',
  'The Elite Dangerous Star Map knows the systems commanders have '
          'visited. E.D.N.A. shows its data without a key; with yours it can keep'
          ' your travel log there.':
      'Die Elite Dangerous Star Map kennt die Systeme, die Kommandanten '
      'besucht haben. E.D.N.A. zeigt ihre Daten ohne Schlüssel; mit '
      'deinem kann es dein Reiselog dort führen.',
  'The login at Frontier tells E.D.N.A. who you are and lets it ask the '
          'Companion API for your fleet, your carrier and the market you are '
          'docked at. You log in on the website of Frontier; E.D.N.A. never sees '
          'your password.':
      'Die Anmeldung bei Frontier sagt E.D.N.A., wer du bist, und erlaubt'
      ' ihm, die Companion-API nach deiner Flotte, deinem Carrier und dem'
      ' Markt zu fragen, an dem du angedockt bist. Du meldest dich auf '
      'der Website von Frontier an; E.D.N.A. sieht dein Passwort nie.',
  'This Device': 'Dieses Gerät',
  'Volunteers who come to your aid: the Fuel Rats bring fuel when your '
          'tank runs dry, the Hull Seals repair hulls. Set up your accounts here '
          'to call them quickly.':
      'Freiwillige, die dir zu Hilfe kommen: Die Fuel Rats bringen '
      'Treibstoff, wenn dein Tank leer ist, die Hull Seals reparieren '
      'Hüllen. Richte hier deine Konten ein, um sie schnell zu rufen.',
  'AI': 'KI',
  'Model Context Protocol': 'Model Context Protocol',
  'Lets an AI assistant on this computer, such as Claude, read what '
          'E.D.N.A. knows about your game through the Model Context Protocol '
          '(MCP). It can only read: it presses no keys and changes nothing. Off '
          'until you switch it on.':
      'Lässt einen KI-Assistenten auf diesem Rechner, etwa Claude, über '
      'das Model Context Protocol (MCP) lesen, was E.D.N.A. über dein '
      'Spiel weiß. Er kann nur lesen: Er drückt keine Tasten und ändert '
      'nichts. Aus, bis du es einschaltest.',
  'MCP Server': 'MCP-Server',
  'Allow AI assistants': 'KI-Assistenten zulassen',
  'Could not start: {error}': 'Konnte nicht starten: {error}',
  'Only programs on this computer can connect, and only with the token '
          'below. Web pages cannot. What the assistant reads goes to the AI '
          'service it uses.':
      'Nur Programme auf diesem Rechner können sich verbinden, und nur '
      'mit dem Token unten. Webseiten können es nicht. Was der Assistent '
      'liest, geht an den KI-Dienst, den er nutzt.',
  'Token': 'Token',
  'The assistant sends it as a bearer token in the Authorization header. '
          'A new token shuts out every assistant which has the old one.':
      'Der Assistent sendet es als Bearer-Token im Authorization-Header. '
      'Ein neues Token sperrt jeden Assistenten aus, der das alte hat.',
  'New token': 'Neues Token',
  'Claude Code': 'Claude Code',
  'Copies the command which adds E.D.N.A. to Claude Code, token included.'
          ' Other assistants take the same address and header.':
      'Kopiert den Befehl, der E.D.N.A. zu Claude Code hinzufügt, samt '
      'Token. Andere Assistenten nehmen dieselbe Adresse und denselben '
      'Header.',
  'Colours': 'Farben',
  'The colours of the HUD as set in the game, or one of your own. Your '
          'other devices show the same.':
      'Die Farben des HUD wie im Spiel eingestellt, oder eigene. Deine '
      'anderen Geräte zeigen dieselben.',
  'Chosen on the E.D.N.A. server this device is paired with.':
      'Gewählt auf dem E.D.N.A.-Server, mit dem dieses Gerät gekoppelt ist.',
  'As in the game': 'Wie im Spiel',
  'Elite orange': 'Elite-Orange',
  'Green': 'Grün',
  'Cyan': 'Cyan',
  'Magenta': 'Magenta',
  'Purple': 'Lila',
  'Brown': 'Braun',
  'Blue': 'Blau',
  'White': 'Weiß',
  'Paused: game {version} is newer than this version of E.D.N.A. knows':
      'Pausiert: Spiel {version} ist neuer, als diese Version von '
      'E.D.N.A. kennt',
  'No credential store of the system can be reached (on Linux: a keyring '
          'such as GNOME Keyring, KWallet or KeePassXC). Logins, API keys and '
          'tokens are kept until E.D.N.A. closes, never in plain text.':
      'Kein Anmeldedatenspeicher des Systems erreichbar (unter Linux: ein '
      'Schlüsselbund wie GNOME Keyring, KWallet oder KeePassXC). Anmeldungen, '
      'API-Schlüssel und Tokens bleiben nur, bis E.D.N.A. schließt - nie im '
      'Klartext.',
  'Star catalogue': 'Sternkatalog',
  'Downloading…': 'Wird heruntergeladen…',
  'Importing…': 'Wird eingelesen…',
  'Updating…': 'Wird aktualisiert…',
  '{systems} systems, as of {date}': '{systems} Systeme, Stand {date}',
  'Not downloaded': 'Nicht heruntergeladen',
  'All systems of EDSM': 'Alle Systeme von EDSM',
  'Imports system positions from the nightly EDSM dump into the galaxy '
          'database for local searches. The download is about 4 GB. After import,'
          ' EDNA checks daily for systems updated in the last seven days.':
      'Importiert die Positionen aus dem nächtlichen EDSM-Dump in die '
      'Galaxiedatenbank für lokale Suchen. Der Download ist etwa 4 GB '
      'groß. Nach dem Import prüft EDNA täglich, welche Systeme in den '
      'letzten sieben Tagen aktualisiert wurden.',
  'Failed: {error}': 'Fehlgeschlagen: {error}',
  'Stop': 'Anhalten',
  'Download': 'Herunterladen',
  'Update': 'Aktualisieren',
  'Delete': 'Löschen',
  'Not brought up to date for more than seven days: the systems EDSM '
          'learned since {date} and more than seven days ago are missing until it'
          ' is downloaded again.':
      'Seit mehr als sieben Tagen nicht aktualisiert: Die Systeme, die '
      'EDSM seit {date} und vor mehr als sieben Tagen kennengelernt hat, '
      'fehlen, bis er neu heruntergeladen wird.',
  'Input': 'Eingabe',
  'Joysticks & HOTAS': 'Joysticks & HOTAS',
  'Devices on this computer which E.D.N.A. uses besides the '
          'screen, such as the display of a Logitech X52 Pro.':
      'Geräte an diesem Computer, die E.D.N.A. neben dem Bildschirm nutzt, '
      'etwa das Display eines Logitech X52 Pro.',
  'Linux only': 'Nur unter Linux',
  'Sorry: E.D.N.A. can write to the display of the X52 on Linux only.':
      'Leider kann E.D.N.A. nur unter Linux auf das Display des X52 schreiben.',
  'Show on the display': 'Auf dem Display zeigen',
  'E.D.N.A. controls the text on the display and the lights of the buttons.':
      'E.D.N.A. steuert den Text auf dem Display und die Beleuchtung der Tasten.',
  'Connected: {name}': 'Verbunden: {name}',
  'An X52 is connected, but E.D.N.A. may not write to it. Give the '
          'user at the computer access with a udev rule:':
      'Ein X52 ist angeschlossen, aber E.D.N.A. darf nicht darauf schreiben. '
      'Gib dem Benutzer am Computer mit einer udev-Regel Zugriff:',
  'The display cannot be written: {reason}':
      'Das Display lässt sich nicht beschreiben: {reason}',
  'No X52 found. Connect it. If it is connected, E.D.N.A. may not '
          'see or use it: give the user at the computer access with a udev '
          'rule:':
      'Kein X52 gefunden. Schließe ihn an. Ist er angeschlossen, kann '
      'E.D.N.A. ihn womöglich nicht sehen oder nutzen: Gib dem Benutzer am '
      'Computer mit einer udev-Regel Zugriff:',
  'Then unplug the X52 and plug it in again. The .deb and .rpm '
          'packages of E.D.N.A. bring this rule along; the Flatpak cannot.':
      'Zieh den X52 dann ab und steck ihn wieder ein. Die .deb- und '
      '.rpm-Pakete von E.D.N.A. bringen diese Regel mit, das Flatpak kann '
      'das nicht.',
  // Preferences > Telemetry.
  'For those who watch their computers with OpenTelemetry: E.D.N.A. sends '
          'its log and its state to your collector, next to everything else you '
          'watch there. Nothing goes to the developers of E.D.N.A. or to anyone '
          'else. Off until you switch it on.':
      'Für alle, die ihre Rechner mit OpenTelemetry beobachten: E.D.N.A. '
      'schickt sein Protokoll und seinen Zustand an deinen Collector, '
      'neben alles andere, was du dort beobachtest. Nichts geht an die '
      'Entwickler von E.D.N.A. oder an sonst wen. Aus, bis du es '
      'einschaltest.',
  'Send telemetry': 'Telemetrie senden',
  'Sent at {time}': 'Gesendet um {time}',
  'Not sent yet': 'Noch nichts gesendet',
  'Sends to an OpenTelemetry endpoint of yours, such as a collector, with '
          'OTLP over HTTP, as JSON.':
      'Sendet an einen OpenTelemetry-Endpunkt von dir, etwa einen '
      'Collector, mit OTLP über HTTP, als JSON.',
  'Endpoint': 'Endpunkt',
  'The base address: logs go to /v1/logs, metrics to /v1/metrics. Left '
          'empty, OTEL_EXPORTER_OTLP_ENDPOINT or {endpoint}.':
      'Die Basisadresse: Protokolle gehen an /v1/logs, Metriken an '
      '/v1/metrics. Leer: OTEL_EXPORTER_OTLP_ENDPOINT oder {endpoint}.',
  'Not an http or https address: {url}':
      'Keine http- oder https-Adresse: {url}',
  'Headers': 'Header',
  'Sent with every export, such as the credentials of the endpoint: '
          'key=value pairs separated by commas, as in '
          'OTEL_EXPORTER_OTLP_HEADERS. Left empty, that variable.':
      'Werden mit jedem Export gesendet, etwa die Zugangsdaten des '
      'Endpunkts: Paare key=value, durch Kommas getrennt, wie in '
      'OTEL_EXPORTER_OTLP_HEADERS. Leer: diese Variable.',
  'Signals': 'Signale',
  'Every entry of the log from the moment telemetry is switched on: what '
          'E.D.N.A. says and its requests to other services, as the debug page '
          'shows them, keys and tokens blanked out.':
      'Jeder Eintrag des Protokolls, sobald die Telemetrie eingeschaltet '
      'ist: was E.D.N.A. sagt und seine Anfragen an andere Dienste, wie '
      'die Debug-Seite sie zeigt, Schlüssel und Tokens geschwärzt.',
  'Metrics': 'Metriken',
  'edna.info, once a minute: the version and installation of E.D.N.A., the '
          'operating system, and the version, build, language and mode of the '
          'running game. Nothing about your commander.':
      'edna.info, einmal pro Minute: Version und Installation von '
      'E.D.N.A., das Betriebssystem sowie Version, Build, Sprache und '
      'Modus des laufenden Spiels. Nichts über deinen Commander.',
};
