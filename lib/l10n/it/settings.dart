/// Italian texts, see `tr`.
const Map<String, String> itSettings = {
  'Logged in as {user}': 'Accesso effettuato come {user}',
  'Log out': 'Esci',
  'Waiting for the login at Frontier': "In attesa dell'accesso a Frontier",
  'Open this address in a browser on the machine the E.D.N.A. server runs '
          'on:\n{url}\nThe login is performed by the server, so this device '
          'never sees your Frontier password. The browser will warn about the '
          'self-signed certificate of the server: accept it to continue.':
      'Apri questo indirizzo in un browser sulla macchina su cui gira il '
      "server E.D.N.A.:\n{url}\nL'accesso viene eseguito dal server, quindi "
      'questo dispositivo non vede mai la tua password Frontier. Il browser '
      'avviserà del certificato autofirmato del server: accettalo per '
      'continuare.',
  'Do it later': 'Più tardi',
  'The login at Frontier did not work':
      "L'accesso a Frontier non ha funzionato",
  'Try again': 'Riprova',
  'Not logged in': 'Accesso non effettuato',
  'E.D.N.A. needs to know which player it is reading the journal of and may '
          'ask Frontier for information about the galaxy.':
      'E.D.N.A. deve sapere di quale giocatore sta leggendo il journal e può '
      'chiedere a Frontier informazioni sulla galassia.',
  'Log in with Frontier': 'Accedi con Frontier',
  'Screenshot conversion': 'Conversione delle schermate',
  'E.D.N.A. names converted screenshots using the capture date, time and '
          'body or system name. It skips files that already exist.':
      'E.D.N.A. assegna a ogni schermata convertita un nome con la data e '
      'l’ora di acquisizione e il nome del corpo celeste o del sistema. Se '
      'il file di destinazione esiste già, salta la conversione.',
  'Screenshots': 'Schermate',
  'Automatically convert new screenshots':
      'Converti automaticamente le nuove schermate',
  'Output format': 'Formato di destinazione',
  'Shared files may reveal your commander name and location. '
          'Use Copy in the gallery to share only the image.':
      'Il file può rivelare il tuo nome di Commander e la tua posizione. '
      'Usa «Copia» nella galleria per condividere solo l’immagine.',
  'Lossless WebP': 'WebP senza perdita di qualità',
  'JPEG quality': 'Qualità JPEG',
  'WebP quality': 'Qualità WebP',
  'Archive original BMP files': 'Archivia i file BMP originali',
  'Moves each BMP to the “originals” subfolder after successful '
          'conversion.':
      'Sposta ogni BMP nella sottocartella «originals» dopo averlo '
      'convertito correttamente.',
  'Checks your journals and converts only BMP files with a matching '
          'Screenshot event.':
      'Cerca nei journal e converte solo i file BMP associati a un evento '
      'Screenshot.',
  'Existing screenshots': 'Schermate esistenti',
  'Convert now': 'Converti ora',
  'Could not read the screenshots folder.':
      'Impossibile leggere la cartella delle schermate.',
  'Could not read the journal folder.':
      'Impossibile leggere la cartella del journal.',
  'Looking up screenshots in journals…': 'Ricerca delle schermate nei journal…',
  '{done} of {total} processed': '{done} di {total} elaborati',
  'No matching BMP files found.': 'Nessun file BMP corrispondente trovato.',
  '{converted} converted, {skipped} skipped, {failed} failed':
      '{converted} convertiti, {skipped} ignorati, {failed} non riusciti',
  'Dates and times': 'Date e orari',
  "Local time, or the game's: UTC, in the year of the game (3312 for 2026).":
      "Ora locale, oppure quella del gioco: UTC, nell'anno del gioco (3312 "
      'per il 2026).',
  'Local time': 'Ora locale',
  'Game time': 'Ora del gioco',
  'Reads the journal and presses keys in Elite Dangerous':
      'Legge il journal e preme tasti in Elite Dangerous',
  'Shows the journal of the server and sends key presses to it':
      'Mostra il journal del server e gli invia pressioni di tasti',
  'Preferences': 'Preferenze',
  'Reset and restart event source': 'Reimposta e riavvia la fonte degli eventi',
  'Appearance': 'Aspetto',
  'Language': 'Lingua',
  'Choose the app display language': "Scegli la lingua dell'app",
  'Device settings ({language})': 'Impostazioni del dispositivo ({language})',
  'Behavior': 'Comportamento',
  'Device Name': 'Nome del dispositivo',
  ' (default)': ' (predefinito)',
  'How this device is shown on the devices it is paired with. Leave empty to '
          'use the name of the device.':
      'Come questo dispositivo appare sui dispositivi a cui è abbinato. '
      'Lascia vuoto per usare il nome del dispositivo.',
  'Name of this device': 'Nome di questo dispositivo',
  'Operation Mode': 'Modalità di funzionamento',
  'E.D.N.A Servers': 'Server E.D.N.A',
  'Servers are paired once and then trusted by their certificate. Tap a '
          'server to use it.':
      'I server vengono abbinati una volta e poi riconosciuti come affidabili '
      'tramite il loro certificato. Tocca un server per usarlo.',
  'Paired Devices': 'Dispositivi abbinati',
  'Only paired devices can connect to this server.':
      'Solo i dispositivi abbinati possono connettersi a questo server.',
  'Player Journal Location': 'Posizione del Player Journal',
  'Not found': 'Non trovato',
  'Frontier Account': 'Account Frontier',
  'Frontier Login': 'Accesso a Frontier',
  'Client Id': 'Client id',
  'Not configured': 'Non configurato',
  'Needed to log in': "Necessario per l'accesso",
  'This build of E.D.N.A. has no Frontier client id of its own. '
          'Register an application at Frontier with the redirect URI '
          'below and enter the client id it was given.':
      'Questa build di E.D.N.A. non ha un proprio client id Frontier. '
      "Registra un'applicazione presso Frontier con il redirect URI "
      'qui sotto e inserisci il client id ricevuto.',
  'Register at Frontier': 'Registrati presso Frontier',
  'A client id is a UUID: 32 hex digits in groups of 8-4-4-4-12.':
      'Un client id è un UUID: 32 cifre esadecimali in gruppi di '
      '8-4-4-4-12.',
  'No Frontier client id': 'Nessun client id Frontier',
  'This build of E.D.N.A. has no client id of its own. Enter one '
          'under Frontier Login to log in.':
      'Questa build di E.D.N.A. non ha un proprio client id. '
      'Inseriscine uno in Accesso a Frontier per accedere.',
  'Frontier Client Id': 'Client id Frontier',
  'Client Secret': 'Client secret',
  'None, E.D.N.A. logs in without one': 'Nessuno, E.D.N.A. accede senza',
  'Configured': 'Configurato',
  'Only needed for client ids which require one. It never leaves this machine.':
      'Serve solo per i client id che lo richiedono. Non lascia mai questa '
      'macchina.',
  'Frontier Client Secret': 'Client secret Frontier',
  'Leave empty to log in without a secret':
      'Lascia vuoto per accedere senza secret',
  'Redirect URI': 'Redirect URI',
  'Not reachable until the server runs':
      'Non raggiungibile finché il server non è in esecuzione',
  'Where Frontier sends the player back to: HTTPS with the self-signed '
          'certificate of E.D.N.A. Register this address for your client id '
          'there. Change it only if you registered another HTTPS address.':
      'Dove Frontier rimanda il giocatore: HTTPS con il certificato '
      'autofirmato di E.D.N.A. Registra questo indirizzo lì per il tuo client '
      'id. Cambialo solo se hai registrato un altro indirizzo HTTPS.',
  'Frontier Redirect URI': 'Redirect URI Frontier',
  'Empty to use the address of this server on localhost':
      "Vuoto per usare l'indirizzo di questo server su localhost",
  'API Key': 'Chiave API',
  'inara.cz hands out an API key on the account page there. E.D.N.A. asks and '
          'reports with that key - it has nothing to do with the Frontier '
          'login. Without a key nothing is fetched and nothing is sent.':
      "inara.cz rilascia una chiave API nella sua pagina dell'account. "
      'E.D.N.A. interroga e invia dati con quella chiave - non ha nulla a che '
      "fare con l'accesso a Frontier. Senza chiave non viene scaricato né "
      'inviato nulla.',
  'Inara API Key': 'Chiave API di Inara',
  'The account the key belongs to. Its commander has to be the one of the '
          'journal, or nothing is sent. Inara is asked while sending is '
          'on, or when tapped here; an answer is kept for eight hours.':
      "L'account a cui appartiene la chiave. Il suo commander deve essere "
      'quello del journal, altrimenti non viene inviato nulla. Inara '
      'viene interrogato finché l\'invio è attivo, o toccando qui; una '
      'risposta vale per otto ore.',
  'edsm.net hands out an API key on its settings page. E.D.N.A. uses it only '
          'once EDSM confirmed it belongs to the commander of the journal. '
          'System data of EDSM is shown without a key, too.':
      'edsm.net rilascia una chiave API nella sua pagina delle impostazioni. '
      'E.D.N.A. la usa solo dopo che EDSM ha confermato che appartiene al '
      'commander del journal. I dati dei sistemi di EDSM vengono mostrati '
      'anche senza chiave.',
  'EDSM API Key': 'Chiave API di EDSM',
  'Key from www.edsm.net/en/settings/api':
      'Chiave da www.edsm.net/en/settings/api',
  'EDSM Commander': 'Commander EDSM',
  'Whether the key belongs to the commander of the journal. Tap to ask EDSM '
          'again.':
      'Se la chiave appartiene al commander del journal. Tocca per chiedere '
      'di nuovo a EDSM.',
  'No API key configured.': 'Nessuna chiave API configurata.',
  'Waiting for the journal to name the commander.':
      'In attesa che il journal indichi il commander.',
  'Checking the API key…': 'Verifica della chiave API…',
  'The key belongs to CMDR {name}.': 'La chiave appartiene a CMDR {name}.',
  'The key does not belong to CMDR {name}. Nothing is shared with {service}.':
      'La chiave non appartiene a CMDR {name}. Non viene condiviso nulla con '
      '{service}.',
  'The key belongs to CMDR {account}, the journal to CMDR {name}. Nothing is '
          'shared with {service}.':
      'La chiave appartiene a CMDR {account}, il journal a CMDR {name}. Non '
      'viene condiviso nulla con {service}.',
  'No commander name is set in your {service} account, so E.D.N.A. cannot '
          'tell whether the key is yours. Set the name of your commander in '
          'the settings of your account at {service}. Until then nothing is '
          'shared with {service}.':
      'Nel tuo account {service} non è impostato alcun nome di commander, '
      'quindi E.D.N.A. non può capire se la chiave è tua. Imposta il nome del '
      'tuo commander nelle impostazioni del tuo account su {service}. Fino ad '
      'allora non viene condiviso nulla con {service}.',
  '{service} cannot be reached to check the key. Nothing is shared until it '
          'can.':
      '{service} non è raggiungibile per verificare la chiave. Non viene '
      'condiviso nulla finché non lo sarà.',
  'Key from your account page at inara.cz':
      "Chiave dalla tua pagina dell'account su inara.cz",
  'Send Data to Inara': 'Invia dati a Inara',
  'Hands the jumps, dockings, ranks and statistics of the journal over to '
          'inara.cz, in batches of at most one request per minute. Off until '
          'you say otherwise.':
      'Trasmette a inara.cz i salti, gli attracchi, i gradi e le statistiche '
      'del journal, a blocchi, al massimo una richiesta al minuto. '
      'Disattivato finché non decidi diversamente.',
  'Inara Profile': 'Profilo Inara',
  'Not asked yet': 'Non ancora richiesto',
  'Expert': 'Esperto',
  'HUD Effects': 'Effetti HUD',
  'Adds glow to the HUD and animates the backdrop and page transitions.':
      "Fa brillare l'HUD e anima lo sfondo e le transizioni tra le pagine.",
  'Player Journal is Online': 'Il Player Journal è online',
  'Player Journal is Offline': 'Il Player Journal è offline',
  'Save': 'Salva',
  'Override Journal Directory': 'Sostituisci la cartella del journal',
  'Leave empty for defaults': 'Lascia vuoto per i valori predefiniti',
  'Provided by {author} - thank you!': 'Fornito da {author} - grazie!',
  'Account': 'Account',
  'Account & Companion API': 'Account e Companion API',
  'Devices': 'Dispositivi',
  'E.D.N.A. runs next to the game and shows it on your other devices: phones, '
          'tablets, browsers. Devices are paired once and then trust each '
          'other by their certificates - nothing unknown gets in.':
      'E.D.N.A. gira accanto al gioco e lo mostra sugli altri tuoi '
      'dispositivi: telefoni, tablet, browser. I dispositivi vengono abbinati '
      "una volta e poi si fidano l'uno dell'altro tramite i loro certificati "
      '- non entra nulla di sconosciuto.',
  'Frontier': 'Frontier',
  'General': 'Generale',
  'How E.D.N.A. looks, which language it speaks, what it does on this device '
          'and where it finds the journal of the game.':
      'Come appare E.D.N.A., che lingua parla, cosa fa su questo dispositivo '
      'e dove trova il journal del gioco.',
  'Inara is the companion website of many commanders: profiles, squadrons, '
          'engineers and markets. With your API key E.D.N.A. shows your '
          'profile and can keep your log there up to date.':
      'Inara è il sito companion di molti commander: profili, squadron, '
      'Engineer e mercati. Con la tua chiave API E.D.N.A. mostra il tuo '
      'profilo e può tenere aggiornato lì il tuo registro.',
  'Language, Mode & Display': 'Lingua, modalità e visualizzazione',
  'Pairing & Trust': 'Abbinamento e fiducia',
  'Profile & Commander Log': 'Profilo e registro del commander',
  'Share With the Community': 'Condividi con la community',
  'Sharing': 'Condivisione',
  'Star Map & Travel Log': 'Mappa stellare e diario di viaggio',
  'The Elite Dangerous Data Network passes what commanders find on to the '
          'tools of the community. Sharing is anonymous and keeps markets, '
          'systems and routes up to date for everyone.':
      "L'Elite Dangerous Data Network trasmette ciò che i commander trovano "
      'agli strumenti della community. La condivisione è anonima e mantiene '
      'aggiornati per tutti mercati, sistemi e rotte.',
  'The Elite Dangerous Star Map knows the systems commanders have visited. '
          'E.D.N.A. shows its data without a key; with yours it can keep your '
          'travel log there.':
      'La Elite Dangerous Star Map conosce i sistemi visitati dai commander. '
      'E.D.N.A. mostra i suoi dati senza chiave; con la tua può tenere lì il '
      'tuo diario di viaggio.',
  'The login at Frontier tells E.D.N.A. who you are and lets it ask the '
          'Companion API for your fleet, your carrier and the market you are '
          'docked at. You log in on the website of Frontier; E.D.N.A. never '
          'sees your password.':
      "L'accesso a Frontier dice a E.D.N.A. chi sei e gli permette di "
      'chiedere alla Companion API la tua flotta, il tuo carrier e il mercato '
      'in cui sei attraccato. Accedi sul sito di Frontier; E.D.N.A. non vede '
      'mai la tua password.',
  'This Device': 'Questo dispositivo',
  'Volunteers who come to your aid: the Fuel Rats bring fuel when your tank '
          'runs dry, the Hull Seals repair hulls. Set up your accounts here '
          'to call them quickly.':
      'Volontari che vengono in tuo aiuto: i Fuel Rats portano carburante '
      'quando resti a secco, gli Hull Seals riparano gli scafi. Configura qui '
      'i tuoi account per chiamarli rapidamente.',
  'AI': 'IA',
  'Model Context Protocol': 'Model Context Protocol',
  'Lets an AI assistant on this computer, such as Claude, read what E.D.N.A. '
          'knows about your game through the Model Context Protocol (MCP). It '
          'can only read: it presses no keys and changes nothing. Off until '
          'you switch it on.':
      'Permette a un assistente IA su questo computer, come Claude, di '
      'leggere ciò che E.D.N.A. sa del tuo gioco tramite il Model Context '
      'Protocol (MCP). Può solo leggere: non preme tasti e non cambia nulla. '
      'Disattivato finché non lo attivi.',
  'MCP Server': 'Server MCP',
  'Allow AI assistants': 'Consenti assistenti IA',
  'Could not start: {error}': 'Impossibile avviare: {error}',
  'Only programs on this computer can connect, and only with the token below. '
          'Web pages cannot. What the assistant reads goes to the AI service '
          'it uses.':
      'Solo i programmi su questo computer possono connettersi, e solo con il '
      "token qui sotto. Le pagine web no. Ciò che l'assistente legge va al "
      'servizio IA che utilizza.',
  'Token': 'Token',
  'The assistant sends it as a bearer token in the Authorization header. A '
          'new token shuts out every assistant which has the old one.':
      "L'assistente lo invia come bearer token nell'header Authorization. Un "
      'nuovo token esclude ogni assistente che ha quello vecchio.',
  'New token': 'Nuovo token',
  'Claude Code': 'Claude Code',
  'Copies the command which adds E.D.N.A. to Claude Code, token included. '
          'Other assistants take the same address and header.':
      'Copia il comando che aggiunge E.D.N.A. a Claude Code, token incluso. '
      'Gli altri assistenti usano lo stesso indirizzo e lo stesso header.',
  'Colours': 'Colori',
  'The colours of the HUD as set in the game, or one of your own. Your other '
          'devices show the same.':
      "I colori dell'HUD come impostati nel gioco, oppure dei tuoi. Gli altri "
      'tuoi dispositivi mostrano gli stessi.',
  'Chosen on the E.D.N.A. server this device is paired with.':
      'Scelti sul server E.D.N.A. a cui questo dispositivo è abbinato.',
  'As in the game': 'Come nel gioco',
  'Elite orange': 'Arancione Elite',
  'Green': 'Verde',
  'Cyan': 'Ciano',
  'Magenta': 'Magenta',
  'Purple': 'Viola',
  'Brown': 'Marrone',
  'Blue': 'Blu',
  'White': 'Bianco',
  'Paused: game {version} is newer than this version of E.D.N.A. knows':
      'In pausa: il gioco {version} è più recente di quanto questa versione '
      'di E.D.N.A. conosca',
  'No credential store of the system can be reached (on Linux: a keyring such '
          'as GNOME Keyring, KWallet or KeePassXC). Logins, API keys and '
          'tokens are kept until E.D.N.A. closes, never in plain text.':
      'Non è raggiungibile alcun archivio di credenziali del sistema (su '
      'Linux: un portachiavi come GNOME Keyring, KWallet o KeePassXC). '
      'Accessi, chiavi API e token vengono conservati solo finché E.D.N.A. '
      'resta aperto, mai in chiaro.',
  'Star catalogue': 'Catalogo stellare',
  'Downloading…': 'Download in corso…',
  'Importing…': 'Importazione in corso…',
  'Updating…': 'Aggiornamento in corso…',
  '{systems} systems, as of {date}': '{systems} sistemi, aggiornati al {date}',
  'Not downloaded': 'Non scaricato',
  'All systems of EDSM': 'Tutti i sistemi di EDSM',
  'Imports system positions from the nightly EDSM dump into the galaxy '
          'database for local searches. The download is about 4 GB. After import,'
          ' EDNA checks daily for systems updated in the last seven days.':
      'Importa le posizioni dal dump notturno di EDSM nella banca dati '
      'galattica per le ricerche locali. Il download è di circa 4 GB. '
      'Dopo l’importazione, EDNA controlla ogni giorno quali sistemi sono'
      ' stati aggiornati negli ultimi sette giorni.',
  'Failed: {error}': 'Non riuscito: {error}',
  'Stop': 'Interrompi',
  'Download': 'Scarica',
  'Update': 'Aggiorna',
  'Delete': 'Elimina',
  'Not brought up to date for more than seven days: the systems EDSM '
          'learned since {date} and more than seven days ago are missing until it'
          ' is downloaded again.':
      'Non aggiornato da più di sette giorni: i sistemi che EDSM ha '
      'conosciuto dal {date} a più di sette giorni fa mancano finché non '
      'viene scaricato di nuovo.',
  'Input': 'Input',
  'Joysticks & HOTAS': 'Joystick e HOTAS',
  'Devices on this computer which E.D.N.A. uses besides the '
          'screen, such as the display of a Logitech X52 Pro.':
      'Dispositivi di questo computer che E.D.N.A. usa oltre allo schermo, '
      'come il display di un Logitech X52 Pro.',
  'Linux only': 'Solo Linux',
  'Sorry: E.D.N.A. can write to the display of the X52 on Linux only.':
      'Spiacenti: E.D.N.A. può scrivere sul display dell’X52 solo su Linux.',
  'Show on the display': 'Mostra sul display',
  'E.D.N.A. controls the text on the display and the lights of the buttons.':
      'E.D.N.A. controlla il testo sul display e l’illuminazione dei pulsanti.',
  'Connected: {name}': 'Connesso: {name}',
  'An X52 is connected, but E.D.N.A. may not write to it. Give the '
          'user at the computer access with a udev rule:':
      'Un X52 è collegato, ma E.D.N.A. non può scriverci. Dai accesso '
      'all’utente del computer con una regola udev:',
  'The display cannot be written: {reason}':
      'Impossibile scrivere sul display: {reason}',
  'No X52 found. Connect it. If it is connected, E.D.N.A. may not '
          'see or use it: give the user at the computer access with a udev '
          'rule:':
      'Nessun X52 trovato. Collegalo. Se è collegato, E.D.N.A. forse non lo '
      'vede o non può usarlo: dai accesso all’utente del computer con una '
      'regola udev:',
  'Then unplug the X52 and plug it in again. The .deb and .rpm '
          'packages of E.D.N.A. bring this rule along; the Flatpak cannot.':
      'Poi scollega l’X52 e ricollegalo. I pacchetti .deb e .rpm di E.D.N.A. '
      'portano questa regola; il Flatpak non può.',
  // Preferences > Telemetry.
  'For those who watch their computers with OpenTelemetry: E.D.N.A. sends '
          'its log and its state to your collector, next to everything else you '
          'watch there. Nothing goes to the developers of E.D.N.A. or to anyone '
          'else. Off until you switch it on.':
      'Per chi sorveglia i propri computer con OpenTelemetry: E.D.N.A. '
      'invia il suo log e il suo stato al tuo collector, accanto a tutto '
      'il resto che sorvegli lì. Nulla va agli sviluppatori di E.D.N.A. o'
      ' a chiunque altro. Disattivato finché non lo attivi.',
  'Send telemetry': 'Invia telemetria',
  'Sent at {time}': 'Inviato alle {time}',
  'Not sent yet': 'Ancora nulla inviato',
  'Sends to an OpenTelemetry endpoint of yours, such as a collector, with '
          'OTLP over HTTP, as JSON.':
      'Invia a un endpoint OpenTelemetry tuo, per esempio un collector, '
      'con OTLP su HTTP, in JSON.',
  'Endpoint': 'Endpoint',
  'The base address: logs go to /v1/logs, metrics to /v1/metrics. Left '
          'empty, OTEL_EXPORTER_OTLP_ENDPOINT or {endpoint}.':
      'L’indirizzo di base: i log vanno a /v1/logs, le metriche a '
      '/v1/metrics. Vuoto: OTEL_EXPORTER_OTLP_ENDPOINT o {endpoint}.',
  'Not an http or https address: {url}':
      'Non è un indirizzo http o https: {url}',
  'Headers': 'Header',
  'Sent with every export, such as the credentials of the endpoint: '
          'key=value pairs separated by commas, as in '
          'OTEL_EXPORTER_OTLP_HEADERS. Left empty, that variable.':
      'Inviati con ogni esportazione, per esempio le credenziali '
      'dell’endpoint: coppie chiave=valore separate da virgole, come in '
      'OTEL_EXPORTER_OTLP_HEADERS. Vuoto: quella variabile.',
  'Signals': 'Segnali',
  'Every entry of the log from the moment telemetry is switched on: what '
          'E.D.N.A. says and its requests to other services, as the debug page '
          'shows them, keys and tokens blanked out.':
      'Ogni voce del log da quando la telemetria è attiva: ciò che dice '
      'E.D.N.A. e le sue richieste ad altri servizi, come le mostra la '
      'pagina di debug, con chiavi e token oscurati.',
  'Metrics': 'Metriche',
  'edna.info, once a minute: the version and installation of E.D.N.A., the '
          'operating system, and the version, build, language and mode of the '
          'running game. Nothing about your commander.':
      'edna.info, una volta al minuto: la versione e l’installazione di '
      'E.D.N.A., il sistema operativo, e la versione, la build, la lingua'
      ' e la modalità del gioco in esecuzione. Nulla sul tuo commander.',
};
