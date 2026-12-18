/// French texts, see `tr`.
const Map<String, String> frNetwork = {
  'The connection to the server is lost. The view opens again as soon as it is back.':
      'La connexion au serveur est perdue. La vue se rouvrira dès qu’elle '
      'sera rétablie.',
  'Elite Dangerous is not running. The view opens again as soon as it is.':
      'Elite Dangerous n’est pas lancé. La vue se rouvrira dès qu’il le '
      'sera.',
  'The view is available again.': 'La vue est de nouveau disponible.',
  'No connection to the server': 'Pas de connexion au serveur',
  'DEVELOPER BUILD': 'VERSION DE DÉVELOPPEMENT',
  'Not answering: {services}': 'Ne répondent pas : {services}',
  'See Status & information': 'Voir État et informations',
  'Frontier Companion API': 'Frontier Companion API',
  'Frontier login': 'Connexion Frontier',
  'Elite Dangerous server status': 'État des serveurs d’Elite Dangerous',
  'Maintenance (HTTP 418)': 'Maintenance (HTTP 418)',
  // Pairing dialogs.
  'No device is paired yet. Only paired devices can connect to '
          'this E.D.N.A. server.':
      'Aucun appareil n’est encore appairé. Seuls les appareils appairés '
      'peuvent se connecter à ce serveur E.D.N.A.',
  'Web browser': 'Navigateur web',
  'Server stopped': 'Serveur arrêté',
  'Connected': 'Connecté',
  'Not connected': 'Non connecté',
  'Unpair': 'Désappairer',
  '{count} browser(s) connecting…': '{count} navigateur(s) en connexion…',
  'Pair new device': 'Appairer un nouvel appareil',
  'Server not running': 'Serveur arrêté',
  'Pairing needs the E.D.N.A. server, which only runs while the game '
          'does and E.D.N.A. is in server mode.':
      'L’appairage nécessite le serveur E.D.N.A., qui ne fonctionne que '
      'pendant que le jeu tourne et qu’E.D.N.A. est en mode serveur.',
  'Close': 'Fermer',
  'Pair a new device': 'Appairer un nouvel appareil',
  'Scan this QR code with E.D.N.A. on the other device, or enter '
          'the code there.':
      'Scannez ce QR code avec E.D.N.A. sur l’autre appareil, ou saisissez-y '
      'le code.',
  'Valid for another {time} minutes.': 'Encore valable {time} minutes.',
  'Or pair by address:': 'Ou appairez par adresse :',
  'Or open in a browser and enter the code:':
      'Ou ouvrez dans un navigateur et saisissez le code :',
  'Cancel': 'Annuler',
  'In network': 'Sur le réseau',
  'Not selected': 'Non sélectionné',
  'Connecting…': 'Connexion…',
  'Connection failed': 'Échec de la connexion',
  'No server is paired yet. Put the server into pairing mode '
          'in its preferences, then scan its QR code or enter its '
          'address and code.':
      'Aucun serveur n’est encore appairé. Mettez le serveur en mode '
      'appairage dans ses préférences, puis scannez son QR code ou '
      'saisissez son adresse et son code.',
  'Forget this server': 'Oublier ce serveur',
  'Found in your network, not paired yet. Tap one and enter '
          'the code its server shows:':
      'Trouvés sur votre réseau, pas encore appairés. Touchez-en un et '
      'saisissez le code affiché par son serveur :',
  'Pair with code…': 'Appairer avec un code…',
  'Scan QR code': 'Scanner le QR code',
  'Enter the address and the six digit code.':
      'Saisissez l’adresse et le code à six chiffres.',
  'Pair with a server': 'Appairer avec un serveur',
  'Pair with {server}': 'Appairer avec {server}',
  'Enter the 6-digit code the server shows in its preferences '
          '(Paired Devices, Pair new device).':
      'Saisissez le code à 6 chiffres que le serveur affiche dans ses '
      'préférences (Appareils appairés, Appairer un nouvel appareil).',
  'Server address': 'Adresse du serveur',
  'hostname, ip, hostname:port or [ipv6]:port':
      'nom d’hôte, IP, nom d’hôte:port ou [IPv6]:port',
  'Pairing code': 'Code d’appairage',
  'Pair': 'Appairer',
  'Scan the QR code of the server': 'Scanner le QR code du serveur',

  // Pairing errors.
  'The server presented a different certificate than the one this '
          'device was paired with. Forget the server in the preferences and pair '
          'again, if you trust it.':
      'Le serveur a présenté un certificat différent de celui avec lequel '
      'cet appareil a été appairé. Oubliez le serveur dans les préférences '
      'et appairez-le de nouveau, si vous lui faites confiance.',
  'The server refused this device. It may have unpaired it. Pair '
          'again: put the server into pairing mode (preferences, Paired '
          'Devices), then forget the server here and pair with it anew.':
      'Le serveur a refusé cet appareil. Il l’a peut-être désappairé. '
      'Appairez de nouveau : mettez le serveur en mode appairage '
      '(préférences, Appareils appairés), puis oubliez le serveur ici et '
      'appairez-le à nouveau.',
  'The server did not present a certificate.':
      'Le serveur n’a présenté aucun certificat.',
  'The server refused the pairing code. Is the server in pairing '
          'mode, and is the code still current?':
      'Le serveur a refusé le code d’appairage. Le serveur est-il en mode '
      'appairage, et le code est-il toujours valable ?',
  'The server answered {status} to the pairing request.':
      'Le serveur a répondu {status} à la demande d’appairage.',
  'The server sent something unexpected.':
      'Le serveur a envoyé quelque chose d’inattendu.',
  'Could not reach the server: {error}': 'Serveur injoignable : {error}',
  'The server could not prove it knows the pairing code. '
          'Somebody might be listening in, pairing was cancelled.':
      'Le serveur n’a pas pu prouver qu’il connaît le code d’appairage. '
      'Quelqu’un est peut-être à l’écoute, l’appairage a été annulé.',

  // Web client.
  'The server sent no token.': 'Le serveur n’a envoyé aucun jeton.',
  'The server is not in pairing mode. Open the preferences of '
          'E.D.N.A. on the server and choose "Pair new device".':
      'Le serveur n’est pas en mode appairage. Ouvrez les préférences '
      'd’E.D.N.A. sur le serveur et choisissez « Appairer un nouvel '
      'appareil ».',
  'Wrong code. Pairing mode ended: start it again on the '
          'server.':
      'Code erroné. Le mode appairage est terminé : relancez-le sur le '
      'serveur.',
  'Wrong code. {count} attempts left.':
      'Code erroné. Encore {count} tentatives.',
  'The server refused this page.': 'Le serveur a refusé cette page.',
  'The server answered {status}.': 'Le serveur a répondu {status}.',
  'The connection to the server was lost.':
      'La connexion au serveur a été perdue.',
  'This browser is not paired with the server (any more). Pair it '
          'again.':
      'Ce navigateur n’est pas (plus) appairé avec le serveur. Appairez-le '
      'de nouveau.',
  'The server cannot be reached. Trying again…':
      'Le serveur est injoignable. Nouvelle tentative…',
  'No connection to the server.': 'Pas de connexion au serveur.',
  'the route request': 'la demande d’itinéraire',
  'the bookmark request': 'la demande de favori',
  'the login': 'la connexion',
  'the logout': 'la déconnexion',
  'No connection to the E.D.N.A. server.':
      'Pas de connexion au serveur E.D.N.A.',
  'Could not send {what} to the E.D.N.A. server: {error}':
      'Impossible d’envoyer {what} au serveur E.D.N.A. : {error}',
  'Pair this browser': 'Appairer ce navigateur',
  'On the computer which runs Elite Dangerous, open the '
          'preferences of E.D.N.A., choose "Pair new device" and enter '
          'the six digits it shows.':
      'Sur l’ordinateur où tourne Elite Dangerous, ouvrez les préférences '
      'd’E.D.N.A., choisissez « Appairer un nouvel appareil » et saisissez '
      'les six chiffres affichés.',
  'Name of this browser': 'Nom de ce navigateur',
  'Pairing…': 'Appairage…',
  'The server uses a certificate it made itself, which is why '
          'your browser warned you. Only enter the code if this '
          'address is the one of your own computer.':
      'Le serveur utilise un certificat qu’il a créé lui-même, c’est '
      'pourquoi votre navigateur vous a averti. Ne saisissez le code que si '
      'cette adresse est celle de votre propre ordinateur.',
  'On Foot': 'À pied',
  'SRV': 'VRS',
  'Ship Controls': 'Commandes du vaisseau',
  'Ship Status': 'État du vaisseau',
  'System Map': 'Carte du système',
  'Galaxy Map': 'Carte de la galaxie',
  'Wing': 'Escadrille',
  'Camera Suite': 'Caméra',
  'Comms': 'Comms',
  'Pilot Information': 'Informations du pilote',
  'Status & information': 'État et informations',
  'Forget this pairing': 'Oublier cet appairage',
  'This Browser': 'Ce navigateur',
  'How this browser is shown on the E.D.N.A. server.':
      'Comment ce navigateur apparaît sur le serveur E.D.N.A.',
  'Asks for a pairing code again. The server lists this browser until it is unpaired there.':
      'Redemande un code d’appairage. Le serveur liste ce navigateur jusqu’à ce qu’il y soit désappairé.',
  'Connecting to the server…': 'Connexion au serveur…',
  'Elite Dangerous is not running.': 'Elite Dangerous n’est pas lancé.',
  'Waiting for the server…': 'En attente du serveur…',

  // Web client page served by the server.
  'E.D.N.A. server': 'Serveur E.D.N.A.',
  'This server is running, but it has no web client to deliver.':
      'Ce serveur fonctionne, mais n’a aucun client web à servir.',
  'Build it with {make} and put the result in the {dir} directory next to the E.D.N.A. executable (or point {env} to it).':
      'Construisez-le avec {make} et placez le résultat dans le dossier '
      '{dir} à côté de l’exécutable d’E.D.N.A. (ou faites pointer {env} '
      'dessus).',
  'This E.D.N.A. instance does not log into Frontier.':
      'Cette instance d’E.D.N.A. ne se connecte pas à Frontier.',
  'The login did not work: {error}': 'La connexion a échoué : {error}',

  // Frontier.
  'This login does not match the one this E.D.N.A. instance started. '
          'Ask the player to start the login again.':
      'Cette connexion ne correspond pas à celle lancée par cette instance '
      'd’E.D.N.A. Relancez la connexion.',
  'Frontier did not log the player in: {reason}':
      'Frontier n’a pas connecté le joueur : {reason}',
  'The response from Frontier carries no authorization code.':
      'La réponse de Frontier ne contient aucun code d’autorisation.',
  'The login at Frontier has expired and cannot be renewed. Ask the '
          'player to log in again.':
      'La connexion à Frontier a expiré et ne peut pas être renouvelée. '
      'Reconnectez-vous.',
  'Frontier answered the token request with something that is not '
          'JSON (HTTP {status}).':
      'Frontier a répondu à la demande de jeton par autre chose que du JSON '
      '(HTTP {status}).',
  'Frontier answered the token request without a JSON object.':
      'Frontier a répondu à la demande de jeton sans objet JSON.',
  'Frontier did not hand out an access token.':
      'Frontier n’a pas délivré de jeton d’accès.',
  'Frontier answered with HTTP {status}.':
      'Frontier a répondu avec HTTP {status}.',
  'This E.D.N.A. instance cannot log into Frontier. Start the E.D.N.A. '
          'server on the machine Elite Dangerous runs on and log in there or '
          'from a client.':
      'Cette instance d’E.D.N.A. ne peut pas se connecter à Frontier. '
      'Lancez le serveur E.D.N.A. sur la machine où tourne Elite Dangerous '
      'et connectez-vous là-bas ou depuis un client.',
  'The login kept was made with another Frontier client id. Log in '
          'again.':
      'La connexion gardée a été faite avec un autre ID client Frontier. Reconnectez-vous.',
  'This build of E.D.N.A. has no Frontier client id. Enter one in '
          'the Frontier preferences of the E.D.N.A. server.':
      'Cette version d’E.D.N.A. n’a pas d’ID client Frontier. '
      'Saisissez-en un dans les préférences Frontier du serveur '
      'E.D.N.A.',
  'Logged in as {user} - you can close this tab and start using '
          'E.D.N.A.':
      'Connecté en tant que {user} - vous pouvez fermer cet onglet et '
      'commencer à utiliser E.D.N.A.',
  '<unknown>': '<inconnu>',
  'That did not work: {reason}': 'Cela n’a pas fonctionné : {reason}',
  'The E.D.N.A. server is not running, so it cannot receive the '
          'login at Frontier. Most likely other programs use ports {ports}, '
          'which E.D.N.A. needs: close one of them and restart E.D.N.A.':
      'Le serveur E.D.N.A. ne fonctionne pas et ne peut donc pas recevoir la connexion à Frontier. D’autres programmes utilisent probablement les ports {ports}, dont E.D.N.A. a besoin : fermez l’un d’eux et relancez E.D.N.A.',
  'The login did not work.': 'La connexion a échoué.',
  'Frontier is busy and asked E.D.N.A. to wait. Try again in a few '
          'minutes.':
      'Frontier est surchargé et a demandé à E.D.N.A. de patienter. '
      'Réessayez dans quelques minutes.',
  'This Frontier account has no Elite Dangerous game account. Log in '
          'with the account the game is played with.':
      'Ce compte Frontier n’a pas de compte de jeu Elite Dangerous. '
      'Connectez-vous avec le compte utilisé pour jouer.',

  // Input.
  'The key bindings in {path} cannot be read: {error}':
      'Les assignations de touches dans {path} ne peuvent pas être lues : '
      '{error}',
  'The key bindings in {path} have not been read, yet.':
      'Les assignations de touches dans {path} n’ont pas encore été lues.',
  'The key bindings of Elite Dangerous are not in {path}.':
      'Les assignations de touches d’Elite Dangerous ne sont pas dans '
      '{path}.',
  'Could not press the key "{key}" of {action}: {error}':
      'Impossible d’appuyer sur la touche « {key} » de {action} : {error}',
  '{action} is not part of the key bindings in {path}.':
      '{action} ne fait pas partie des assignations de touches dans {path}.',
  '{action} has no key binding. Bind it in Elite Dangerous under '
          'Options - Controls.':
      '{action} n’a aucune touche assignée. Assignez-en une dans Elite '
      'Dangerous sous Options - Commandes.',
  '{action} is bound to "{key}" on {device}, which E.D.N.A. cannot press.':
      '{action} est assigné à « {key} » sur {device}, qu’E.D.N.A. ne peut '
      'pas actionner.',
  'This E.D.N.A. instance is not connected to {server}, which emits '
          'the key presses.':
      'Cette instance d’E.D.N.A. n’est pas connectée à {server}, qui émet '
      'les appuis de touches.',
  'Could not send {action} to {server}: {error}':
      'Impossible d’envoyer {action} à {server} : {error}',
  'This E.D.N.A. instance is in client mode but has no connection to '
          'a server, which would emit the key presses.':
      'Cette instance d’E.D.N.A. est en mode client mais n’est connectée à '
      'aucun serveur qui émettrait les appuis de touches.',
  'E.D.N.A. does not know where Elite Dangerous keeps its key '
          'bindings on this platform.':
      'E.D.N.A. ne sait pas où Elite Dangerous range ses assignations de '
      'touches sur cette plateforme.',
  'Key presses cannot be emitted on this platform':
      'Les appuis de touches ne peuvent pas être émis sur cette plateforme',
  'the uinput kernel module is not available, load it with '
          '`sudo modprobe uinput`':
      'le module noyau uinput n’est pas disponible, chargez-le avec '
      '`sudo modprobe uinput`',
  '{path} is not writable, add a udev rule like '
          '`KERNEL=="uinput", GROUP="input", MODE="0660"` and add the '
          'user to the `input` group':
      '{path} n’est pas accessible en écriture, ajoutez une règle udev '
      'comme `KERNEL=="uinput", GROUP="input", MODE="0660"` et ajoutez '
      'l’utilisateur au groupe `input`',
  'the device is busy, key codes can only be registered before the '
          'device is created':
      'le périphérique est occupé, les codes de touches ne peuvent être '
      'enregistrés qu’avant la création du périphérique',
  // The kill switch, see `ClientVersions`.
  'E.D.N.A. {version} has been switched off.':
      'E.D.N.A. {version} a été désactivé.',
  'Its developers found a fault in this version and switched it off. '
          'It sends nothing to any service any more. Please install a newer '
          'version.':
      'Ses développeurs ont trouvé un défaut dans cette version et l’ont '
      'désactivée. Elle n’envoie plus rien à aucun service. Veuillez '
      'installer une version plus récente.',
  'Download E.D.N.A.': 'Télécharger E.D.N.A.',
  // A newer version, see `UpdateBanner`.
  'E.D.N.A. {latest} is available; this is {version}.':
      'E.D.N.A. {latest} est disponible ; cette version est la {version}.',
  'Dismiss': 'Masquer',
  // What a paired client shows.
  'What this device shows': 'Ce que cet appareil affiche',
  'Whole app': 'Application entière',
  '{section}: all pages': '{section} : toutes les pages',
  'Shows': 'Affiche',
  'Pinned to a section, the device shows only its pages; pinned to a page, it shows no navigation at all. Its preferences and its information stay reachable.':
      'Épinglé à une section, l\'appareil n\'affiche que ses pages ; épinglé à une page, il n\'affiche aucune navigation. Ses préférences et ses informations restent accessibles.',
  'The device follows this choice and can choose otherwise in its own preferences.':
      'L\'appareil suit ce choix et peut en faire un autre dans ses propres préférences.',
  'The server may suggest another choice; this device follows it when the suggestion changes.':
      'Le serveur peut suggérer un autre choix ; cet appareil le suit quand la suggestion change.',
  // Why the server does not run.
  'Ports {ports} are used by other programs, most likely other '
          'E.D.N.A.s that are still running. Quit one and start E.D.N.A. '
          'again.':
      'Les ports {ports} sont utilisés par d’autres programmes, très probablement d’autres E.D.N.A. encore en cours d’exécution. Quittez-en un et relancez E.D.N.A.',
  'The server cannot listen at port {port}: {error}':
      'Le serveur ne peut pas écouter sur le port {port} : {error}',
};
