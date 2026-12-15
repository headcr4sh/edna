/// French texts, see `tr`.
const Map<String, String> frSettings = {
  'Logged in as {user}': 'Connecté en tant que {user}',
  'Log out': 'Se déconnecter',
  'Waiting for the login at Frontier': 'En attente de la connexion à Frontier',
  'Open this address in a browser on the machine the E.D.N.A. server runs'
          ' on:\n{url}\nThe login is performed by the server, so this device '
          'never sees your Frontier password. The browser will warn about the '
          'self-signed certificate of the server: accept it to continue.':
      'Ouvrez cette adresse dans un navigateur sur la machine où tourne le '
      'serveur E.D.N.A. :\n{url}\nLa connexion est effectuée par le '
      'serveur, cet appareil ne voit donc jamais votre mot de passe '
      'Frontier. Le navigateur vous avertira du certificat auto-signé du '
      'serveur : acceptez-le pour continuer.',
  'Do it later': 'Plus tard',
  'The login at Frontier did not work': 'La connexion à Frontier a échoué',
  'Try again': 'Réessayer',
  'Not logged in': 'Non connecté',
  'E.D.N.A. needs to know which player it is reading the journal of and '
          'may ask Frontier for information about the galaxy.':
      'E.D.N.A. doit savoir de quel joueur il lit le journal et peut '
      'demander à Frontier des informations sur la galaxie.',
  'Log in with Frontier': 'Se connecter avec Frontier',
  'Screenshot conversion': 'Conversion des captures d’écran',
  'E.D.N.A. names converted screenshots using the capture date, time and '
          'body or system name. It skips files that already exist.':
      'E.D.N.A. nomme les captures converties d’après la date et l’heure '
      'de capture et le nom de l’astre ou du système. Si le fichier de '
      'destination existe déjà, E.D.N.A. ignore la capture.',
  'Screenshots': 'Captures d’écran',
  'Automatically convert new screenshots':
      'Convertir automatiquement les nouvelles captures d’écran',
  'Output format': 'Format de sortie',
  'Shared files may reveal your commander name and location. '
          'Use Copy in the gallery to share only the image.':
      'Le fichier peut révéler votre nom de commandant et votre position. '
      'Utilisez « Copier » dans la galerie pour partager uniquement l’image.',
  'Lossless WebP': 'WebP sans perte',
  'JPEG quality': 'Qualité JPEG',
  'WebP quality': 'Qualité WebP',
  'Archive original BMP files': 'Archiver les fichiers BMP d’origine',
  'Moves each BMP to the “originals” subfolder after successful '
          'conversion.':
      'Déplace chaque fichier BMP dans le sous-dossier « originals » après '
      'une conversion réussie.',
  'Checks your journals and converts only BMP files with a matching '
          'Screenshot event.':
      'Parcourt vos journaux et convertit uniquement les fichiers BMP '
      'associés à un événement Screenshot.',
  'Existing screenshots': 'Captures d’écran existantes',
  'Convert now': 'Convertir maintenant',
  'Could not read the screenshots folder.':
      'Impossible de lire le dossier des captures d’écran.',
  'Could not read the journal folder.':
      'Impossible de lire le dossier du journal.',
  'Looking up screenshots in journals…':
      'Recherche des captures d’écran dans les journaux…',
  '{done} of {total} processed': '{done} sur {total} traités',
  'No matching BMP files found.': 'Aucun fichier BMP correspondant trouvé.',
  '{converted} converted, {skipped} skipped, {failed} failed':
      '{converted} convertis, {skipped} ignorés, {failed} échecs',
  'Dates and times': 'Dates et heures',
  "Local time, or the game's: UTC, in the year of the game (3312 for 2026).":
      'L’heure locale, ou celle du jeu : UTC, dans l’année du jeu (3312 '
      'pour 2026).',
  'Local time': 'Heure locale',
  'Game time': 'Heure du jeu',
  'Reads the journal and presses keys in Elite Dangerous':
      'Lit le journal et appuie sur des touches dans Elite Dangerous',
  'Shows the journal of the server and sends key presses to it':
      'Affiche le journal du serveur et lui envoie des appuis de touches',
  'Preferences': 'Préférences',
  'Reset and restart event source':
      'Réinitialiser et relancer la source d’événements',
  'Appearance': 'Apparence',
  'Language': 'Langue',
  'Choose the app display language': 'Choisir la langue de l’application',
  'Device settings ({language})': 'Paramètres de l’appareil ({language})',
  'Behavior': 'Comportement',
  'Device Name': 'Nom de l’appareil',
  ' (default)': ' (par défaut)',
  'How this device is shown on the devices it is paired with. Leave empty'
          ' to use the name of the device.':
      'Comment cet appareil apparaît sur les appareils avec lesquels il est '
      'appairé. Laissez vide pour utiliser le nom de l’appareil.',
  'Name of this device': 'Nom de cet appareil',
  'Operation Mode': 'Mode de fonctionnement',
  'E.D.N.A Servers': 'Serveurs E.D.N.A',
  'Servers are paired once and then trusted by their certificate. Tap a '
          'server to use it.':
      'Les serveurs sont appairés une fois, puis reconnus par leur '
      'certificat. Touchez un serveur pour l’utiliser.',
  'Paired Devices': 'Appareils appairés',
  'Only paired devices can connect to this server.':
      'Seuls les appareils appairés peuvent se connecter à ce serveur.',
  'Player Journal Location': 'Emplacement du journal du joueur',
  'Not found': 'Introuvable',
  'Frontier Account': 'Compte Frontier',
  'Frontier Login': 'Connexion Frontier',
  'Client Id': 'ID client',
  'Not configured': 'Non configuré',
  'Needed to log in': 'Nécessaire pour se connecter',
  'This build of E.D.N.A. has no Frontier client id of its own. '
          'Register an application at Frontier with the redirect URI '
          'below and enter the client id it was given.':
      'Cette version d’E.D.N.A. n’a pas d’ID client Frontier à elle. '
      'Enregistrez une application chez Frontier avec l’URI de '
      'redirection ci-dessous et saisissez l’ID client obtenu.',
  'Register at Frontier': 'S’enregistrer chez Frontier',
  'A client id is a UUID: 32 hex digits in groups of 8-4-4-4-12.':
      'Un ID client est un UUID : 32 chiffres hexadécimaux en groupes '
      'de 8-4-4-4-12.',
  'No Frontier client id': 'Aucun ID client Frontier',
  'This build of E.D.N.A. has no client id of its own. Enter one '
          'under Frontier Login to log in.':
      'Cette version d’E.D.N.A. n’a pas d’ID client à elle. '
      'Saisissez-en un sous Connexion Frontier pour vous connecter.',
  'Frontier Client Id': 'ID client Frontier',
  'Client Secret': 'Secret client',
  'None, E.D.N.A. logs in without one':
      'Aucun, E.D.N.A. se connecte sans secret',
  'Configured': 'Configuré',
  'Only needed for client ids which require one. It never leaves this machine.':
      'Nécessaire uniquement pour les ID client qui l’exigent. Il ne quitte '
      'jamais cette machine.',
  'Frontier Client Secret': 'Secret client Frontier',
  'Leave empty to log in without a secret':
      'Laissez vide pour vous connecter sans secret',
  'Redirect URI': 'URI de redirection',
  'Not reachable until the server runs':
      'Injoignable tant que le serveur ne fonctionne pas',
  'Where Frontier sends the player back to: HTTPS with the self-signed '
          'certificate of E.D.N.A. Register this address for your client id '
          'there. Change it only if you registered another HTTPS address.':
      'Où Frontier renvoie le joueur : HTTPS avec le certificat auto-signé '
      'd’E.D.N.A. Enregistrez cette adresse là-bas pour votre ID client. Ne '
      'la changez que si vous avez enregistré une autre adresse HTTPS.',
  'Frontier Redirect URI': 'URI de redirection Frontier',
  'Empty to use the address of this server on localhost':
      'Vide pour utiliser l’adresse de ce serveur sur localhost',
  'API Key': 'Clé API',
  'inara.cz hands out an API key on the account page there. E.D.N.A. asks'
          ' and reports with that key - it has nothing to do with the Frontier '
          'login. Without a key nothing is fetched and nothing is sent.':
      'inara.cz délivre une clé API sur la page de votre compte. E.D.N.A. '
      'interroge et transmet avec cette clé - elle n’a rien à voir avec la '
      'connexion Frontier. Sans clé, rien n’est récupéré ni envoyé.',
  'Inara API Key': 'Clé API Inara',
  'The account the key belongs to. Its commander has to be the one of the'
          ' journal, or nothing is sent. Inara is asked while sending is on, or '
          'when tapped here; an answer is kept for eight hours.':
      'Le compte auquel appartient la clé. Son commandant doit être celui du '
      'journal, sinon rien n’est envoyé. Inara est interrogé tant que '
      'l’envoi est activé, ou en touchant ici ; une réponse est conservée'
      ' huit heures.',
  'edsm.net hands out an API key on its settings page. E.D.N.A. uses it '
          'only once EDSM confirmed it belongs to the commander of the journal. '
          'System data of EDSM is shown without a key, too.':
      'edsm.net délivre une clé API sur sa page de paramètres. E.D.N.A. ne '
      'l’utilise qu’une fois qu’EDSM a confirmé qu’elle appartient au '
      'commandant du journal. Les données système d’EDSM s’affichent aussi '
      'sans clé.',
  'EDSM API Key': 'Clé API EDSM',
  'Key from www.edsm.net/en/settings/api':
      'Clé de www.edsm.net/en/settings/api',
  'EDSM Commander': 'Commandant EDSM',
  'Whether the key belongs to the commander of the journal. Tap to ask '
          'EDSM again.':
      'Si la clé appartient au commandant du journal. Touchez pour '
      'redemander à EDSM.',
  'No API key configured.': 'Aucune clé API configurée.',
  'Waiting for the journal to name the commander.':
      'En attente du nom du commandant dans le journal.',
  'Checking the API key…': 'Vérification de la clé API…',
  'The key belongs to CMDR {name}.': 'La clé appartient à CMDR {name}.',
  'The key does not belong to CMDR {name}. Nothing is shared with {service}.':
      'La clé n’appartient pas à CMDR {name}. Rien n’est partagé avec '
      '{service}.',
  'The key belongs to CMDR {account}, the journal to CMDR {name}. Nothing'
          ' is shared with {service}.':
      'La clé appartient à CMDR {account}, le journal à CMDR {name}. Rien '
      'n’est partagé avec {service}.',
  'No commander name is set in your {service} account, so E.D.N.A. cannot'
          ' tell whether the key is yours. Set the name of your commander in the '
          'settings of your account at {service}. Until then nothing is shared '
          'with {service}.':
      'Aucun nom de commandant n’est défini dans votre compte {service}, '
      'E.D.N.A. ne peut donc pas savoir si la clé est la vôtre. Indiquez le '
      'nom de votre commandant dans les paramètres de votre compte '
      '{service}. D’ici là, rien n’est partagé avec {service}.',
  '{service} cannot be reached to check the key. Nothing is shared until '
          'it can.':
      '{service} est injoignable pour vérifier la clé. Rien n’est partagé '
      'tant que ce n’est pas possible.',
  'Key from your account page at inara.cz':
      'Clé de la page de votre compte sur inara.cz',
  'Send Data to Inara': 'Envoyer des données à Inara',
  'Hands the jumps, dockings, ranks and statistics of the journal over to'
          ' inara.cz, in batches of at most one request per minute. Off until you'
          ' say otherwise.':
      'Transmet à inara.cz les sauts, amarrages, rangs et statistiques du '
      'journal, par lots d’au plus une requête par minute. Désactivé tant '
      'que vous n’en décidez pas autrement.',
  'Inara Profile': 'Profil Inara',
  'Not asked yet': 'Pas encore demandé',
  'Expert': 'Expert',
  'HUD Effects': 'Effets du HUD',
  'Adds glow to the HUD and animates the backdrop and page transitions.':
      'Fait briller le HUD et anime l’arrière-plan et les transitions '
      'entre les pages.',
  'Player Journal is Online': 'Le journal du joueur est en ligne',
  'Player Journal is Offline': 'Le journal du joueur est hors ligne',
  'Save': 'Enregistrer',
  'Override Journal Directory': 'Remplacer le dossier du journal',
  'Leave empty for defaults': 'Laissez vide pour les valeurs par défaut',
  'Provided by {author} - thank you!': 'Fourni par {author} - merci !',
  'Account': 'Compte',
  'Account & Companion API': 'Compte et Companion API',
  'Devices': 'Appareils',
  'E.D.N.A. runs next to the game and shows it on your other devices: '
          'phones, tablets, browsers. Devices are paired once and then trust each'
          ' other by their certificates - nothing unknown gets in.':
      'E.D.N.A. tourne à côté du jeu et l’affiche sur vos autres appareils : '
      'téléphones, tablettes, navigateurs. Les appareils sont appairés une '
      'fois, puis se font confiance grâce à leurs certificats - rien '
      'd’inconnu n’entre.',
  'Frontier': 'Frontier',
  'General': 'Général',
  'How E.D.N.A. looks, which language it speaks, what it does on this '
          'device and where it finds the journal of the game.':
      'L’apparence d’E.D.N.A., la langue qu’il parle, ce qu’il fait sur cet '
      'appareil et où il trouve le journal du jeu.',
  'Inara is the companion website of many commanders: profiles, '
          'squadrons, engineers and markets. With your API key E.D.N.A. shows '
          'your profile and can keep your log there up to date.':
      'Inara est le site compagnon de nombreux commandants : profils, '
      'escadrons, ingénieurs et marchés. Avec votre clé API, E.D.N.A. '
      'affiche votre profil et peut y tenir votre journal à jour.',
  'Language, Mode & Display': 'Langue, mode et affichage',
  'Pairing & Trust': 'Appairage et confiance',
  'Profile & Commander Log': 'Profil et journal du commandant',
  'Share With the Community': 'Partager avec la communauté',
  'Sharing': 'Partage',
  'Star Map & Travel Log': 'Carte stellaire et journal de voyage',
  'The Elite Dangerous Data Network passes what commanders find on to the'
          ' tools of the community. Sharing is anonymous and keeps markets, '
          'systems and routes up to date for everyone.':
      'L’Elite Dangerous Data Network transmet ce que les commandants '
      'trouvent aux outils de la communauté. Le partage est anonyme et '
      'tient à jour marchés, systèmes et itinéraires pour tous.',
  'The Elite Dangerous Star Map knows the systems commanders have '
          'visited. E.D.N.A. shows its data without a key; with yours it can keep'
          ' your travel log there.':
      'L’Elite Dangerous Star Map connaît les systèmes visités par les '
      'commandants. E.D.N.A. affiche ses données sans clé ; avec la vôtre, '
      'il peut y tenir votre journal de voyage.',
  'The login at Frontier tells E.D.N.A. who you are and lets it ask the '
          'Companion API for your fleet, your carrier and the market you are '
          'docked at. You log in on the website of Frontier; E.D.N.A. never sees '
          'your password.':
      'La connexion à Frontier indique à E.D.N.A. qui vous êtes et lui '
      'permet de demander à la Companion API votre flotte, votre '
      'porte-vaisseaux et le marché où vous êtes amarré. Vous vous '
      'connectez sur le site de Frontier ; E.D.N.A. ne voit jamais votre mot '
      'de passe.',
  'This Device': 'Cet appareil',
  'Volunteers who come to your aid: the Fuel Rats bring fuel when your '
          'tank runs dry, the Hull Seals repair hulls. Set up your accounts here '
          'to call them quickly.':
      'Des bénévoles qui viennent à votre aide : les Fuel Rats apportent du '
      'carburant quand votre réservoir est vide, les Hull Seals réparent les '
      'coques. Configurez vos comptes ici pour les appeler rapidement.',
  'AI': 'IA',
  'Model Context Protocol': 'Model Context Protocol',
  'Lets an AI assistant on this computer, such as Claude, read what '
          'E.D.N.A. knows about your game through the Model Context Protocol '
          '(MCP). It can only read: it presses no keys and changes nothing. Off '
          'until you switch it on.':
      'Permet à un assistant IA sur cet ordinateur, comme Claude, de lire ce '
      'qu’E.D.N.A. sait de votre partie via le Model Context Protocol (MCP). '
      'Il peut seulement lire : il n’appuie sur aucune touche et ne modifie '
      'rien. Désactivé tant que vous ne l’activez pas.',
  'MCP Server': 'Serveur MCP',
  'Allow AI assistants': 'Autoriser les assistants IA',
  'Could not start: {error}': 'Démarrage impossible : {error}',
  'Only programs on this computer can connect, and only with the token '
          'below. Web pages cannot. What the assistant reads goes to the AI '
          'service it uses.':
      'Seuls les programmes de cet ordinateur peuvent se connecter, et '
      'uniquement avec le jeton ci-dessous. Les pages web ne le peuvent '
      'pas. Ce que l’assistant lit part vers le service d’IA qu’il utilise.',
  'Token': 'Jeton',
  'The assistant sends it as a bearer token in the Authorization header. '
          'A new token shuts out every assistant which has the old one.':
      'L’assistant l’envoie comme jeton bearer dans l’en-tête '
      'Authorization. Un nouveau jeton exclut tout assistant qui possède '
      'l’ancien.',
  'New token': 'Nouveau jeton',
  'Claude Code': 'Claude Code',
  'Copies the command which adds E.D.N.A. to Claude Code, token included.'
          ' Other assistants take the same address and header.':
      'Copie la commande qui ajoute E.D.N.A. à Claude Code, jeton compris. '
      'Les autres assistants utilisent la même adresse et le même en-tête.',
  'Colours': 'Couleurs',
  'The colours of the HUD as set in the game, or one of your own. Your '
          'other devices show the same.':
      'Les couleurs du HUD telles que réglées dans le jeu, ou les vôtres. '
      'Vos autres appareils affichent les mêmes.',
  'Chosen on the E.D.N.A. server this device is paired with.':
      'Choisies sur le serveur E.D.N.A. avec lequel cet appareil est '
      'appairé.',
  'As in the game': 'Comme dans le jeu',
  'Elite orange': 'Orange Elite',
  'Green': 'Vert',
  'Cyan': 'Cyan',
  'Magenta': 'Magenta',
  'Purple': 'Violet',
  'Brown': 'Marron',
  'Blue': 'Bleu',
  'White': 'Blanc',
  'Paused: game {version} is newer than this version of E.D.N.A. knows':
      'En pause : le jeu {version} est plus récent que ce que connaît cette '
      'version d’E.D.N.A.',
  'No credential store of the system can be reached (on Linux: a keyring '
          'such as GNOME Keyring, KWallet or KeePassXC). Logins, API keys and '
          'tokens are kept until E.D.N.A. closes, never in plain text.':
      'Aucun magasin d’identifiants du système n’est joignable (sous Linux : '
      'un trousseau comme GNOME Keyring, KWallet ou KeePassXC). Connexions, '
      'clés API et jetons sont conservés jusqu’à la fermeture d’E.D.N.A., '
      'jamais en clair.',
  'Star catalogue': 'Catalogue d’étoiles',
  'Downloading…': 'Téléchargement…',
  'Importing…': 'Importation…',
  'Updating…': 'Mise à jour…',
  '{systems} systems, as of {date}': '{systems} systèmes, au {date}',
  'Not downloaded': 'Non téléchargé',
  'All systems of EDSM': 'Tous les systèmes d’EDSM',
  'Imports system positions from the nightly EDSM dump into the galaxy '
          'database for local searches. The download is about 4 GB. After import,'
          ' EDNA checks daily for systems updated in the last seven days.':
      'Importe les positions du fichier nocturne EDSM dans la base de '
      'données galactique pour les recherches locales. Le téléchargement '
      'fait environ 4 Go. Après l’importation, EDNA vérifie chaque jour '
      'quels systèmes ont été mis à jour au cours des sept derniers '
      'jours.',
  'Failed: {error}': 'Échec : {error}',
  'Stop': 'Arrêter',
  'Download': 'Télécharger',
  'Update': 'Mettre à jour',
  'Delete': 'Supprimer',
  'Not brought up to date for more than seven days: the systems EDSM '
          'learned since {date} and more than seven days ago are missing until it'
          ' is downloaded again.':
      'Pas mis à jour depuis plus de sept jours : les systèmes qu’EDSM a '
      'appris depuis le {date} et il y a plus de sept jours manquent '
      'jusqu’à un nouveau téléchargement.',
  'Input': 'Entrées',
  'Joysticks & HOTAS': 'Joysticks & HOTAS',
  'Devices on this computer which E.D.N.A. uses besides the '
          'screen, such as the display of a Logitech X52 Pro.':
      'Les appareils de cet ordinateur qu’E.D.N.A. utilise en plus de '
      'l’écran, comme l’écran d’un Logitech X52 Pro.',
  'Linux only': 'Linux uniquement',
  'Sorry: E.D.N.A. can write to the display of the X52 on Linux only.':
      'Désolé : E.D.N.A. ne peut écrire sur l’écran du X52 que sous Linux.',
  'Show on the display': 'Afficher sur l’écran',
  'E.D.N.A. controls the text on the display and the lights of the buttons.':
      'E.D.N.A. contrôle le texte de l’écran et l’éclairage des boutons.',
  'Connected: {name}': 'Connecté : {name}',
  'An X52 is connected, but E.D.N.A. may not write to it. Give the '
          'user at the computer access with a udev rule:':
      'Un X52 est branché, mais E.D.N.A. n’a pas le droit d’y écrire. '
      'Donnez l’accès à l’utilisateur de l’ordinateur avec une règle udev :',
  'The display cannot be written: {reason}':
      'Impossible d’écrire sur l’écran : {reason}',
  'No X52 found. Connect it. If it is connected, E.D.N.A. may not '
          'see or use it: give the user at the computer access with a udev '
          'rule:':
      'Aucun X52 trouvé. Branchez-le. S’il est branché, E.D.N.A. ne peut '
      'peut-être pas le voir ou l’utiliser : donnez l’accès à l’utilisateur '
      'de l’ordinateur avec une règle udev :',
  'Then unplug the X52 and plug it in again. The .deb and .rpm '
          'packages of E.D.N.A. bring this rule along; the Flatpak cannot.':
      'Débranchez ensuite le X52 et rebranchez-le. Les paquets .deb et '
      '.rpm d’E.D.N.A. apportent cette règle ; le Flatpak ne le peut pas.',
  // Preferences > Telemetry.
  'For those who watch their computers with OpenTelemetry: E.D.N.A. sends '
          'its log and its state to your collector, next to everything else you '
          'watch there. Nothing goes to the developers of E.D.N.A. or to anyone '
          'else. Off until you switch it on.':
      'Pour celles et ceux qui surveillent leurs ordinateurs avec '
      'OpenTelemetry : E.D.N.A. envoie son journal et son état à votre '
      'collecteur, à côté de tout ce que vous y surveillez déjà. Rien ne '
      'part vers les développeurs d’E.D.N.A. ni vers qui que ce soit '
      'd’autre. Désactivé tant que vous ne l’activez pas.',
  'Send telemetry': 'Envoyer la télémétrie',
  'Sent at {time}': 'Envoyé à {time}',
  'Not sent yet': 'Rien envoyé pour l’instant',
  'Sends to an OpenTelemetry endpoint of yours, such as a collector, with '
          'OTLP over HTTP, as JSON.':
      'Envoie à un point de terminaison OpenTelemetry à vous, par exemple'
      ' un collecteur, en OTLP sur HTTP, au format JSON.',
  'Endpoint': 'Point de terminaison',
  'The base address: logs go to /v1/logs, metrics to /v1/metrics. Left '
          'empty, OTEL_EXPORTER_OTLP_ENDPOINT or {endpoint}.':
      'L’adresse de base : les journaux vont à /v1/logs, les métriques à '
      '/v1/metrics. Vide : OTEL_EXPORTER_OTLP_ENDPOINT ou {endpoint}.',
  'Not an http or https address: {url}':
      'Pas une adresse http ou https : {url}',
  'Headers': 'En-têtes',
  'Sent with every export, such as the credentials of the endpoint: '
          'key=value pairs separated by commas, as in '
          'OTEL_EXPORTER_OTLP_HEADERS. Left empty, that variable.':
      'Envoyés avec chaque export, par exemple les identifiants du point '
      'de terminaison : des paires clé=valeur séparées par des virgules, '
      'comme dans OTEL_EXPORTER_OTLP_HEADERS. Vide : cette variable.',
  'Signals': 'Signaux',
  'Every entry of the log from the moment telemetry is switched on: what '
          'E.D.N.A. says and its requests to other services, as the debug page '
          'shows them, keys and tokens blanked out.':
      'Chaque entrée du journal dès que la télémétrie est activée : ce '
      'que dit E.D.N.A. et ses requêtes aux autres services, comme la '
      'page de débogage les montre, clés et jetons masqués.',
  'Metrics': 'Métriques',
  'edna.info, once a minute: the version and installation of E.D.N.A., the '
          'operating system, and the version, build, language and mode of the '
          'running game. Nothing about your commander.':
      'edna.info, une fois par minute : la version et l’installation '
      'd’E.D.N.A., le système d’exploitation, ainsi que la version, le '
      'build, la langue et le mode du jeu en cours. Rien sur votre '
      'commandant.',
};
