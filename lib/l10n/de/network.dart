/// German texts, see `tr`.
const Map<String, String> deNetwork = {
  'The connection to the server is lost. The view opens again as soon as it is back.':
      'Die Verbindung zum Server ist unterbrochen. Die Ansicht öffnet sich wieder, sobald sie steht.',
  'Elite Dangerous is not running. The view opens again as soon as it is.':
      'Elite Dangerous läuft nicht. Die Ansicht öffnet sich wieder, sobald es läuft.',
  'The view is available again.': 'Die Ansicht ist wieder verfügbar.',
  'No connection to the server': 'Keine Verbindung zum Server',
  'DEVELOPER BUILD': 'ENTWICKLER-BUILD',
  'Not answering: {services}': 'Antworten nicht: {services}',
  'See Status & information': 'Siehe Status & Informationen',
  'Frontier Companion API': 'Frontier Companion API',
  'Frontier login': 'Frontier-Anmeldung',
  'Elite Dangerous server status': 'Status der Elite-Dangerous-Server',
  'Maintenance (HTTP 418)': 'Wartung (HTTP 418)',
  // Pairing dialogs.
  'No device is paired yet. Only paired devices can connect to '
          'this E.D.N.A. server.':
      'Noch kein Gerät gekoppelt. Nur gekoppelte Geräte können sich mit '
      'diesem E.D.N.A.-Server verbinden.',
  'Web browser': 'Webbrowser',
  'Server stopped': 'Server gestoppt',
  'Connected': 'Verbunden',
  'Not connected': 'Nicht verbunden',
  'Unpair': 'Kopplung aufheben',
  '{count} browser(s) connecting…': '{count} Browser verbinde(n) sich…',
  'Pair new device': 'Neues Gerät koppeln',
  'Server not running': 'Server läuft nicht',
  'Pairing needs the E.D.N.A. server, which only runs while the game '
          'does and E.D.N.A. is in server mode.':
      'Zum Koppeln wird der E.D.N.A.-Server benötigt. Er läuft nur, solange '
      'das Spiel läuft und E.D.N.A. im Servermodus ist.',
  'Close': 'Schließen',
  'Pair a new device': 'Neues Gerät koppeln',
  'Scan this QR code with E.D.N.A. on the other device, or enter '
          'the code there.':
      'Diesen QR-Code mit E.D.N.A. auf dem anderen Gerät scannen oder den '
      'Code dort eingeben.',
  'Valid for another {time} minutes.': 'Noch {time} Minuten gültig.',
  'Or pair by address:': 'Oder per Adresse koppeln:',
  'Or open in a browser and enter the code:':
      'Oder im Browser öffnen und den Code eingeben:',
  'Cancel': 'Abbrechen',
  'In network': 'Im Netzwerk',
  'Not selected': 'Nicht ausgewählt',
  'Connecting…': 'Verbinde…',
  'Connection failed': 'Verbindung fehlgeschlagen',
  'No server is paired yet. Put the server into pairing mode '
          'in its preferences, then scan its QR code or enter its '
          'address and code.':
      'Noch kein Server gekoppelt. Den Server in den Einstellungen in den '
      'Kopplungsmodus versetzen, dann seinen QR-Code scannen oder '
      'Adresse und Code eingeben.',
  'Forget this server': 'Diesen Server vergessen',
  'Found in your network, not paired yet. Tap one and enter '
          'the code its server shows:':
      'In deinem Netzwerk gefunden, noch nicht gekoppelt. Einen antippen '
      'und den Code eingeben, den der Server anzeigt:',
  'Pair with code…': 'Mit Code koppeln…',
  'Scan QR code': 'QR-Code scannen',
  'Enter the address and the six digit code.':
      'Adresse und sechsstelligen Code eingeben.',
  'Pair with a server': 'Mit einem Server koppeln',
  'Pair with {server}': 'Mit {server} koppeln',
  'Enter the 6-digit code the server shows in its preferences '
          '(Paired Devices, Pair new device).':
      'Den 6-stelligen Code eingeben, den der Server in seinen Einstellungen '
      'anzeigt (Gekoppelte Geräte, Neues Gerät koppeln).',
  'Server address': 'Serveradresse',
  'hostname, ip, hostname:port or [ipv6]:port':
      'Hostname, IP, Hostname:Port oder [IPv6]:Port',
  'Pairing code': 'Kopplungscode',
  'Pair': 'Koppeln',
  'Scan the QR code of the server': 'QR-Code des Servers scannen',

  // Pairing errors.
  'The server presented a different certificate than the one this '
          'device was paired with. Forget the server in the preferences and pair '
          'again, if you trust it.':
      'Der Server hat ein anderes Zertifikat vorgelegt als das, mit dem '
      'dieses Gerät gekoppelt wurde. Den Server in den Einstellungen '
      'vergessen und erneut koppeln, falls du ihm vertraust.',
  'The server refused this device. It may have unpaired it. Pair '
          'again: put the server into pairing mode (preferences, Paired '
          'Devices), then forget the server here and pair with it anew.':
      'Der Server hat dieses Gerät abgewiesen, möglicherweise wurde die '
      'Kopplung aufgehoben. Erneut koppeln: den Server in den '
      'Kopplungsmodus versetzen (Einstellungen, Gekoppelte Geräte), dann '
      'den Server hier vergessen und neu koppeln.',
  'The server did not present a certificate.':
      'Der Server hat kein Zertifikat vorgelegt.',
  'The server refused the pairing code. Is the server in pairing '
          'mode, and is the code still current?':
      'Der Server hat den Kopplungscode abgelehnt. Ist der Server im '
      'Kopplungsmodus und der Code noch aktuell?',
  'The server answered {status} to the pairing request.':
      'Der Server hat die Kopplungsanfrage mit {status} beantwortet.',
  'The server sent something unexpected.':
      'Der Server hat etwas Unerwartetes gesendet.',
  'Could not reach the server: {error}': 'Server nicht erreichbar: {error}',
  'The server could not prove it knows the pairing code. '
          'Somebody might be listening in, pairing was cancelled.':
      'Der Server konnte nicht nachweisen, dass er den Kopplungscode kennt. '
      'Möglicherweise hört jemand mit, die Kopplung wurde abgebrochen.',

  // Web client.
  'The server sent no token.': 'Der Server hat kein Token gesendet.',
  'The server is not in pairing mode. Open the preferences of '
          'E.D.N.A. on the server and choose "Pair new device".':
      'Der Server ist nicht im Kopplungsmodus. Die Einstellungen von '
      'E.D.N.A. auf dem Server öffnen und „Neues Gerät koppeln“ wählen.',
  'Wrong code. Pairing mode ended: start it again on the '
          'server.':
      'Falscher Code. Der Kopplungsmodus wurde beendet: auf dem Server '
      'erneut starten.',
  'Wrong code. {count} attempts left.': 'Falscher Code. Noch {count} Versuche.',
  'The server refused this page.': 'Der Server hat diese Seite abgewiesen.',
  'The server answered {status}.': 'Der Server hat mit {status} geantwortet.',
  'The connection to the server was lost.':
      'Die Verbindung zum Server wurde unterbrochen.',
  'This browser is not paired with the server (any more). Pair it '
          'again.':
      'Dieser Browser ist nicht (mehr) mit dem Server gekoppelt. Bitte '
      'erneut koppeln.',
  'The server cannot be reached. Trying again…':
      'Der Server ist nicht erreichbar. Neuer Versuch…',
  'No connection to the server.': 'Keine Verbindung zum Server.',
  'the route request': 'die Routenanfrage',
  'the bookmark request': 'die Lesezeichenanfrage',
  'the login': 'die Anmeldung',
  'the logout': 'die Abmeldung',
  'No connection to the E.D.N.A. server.':
      'Keine Verbindung zum E.D.N.A.-Server.',
  'Could not send {what} to the E.D.N.A. server: {error}':
      '{what} konnte nicht an den E.D.N.A.-Server gesendet werden: {error}',
  'Pair this browser': 'Diesen Browser koppeln',
  'On the computer which runs Elite Dangerous, open the '
          'preferences of E.D.N.A., choose "Pair new device" and enter '
          'the six digits it shows.':
      'Auf dem Computer, auf dem Elite Dangerous läuft, die Einstellungen '
      'von E.D.N.A. öffnen, „Neues Gerät koppeln“ wählen und die '
      'angezeigten sechs Ziffern eingeben.',
  'Name of this browser': 'Name dieses Browsers',
  'Pairing…': 'Koppeln…',
  'The server uses a certificate it made itself, which is why '
          'your browser warned you. Only enter the code if this '
          'address is the one of your own computer.':
      'Der Server verwendet ein selbst erzeugtes Zertifikat, weshalb dein '
      'Browser dich gewarnt hat. Den Code nur eingeben, wenn diese '
      'Adresse die deines eigenen Computers ist.',
  'On Foot': 'Zu Fuß',
  'SRV': 'SRV',
  'Ship Controls': 'Schiffssteuerung',
  'Ship Status': 'Schiffsstatus',
  'System Map': 'Systemkarte',
  'Galaxy Map': 'Galaxiekarte',
  'Wing': 'Wing',
  'Camera Suite': 'Kamera-Suite',
  'Comms': 'Comms',
  'Pilot Information': 'Pilotinformationen',
  'Status & information': 'Status & Informationen',
  'Forget this pairing': 'Diese Kopplung vergessen',
  'This Browser': 'Dieser Browser',
  'How this browser is shown on the E.D.N.A. server.':
      'Wie dieser Browser auf dem E.D.N.A.-Server angezeigt wird.',
  'Asks for a pairing code again. The server lists this browser until it is unpaired there.':
      'Fragt erneut nach einem Kopplungscode. Der Server führt diesen Browser, bis er dort entkoppelt wird.',
  'Connecting to the server…': 'Verbinde mit dem Server…',
  'Elite Dangerous is not running.': 'Elite Dangerous läuft nicht.',
  'Waiting for the server…': 'Warte auf den Server…',

  // Web client page served by the server.
  'E.D.N.A. server': 'E.D.N.A.-Server',
  'This server is running, but it has no web client to deliver.':
      'Dieser Server läuft, hat aber keinen Webclient zum Ausliefern.',
  'Build it with {make} and put the result in the {dir} directory next to the E.D.N.A. executable (or point {env} to it).':
      'Mit {make} erzeugen und das Ergebnis in das Verzeichnis {dir} neben '
      'der E.D.N.A.-Programmdatei legen (oder {env} darauf zeigen lassen).',
  'This E.D.N.A. instance does not log into Frontier.':
      'Diese E.D.N.A.-Instanz meldet sich nicht bei Frontier an.',
  'The login did not work: {error}':
      'Die Anmeldung hat nicht funktioniert: {error}',

  // Frontier.
  'This login does not match the one this E.D.N.A. instance started. '
          'Ask the player to start the login again.':
      'Diese Anmeldung gehört nicht zu der, die diese E.D.N.A.-Instanz '
      'gestartet hat. Die Anmeldung erneut starten.',
  'Frontier did not log the player in: {reason}':
      'Frontier hat den Spieler nicht angemeldet: {reason}',
  'The response from Frontier carries no authorization code.':
      'Die Antwort von Frontier enthält keinen Autorisierungscode.',
  'The login at Frontier has expired and cannot be renewed. Ask the '
          'player to log in again.':
      'Die Anmeldung bei Frontier ist abgelaufen und kann nicht erneuert '
      'werden. Bitte erneut anmelden.',
  'Frontier answered the token request with something that is not '
          'JSON (HTTP {status}).':
      'Frontier hat die Token-Anfrage mit etwas beantwortet, das kein JSON '
      'ist (HTTP {status}).',
  'Frontier answered the token request without a JSON object.':
      'Frontier hat die Token-Anfrage ohne JSON-Objekt beantwortet.',
  'Frontier did not hand out an access token.':
      'Frontier hat kein Zugriffstoken ausgegeben.',
  'Frontier answered with HTTP {status}.':
      'Frontier hat mit HTTP {status} geantwortet.',
  'This E.D.N.A. instance cannot log into Frontier. Start the E.D.N.A. '
          'server on the machine Elite Dangerous runs on and log in there or '
          'from a client.':
      'Diese E.D.N.A.-Instanz kann sich nicht bei Frontier anmelden. Den '
      'E.D.N.A.-Server auf dem Rechner starten, auf dem Elite Dangerous '
      'läuft, und sich dort oder von einem Client aus anmelden.',
  'The login kept was made with another Frontier client id. Log in '
          'again.':
      'Die gespeicherte Anmeldung wurde mit einer anderen Frontier-Client-ID gemacht. Bitte erneut anmelden.',
  'This build of E.D.N.A. has no Frontier client id. Enter one in '
          'the Frontier preferences of the E.D.N.A. server.':
      'Dieser Build von E.D.N.A. hat keine Frontier-Client-ID. Eine '
      'in den Frontier-Einstellungen des E.D.N.A.-Servers eintragen.',
  'Logged in as {user} - you can close this tab and start using '
          'E.D.N.A.':
      'Angemeldet als {user} - dieser Tab kann geschlossen und E.D.N.A. '
      'verwendet werden.',
  '<unknown>': '<unbekannt>',
  'That did not work: {reason}': 'Das hat nicht funktioniert: {reason}',
  'The E.D.N.A. server is not running, so it cannot receive the '
          'login at Frontier. Most likely other programs use ports {ports}, '
          'which E.D.N.A. needs: close one of them and restart E.D.N.A.':
      'Der E.D.N.A.-Server läuft nicht und kann die Anmeldung bei Frontier daher nicht empfangen. Wahrscheinlich belegen andere Programme die Ports {ports}, die E.D.N.A. braucht: eines davon schließen und E.D.N.A. neu starten.',
  'The login did not work.': 'Die Anmeldung hat nicht funktioniert.',
  'Frontier is busy and asked E.D.N.A. to wait. Try again in a few '
          'minutes.':
      'Frontier ist ausgelastet und hat E.D.N.A. gebeten zu warten. In ein '
      'paar Minuten erneut versuchen.',
  'This Frontier account has no Elite Dangerous game account. Log in '
          'with the account the game is played with.':
      'Dieses Frontier-Konto hat kein Spielkonto für Elite Dangerous. Mit '
      'dem Konto anmelden, mit dem das Spiel gespielt wird.',

  // Input.
  'The key bindings in {path} cannot be read: {error}':
      'Die Tastenbelegung in {path} kann nicht gelesen werden: {error}',
  'The key bindings in {path} have not been read, yet.':
      'Die Tastenbelegung in {path} wurde noch nicht gelesen.',
  'The key bindings of Elite Dangerous are not in {path}.':
      'Die Tastenbelegung von Elite Dangerous liegt nicht in {path}.',
  'Could not press the key "{key}" of {action}: {error}':
      'Taste „{key}“ für {action} konnte nicht gedrückt werden: {error}',
  '{action} is not part of the key bindings in {path}.':
      '{action} ist nicht Teil der Tastenbelegung in {path}.',
  '{action} has no key binding. Bind it in Elite Dangerous under '
          'Options - Controls.':
      '{action} hat keine Tastenbelegung. In Elite Dangerous unter '
      'Optionen - Steuerung belegen.',
  '{action} is bound to "{key}" on {device}, which E.D.N.A. cannot press.':
      '{action} ist auf „{key}“ an {device} belegt, was E.D.N.A. nicht '
      'drücken kann.',
  'This E.D.N.A. instance is not connected to {server}, which emits '
          'the key presses.':
      'Diese E.D.N.A.-Instanz ist nicht mit {server} verbunden, das die '
      'Tastendrücke ausführt.',
  'Could not send {action} to {server}: {error}':
      '{action} konnte nicht an {server} gesendet werden: {error}',
  'This E.D.N.A. instance is in client mode but has no connection to '
          'a server, which would emit the key presses.':
      'Diese E.D.N.A.-Instanz ist im Clientmodus, hat aber keine Verbindung '
      'zu einem Server, der die Tastendrücke ausführen würde.',
  'E.D.N.A. does not know where Elite Dangerous keeps its key '
          'bindings on this platform.':
      'E.D.N.A. weiß nicht, wo Elite Dangerous auf dieser Plattform seine '
      'Tastenbelegung ablegt.',
  'Key presses cannot be emitted on this platform':
      'Tastendrücke können auf dieser Plattform nicht ausgeführt werden.',
  'the uinput kernel module is not available, load it with '
          '`sudo modprobe uinput`':
      'das uinput-Kernelmodul ist nicht verfügbar, mit '
      '`sudo modprobe uinput` laden',
  '{path} is not writable, add a udev rule like '
          '`KERNEL=="uinput", GROUP="input", MODE="0660"` and add the '
          'user to the `input` group':
      '{path} ist nicht beschreibbar, eine udev-Regel wie '
      '`KERNEL=="uinput", GROUP="input", MODE="0660"` hinzufügen und den '
      'Benutzer zur Gruppe `input` hinzufügen',
  'the device is busy, key codes can only be registered before the '
          'device is created':
      'das Gerät ist belegt, Tastencodes können nur registriert werden, '
      'bevor das Gerät erstellt wird',
  // The kill switch, see `ClientVersions`.
  'E.D.N.A. {version} has been switched off.':
      'E.D.N.A. {version} wurde abgeschaltet.',
  'Its developers found a fault in this version and switched it off. '
          'It sends nothing to any service any more. Please install a newer '
          'version.':
      'Die Entwickler haben einen Fehler in dieser Version gefunden und sie '
      'abgeschaltet. Sie sendet nichts mehr an irgendeinen Dienst. Bitte '
      'installiere eine neuere Version.',
  'Download E.D.N.A.': 'E.D.N.A. herunterladen',
  // A newer version, see `UpdateBanner`.
  'E.D.N.A. {latest} is available; this is {version}.':
      'E.D.N.A. {latest} ist verfügbar; dies ist {version}.',
  'Dismiss': 'Ausblenden',
  // What a paired client shows.
  'What this device shows': 'Was dieses Gerät zeigt',
  'Whole app': 'Ganze App',
  '{section}: all pages': '{section}: alle Seiten',
  'Shows': 'Zeigt',
  'Pinned to a section, the device shows only its pages; pinned to a page, it shows no navigation at all. Its preferences and its information stay reachable.':
      'An einen Bereich geheftet, zeigt das Gerät nur dessen Seiten; an eine Seite geheftet, zeigt es gar keine Navigation. Seine Einstellungen und Informationen bleiben erreichbar.',
  'The device follows this choice and can choose otherwise in its own preferences.':
      'Das Gerät folgt dieser Wahl und kann in seinen eigenen Einstellungen etwas anderes wählen.',
  'The server may suggest another choice; this device follows it when the suggestion changes.':
      'Der Server kann eine andere Wahl vorschlagen; dieses Gerät folgt ihr, wenn sich der Vorschlag ändert.',
  // Why the server does not run.
  'Ports {ports} are used by other programs, most likely other '
          'E.D.N.A.s that are still running. Quit one and start E.D.N.A. '
          'again.':
      'Die Ports {ports} werden von anderen Programmen belegt, wahrscheinlich von anderen E.D.N.A.s, die noch laufen. Eines beenden und E.D.N.A. neu starten.',
  'The server cannot listen at port {port}: {error}':
      'Der Server kann nicht an Port {port} lauschen: {error}',
};
