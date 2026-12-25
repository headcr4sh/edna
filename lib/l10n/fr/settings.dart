/// French texts, see `tr`.
const Map<String, String> frSettings = {
  'Orrery anti-aliasing': 'Anticrénelage du planétaire',
  'Automatic': 'Automatique',
  "Visited Systems": "Systèmes visités",
  "Import visited systems": "Importer les systèmes visités",
  "Never imported": "Jamais importé",
  "{count} systems on {date}": "{count} systèmes le {date}",
  "Asks Frontier for the systems the game lists as visited, also those of before the journals on this computer, and adds them to the galaxy map. Frontier may take a few minutes to prepare the list; E.D.N.A. asks again until it is there. Once a day at most.":
      "Demande à Frontier les systèmes que le jeu indique comme visités, y compris ceux d'avant les journaux de cet ordinateur, et les ajoute à la carte de la galaxie. Frontier peut mettre quelques minutes à préparer la liste ; E.D.N.A. redemande jusqu'à ce qu'elle soit prête. Une fois par jour au plus.",
  "{count} of them were not in the journals.":
      "{count} d'entre eux n'étaient pas dans les journaux.",
  "Asked on {date}, last checked on {checked}.":
      "Demandé le {date}, dernière vérification le {checked}.",
  "Again from {date}.": "De nouveau à partir du {date}.",
  "Frontier sent a list E.D.N.A. cannot read":
      "Frontier a envoyé une liste que E.D.N.A. ne sait pas lire",
  "Log in at Frontier first": "Connectez-vous d'abord chez Frontier",
  "The Frontier account has no Elite Dangerous":
      "Le compte Frontier n'a pas Elite Dangerous",
  "Frontier did not hand the list out within an hour":
      "Frontier n'a pas fourni la liste en une heure",
  'Logged in as {user}': 'Connecté en tant que {user}',
  'Log out': 'Se déconnecter',
  'Waiting for the login at Frontier': 'En attente de la connexion à Frontier',
  'Address copied': 'Adresse copiée',
  'No browser could be opened. Copy this address into a browser '
          'on this machine:':
      'Aucun navigateur n’a pu être ouvert. Copiez cette adresse dans un navigateur sur cette machine :',
  'Log in on the page of Frontier in your browser. If it did '
          'not open, copy this address into a browser on this machine:':
      'Connectez-vous sur la page de Frontier dans votre navigateur. S’il ne s’est pas ouvert, copiez cette adresse dans un navigateur sur cette machine :',
  'E.D.N.A. never sees your Frontier password. The browser will '
          'warn about the self-signed certificate of E.D.N.A.: accept '
          'it to continue.':
      'E.D.N.A. ne voit jamais votre mot de passe Frontier. Le navigateur avertira au sujet du certificat auto-signé d’E.D.N.A. : acceptez-le pour continuer.',
  'Copy address': 'Copier l’adresse',
  'Open in browser': 'Ouvrir dans le navigateur',
  'Do it later': 'Plus tard',
  'The login at Frontier did not work': 'La connexion à Frontier a échoué',
  'Try again': 'Réessayer',
  'Not logged in': 'Non connecté',
  'E.D.N.A. needs to know which player it is reading the journal of and '
          'may ask Frontier for information about the galaxy.':
      'E.D.N.A. doit savoir de quel joueur il lit le journal et peut '
      'demander à Frontier des informations sur la galaxie.',
  'Log in with Frontier': 'Se connecter avec Frontier',
  'Overlay': 'Superposition',
  'In-game HUD': 'HUD en jeu',
  'Shows a HUD over the Elite Dangerous window.':
      'Affiche un HUD sur la fenêtre d’Elite Dangerous.',
  'Enable overlay': 'Activer la superposition',
  'Horizontal visor curvature': 'Courbure horizontale de la visière',
  'Vertical visor curvature': 'Courbure verticale de la visière',
  'Background opacity': 'Opacité du fond',
  'Test panel': 'Panneau de test',
  'Lorem ipsum dolor sit amet, consectetur adipiscing elit.':
      'Lorem ipsum dolor sit amet, consectetur adipiscing elit.',
  'Estimated time left is {time}, assuming 10 minutes from docking clearance.':
      'Il reste environ {time}, sur la base de dix minutes après l’autorisation d’appontage.',
  'Set Elite Dangerous to Borderless mode to use the overlay. Exclusive '
          'fullscreen hides the HUD.':
      'Activez le mode sans bordure dans Elite Dangerous pour utiliser la '
      'superposition. Le plein écran exclusif masque le HUD.',
  'GUI Focus: {focus}': 'Focus de l’interface : {focus}',
  'Main Menu': 'Menu principal',
  'Cockpit': 'Cockpit',
  'Internal panel': 'Panneau interne',
  'Navigation panel': 'Panneau de navigation',
  'Navigation': 'Navigation',
  'Cobra Test': 'Test du Cobra',
  'Comms panel': 'Panneau de communications',
  'Role panel': 'Panneau de rôle',
  'Station services': 'Services de la station',
  'Carrier Management': 'Gestion du porte-vaisseaux',
  'Detailed Surface Scanner': 'Scanner de surface détaillé',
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
  'After successful conversion, E.D.N.A. moves the BMP to '
          '“originals” or deletes it if this option is off.':
      'Après une conversion réussie, E.D.N.A. déplace le fichier BMP dans '
      'le dossier « originals » ou le supprime si cette option est désactivée.',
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
  'Last read in full on {date}.': 'Dernière lecture complète le {date}.',
  'Read all journals again': 'Relire tous les journaux',
  'Reads every journal again from the first one, for what E.D.N.A. has learned to find in them since. What it has kept stays.':
      'Relit chaque journal depuis le premier, pour ce qu’E.D.N.A. a appris à y trouver depuis. Ce qu’il a déjà gardé reste.',
  'Not found': 'Introuvable',
  'Frontier Account': 'Compte Frontier',
  'Frontier Login': 'Connexion Frontier',
  'Client Id': 'ID client',
  'Not configured': 'Non configuré',
  'Needed to log in': 'Nécessaire pour se connecter',
  'This build of E.D.N.A. has no Frontier client id of its own. '
          'Register an application at Frontier with the redirect URIs '
          '{https} and {app}, and enter the client id it was given.':
      'Cette version d’E.D.N.A. n’a pas d’ID client Frontier à elle. Enregistrez une application chez Frontier avec les URI de redirection {https} et {app}, puis saisissez l’ID client obtenu.',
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
  'Inara Application': "Application Inara",
  'Application Key': "Clé d’application",
  'This build of E.D.N.A. has no generic Inara key of its own. '
          'Inara hands one out to applications for read-only '
          'questions; it is never used to send anything.':
      "Cette version d’E.D.N.A. n’a pas de clé Inara générique à elle. Inara en remet une aux applications pour les requêtes en lecture seule ; elle ne sert jamais à envoyer quoi que ce soit.",
  'Inara Application Key': "Clé d’application Inara",
  'Generic key Inara gave the application':
      "Clé générique donnée par Inara à l’application",
  'Configured': 'Configuré',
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
  'Hands what the journal tells about your commander over to inara.cz, as far as you choose below, in batches of at most one request per minute. Off until you say otherwise.':
      'Transmet à inara.cz ce que le journal dit de votre commandant, dans la mesure choisie ci-dessous, par lots d’au plus une requête par minute. Désactivé tant que vous n’en décidez pas autrement.',
  'Send all': 'Tout envoyer',
  'Jumps and dockings': 'Sauts et amarrages',
  'Landings': 'Atterrissages',
  'Pilot ranks': 'Rangs de pilote',
  'Statistics': 'Statistiques',
  'Reputation': 'Réputation',
  'Ships and fleet': 'Vaisseaux et flotte',
  'Ship loadouts': 'Équipement des vaisseaux',
  'Suit loadouts': 'Équipements de combinaison',
  'Permits': 'Permis',
  'At the start of a session': 'Au début d’une session',
  'Names the commanders you fought':
      'Nomme les commandants que vous avez combattus',
  'Inara sends them a friend request': 'Inara leur envoie une demande d’ami',
  'Look up commander profiles with your Inara API key.':
      'Consultez les profils des commandants avec votre clé API Inara.',
  'Inara Profile': 'Profil Inara',
  'Not asked yet': 'Pas encore demandé',
  'Expert': 'Expert',
  'HUD Effects': 'Effets du HUD',
  'Adds glow to the HUD and animates the backdrop and page transitions.':
      'Fait briller le HUD et anime l’arrière-plan et les transitions '
      'entre les pages.',
  'Scan lines and running light': 'Lignes de balayage et lumière mobile',
  'Scan lines over the backdrop, light running along the rules and the planets of the logo moving. Only with HUD Effects on.':
      'Lignes de balayage sur l’arrière-plan, lumière qui parcourt les filets et planètes du logo en mouvement. Seulement avec les effets du HUD.',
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
  'The Spansh file has changed or cannot be resumed. Start a new download.':
      'Le fichier Spansh a changé ou la reprise est impossible. Relancez le téléchargement.',
  'Ask Spansh about colonies': 'Demander les colonies à Spansh',
  'Offers the Colonies layer of the Galaxy Map and colonies in '
          '"Find nearest…". E.D.N.A. sends Spansh a position and nothing '
          'about you, for the 100 colonies nearest to you and to where '
          'the map rests, at most every 10 seconds; answers are kept for '
          'a day. Off until you switch it on.':
      'Propose le calque Colonies de la carte de la galaxie et les colonies dans « Trouver le plus proche… ». E.D.N.A. envoie à Spansh une position et rien sur vous, pour les 100 colonies les plus proches de vous et de l\'endroit où la carte s\'arrête, au plus toutes les 10 secondes ; les réponses sont gardées un jour. Désactivé tant que vous ne l\'activez pas.',
  'Spansh provides system positions and main star types for the '
          'Galaxy Map. The local catalogue lets you search offline.':
      'Spansh fournit les positions des systèmes et les types des étoiles '
      'principales pour la Carte de la galaxie. Le catalogue local permet '
      'de faire des recherches hors ligne.',
  'Importing…': 'Importation…',
  'Updating…': 'Mise à jour…',
  '{processed} processed · {added} added':
      '{processed} traités · {added} ajoutés',
  '{n} systems/s': '{n} systèmes/s',
  '{minutes} min': '{minutes} min',
  '{seconds} s': '{seconds} s',
  'Estimated time left at the current import rate':
      'Temps restant estimé au rythme d’importation actuel',
  'Finalizing catalogue…': 'Finalisation du catalogue…',
  'Pause': 'Pause',
  'Resume': 'Reprendre',
  '{systems} systems, as of {date}': '{systems} systèmes, au {date}',
  'Not downloaded': 'Non téléchargé',
  'E.D.N.A. imports the full catalogue as it downloads (about 6.6 '
          'GB), then checks daily for smaller updates.':
      'E.D.N.A. importe le catalogue complet pendant le téléchargement '
      '(environ 6,6 Go), puis vérifie chaque jour si des mises à jour '
      'plus légères sont disponibles.',
  'Spansh updates cover up to six months. Download the full catalogue '
          'again to catch up.':
      'Les mises à jour de Spansh couvrent jusqu’à six mois. Téléchargez '
      'à nouveau le catalogue complet pour récupérer les données '
      'manquantes.',
  'Failed: {error}': 'Échec : {error}',
  'Stop': 'Arrêter',
  'Download': 'Télécharger',
  'Update': 'Mettre à jour',
  'Delete': 'Supprimer',
  'Linux only': 'Linux uniquement',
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
  // The lights of the X52.
  'Lights, display and ministick': 'Éclairage, écran et mini-stick',
  'Set up on the drawing': 'Réglages sur le dessin',
  'Combat mode': 'Mode combat',
  'Analysis mode': 'Mode analyse',
  'Leave the FSS': 'Quitter le scanner de système',
  'Mode selector': 'Sélecteur de mode',
  'FSS scanner': 'Scanner FSS',
  'Set when the selector rests on this mode, and again on boarding the ship or SRV and on entering supercruise, where the FSS opens. E.D.N.A. presses the toggles of the game only if needed, and leaves what you set with them in between.':
      'Activé quand le sélecteur s’arrête sur ce mode, puis à nouveau en montant à bord du vaisseau ou du VRS et en entrant en supercroisière, où le scanner de système s’ouvre. E.D.N.A. n’appuie sur les bascules du jeu que si nécessaire et laisse ce que vous réglez avec elles entre-temps.',
  'E.D.N.A. drives the display, the lights and the mode selector of the X52 while you play.':
      'E.D.N.A. pilote l’écran, l’éclairage et le sélecteur de mode du X52 pendant que vous jouez.',
  'Each mode of the stick has its own page. Point at a callout to find its control on the drawing.':
      'Chaque mode du stick a sa propre page. Pointez une étiquette pour trouver sa commande sur le dessin.',
  'Info': 'Infos',
  'The X52 with E.D.N.A.': 'Le X52 avec E.D.N.A.',
  'The display shows the first of these that applies:':
      'L’écran affiche le premier de ces éléments qui s’applique :',
  'Jump in 5s during the FSD countdown, then Jumping: ETA 13s with the estimated flight time remaining. The destination is shown below.':
      'Jump in 5s s’affiche pendant le compte à rebours du FSD, puis Jumping: ETA 13s indique le temps de vol restant estimé. La destination est affichée en dessous.',
  '> DOCKING or > AUTODOCK with the estimated landing time remaining in MM:SS. During manual docking, !LANDING GEAR! alternates with the countdown while the gear is up.':
      '> DOCKING ou > AUTODOCK avec le temps restant estimé pour atterrir au format MM:SS. En amarrage manuel, !LANDING GEAR! alterne avec le compte à rebours tant que le train est rentré.',
  'The pad number is always shown. Where the entrance layout is known, [R←→G] means red lights on the left and green on the right when flying in. The next line shows the pad’s clock position and depth, such as 6 o\'clock near, using the EDDI pad table.':
      'Le numéro de la plateforme est toujours affiché. Lorsque la disposition de l’entrée est connue, [R←→G] indique les feux rouges à gauche et verts à droite en entrant. La ligne suivante indique la position horaire et la profondeur de la plateforme selon la table d’EDDI.',
  'The greeting when the stick is connected, and the ships when you switch them.':
      'Le message d’accueil à la connexion du stick, et les vaisseaux quand vous en changez.',
  'The station, while docked.': 'La station, pendant que vous êtes amarré.',
  'The star system, otherwise.': 'Sinon, le système stellaire.',
  'Clock and backlight': 'Horloge et rétroéclairage',
  'The clock and the date show the time as E.D.N.A. shows it, the game\'s or this device\'s, the same in every mode. The brightness of the display and how long it stays lit after a change are set per mode.':
      'L’horloge et la date affichent l’heure telle qu’E.D.N.A. l’affiche, celle du jeu ou celle de cet appareil, la même dans chaque mode. La luminosité de l’écran et la durée pendant laquelle il reste allumé après un changement se règlent par mode.',
  'Each mode has its own colours for the buttons. They flash red while the game reports danger, an interdiction, overheating, or low oxygen or health on foot.':
      'Chaque mode a ses propres couleurs pour les boutons. Ils clignotent en rouge tant que le jeu signale un danger, une interdiction, une surchauffe, ou à pied un manque d’oxygène ou de santé.',
  'Each mode of the stick has its own page; the page of the mode selected on the stick opens first. Point at a callout to find its control on the drawing.':
      'Chaque mode du stick a sa propre page ; celle du mode sélectionné sur le stick s’ouvre en premier. Pointez une étiquette pour trouver sa commande sur le dessin.',
  'In each mode the selector can set combat mode, analysis mode or the FSS. E.D.N.A. presses the toggles of the game only when the cockpit differs, and only in the ship or SRV, with no panel or map open and not in a jump.':
      'Dans chaque mode, le sélecteur peut activer le mode combat, le mode analyse ou le FSS. E.D.N.A. n’appuie sur les bascules du jeu que si le cockpit diffère, et seulement dans le vaisseau ou le VRS, sans panneau ni carte ouverts et hors saut.',
  'Modes 1 and 3 are set at once. The wheel passes mode 2 between them, so mode 2 is set only once it rests there.':
      'Les modes 1 et 3 sont activés aussitôt. La molette passe par le mode 2 entre les deux, le mode 2 n’est donc activé que lorsqu’elle s’y arrête.',
  'It is set again when you board the ship or SRV, enter or leave supercruise, jump, dock or undock. In between, what you set with the keys of the game stands.':
      'Il est réactivé quand vous montez à bord du vaisseau ou du VRS, entrez en supercroisière ou en sortez, sautez, vous amarrez ou décollez. Entre-temps, ce que vous réglez avec les touches du jeu est conservé.',
  'The FSS opens only in supercruise: elsewhere its mode is analysis mode, and the FSS opens on entering supercruise. The SRV has no FSS.':
      'Le FSS ne s’ouvre qu’en supercroisière : ailleurs, son mode est le mode analyse, et le FSS s’ouvre à l’entrée en supercroisière. Le VRS n’a pas de FSS.',
  'Ministick and pinkie switch': 'Mini-stick et bouton auriculaire',
  'Per mode, the ministick can move the pointer, and the pinkie switch can hold Shift, for bindings with Shift in the game, and light SHIFT on the display.':
      'Par mode, le mini-stick peut déplacer le pointeur, et le bouton auriculaire peut maintenir Maj, pour les affectations avec Maj dans le jeu, et allumer SHIFT sur l’écran.',
  'How the stick is driven: libx52 by Nirenjan Krishnan. Where the landing pads are: EDDI. How long docking is granted: the Elite Dangerous Wiki.':
      'Comment le stick est piloté : libx52 de Nirenjan Krishnan. Où se trouvent les plateformes : EDDI. Combien de temps l’amarrage est autorisé : l’Elite Dangerous Wiki.',
  'Left wheel: activity':
      'Molette gauche : activité',
  'Right wheel: overlay':
      'Molette droite : superposition',
  'Wheels below the display':
      'Molettes sous l’écran',
  'Holds Shift for bindings with Shift in the game, and lights SHIFT on the display.':
      'Maintient Maj pour les affectations avec Maj dans le jeu et allume SHIFT sur l’écran.',
  'Turn the wheel to switch the activity: down for the next, up for the one before. The display names the new one.':
      'Tourner la molette change d’activité : vers le bas la suivante, vers le haut la précédente. L’écran indique la nouvelle.',
  'Turn the wheel to change the opacity of the background of the overlay, from 30 to 100 %; click it to switch the debug view of the overlay on or off.':
      'Tourner la molette change l’opacité du fond de la superposition, de 30 à 100 % ; un clic active ou désactive son affichage de débogage.',
  'Per mode, the two wheels of the X52 Pro can control E.D.N.A.:':
      'Par mode, les deux molettes du X52 Pro peuvent commander E.D.N.A. :',
  'Left wheel: turning it down switches to the next activity, up to the one before. Quick notches are counted and the activity changes once, half a second after the last; the display names it for 3 seconds. Its click stays with the stick, which switches between its clock and stopwatch.':
      'Molette gauche : la tourner vers le bas passe à l’activité suivante, vers le haut à la précédente. Les crans rapides sont comptés et l’activité change une seule fois, une demi-seconde après le dernier ; l’écran l’indique pendant 3 secondes. Son clic reste au stick, qui passe ainsi de l’horloge au chronomètre et inversement.',
  'Right wheel: turning it up makes the background of the overlay more opaque, down less, from 30 to 100 %; the display shows the new value for 2 seconds. A click switches the debug view of the overlay on or off.':
      'Molette droite : la tourner vers le haut rend le fond de la superposition plus opaque, vers le bas moins, de 30 à 100 % ; l’écran affiche la nouvelle valeur pendant 2 secondes. Un clic active ou désactive l’affichage de débogage de la superposition.',
  'Pinkie switch as Shift': 'Bouton auriculaire comme Maj',
  'Mode {n}': 'Mode {n}',
  'selected on the stick': 'sélectionné sur le stick',
  'Backlight always on': 'Éclairage permanent',
  'Backlight off after {seconds} s': 'Extinction après {seconds} s',
  'Ministick as mouse': 'Mini-stick comme souris',
  'Display': 'Écran',
  'No access': 'Pas d\'accès',
  'Ministick not found': 'Mini-stick introuvable',
  'Fire button': 'Bouton de tir',
  'Button A': 'Bouton A',
  'Button B': 'Bouton B',
  'Button D': 'Bouton D',
  'Button E': 'Bouton E',
  'POV hat 2': 'Chapeau chinois 2',
  'Toggles T1 and T2': 'Interrupteurs T1 et T2',
  'Toggles T3 and T4': 'Interrupteurs T3 et T4',
  'Toggles T5 and T6': 'Interrupteurs T5 et T6',
  'Clutch button (i)': 'Bouton d\'embrayage (i)',
  'Amber': 'Ambre',
  'Red': 'Rouge',
  'Lights of the throttle scale': 'Éclairage de la graduation des gaz',
  'Drawing of the X52 Pro': 'Dessin du X52 Pro',
  'Sorry: E.D.N.A. can control the X52 on Linux only.':
      'Désolé : E.D.N.A. ne peut piloter le X52 que sous Linux.',
  'Connect to Elite Dangerous': 'Connecter à Elite Dangerous',
  'Hardware': 'Matériel',
  'HOTAS & Lighting': 'HOTAS & éclairage',
  'Connect a Logitech X52 Pro or a be quiet! Dark Mount, or set up lighting for Razer devices and QMK keyboards.':
      'Connectez un Logitech X52 Pro ou un be quiet! Dark Mount, ou configurez l’éclairage des appareils Razer et des claviers QMK.',
  'Light Razer devices': 'Éclairer les périphériques Razer',
  'E.D.N.A. lights your Razer devices in the colour of the HUD, flashes them red in danger, as the X52, and lets them breathe in the colours of hyperspace during a jump. Devices without breathing stay in the first of these colours. Their own lighting cannot be read: when this is turned off, they keep the colour of the HUD.':
      'E.D.N.A. éclaire vos périphériques Razer dans la couleur du HUD, les fait clignoter en rouge en cas de danger, comme le X52, et les fait respirer dans les couleurs de l\'hyperespace pendant un saut. Les périphériques sans effet de respiration restent dans la première de ces couleurs. Leur propre éclairage ne peut pas être lu : une fois ceci désactivé, ils gardent la couleur du HUD.',
  'Lit through the OpenRazer driver.': 'Éclairés par le pilote OpenRazer.',
  'The OpenRazer driver is not loaded. Install it as openrazer.github.io describes for your distribution; its daemon is not needed.':
      'Le pilote OpenRazer n\'est pas chargé. Installez-le comme openrazer.github.io le décrit pour votre distribution ; son démon n\'est pas nécessaire.',
  'No Razer device with lights found.':
      'Aucun périphérique Razer éclairé trouvé.',
  'E.D.N.A. may not write to the Razer devices. Add the user at the computer to the group plugdev, then log in again:':
      'E.D.N.A. n\'a pas le droit d\'écrire sur les périphériques Razer. Ajoutez l\'utilisateur de l\'ordinateur au groupe plugdev, puis reconnectez-vous :',
  'The lights cannot be set: {reason}':
      'L\'éclairage ne peut pas être réglé : {reason}',
  'Keyboards': 'Claviers',
  'Mice': 'Souris',
  'Headsets': 'Casques',
  'Mouse mats': 'Tapis de souris',
  'Keypads': 'Keypads',
  'Linux and Windows only': 'Linux et Windows uniquement',
  'Sorry: E.D.N.A. can light Razer devices on Linux, with the OpenRazer driver, and on Windows, with Razer Synapse, only.':
      'Désolé : E.D.N.A. ne peut éclairer les périphériques Razer que sous Linux, avec le pilote OpenRazer, et sous Windows, avec Razer Synapse.',
  'E.D.N.A. lights your Razer devices in the colour of the HUD, flashes them red in danger, as the X52, and lets them breathe in the colours of hyperspace during a jump, through Razer Synapse. When this is turned off, Synapse lights them as before.':
      'E.D.N.A. éclaire vos périphériques Razer dans la couleur du HUD par Razer Synapse, les fait clignoter en rouge en cas de danger, comme le X52, et les fait respirer dans les couleurs de l\'hyperespace pendant un saut. Une fois ceci désactivé, Synapse les éclaire comme avant.',
  'Kinds of devices': 'Types de périphériques',
  'All kinds Synapse knows': 'Tous les types connus de Synapse',
  'Synapse lights all devices of a kind together and does not tell which are connected: turn off the kinds E.D.N.A. is to leave alone.':
      'Synapse éclaire ensemble tous les périphériques d\'un même type et n\'indique pas lesquels sont branchés : désactivez les types qu\'E.D.N.A. doit laisser tranquilles.',
  'Razer Synapse does not answer. Install it with Chroma Connect, which brings the Chroma SDK, and keep it running.':
      'Razer Synapse ne répond pas. Installez-le avec Chroma Connect, qui apporte le Chroma SDK, et laissez-le tourner.',
  'Backlight': 'Rétroéclairage',
  'Underglow': 'Éclairage par-dessous',
  'RGB matrix': 'Matrice RGB',
  'LED matrix': 'Matrice LED',
  'Lights under the keys in one colour: E.D.N.A. sets how bright they are.':
      'Des lumières sous les touches, d\'une seule couleur : E.D.N.A. règle leur luminosité.',
  'A strip of coloured lights, often under the keyboard.':
      'Une bande de lumières colorées, souvent sous le clavier.',
  'A coloured light under every key: E.D.N.A. lights them all in one colour.':
      'Une lumière colorée sous chaque touche : E.D.N.A. les allume toutes d\'une même couleur.',
  'A light for every key in one colour: E.D.N.A. sets how bright they are.':
      'Une lumière par touche, d\'une seule couleur : E.D.N.A. règle leur luminosité.',
  'Lit through Razer Synapse.': 'Éclairé via Razer Synapse.',
  'Sorry: E.D.N.A. can light QMK keyboards on Linux only.':
      'Désolé : E.D.N.A. ne peut éclairer les claviers QMK que sous Linux.',
  'Light QMK keyboards': 'Éclairer les claviers QMK',
  'E.D.N.A. lights your keyboards with QMK and VIA in the colour of the HUD, flashes them red in danger, as the X52, and lets them breathe in the colours of hyperspace during a jump. Lights in one colour only get brighter and darker. Nothing is saved on the keyboard: when this is turned off, it gets its own lighting back.':
      'E.D.N.A. éclaire vos claviers QMK avec VIA de la couleur du HUD, les fait clignoter en rouge en cas de danger, comme le X52, et les fait respirer aux couleurs de l\'hyperespace pendant un saut. Les lumières d\'une seule couleur deviennent seulement plus claires et plus sombres. Rien n\'est enregistré sur le clavier : quand ceci est désactivé, il retrouve son propre éclairage.',
  'Lit through VIA.': 'Éclairé via VIA.',
  'No keyboard with VIA found. E.D.N.A. lights keyboards whose QMK firmware has VIA turned on, as the VIA app does.':
      'Aucun clavier avec VIA trouvé. E.D.N.A. éclaire les claviers dont le firmware QMK a VIA activé, comme le fait l\'application VIA.',
  'E.D.N.A. may not write to the keyboard. Let the user at the computer write to it with a udev rule:':
      'E.D.N.A. n\'a pas le droit d\'écrire sur le clavier. Autorisez l\'utilisateur de l\'ordinateur avec une règle udev :',
  'Another program, such as IO Center, has the keyboard. E.D.N.A. takes it once it is closed.':
      'Un autre programme, comme IO Center, a le clavier. E.D.N.A. le prend dès qu\'il est fermé.',
  'Keyboard': 'Clavier',
  'Click a display key above the numpad to assign a game action. Icons and key assignments stay on the keyboard when you turn this off or close E.D.N.A.':
      'Cliquez sur une touche à écran au-dessus du pavé numérique pour lui attribuer une action du jeu. Le clavier conserve les icônes et les affectations après la désactivation ou la fermeture d’E.D.N.A.',
  'Waiting for the Elite Dangerous key bindings.':
      'En attente des affectations de touches d’Elite Dangerous.',
  'In Elite Dangerous under Options → Controls, assign a key with or without Shift, Ctrl, Alt or Win.':
      'Dans Elite Dangerous, sous Options → Commandes, attribuez une touche avec ou sans Maj, Ctrl, Alt ou Windows.',
  'Physical keyboard layout': 'Disposition physique du clavier',
  'US ANSI': 'US ANSI',
  'DE ISO': 'DE ISO',
  'UK ISO': 'UK ISO',
  'FR ISO': 'FR ISO',
  '{keys} keys · {edge} edge LEDs': '{keys} touches · {edge} LED de contour',
  'No Dark Mount found.': 'Aucun Dark Mount trouvé.',
  'Nothing': 'Rien',
  'Target next system in route': 'Cibler le prochain système de l’itinéraire',
  'Full Spectrum System Scanner': 'Scanner de système à spectre complet',
  'Toggle orbit lines': 'Afficher ou masquer les orbites',
  'Switch cockpit mode': 'Changer de mode du cockpit',
  'Target highest threat': 'Cibler la menace principale',
  'Preview jump': 'Tester le saut',
  'Preview danger': 'Tester l’alerte de danger',
  'Stop the preview': 'Arrêter l\'aperçu',
  'Display keys · Retrying automatically ({reason})':
      'Touches à écran · Nouvelle tentative automatique ({reason})',
  'The display keys are ready.': 'Les touches à écran sont prêtes.',
  'The numpad with the display keys is not attached.':
      'Le pavé numérique avec les touches à écran n\'est pas branché.',
  'Key assignments': 'Affectation des touches',
  'E.D.N.A. supports the Dark Mount on Linux only.':
      'E.D.N.A. prend en charge le Dark Mount uniquement sous Linux.',
  'The edge LEDs pulse blue during hyperspace jumps and red in danger. The keys keep their colours. Your colours return after effects and stay on when E.D.N.A. closes. Close IO Center before connecting.':
      'Les LED du contour pulsent en bleu pendant les sauts en hyperespace et en rouge en cas de danger. Les touches gardent leurs couleurs. Vos couleurs reviennent après les effets et restent affichées à la fermeture d’E.D.N.A. Fermez IO Center avant la connexion.',
  'Colour editing is paused during the preview.':
      'La modification des couleurs est suspendue pendant l’aperçu.',
  'Choose a colour, then click an LED to apply it.':
      'Choisissez une couleur, puis cliquez sur une LED pour l’appliquer.',
  'Reset LED colours': 'Réinitialiser les couleurs des LED',
  'Add colour': 'Ajouter une couleur',
  'Remove selected colour from palette':
      'Retirer la couleur sélectionnée de la palette',
  'be quiet! Dark Mount': 'be quiet! Dark Mount',
  '#RRGGBB': '#RRGGBB',
  'LED {id} · {colour}': 'LED {id} · {colour}',
  'Sent with every export, such as the credentials of the endpoint. Without any, those of OTEL_EXPORTER_OTLP_HEADERS.':
      'Envoyés avec chaque export, par exemple les identifiants du point de terminaison. À défaut, ceux de OTEL_EXPORTER_OTLP_HEADERS.',
  'Key': 'Clé',
  'Add header': 'Ajouter un en-tête',
  'Show values': 'Afficher les valeurs',
  'Hide values': 'Masquer les valeurs',
  'Missing': 'Manquant',
  'Not allowed': 'Non autorisé',
  'Used twice': 'En double',
};
