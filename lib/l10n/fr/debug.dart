/// French texts, see `tr`.
const Map<String, String> frDebug = {
  'Debug': 'Débogage',
  'Logs': 'Journaux',
  'Errors': 'Erreurs',
  'Messages & requests': 'Messages et requêtes',
  'Since launch': 'Depuis le lancement',
  'mDNS': 'mDNS',
  'Servers on the network': 'Serveurs sur le réseau',
  'The E.D.N.A. servers found on the local network by mDNS, this one included, with what each announces about itself.':
      'Les serveurs E.D.N.A. trouvés sur le réseau local par mDNS, celui-ci '
      'compris, avec ce que chacun annonce sur lui-même.',
  'No E.D.N.A. servers found on the network.':
      'Aucun serveur E.D.N.A. trouvé sur le réseau.',
  'Searching': 'Recherche en cours',
  'Not searching': 'Pas de recherche',
  'Announced on port {port}': 'Annoncé sur le port {port}',
  'Not announced': 'Non annoncé',
  '{n} found': '{n} trouvés',
  'Search again': 'Chercher à nouveau',
  'Instance': 'Instance',
  'Host name': 'Nom d’hôte',
  'Addresses': 'Adresses',
  'Operating system': 'Système d’exploitation',
  'E.D.N.A. version': 'Version d’E.D.N.A.',
  'Game version': 'Version du jeu',
  'Server id': 'ID du serveur',
  'TXT record': 'Enregistrement TXT',
  'No address yet': 'Pas encore d’adresse',
  'This device': 'Cet appareil',
  'Unresolved': 'Non résolu',
  'What E.D.N.A. says, and every request to the services it talks to '
          'with the answer. API keys and tokens are never shown. The log is '
          'kept for a while, but never takes more than 100 MB. A client talks '
          'to its server alone and shows the log of its server too.':
      'Ce qu’E.D.N.A. signale, et chaque requête aux services avec lesquels '
      'il communique, avec la réponse. Les clés API et les jetons ne sont '
      'jamais affichés. Le journal est conservé un certain temps, sans '
      'jamais dépasser 100 Mo. Un client ne communique qu’avec son serveur et affiche aussi le journal de celui-ci.',
  'The errors since E.D.N.A. was started, the latest first. An error which happened more than once is listed once, with how often.':
      'Les erreurs depuis le démarrage d’E.D.N.A., les plus récentes '
      'd’abord. Une erreur survenue plusieurs fois n’est listée qu’une '
      'fois, avec son nombre.',
  'Search the log': 'Rechercher dans le journal',
  'Nothing logged yet.': 'Rien de journalisé pour le moment.',
  'No entry matches the search.': 'Aucune entrée ne correspond à la recherche.',
  'No errors since the start. o7': 'Aucune erreur depuis le démarrage. o7',
  '{source} · {time}': '{source} · {time}',
  '{source} · first {first}, last {last}':
      '{source} · première {first}, dernière {last}',
  'App logs': 'Journal de l’application',
  'Inara API': 'API Inara',
  'EDSM API': 'API EDSM',
  'Spansh API': 'API Spansh',
  'Frontier API': 'API Frontier',
  'I.N.T.R.A. API': 'API I.N.T.R.A.',
  'Rescue groups': 'Groupes de sauvetage',
  'Other requests': 'Autres requêtes',
  // The licences, see lib/help/license_view.dart.
  'Licenses': 'Licences',
  'SPDX: {id}': 'SPDX : {id}',
  "E.D.N.A.'s licence": 'La licence d’E.D.N.A.',
  'E.D.N.A. is free and open source software under the MIT License: anyone may use, copy, change, merge, publish, distribute, sublicense and sell it, as long as the copyright and permission notice go with it. It comes without any warranty.':
      'E.D.N.A. est un logiciel libre et open source sous licence MIT : '
      'chacun peut l’utiliser, le copier, le modifier, le fusionner, le '
      'publier, le distribuer, le sous-licencier et le vendre, tant que la '
      'mention de copyright et d’autorisation l’accompagne. Il est fourni '
      'sans aucune garantie.',
  // The size of the log, see lib/settings/settings_page.dart.
  'Diagnostics': 'Diagnostic',
  'Log size': 'Taille du journal',
  'How large the log of the debug page (Info > Debug) may grow on disk. Once it is close to full, the oldest entries make room.':
      'Taille maximale du journal de la page de débogage (Infos > Débogage) sur le disque. Quand il est presque plein, les entrées les plus anciennes font place.',
  '{n} MB': '{n} Mo',
  '{n} GB': '{n} Go',
  'Oldest first - show the newest first':
      'Plus anciennes d’abord - afficher les plus récentes d’abord',
  'Newest first - show the oldest first':
      'Plus récentes d’abord - afficher les plus anciennes d’abord',
  'The newest {n} entries.': 'Les {n} entrées les plus récentes.',
  'The E.D.N.A. server': 'Le serveur E.D.N.A.',
  'Read the log of the server again': 'Relire le journal du serveur',
  'The log of the E.D.N.A. server, as it sends it.':
      'Le journal du serveur E.D.N.A., tel qu’il l’envoie.',
  'The log of the server cannot be read: {error}':
      'Le journal du serveur ne peut pas être lu : {error}',
  // The start of E.D.N.A.
  'Reading the identity of this device':
      'Lecture de l\'identité de cet appareil',
  'Loading the preferences': 'Chargement des préférences',
  'Opening the log': 'Ouverture du journal',
  'Checking the galaxy database':
      'Vérification de la base de données de la galaxie',
  'The galaxy database uses schema version {found}. This version of '
          'E.D.N.A. supports up to {supported}. Start a newer version of E.D.N.A.':
      'La base de données de la galaxie utilise la version de schéma {found}. Cette version d’E.D.N.A. prend en charge les versions jusqu’à {supported}. Lancez une version plus récente d’E.D.N.A.',
  'Checking whether this version may run':
      'Vérification que cette version peut fonctionner',
  'Preparing the pages': 'Préparation des pages',
  'Importing journals': 'Importation des journaux',
  '{n} MB/s': '{n} Mo/s',
  'This takes longer than it should.': 'Cela prend plus de temps que prévu.',
  'E.D.N.A. could not start.': 'E.D.N.A. n’a pas pu démarrer.',
  'Failed while: {step}': 'Échec lors de : {step}',
  'The startup log tells what happened. Please send it along when you report the problem:':
      'Le journal de démarrage indique ce qui s’est passé. Merci de le joindre lorsque vous signalez le problème :',
  'Copy details': 'Copier les détails',
  'Copied.': 'Copié.',
  // The databases, see lib/debug/sql/.
  'Databases': 'Bases de données',
  'Browse & query': 'Parcourir et interroger',
  'The SQLite databases E.D.N.A. keeps on this device, to look at and to query. They are opened for reading only: nothing can be changed here.':
      'Les bases de données SQLite qu’E.D.N.A. conserve sur cet appareil, à parcourir et à interroger. Elles sont ouvertes en lecture seule : rien ne peut être modifié ici.',
  'No databases on this device yet.':
      'Pas encore de base de données sur cet appareil.',
  'Browse': 'Parcourir',
  'Add a filter': 'Ajouter un filtre',
  'Read again': 'Relire',
  'contains': 'contient',
  'is empty (NULL)': 'est vide (NULL)',
  'is not empty': 'n’est pas vide',
  'Run (Ctrl+Enter)': 'Exécuter (Ctrl+Entrée)',
  'Query history': 'Historique des requêtes',
  'No query run yet.': 'Aucune requête exécutée pour l’instant.',
  'Clear history': 'Effacer l’historique',
  'Only SELECT statements can be run here.':
      'Seules les instructions SELECT peuvent être exécutées ici.',
  'Only one statement at a time.': 'Une seule instruction à la fois.',
  'Running for {n} s': 'En cours depuis {n} s',
  'Stopping ... {n} s': 'Arrêt en cours... {n} s',
  'Cancelled after {n} s.': 'Annulé après {n} s.',
  'Rows {from} to {to} in {n} s': 'Lignes {from} à {to} en {n} s',
  '{n} s': '{n} s',
  'No rows.': 'Aucune ligne.',
  'Row': 'Ligne',
  'The beginning of {n} bytes': 'Le début de {n} octets',
  'The beginning of {n} characters': 'Le début de {n} caractères',
  'Apply': 'Appliquer',
  'Caches': 'Caches',
  'Size & clearing': 'Taille et vidage',
  'What E.D.N.A. fetched and keeps on this device, so that it need not ask again. Once cleared, it is fetched anew when it is next needed. Your own data stays: the galaxy, bookmarks, met commanders, settings and logins. A pause a service asked for lasts until it is over.':
      'Ce qu’E.D.N.A. a récupéré et garde sur cet appareil pour ne pas redemander. Une fois vidé, c’est récupéré à nouveau dès que nécessaire. Vos propres données restent : la galaxie, les favoris, les commandants rencontrés, les paramètres et les connexions. Une pause demandée par un service dure jusqu’à son terme.',
  'Internet data': 'Données Internet',
  'News, commanders, stations, routes':
      'Actualités, commandants, stations, itinéraires',
  'Systems, bodies, stations, markets':
      'Systèmes, corps célestes, stations, marchés',
  'Answers about API keys and profiles':
      'Réponses sur les clés API et les profils',
  'Answers of the Companion API': 'Réponses de la Companion API',
  'Images': 'Images',
  'News pictures, logos, profile pictures':
      'Images d’actualité, logos, photos de profil',
  'Total': 'Total',
  'Entries: {n}': 'Entrées : {n}',
  'Clear all caches': 'Vider tous les caches',
  'Clear all caches?': 'Vider tous les caches ?',
  'This deletes {size}. It is fetched anew when needed.':
      '{size} seront supprimés et récupérés à nouveau si nécessaire.',
};
