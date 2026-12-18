# French messages for the install stick. Plain sh assignments only: the boot step
# (initrd, busybox sh) and the bash scripts both source this file. The English
# originals sit in each script; a missing line keeps the English one.
#   B_*  initrd/30mini-iso-menu        (copied into the initrd by build.sh)
#   A_*  cidata/clavarium/gen-autoinstall.sh
#   F_*  cidata/clavarium/firstboot.sh
# A %s is filled in by printf. To add a language: copy this file as <lang>.sh,
# <lang> being the start of "locale" (de for de_DE.UTF-8).

B_TITLE='Installation de Clavarium'
B_NOTHING="Rien n'a été effacé. Retirez la clé et redémarrez (bouton d'alimentation)."
B_E_PARTITION='La partition CLAVARIUM de la clé est introuvable.'
B_E_SETTINGS="Réglages : clavarium/settings.json manque ou n'est pas du JSON."
B_E_NO_DISK='Aucun disque interne trouvé (les clés et disques USB sont ignorés).'
B_SEVERAL='Plusieurs disques internes trouvés :'
B_E_SEVERAL="Clavarium s'installe sur une machine qui n'a qu'un disque interne. Débranchez les autres."
B_DISK='Disque %s'
B_GB='Go'; B_TB='To'; B_DECIMAL=','
B_WINDOWS='Windows et tout son contenu'
B_ALL='tout son contenu'
B_EMPTY='disque vide'
B_MACHINE='Machine : %s'
B_DURATION='Durée : environ 45 min en tout, ne débranchez pas.'
B_ERASE='Effacer %s %s (%s) ?'
B_TYPE_YES='Tapez oui pour effacer, autre chose pour arrêter : '
B_YES='oui'; B_Y='o'
B_STOPPED='Arrêté à votre demande.'
B_SEARCH="Recherche d'Ubuntu Server %s ..."
B_E_ONLINE="Ubuntu Server %s introuvable en ligne. Branchez un câble réseau (ou le partage de connexion USB d'un téléphone) et recommencez."
B_LOADING='Chargement de %s (%s Mo) en mémoire ...'
B_E_RAM='Pas assez de mémoire vive pour charger Ubuntu (il faut au moins 6 Go).'
B_E_RESERVED='Mémoire réservée introuvable (%s).'
B_DOWNLOAD='Téléchargement de %s ...'
B_E_DOWNLOAD='Téléchargement interrompu. Vérifiez le réseau et recommencez.'
B_CHECKING='Vérification ...'
B_E_CHECKSUM='Le fichier téléchargé est abîmé (somme de contrôle). Recommencez.'

A_STOP='ARRÊT : %s'
A_NOTHING="Rien n'a été effacé."
A_E_PARTITION='partition CLAVARIUM introuvable'
A_E_SETTINGS='réglages : %s'
A_E_TZ='fuseau horaire inconnu : %s'
A_E_CONFIRMED='aucun disque confirmé'
A_E_ONE_DISK='il faut exactement un disque interne (trouvés : %s)'
A_NONE='aucun'
A_E_NOT_CONFIRMED="le disque %s n'est pas celui confirmé"
A_DISK='disque : /dev/%s ; mode : %s'
A_WRITTEN="configuration écrite, installation d'Ubuntu (environ 15 min)"

F_TITLE='Clavarium : installation'
F_DURATION='Environ 30 min encore (45 min en tout), ne débranchez pas.'
F_FAILED='ÉCHEC : %s'
F_DETAILS='Détails : %s. Redémarrez pour réessayer.'
F_SETTINGS='réglages : %s'
F_NETWORK='Attente du réseau ...'
F_ALREADY='Clavarium est déjà en ligne (%s).'
F_E_DOWNLOAD="téléchargement de l'installateur"
F_E_INSTALL='installation de Clavarium'
F_INSTALLED='Clavarium installé en %s min.'
F_LOCAL='%s (sur cette machine seulement : mode essai)'
F_E_ONLINE='mise en ligne'
F_CODE="Tapez maintenant le code d'invitation (8 caractères)."
F_CODE_ENTER='(Entrée sans code : cette machine installe elle-même le relais %s) : '
F_RELAY_FAILED="La mise en place du relais n'a pas abouti. Réessayez."
F_CODE_FAILED="Ce code n'a pas marché. Réessayez (ou demandez-en un nouveau)."
F_READY='Clavarium est prêt'
F_ADDRESS='Adresse : %s'
F_OTHERS='Autres opérateurs à ajouter dans Réglages : %s'
