/// German texts, see `tr`.
const Map<String, String> deSettings = {
  'Logged in as {user}': 'Angemeldet als {user}',
  'Log out': 'Abmelden',
  'Waiting for the login at Frontier': 'Warten auf die Anmeldung bei Frontier',
  'Open this address in a browser on the machine the E.D.N.A. server runs on:\n{url}\nThe login is performed by the server, so this device never sees your Frontier password. The browser will warn about the self-signed certificate of the server: accept it to continue.':
      'Diese Adresse in einem Browser auf dem Rechner öffnen, auf dem der E.D.N.A.-Server läuft:\n{url}\nDie Anmeldung wird vom Server durchgeführt, dieses Gerät sieht daher nie das Frontier-Passwort. Der Browser warnt vor dem selbstsignierten Zertifikat des Servers: Zum Fortfahren akzeptieren.',
  'Do it later': 'Später',
  'The login at Frontier did not work':
      'Die Anmeldung bei Frontier hat nicht funktioniert',
  'Try again': 'Erneut versuchen',
  'Not logged in': 'Nicht angemeldet',
  'E.D.N.A. needs to know which player it is reading the journal of and may ask Frontier for information about the galaxy.':
      'E.D.N.A. muss wissen, von welchem Spieler es das Journal liest, und kann Frontier nach Informationen über die Galaxie fragen.',
  'Log in with Frontier': 'Mit Frontier anmelden',
  'Shows example data without Elite Dangerous':
      'Zeigt Beispieldaten ohne Elite Dangerous',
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
  'Behavior': 'Verhalten',
  'Device Name': 'Gerätename',
  ' (default)': ' (Standard)',
  'How this device is shown on the devices it is paired with. Leave empty to use the name of the device.':
      'Wie dieses Gerät auf den gekoppelten Geräten angezeigt wird. Leer lassen, um den Namen des Geräts zu verwenden.',
  'Name of this device': 'Name dieses Geräts',
  'Operation Mode': 'Betriebsmodus',
  'E.D.N.A Servers': 'E.D.N.A-Server',
  'Servers are paired once and then trusted by their certificate. Tap a server to use it.':
      'Server werden einmal gekoppelt und danach anhand ihres Zertifikats als vertrauenswürdig behandelt. Zum Verwenden einen Server antippen.',
  'Paired Devices': 'Gekoppelte Geräte',
  'Only paired devices can connect to this server.':
      'Nur gekoppelte Geräte können sich mit diesem Server verbinden.',
  'Player Journal Location': 'Speicherort des Spieler-Journals',
  'Not found': 'Nicht gefunden',
  'Frontier Account': 'Frontier-Konto',
  'Frontier Login': 'Frontier-Anmeldung',
  'Client Id': 'Client-ID',
  'Not configured': 'Nicht konfiguriert',
  'E.D.N.A. logs players into Frontier on this machine: they enter their Frontier account in a browser, this instance receives the answer. Empty uses the client id built into E.D.N.A.':
      'E.D.N.A. meldet Spieler auf diesem Rechner bei Frontier an: Sie geben ihr Frontier-Konto in einem Browser ein, diese Instanz erhält die Antwort. Leer verwendet die in E.D.N.A. eingebaute Client-ID.',
  'Frontier Client Id': 'Frontier-Client-ID',
  'Id issued by the Frontier Auth service':
      'ID, die der Frontier-Auth-Dienst ausgestellt hat',
  'Client Secret': 'Client-Secret',
  'None, E.D.N.A. logs in without one': 'Keins, E.D.N.A. meldet sich ohne an',
  'Configured': 'Konfiguriert',
  'Only needed for client ids which require one. It never leaves this machine.':
      'Nur für Client-IDs nötig, die eines verlangen. Es verlässt nie diesen Rechner.',
  'Frontier Client Secret': 'Frontier-Client-Secret',
  'Leave empty to log in without a secret':
      'Leer lassen, um sich ohne Secret anzumelden',
  'Redirect URI': 'Redirect-URI',
  'Not reachable until the server runs':
      'Nicht erreichbar, solange der Server nicht läuft',
  'Where Frontier sends the player back to: HTTPS with the self-signed certificate of E.D.N.A. Register this address for your client id there. Change it only if you registered another HTTPS address.':
      'Wohin Frontier den Spieler zurückschickt: HTTPS mit dem selbstsignierten Zertifikat von E.D.N.A. Diese Adresse dort für die eigene Client-ID registrieren. Nur ändern, wenn eine andere HTTPS-Adresse registriert wurde.',
  'Frontier Redirect URI': 'Frontier-Redirect-URI',
  'Empty to use the address of this server on localhost':
      'Leer lassen, um die Adresse dieses Servers auf localhost zu verwenden',
  'API Key': 'API-Schlüssel',
  'inara.cz hands out an API key on the account page there. E.D.N.A. asks and reports with that key - it has nothing to do with the Frontier login above. Without a key nothing is fetched and nothing is sent.':
      'inara.cz stellt auf der dortigen Kontoseite einen API-Schlüssel aus. E.D.N.A. fragt und meldet mit diesem Schlüssel - er hat nichts mit der Frontier-Anmeldung oben zu tun. Ohne Schlüssel wird nichts abgerufen und nichts gesendet.',
  'Inara API Key': 'Inara-API-Schlüssel',
  'The account the key belongs to. Its commander has to be the one of the journal, or nothing is sent. Tap to ask again - an answer is kept for ten minutes.':
      'Das Konto, zu dem der Schlüssel gehört. Sein Commander muss der des Journals sein, sonst wird nichts gesendet. Tippen, um erneut zu fragen - eine Antwort gilt zehn Minuten.',
  'edsm.net hands out an API key on its settings page. E.D.N.A. uses it only once EDSM confirmed it belongs to the commander of the journal. System data of EDSM is shown without a key, too.':
      'edsm.net vergibt einen API-Schlüssel auf seiner Einstellungsseite. E.D.N.A. verwendet ihn erst, wenn EDSM bestätigt hat, dass er zum Commander des Journals gehört. Systemdaten von EDSM werden auch ohne Schlüssel angezeigt.',
  'EDSM API Key': 'EDSM-API-Schlüssel',
  'Key from www.edsm.net/en/settings/api':
      'Schlüssel von www.edsm.net/en/settings/api',
  'EDSM Commander': 'EDSM-Commander',
  'Whether the key belongs to the commander of the journal. Tap to ask EDSM again.':
      'Ob der Schlüssel zum Commander des Journals gehört. Tippen, um EDSM erneut zu fragen.',
  'No API key configured.': 'Kein API-Schlüssel eingerichtet.',
  'Waiting for the journal to name the commander.':
      'Warte darauf, dass das Journal den Commander nennt.',
  'Checking the API key…': 'Prüfe den API-Schlüssel…',
  'The key belongs to CMDR {name}.': 'Der Schlüssel gehört CMDR {name}.',
  'The key does not belong to CMDR {name}. Nothing is shared with {service}.':
      'Der Schlüssel gehört nicht CMDR {name}. Mit {service} wird nichts geteilt.',
  'The key belongs to CMDR {account}, the journal to CMDR {name}. Nothing is shared with {service}.':
      'Der Schlüssel gehört CMDR {account}, das Journal CMDR {name}. Mit {service} wird nichts geteilt.',
  'No commander name is set in your {service} account, so E.D.N.A. cannot tell whether the key is yours. Set the name of your commander in the settings of your account at {service}. Until then nothing is shared with {service}.':
      'In deinem {service}-Konto ist kein Commander-Name eingetragen, daher kann E.D.N.A. nicht prüfen, ob der Schlüssel dir gehört. Trage den Namen deines Commanders in den Einstellungen deines Kontos bei {service} ein. Bis dahin wird nichts mit {service} geteilt.',
  '{service} cannot be reached to check the key. Nothing is shared until it can.':
      '{service} ist zum Prüfen des Schlüssels nicht erreichbar. Bis dahin wird nichts geteilt.',
  'Key from your account page at inara.cz':
      'Schlüssel von der eigenen Kontoseite bei inara.cz',
  'Send Data to Inara': 'Daten an Inara senden',
  'Hands the jumps, dockings, ranks and statistics of the journal over to inara.cz, in batches of at most one request per minute. Off until you say otherwise.':
      'Übergibt die Sprünge, Andockvorgänge, Ränge und Statistiken des Journals an inara.cz, gebündelt mit höchstens einer Anfrage pro Minute. Aus, bis es eingeschaltet wird.',
  'Inara Profile': 'Inara-Profil',
  'Not asked yet': 'Noch nicht abgefragt',
  'What inara.cz knows about the commander of this journal. Tap to ask again - an answer is kept for ten minutes.':
      'Was inara.cz über den Kommandanten dieses Journals weiß. Antippen, um erneut abzufragen - eine Antwort wird zehn Minuten lang behalten.',
  'Expert': 'Experte',
  'Expert Settings': 'Experteneinstellungen',
  'Shows the settings which rarely need a change, like the Frontier login of a server.':
      'Zeigt Einstellungen, die selten geändert werden müssen, etwa die Frontier-Anmeldung eines Servers.',
  'Player Journal is Online': 'Spieler-Journal ist online',
  'Player Journal is Offline': 'Spieler-Journal ist offline',
  'Save': 'Speichern',
  'Override Journal Directory': 'Journal-Verzeichnis überschreiben',
  'Leave empty for defaults': 'Leer lassen für Standardwerte',
};
