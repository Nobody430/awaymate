# Awaymate ✈️

[English](README.md) · [Deutsch](README.de.md) · **Français** · [Italiano](README.it.md) · [Español](README.es.md)

**Site :** <https://awaymate.ranobody.workers.dev> · **Essayer :** [TestFlight](https://testflight.apple.com/join/daXXhRkg)

Un compagnon de vol et de voyage pour iPhone (SwiftUI, iOS 17+). Pas d'abonnement ni de service central : chacun utilise
ses propres clés API et peut gérer ses voyages sur son appareil. Si tu veux, tu peux aussi faire tourner ton propre petit serveur push.

L'app est disponible en allemand, anglais, français, italien et espagnol.

> **À propos du nom :** l'app s'appelait auparavant *Skylog*. Les dossiers, la cible Xcode, le bundle ID
> (`com.nobody430.skylog`) et les adresses des serveurs (`skylog-push`, `skylog-relay`) gardent l'ancien nom pour que
> les installations et les données existantes continuent de fonctionner.

- [L'app en un coup d'œil](#lapp-en-un-coup-dœil)
- [Vols](#vols)
- [Notifications, Activité en direct et widgets](#notifications-activité-en-direct-et-widgets)
- [Voyages](#voyages)
- [Hébergements et autres réservations](#hébergements-et-autres-réservations)
- [Itinéraires et courses pour s'y rendre](#itinéraires-et-courses-pour-sy-rendre)
- [La carte "Maintenant"](#la-carte-maintenant)
- [Journal de camping-car](#journal-de-camping-car)
- [Statistiques](#statistiques)
- [La carte à gratter](#la-carte-à-gratter)
- [Import d'e-mails](#import-de-mails)
- [Partager avec la famille et les amis](#partager-avec-la-famille-et-les-amis)
- [Connecteur pour assistants IA](#connecteur-pour-assistants-ia)
- [Réglages](#réglages)
- [Premiers pas](#premiers-pas)
- [Clés et services](#clés-et-services)
- [Ton propre serveur push](#ton-propre-serveur-push-facultatif)
- [Fraîcheur des données](#fraîcheur-des-données)
- [Où se trouve l'IA](#où-se-trouve-lia)
- [Confidentialité](#confidentialité)
- [Compiler l'app toi-même](#compiler-lapp-toi-même)
- [Organisation du code](#organisation-du-code)
- [Limites](#limites)
- [Build](#build)
- [Relais](#relais)
- [Sécurité](#sécurité)
- [Soutenir](#soutenir)
- [Licence](#licence)

## L'app en un coup d'œil

Awaymate a quatre onglets en bas :

| Onglet | À quoi il sert |
|---|---|
| **Voyages** | les vols, hébergements et trajets qui vont ensemble, sous forme d'une chronologie par voyage, avec liste de bagages, checklist pour la maison et infos pays. Si un voyage est en cours aujourd'hui, il s'ouvre directement. |
| **Vols** | tous les vols, les prochains en premier, avec le statut en direct. Touche un vol pour ouvrir sa page. Le **+** ajoute un vol. |
| **Statistiques** | ce que tout cela donne au total, dans le style d'un tableau des départs, avec la carte à gratter des pays où tu es allé. |
| **Réglages** | sources de données et clés, boîte mail, notifications, partage, connecteur, profil, export des données. |

Deux choses fonctionnent partout dans l'app : **secouer le téléphone** ouvre la [carte « Maintenant »](#la-carte-maintenant), et les fichiers
partagés vers Awaymate depuis d'autres apps (PDF, images, cartes Wallet) sont joints à un vol ou lus comme une réservation.

L'app a deux modes. Le **mode simple** ne demande ni configuration ni clés ; le **mode nerd** ajoute les données en direct de sources payantes,
l'import d'e-mails et les fonctions du serveur. Voir [Premiers pas](#premiers-pas).

## Vols

### Ajouter un vol

- **Par numéro de vol et date** (mode nerd, ou avec une invitation) : l'app recherche le vol. Un numéro
  exploité en plusieurs tronçons le même jour (p. ex. ZRH→GRU et GRU→EZE) affiche chaque tronçon au choix.
- **À la main** (toujours) : saisis la ville, choisis l'aéroport, entre les horaires. Les noms de villes allemands sont compris
  (« Mailand », « Genf »).
- **Depuis le calendrier de l'iPhone :** les entrées qui contiennent un numéro de vol sont proposées à l'import. Une entrée avec les deux
  aéroports est reprise telle quelle ; les autres sont vérifiées auprès de la source de données de vol.
- **Depuis des e-mails :** voir [Import d'e-mails](#import-de-mails).
- **Depuis un texte collé ou un PDF :** les confirmations de réservation sont lues de la même façon que les e-mails.
- **Depuis un export JSON** de cette app.

Deux entrées pour le même vol sont reconnues et fusionnées en une seule ; les notes, le siège et le code de réservation sont conservés.

### La page du vol

La page montre ce qui compte dans la phase en cours et garde le reste derrière « Afficher plus » :

| Phase | Ce qui est en haut |
|---|---|
| Avant le jour du voyage | horaires, réservation, documents, le voyage auquel le vol appartient |
| Le jour du voyage | quand partir, terminal, porte, comptoir d'enregistrement, l'avion à l'arrivée, conditions à l'aéroport |
| En vol | position en direct sur la carte, arrivée estimée, altitude et vitesse |
| Après l'atterrissage | tapis à bagages, le chemin vers l'hébergement |

Toujours affichés : le statut, le retard, et les horaires prévus / attendus / réels à l'**heure locale de l'aéroport**.

Détails de la page :

- **Statut** avec un « Roulage » distinct entre le départ de la porte et le décollage ; « Décollé » seulement une fois l'avion en l'air. Un
  statut ne revient jamais en arrière parce qu'une source plus lente annonce encore le précédent.
- **Porte, terminal, comptoir d'enregistrement, tapis à bagages.** Les portes sont vérifiées auprès d'une deuxième source peu avant
  le départ ; une remarque apparaît quand les sources ne sont pas d'accord.
- **« Horaires détaillés » :** départ de la porte, roulage, décollage, atterrissage, arrivée à la porte, durée du vol.
- **« Où est mon avion ? » :** le vol d'arrivée de l'avion et les vols précédents, avec une estimation pour savoir s'il reste
  assez de temps pour la rotation. Un appui sur la carte montre cet avion en direct sur une carte géographique, avec la distance qu'il lui reste jusqu'à ton aéroport (réseaux de position gratuits, actualisé toutes les 20 secondes).
- **Carte de correspondance** avec le temps de transfert et un avertissement quand ça devient serré.
- **Position en direct.** Les positions invraisemblables (loin de la route, ou la valeur de remplacement 0°/0°) ne sont pas dessinées ; l'avion est
  alors affiché à sa position estimée, tandis que l'altitude et la vitesse restent visibles.
- **Journal des modifications** par vol : chaque changement de porte, d'horaire et de statut avec son heure.
- **« Gérer la réservation » :** copie le code de réservation et ouvre une recherche de la page de réservation de la compagnie.
- **Documents :** carte d'embarquement, confirmation de réservation, n'importe quel PDF ou image. Le jour du voyage, ils apparaissent en haut sous
  « Ouvrir la carte d'embarquement ». Ils restent uniquement sur l'iPhone et disparaissent avec le vol quand tu le supprimes ; si un vol
  est modifié, ils suivent le nouveau vol.
- **Infos sur la destination :** heure locale, décalage horaire, météo à l'arrivée, taux de change, prises électriques. Le
  taux de change part de ta monnaie : celle de la région de l'iPhone, ou celle choisie dans Réglages → Domicile.
- **Conditions à l'aéroport de départ :** météo à l'heure du départ et retards signalés (légers / importants, avec la raison).
- **Train et bus** depuis et vers ton arrêt de domicile (Suisse).
- **Indemnisation selon le règlement UE 261/2004 :** une évaluation et un texte de réclamation en allemand ou en anglais. Si la distance du vol n'est pas connue, l'app indique la fourchette (250 à 600 €) au lieu d'un montant fixe.
- **Modifications de réservation :** quand un nouvel e-mail remplace un vol, l'app demande « remplace le vol … – remplacer ? ».
- **Une annulation erronée** s'annule sur la page du vol : ⋯ → « Finalement pas annulé » interroge de nouveau la
  source de données. Si les données de vol annoncent de nouveau comme prévu un vol considéré comme annulé, l'app te le dit
  au lieu de le faire revenir en silence.

## Notifications, Activité en direct et widgets

- **Changements :** changement de porte, nouvelle heure de départ (y compris les retards qui s'allongent peu à peu et ceux que les données de vol ne montrent que dans l'heure d'arrivée), avion à l'arrivée parti / atterri / en retard,
  décollage, atterrissage, tapis à bagages, annulation.
- **Rappels :** 3 h et 45 min avant le départ (le second attend tant que ton avion est encore en approche), 20 min avant l'atterrissage, « en route vers l'hébergement » après l'atterrissage, et « il est temps de
  partir à l'aéroport » 20 minutes avant de devoir te mettre en route (dès que le trajet depuis l'hébergement est connu).
- **Trois jours avant un voyage**, un rappel indique ce qui reste à faire sur la liste de bagages et la checklist pour la maison.
- **Les rappels suivent le plan.** Supprimer un vol supprime tous ses rappels, y compris les deux qui concernent
  l'hébergement. Ajouter, modifier ou supprimer un hébergement replanifie les rappels d'hébergement de tous les vols à
  venir, pour qu'aucun ne mentionne un hébergement qui n'existe plus. À chaque démarrage, l'app retire les rappels dont
  le vol n'existe plus, est terminé ou a été annulé ; leur nombre figure dans le journal de diagnostic.
- **Activité en direct** sur l'écran verrouillé et dans la Dynamic Island : compte à rebours, porte, retard par aéroport, avion à l'arrivée.
  Elle peut démarrer toute seule quatre heures avant le départ.
- **Widgets :** écran d'accueil (petit, moyen) et écran verrouillé (une ligne au-dessus de l'horloge, un bloc en dessous). Il y en a deux : **Prochain vol** (compte à rebours, porte, statut) et **Compte à rebours du voyage** – combien de jours avant le prochain voyage et, pendant un voyage, à quel jour tu en es (« Jour 17 sur 42 ») avec une barre de progression ; sur l'écran verrouillé aussi sous forme de petit anneau.

Sans ton propre serveur, les mises à jour arrivent quand l'app est ouverte ou quand iOS la laisse tourner en arrière-plan (« mode
voyage »). Avec [ton propre serveur push](#ton-propre-serveur-push-facultatif), elles arrivent tout de suite.

## Voyages

Un voyage est une période avec un nom. Chaque vol, hébergement et trajet dont les dates tombent dans cette période en fait partie ; rien n'est à
attribuer à la main.

- **Les voyages se créent tout seuls.** Les vols qui vont ensemble deviennent un voyage : un nouveau vol prolonge le voyage en cours quand il
  part de là où le dernier a atterri. D'autres suggestions sont listées en haut de l'onglet Voyages ; le **+** crée un voyage
  à la main. Un voyage que tu supprimes ne revient pas tout seul ; seul un nouveau vol en crée un à nouveau.
- **La chronologie** (« Déroulement ») montre vol, hébergement, vol, hébergement … dans l'ordre. Entre deux étapes, elle montre le chemin depuis la
  précédente (aéroport → hébergement, hébergement → hébergement, hébergement → aéroport) avec les temps en transports publics, en taxi et à pied. Pendant le voyage, ce qui est passé est replié (« Afficher les entrées passées » le fait revenir), et la page défile jusqu'à ce qui vient ensuite.
- **Remarques :** nuits sans hébergement, hébergements qui se chevauchent, autre aéroport pour le vol suivant, arrivées très tardives ou très
  matinales, passeport qui expire dans les six mois. Les trains, bus et ferries comptent comme couverture pour une nuit. Coche une remarque lue et elle disparaît ; « Afficher les alertes lues » la fait revenir.
- **Notes :** texte libre par voyage, replié par défaut, avec gras, italique et liens.
- **Plan de voyage et lieux :** un plan jour par jour de visites, repas et activités. Ton assistant l'écrit via le
  connecteur, avec le nom et l'adresse de chaque lieu ; tu peux aussi ajouter des lieux toi-même en les cherchant.
  - **Aujourd'hui en haut :** les points du jour, le plus proche d'abord, chacun avec la distance depuis ta position et
    des boutons **Uber**, **Itinéraire** et **Voir** (ouvre Google Maps sur ce lieu). « Aujourd'hui » sur un autre point le ramène à aujourd'hui ; un balayage le
    déplace vers un autre jour ou le supprime. Ce qui est fait est coché et descend à la fin.
  - **L'emplacement d'un lieu vient de la carte, jamais de l'assistant.** L'iPhone cherche chaque point par son nom et
    son adresse, près de l'hébergement du jour ou, à défaut, dans la même partie du monde ; quelques-uns à la fois, un
    long plan se remplit donc en quelques secondes. La ligne sous le point montre ce que la carte a trouvé ; c'est là que va
    la course. Un lieu inconnu de la carte n'a pas de bouton Uber mais « Lieu introuvable – touche pour chercher », où
    tu choisis le bon résultat.
  - **Tout n'est pas un lieu.** Le plan contient aussi des choses à faire et des rappels (type « task » ou « note »,
    ajoutés par l'assistant ou avec « Ajouter une tâche »). Ils se cochent et se déplacent comme le reste mais ne sont
    pas cherchés sur la carte. Seul ce qui a une adresse, ou qui est une visite, un repas, une boutique ou une sortie,
    est recherché.
  - Quand l'assistant réécrit le plan, les points qui gardent leur titre gardent leur coche et leur lieu.
  - La [carte "Maintenant"](#la-carte-maintenant) liste les lieux du jour encore à faire, chacun avec un bouton Uber ; toucher le nom ouvre le lieu dans Google Maps, et le cercle devant le coche (comme dans le programme ; toucher à nouveau annule).
- **Liste de bagages :** groupée par catégorie (documents, santé, technique, vêtements, hygiène, divers), avec la progression. Les éléments
  marqués « par jour » sont comptés selon la durée du voyage. « Tout est emballé » coche tout d'un seul geste. Un PDF imprimable
  a des cases à cocher. Les nouveaux voyages démarrent avec ta liste personnelle tirée du profil de voyage.
- **Avant le départ :** une checklist pour la maison (courrier, plantes, congélateur, ordres permanents …) en trois groupes (tôt, dans la
  semaine qui précède, le jour même). Elle s'allonge avec la durée du voyage et pour les voyages à l'étranger ; aussi en PDF.
- **Infos pays :** pour chaque pays du voyage, numéros d'urgence, prises électriques, monnaie et taux, décalage horaire,
  pourboire. Tout fonctionne hors ligne, sauf le taux.
- **Durée du voyage** en jours et en nuits, pour compter les médicaments et les vêtements. Le premier et le dernier jour d'un voyage sont des jours du calendrier : ils restent les mêmes quand tu changes de fuseau horaire. Un vol fait partie du voyage pendant les jours duquel il décolle – c'est le jour à l'aéroport de départ qui compte.
- **Plan du jour du voyage :** être à l'aéroport, dépose des bagages, embarquement, départ, atterrissage, bagages, avec une marge automatique.
- **Partage :** une page de voyage en direct (avec ton propre serveur) et un fichier calendrier (.ics) pour les personnes qui n'utilisent pas l'app. La page du voyage montre où tu es (le jour d'un changement d'hébergement, l'ancien compte jusqu'au départ du vol, sans vol jusqu'à midi) et où en est le voyage, les chiffres en un coup d'œil, les vols partagés sur une carte (chargée seulement quand on la touche, car elle vient d'autres fournisseurs ; de même sur la page d'un vol) et le voyage jour par jour ; ce qui est passé se replie morceau par morceau (aussi le vol du jour une fois atterri et l'hébergement que tu as quitté). D'un hébergement elle montre le nom et la ville, jamais l'adresse ni le code de porte. Elle s'affiche dans la langue du navigateur (en anglais si ce n'est aucune des cinq) ; en bas, on peut changer de langue.
- **En parler avec un assistant :** un bouton sur la page du voyage ouvre Claude, ChatGPT ou Gemini (au choix) avec un bref résumé du voyage : dates, vols, noms et lieux des réservations, jamais de codes, d'adresses ni de notes. La discussion se déroule dans l'app de l'assistant avec ton compte là-bas ; Awaymate n'a besoin d'aucune clé pour cela. Claude et ChatGPT reçoivent le résumé comme premier message, pour Gemini il est dans le presse-papiers, à coller. Tu peux enregistrer le lien de la discussion pour chaque voyage : le bouton rouvre alors la même discussion (conservé uniquement sur ce téléphone).

### Profil de voyage

Dix questions sur les médicaments, les allergies, les aides, les appareils et ce qui ne doit jamais manquer, auxquelles tu réponds en tapant ou à la
voix. Des réponses découle la liste des choses qui vont sur chaque liste de bagages ; les chargeurs et les câbles sont ajoutés pour
les appareils cités. Le profil contient aussi la date d'expiration du passeport et un texte libre « à propos de moi ». Il peut être rempli
à la main ou par ton assistant via le connecteur.

## Hébergements et autres réservations

Une réservation est un hébergement (hôtel, appartement), une voiture de location, un train, un bus, un ferry ou une activité. Les réservations viennent des e-mails,
d'un PDF partagé, de ton assistant, ou sont saisies à la main dans un voyage (« Ajouter un hébergement ou une réservation »).

- **Modifier :** touche une réservation pour ouvrir sa page : nom, lieu, adresse, dates, code de réservation, plateforme, lien vers la réservation.
  Balaye pour supprimer.
- **Une réservation saisie deux fois :** l'app fusionne les doublons en un seul. Deux entrées sont identiques quand elles ont le même
  code de réservation et que leurs dates se touchent, quand le nom et le lieu correspondent avec une arrivée à un jour d'écart au plus, ou quand un hébergement
  a exactement la même arrivée et le même départ dans la même ville et que les noms partagent un mot caractéristique (un e-mail porte
  le titre original de l'annonce, un autre un titre traduit). Deux codes de réservation différents sont deux réservations (deux nuits réservées l'une après l'autre, un billet aller
  et un billet retour) – sauf pour un hébergement aux mêmes nuits exactement : le numéro propre de l'hôtel à côté de celui du portail. Si un mail ultérieur déplace un hébergement ou une voiture de location à de tout autres dates, l'entrée existante suit au lieu qu'une deuxième apparaisse – si le mail cite le code de réservation et qu'une seule entrée y correspond.
- **Note d'accès :** comment entrer – code de porte, boîte à clés, remarque de l'hôte. Elle est affichée en grand sur la page de la
  réservation et sur la [carte « Maintenant »](#la-carte-maintenant). Elle ne fait jamais partie de la page de voyage partagée.
  Elle est conservée dans le trousseau de l'iPhone, pas dans le fichier des réservations de l'app ni sur le serveur push.
  Le texte ne peut pas être sélectionné ; « Copier l'accès » le copie de façon qu'il reste sur ce téléphone et
  disparaisse après dix minutes. Le code lui-même n'apparaît qu'après Face ID (ou le code de l'iPhone) et reste visible cinq minutes ou jusqu'à ce que tu quittes l'app ; cela se désactive dans les Réglages. Sur un iPhone sans code, il reste masqué et l'app explique pourquoi.
- **Carte d'adresse :** nom et adresse en grand, à montrer à un chauffeur ; fonctionne sans connexion.
- **Météo :** pour chaque hébergement, la prévision de ses jours en mots (« 16 à 29 degrés, presque pas de pluie ») et jour par jour.
- **Calendrier :** les hébergements et les vols peuvent être inscrits dans le calendrier de l'iPhone et y sont tenus à jour. Si deux
  de tes appareils écrivent dans le même calendrier, le second reprend l'entrée déjà présente au lieu d'en créer un doublon.

## Itinéraires et courses pour s'y rendre

Chaque itinéraire et chaque course part de **là où le téléphone se trouve à l'instant**, pas de là où le plan dit que tu devrais être.

- **App de cartes :** Google Maps ou Apple Plans, au choix dans les réglages ; Google Maps est le choix par défaut quand il est installé.
- **Itinéraire :** depuis la page d'un hébergement, depuis la chronologie ou depuis la carte « Maintenant ».
- **Uber :** la destination n'est remplie que lorsqu'elle est certaine. Pour un hébergement avec une adresse, l'appartement et l'étage
  (« Depto 808 ») sont retirés, l'adresse de la rue est recherchée, et le résultat n'est utilisé que si la carte renvoie exactement cette
  rue et ce numéro. Sinon, Uber s'ouvre sans destination, l'adresse est dans le presse-papiers et une
  notification te dit de la coller. Un hébergement sans adresse ne propose aucune course. Le journal de diagnostic note
  si la carte a confirmé la destination, pas l'adresse elle-même.
- **Bolt, Cabify, DiDi, inDrive, FREE NOW :** ouverts avec l'adresse de destination dans le presse-papiers. Toucher un trajet dans la chronologie (vers l'aéroport, vers l'hébergement) propose aussi l'itinéraire et toutes les applis de VTC ; un vol qui ne porte que les codes d'aéroport reçoit l'emplacement de l'aéroport depuis la liste intégrée ou, s'il n'y figure pas, depuis les données de vol en direct (FlightAware ou AeroDataBox, une fois par aéroport).
- **Le bouton Taxi** du programme, de la carte « Maintenant » et du menu d'un hébergement les propose tous ; Uber reçoit la
  destination, les autres l'adresse à coller.
- **Quand partir** pour l'aéroport : l'heure de départ moins le temps que tu as choisi de passer à l'aéroport, moins le trajet depuis l'hébergement,
  moins dix minutes de réserve.
- **Un coup d'œil au lieu :** « Voir » sur un lieu du programme, ou « Voir dans Google Maps » dans le menu d'un hébergement
  (appui long), ouvre Google Maps sur ce lieu – photos, horaires, avis.

## La carte "Maintenant"

Secoue le téléphone quand l'app est ouverte, et une carte montre ce qui est prévu à l'instant :

| Situation | La carte montre |
|---|---|
| Un vol dans les prochaines 24 heures | heure de départ, porte et terminal en grand, statut |
| Un vol en l'air | heure d'atterrissage, tapis à bagages s'il est connu |
| Atterri depuis moins de quatre heures | tapis à bagages en grand, et l'hébergement où tu arrives après ce vol |
| Pas de vol, mais un hébergement aujourd'hui | l'hébergement du jour |

Pour un hébergement, la carte montre la note d'accès en grand (avec « Copier l'accès »), l'adresse, et des boutons pour Uber et pour un itinéraire depuis
l'endroit où tu es. Si rien n'est prévu, secouer ne fait rien.

iOS ne laisse aucune app remarquer une secousse quand elle n'est pas à l'écran. Pour cela, il y a l'action **« Afficher maintenant »** dans
l'app Raccourcis : mets-la sur le bouton Action ou sur un double toucher au dos du téléphone
(Réglages → Accessibilité → Toucher → Toucher le dos de l'appareil) et la carte s'ouvre depuis n'importe où. Le lien `awaymate://now` fait la même chose.

## Journal de camping-car

Pour les voyages en camping-car, où il n'y a pas d'e-mails de réservation à lire.

- **« Cette nuit ici »** (Voyages → **+** → « Cette nuit ici (camping) » ; une fois la première nuit enregistrée, un grand bouton en haut de
  l'onglet Voyages) : l'app prend la position du téléphone, propose un lieu et un nom, et enregistre la nuit comme camping,
  aire de camping-car ou camping sauvage, avec une note facultative.
- **Rester sur place :** si le téléphone est encore à moins de 300 mètres de l'endroit de la nuit dernière, l'entrée est prolongée d'une nuit
  au lieu d'en créer une nouvelle.
- **Le trajet :** de l'endroit précédent au nouveau, l'app demande à la carte l'itinéraire en voiture et enregistre
  les kilomètres et la durée. C'est l'itinéraire que la carte propose, pas celui réellement parcouru ; les détours ne sont pas inclus.
- **Début du voyage :** la première nuit d'un voyage demande d'où tu es parti, pour que la première étape compte. Le lieu est
  mémorisé pour le prochain voyage.
- **Le voyage :** les nuits appartiennent au voyage qui couvre ce jour ; s'il n'y en a pas, l'app en crée un (« En voyage
  novembre 2026 ») et le prolonge nuit après nuit.
- **Terminer un voyage :** « Terminer le voyage en camping » clôt le voyage à la dernière nuit enregistrée ; la prochaine nuit enregistrée commence un
  nouveau voyage. Un voyage se termine aussi tout simplement quand plus aucune nuit n'est enregistrée.
- **Dans le voyage :** une section « Camping » résume les nuits, les lieux et les kilomètres, liste chaque lieu pour l'ouvrir et le modifier,
  supprime d'un balayage et ajoute une nuit à la main pour un jour passé.
- **Dans les statistiques :** nuits par type de lieu, pays, kilomètres parcourus, étape la plus longue et étape moyenne.

Les nuits ajoutées à la main n'ont pas de position enregistrée : aucun trajet n'est calculé pour elles et elles n'allument aucun pays sur la carte.

## Statistiques

L'onglet Statistiques a deux parties, entre lesquelles tu bascules en haut, dans le style d'un tableau des départs. Les pastilles d'année et « Compter
les prévus » s'appliquent aux deux.

**Vols**

| Section | Ce qu'elle montre |
|---|---|
| Nombre | nombre de vols sur des palettes à volets |
| Carte à gratter | voir [La carte à gratter](#la-carte-à-gratter) |
| Distance | kilomètres, temps passé en l'air, tours de la Terre, part du chemin vers la Lune |
| Records | vol le plus long et le plus court, aéroport le plus au nord / au sud / à l'est / à l'ouest, le plus de vols en un jour, retard le plus long |
| Pays | codes de pays sous forme de tampons, aéroports, et – avec une année choisie – les pays nouveaux cette année-là |
| Habitudes | jour de la semaine préféré, part des départs le matin / en journée / le soir / la nuit, vols par mois de l'année |
| Les plus fréquents | compagnies, aéroports, routes |
| Ponctualité | part des arrivées avec moins de 15 minutes de retard, temps perdu en retards, la compagnie la plus ponctuelle (empruntée au moins trois fois) |
| Avions | nombre de types, le même avion (par immatriculation) emprunté plus d'une fois, types les plus fréquents |
| Rétrospective | une image des principaux chiffres à partager |

Les vols annulés ne comptent jamais. Un vol appartient à l'année en cours à l'aéroport de départ.
Pour les vols sans horaires connus, le temps passé en l'air est estimé à partir de la distance.

**En voyage**

| Section | Ce qu'elle montre |
|---|---|
| Nombre | nuits passées ailleurs sur des palettes à volets |
| Logements | nombre, part de l'année choisie, durée moyenne, séjour le plus long, nuits par mois |
| Réservé via | nuits par plateforme de réservation |
| Villes | villes par nombre de nuits |
| En camping-car | voir [Journal de camping-car](#journal-de-camping-car) |
| Voyages | nombre de voyages, voyage le plus long |
| Au sol | trajets en train, trajets en bus, ferries, jours de voiture de location |
| Ce qui est compté | chaque entrée comptée, à ouvrir pour la corriger ou la supprimer |

Seuls les hébergements et les trajets qui **se situent dans l'un de tes voyages** sont comptés. Les e-mails apportent aussi des réservations d'autres personnes ou
des réservations jamais utilisées ; hors d'un voyage, elles étaient invisibles et ne pouvaient pas être corrigées, donc elles ne comptent plus.

**La rétrospective de l'année**

À partir du 1er décembre, une bannière « Ton année de voyage … » figure en haut de l'onglet Statistiques. En janvier, elle montre
l'année qui vient de se terminer, et pour toute année antérieure elle apparaît dès que tu choisis la pastille de cette année. Elle
ouvre une série de cartes en plein écran à parcourir : touche à droite pour la suivante, à gauche pour la précédente, glisse vers le
bas pour fermer.

| Carte | Ce qu'elle montre |
|---|---|
| Début | l'année, premier et dernier vol |
| Vols | nombre de vols, combien sont encore prévus, mois le plus chargé, le plus de vols en un jour, vols par mois |
| Distance | kilomètres, temps passé en l'air, moyenne par vol, kilomètres par jour de l'année, vols de plus de 4000 km |
| Autrement dit | la distance en comparaisons : tours de la Terre, à pied, à vélo, la station spatiale, la Lune ou des marathons |
| Trajets | les trajets et les aéroports de l'année sur la carte de points |
| Au-dessus des nuages | le temps passé en l'air en matchs de foot, longs-métrages, nuits de sommeil et en part de l'année |
| Pays | nombre de pays, leurs codes en tampons, les pays nouveaux cette année-là, continents |
| Voyage dans le temps | de combien d'heures l'horloge a été avancée et reculée, le plus grand saut, ce qu'il en reste au final |
| Records | vol le plus long et le plus court, aéroport le plus au nord / au sud / à l'est / à l'ouest, plus grand retard |
| Curiosités | départ le plus matinal et le plus tardif, plus longue pause au sol, départs avant 7 h, vols de nuit, week-end, vendredi 13 |
| Le plus souvent | compagnie, aéroport, trajet, type d'avion, jour préféré |
| Ponctualité | part des arrivées avec moins de 15 minutes de retard, temps perdu à cause des retards, plus grand retard |
| Empreinte | le CO₂ des vols en estimation grossière (CO₂ seul, un siège en classe économique), comparé à des arbres, un trajet en voiture et des cheeseburgers |
| En voyage | nuits hors de chez toi, part de l'année, voyages, voyage le plus long, séjour le plus long, villes, nuits en camping-car |
| Ton profil de voyageur | ce que l'année dit de toi, par exemple lève-tôt, oiseau de nuit, pro du long-courrier ou explorateur |
| Résumé | les principaux chiffres de l'année sur une seule carte |

Les cartes de comparaisons se terminent par une phrase qui peut changer d'une année à l'autre.

La rétrospective porte sur l'année entière : les vols et les nuits **encore prévus comptent toujours**, quel que soit le réglage
de « Compter les prévus » ; les vols annulés jamais. Une carte est omise quand il n'y a rien à en dire (la ponctualité, par exemple,
demande trois vols aux horaires connus). Chaque carte peut être partagée sous forme d'image au format d'un écran de téléphone
(1080 × 1920).

## La carte à gratter

Le monde sous forme d'une grille de points, en haut des statistiques de vol. Chaque pays où tu es allé est allumé.

- **Tout seuls** s'allument les pays de tes vols (selon le filtre d'année) et ceux des nuits en camping-car enregistrées
  à une position.
- **À la main :** touche un pays ; son nom apparaît avec le bouton « J'y suis allé ». C'est pour les pays où aucun vol de
  l'app ne mène. Une marque peut être retirée. Les marques faites à la main sont toujours allumées, quelle que soit l'année choisie.
- **Depuis une liste :** « Choisir les pays dans la liste » ouvre tous les pays par continent, avec un champ de recherche –
  plus simple que de viser un petit pays sur la carte. Les pays déjà allumés par tes vols et tes nuits sont cochés et le restent.
- **Depuis Google Maps :** « Reprendre depuis Google Maps » lit un export de Vos trajets de Google Maps (Google Maps →
  photo de profil → Paramètres → Contenu personnel → Exporter les données de vos trajets → enregistrer dans Fichiers) et propose les pays
  trouvés. Seuls les lieux où tu as séjourné sont utilisés, pas les chemins entre eux, donc un vol n'allume pas les pays qu'il
  a survolés. Le fichier est lu sur le téléphone et n'est pas conservé.
- Les routes sont des lignes pointillées, les aéroports de petits carrés, les lieux enregistrés des anneaux, un vol en l'air un point lumineux.
- Sous la carte : « x sur 195 pays » avec la part du monde, et les continents.
- Un double toucher bascule entre le monde entier et la partie où se trouvent tes données.

## Import d'e-mails

En mode nerd, avec une boîte mail connectée :

- **Boîte mail :** n'importe quelle boîte mail via IMAP (adresse et mot de passe ; Gmail, iCloud et Yahoo avec un mot de passe d'application), ou connexion
  avec un compte Microsoft. Les e-mails sont seulement lus, jamais modifiés ni marqués comme lus.
- **Ce qui est trouvé :** les vols (confirmations, modifications, annulations, e-mails d'enregistrement, cartes d'embarquement) et les réservations
  (hébergements, voitures de location, trains, bus, ferries, activités).
- **Les réservations de qui :** si ton nom est saisi, seules les réservations où tu es passager ou hôte sont reprises ; les e-mails transférés
  adressés à quelqu'un d'autre sont laissés de côté.
- **Seul ce qu'un prestataire confirme compte.** Les e-mails que tu as écrits toi-même (envoyés, brouillons) ne sont pas
  lus, et un e-mail qui ne fait que demander quelque chose – une demande de modification, un message à une assurance –
  n'est ni une réservation ni une annulation.
  Avec un compte Microsoft, le dossier du courrier indésirable est lui aussi laissé de côté, et la vérification
  automatique ignore aussi les e-mails supprimés.
- **Sans clé IA**, seuls les vols sont reconnus, gratuitement. **Avec une clé IA** (Claude ou OpenAI), le texte des
  e-mails qui ressemblent à du voyage est lu par l'IA, qui trouve aussi les hébergements et les trajets. Les noms sont repris tels qu'ils sont écrits, pas traduits.
- **L'accès :** avec une clé IA, l'app trouve l'accès d'un hébergement (code de porte, boîte à clés) dans le mail de
  réservation. Elle ne l'enregistre jamais d'elle-même : il attend sur l'hébergement comme proposition (« Tiré d'un
  e-mail ») jusqu'à ce que tu l'aies vu et confirmé avec « Enregistrer la note » – un e-mail peut venir de n'importe
  qui. Le texte du mail part, code compris, vers le fournisseur d'IA que tu as choisi.
- **Les mails ne peuvent pas simplement supprimer ou modifier :** un code de réservation ne compte que s'il figure dans
  le mail lui-même. Un mail d'annulation n'annule un vol ou ne retire un hébergement que s'il cite le code de cette
  réservation ; sans ce code, tu reçois une notification qui te dit de vérifier auprès de la compagnie (c'est pareil pour un vol sans code de réservation enregistré, par exemple saisi à la main ; un vol repris d'un e-mail garde le code de cet e-mail). Un hébergement
  avec une note d'accès est marqué comme annulé, jamais retiré. Un mail de changement ne remplace un vol qu'avec le code
  de réservation complet et identique, et un mail ultérieur ne modifie les dates ou le nom d'un hébergement enregistré
  qu'avec le code identique – sinon il ne fait que compléter ce qui était vide. Un mail avec un autre code de réservation pour exactement le même
  hébergement est noté : si le code enregistré est annulé plus tard, l'hébergement reste sous le nouveau code (tu as
  réservé à nouveau), et la notification le dit. Un hébergement réservé à nouveau après son annulation arrive comme une
  nouvelle réservation. L'annonce d'une annulation ou d'une
  modification n'est crue que si elle vient d'un mail que l'IA a lu séparément, pas d'un mail lu avec d'autres.
- **Vérification automatique** en arrière-plan, et un bouton qui vérifie tout de suite ou relit les 30 derniers jours (ce
  qui fait aussi revenir un vol que tu as supprimé par erreur). Une boîte mail très pleine est lue par étapes : d'abord
  les 250 e-mails les plus récents, les plus anciens aux vérifications suivantes, jusqu'à ce qu'il n'en reste plus.
- **Robustesse :** un e-mail illisible ne bloque pas les autres ; un e-mail qui a échoué deux fois n'est pas renvoyé.

## Partager avec la famille et les amis

- **Message de statut** pour un vol, sous forme de texte.
- **Plan de vol ou de voyage en PDF.**
- **Fichier calendrier** (.ics) d'un voyage.
- **Lien de statut** (avec ton propre serveur) : une page dans le navigateur, sans app, dans la langue du destinataire : horaires
  avec retard, porte, terminal, tapis à bagages, carte en direct avec la position de l'avion, et altitude, vitesse et distance
  restante pendant le vol. En dessous figure l'**historique** : chaque notification que le serveur a envoyée pour ce vol
  (porte, nouvelle heure de départ, embarquement, départ de la porte, décollage, atterrissage, tapis à bagages, annulation),
  avec son heure, la plus récente en premier. Le lien ne peut pas être deviné, peut être révoqué, prend fin quand tu supprimes le vol, et
  expire de lui-même un jour après l'atterrissage.
- **Lien de voyage** (avec ton propre serveur) : une seule page pour tout un voyage avec au maximum 60 vols et hébergements au total dans l'ordre, l'endroit où
  le voyageur se trouve à l'instant, et la page en direct de chaque vol. Elle montre les noms, les villes et les dates des hébergements – pas
  d'adresses, de codes de réservation ni de notes d'accès. Le lien prend fin quand tu supprimes le voyage, et expire de
  lui-même un jour après le dernier jour du voyage.
- **Invitations** (avec ton propre serveur) : invite quelqu'un avec un lien (`awaymate://invite?…`). Son app recherche alors
  des vols, affiche le statut en direct et reçoit des notifications via ton serveur et tes clés, sans rien à configurer de
  son côté. Une limite mensuelle par personne protège ton quota ; une invitation peut être retirée.
  Le lien demande d'abord : l'app montre à quel serveur les vols iraient. Une invitation vaut pour trois téléphones au plus.
- **Synchronisation entre tes propres appareils** (avec ton propre serveur) : les vols, les voyages et les réservations restent
  identiques sur iPhone et iPad. Le profil personnel n'est synchronisé que si « Synchroniser aussi le profil personnel »
  est activé (désactivé par défaut, à régler sur chaque appareil). Les documents, les clés et les notes d'accès ne sont
  pas transférés.

## Connecteur pour assistants IA

Avec ton propre serveur et la synchronisation des appareils activée, Claude, ChatGPT ou un autre assistant peut travailler avec tes données de
voyage via un point d'accès MCP.

- **Désactivé tant que tu ne l'actives pas** (Réglages → connecteur). Tu définis un mot de passe du connecteur ; un assistant se connecte avec
  une seule fois (OAuth). Tu peux déconnecter tous les assistants à tout moment ; un nouveau mot de passe (10 à 200 caractères) fait la même chose. Même avec la synchronisation des appareils désactivée, cette page permet de désactiver le connecteur. Accorder davantage à un assistant (écriture, données personnelles) déconnecte
  aussi tout le monde : personne n'obtient de nouveaux droits sans se reconnecter. La page de connexion nomme les droits,
  y compris les données personnelles avec les données de santé.
- **Lecture :** voyages, vols, réservations avec leurs adresses, liste de bagages, checklist ; le profil seulement avec
  « partager les codes » et si le profil est synchronisé.
- **Écriture** (seulement si tu l'autorises) : ajouter, modifier et supprimer des réservations, des voyages et des vols ; écrire le plan de voyage ; cocher ou
  ajouter des éléments de la checklist et de la liste de bagages ; remplir le profil ; définir la note d'accès d'un hébergement. Modifier ou
  supprimer un voyage exige son nom exact ou son identifiant.
- **Les codes de porte restent sur tes appareils.** La note d'accès d'un hébergement est conservée dans le trousseau de
  l'iPhone, pas sur le serveur push ; avec le trousseau iCloud activé, Apple la transmet à tes autres appareils, chiffrée de
  bout en bout. Un code enregistré par un assistant est aussitôt chiffré sur le serveur avec une clé que seuls tes appareils peuvent
  ouvrir. Il ne s'applique pas tout seul : le téléphone envoie une notification, l'hébergement montre la proposition à
  côté de la note actuelle, et seul « Accepter » (puis l'enregistrement de l'hébergement) la reprend ; « Rejeter »
  l'écarte. Avant qu'un assistant puisse enregistrer un code, le téléphone doit avoir synchronisé une fois avec une
  version récente.
- **Codes de porte en écriture seule :** un assistant peut enregistrer ou remplacer la note d'accès d'un hébergement,
  mais jamais la lire – même avec « partager les codes ». Aucun outil ne la renvoie ; l'assistant voit seulement qu'une note attend le
  téléphone.
- Avec « Partager les codes », l’assistant voit aussi les codes de réservation, les notes, les programmes et les notes des listes. Il voit toujours les adresses. Pour lire ou modifier le profil, il lui faut l’autorisation correspondante et une copie du profil sur le serveur.
- **Règles fixes pour les lieux :** à la connexion, l'assistant apprend comment écrire les noms (exactement comme sur la réservation,
  non traduits), les villes (la ville seule) et les adresses (une ligne : rue et numéro, code postal s'il est connu,
  ville, pays ; pas de numéro d'appartement ni d'étage, jamais de coordonnées), pour que la carte trouve la bonne porte
  pour une course. Si une adresse ou le numéro manque, la réponse à l'assistant le signale.
- **Usages typiques :** « planifie trois jours à Lisbonne et mets ça dans mon voyage », « saisis cette réservation » avec une capture d'écran,
  « enregistre le code de porte de ce message avec mon hébergement ».
- Une modification arrive sur le téléphone à sa prochaine synchronisation. Quand le connecteur gagne de nouvelles capacités, déconnecte-le et reconnecte-le dans
  l'assistant et démarre une nouvelle conversation, car les assistants mémorisent la liste des outils.

- **Aide à la configuration :** l'assistant voit ce qui est configuré dans l'app – sous forme de oui/non, jamais une clé – et dispose des
  guides pas à pas ; il peut donc dire ce qui manque encore et t'accompagner pour le faire.

Détails : [`server/README.md`](server/README.md#connector-for-ai-assistants-mcp).

### Configurer l'app avec un assistant

**Le plus rapide :** envoie à n'importe quel assistant (ChatGPT, Claude, Gemini …) cette phrase : « Aide-moi à configurer
l'app Awaymate sur mon iPhone. Lis d'abord ce guide : https://awaymate.ranobody.workers.dev/setup.md ». Le guide commence par
l'installation via TestFlight et se trouve aussi sur le site, avec un bouton qui copie la phrase.

Sans serveur et sans le connecteur : donne à ton assistant le lien vers
[`docs/ASSISTANT-SETUP.md`](docs/ASSISTANT-SETUP.md) et dis « aide-moi à configurer Awaymate avec ce guide ». La page est
écrite pour un assistant : il demande ce que tu veux utiliser, te fait passer par les données de vol, la boîte mail, la clé IA, le calendrier et
le serveur push une étape à la fois, et a pour consigne de ne jamais demander de clé ni de mot de passe dans la conversation.

## Réglages

| Domaine | Ce qu'on y règle |
|---|---|
| Mode nerd | active ou désactive les parties avancées |
| Données de vol | source de données (FlightAware, AeroDataBox, les deux combinées), clés, avec un guide à côté de chaque champ |
| Domicile et voyageur | aéroport d'attache, arrêt de domicile, ton nom tel qu'il figure sur le billet, le temps que tu veux passer à l'aéroport |
| Notifications | notifications de changements, rappels, Activité en direct, mode voyage, actualisation automatique |
| E-mail | boîte mail (IMAP ou Microsoft), vérification automatique, ajouter les vols trouvés sans demander, fournisseur d'IA et clé |
| Calendrier | inscrire les vols et les hébergements dans le calendrier ; importer des vols depuis celui-ci |
| App de cartes | Google Maps ou Apple Plans |
| Push en temps réel | adresse et mot de passe de ton propre serveur, synchronisation des appareils (« Synchroniser aussi le profil personnel », « Supprimer la copie sur le serveur »), invitations, connecteur |
| Profil | passeport, « à propos de moi », questions de voyage, choses pour chaque liste de bagages |
| Données | export et import JSON, journal de diagnostic, supprimer tous les vols |

« Configuration pas à pas » liste ce qui peut être configuré, dans l'ordre, avec ce que chaque élément apporte et coûte.

**Journal de diagnostic** (Réglages → Données) : ce que l'app a demandé en dernier et ce que les sources ont répondu – actualisations, choix de la
source, positions en direct, synchronisation, vérifications des e-mails, si la destination d'une course a été confirmée. Il ne contient ni clés, ni mots de passe, ni contenu d'e-mails, ni adresses de tes hébergements
et il est là pour être partagé quand quelque chose ne va pas.

**Niveaux et plantages :** le journal a trois niveaux : désactivé, « normal » (par défaut) et « détaillé » (chaque étape de
synchronisation, chaque requête à une source de données de vol avec son code de réponse et sa durée, les exécutions en
arrière-plan, les vérifications des e-mails). Il note chaque démarrage de l'app, une fin inattendue au premier plan et les rapports de plantage et de
blocage que collecte iOS. Le fichier partagé commence par un aperçu en oui/non et en chiffres – quelles clés sont dans le
trousseau, combien de notes d'accès sont enregistrées et confirmées, ce que la synchronisation partage – jamais une valeur. « Vider le journal » le vide.

**Langues :** allemand, anglais, français, italien, espagnol (selon la langue de l'iPhone).

## Premiers pas

L'app a deux modes.

**Mode simple** (celui dans lequel démarre une nouvelle installation) : rien à configurer. Une page de bienvenue demande ton nom et la
ville d'où tu pars d'habitude. Les vols sont saisis à la main – saisis la ville, choisis l'aéroport – ou repris du
calendrier de l'iPhone. Le décollage, la position et l'atterrissage viennent des réseaux ADS-B gratuits ; les voyages, la liste de bagages, la checklist
pour la maison, les infos pays, la météo, les rappels, le journal de camping-car et les statistiques fonctionnent aussi. Les portes et les retards viennent
avec une invitation ou le mode nerd ; l'import d'e-mails a besoin du mode nerd.

**Mode nerd** (Réglages → Mode nerd ; activé tout seul dès que des clés ont été saisies) :

1. **Réglages → Données de vol :** choisis la source de données et saisis ta clé. Recommandé : « Les deux combinées ».
   Sous chaque champ, « Comment obtenir la clé » te guide pas à pas dans l'inscription.
2. **Réglages → Domicile :** aéroport d'attache et arrêt de domicile.
3. **Réglages → Voyageur :** ton nom tel qu'il figure sur le billet (pour que seuls tes propres vols soient repris des e-mails).
4. Ajoute un vol : touche **+** dans la liste des vols.
5. Facultatif : clé IA pour l'import d'e-mails, connecter une boîte mail, activer le calendrier, ton propre serveur push.

Tous les guides sont aussi dans l'app, juste à côté du champ auquel ils se rapportent.

## Clés et services

| Pour quoi | Service | Coût | Nécessaire ? |
|---|---|---|---|
| Statut du vol, horaires, avion à l'arrivée | [FlightAware AeroAPI](https://www.flightaware.com/aeroapi/portal/) (« Personal ») | crédit mensuel gratuit, puis à la requête | l'une des deux sources |
| Statut du vol, portes, vols lointains dans le futur | [AeroDataBox](https://rapidapi.com/aedbx-aedbx/api/aerodatabox) via RapidAPI | offre gratuite avec peu de requêtes | l'une des deux sources |
| Position en direct, décollage, atterrissage | adsb.lol, airplanes.live, OpenSky | gratuit, sans clé | automatique |
| Lire les hôtels, voitures et trains dans les nouveaux e-mails et les PDF partagés | Claude (Anthropic) ou OpenAI | à l'usage, en général quelques centimes | facultatif |
| Rechercher dans la boîte mail | n'importe quelle boîte mail via IMAP (adresse et mot de passe ; Gmail, iCloud, Yahoo avec un mot de passe d'application), ou connexion avec un compte Microsoft | gratuit | facultatif |
| Météo, taux de change, transports publics | Open-Meteo, Coinbase, transport.opendata.ch | gratuit, sans clé | automatique |

**« Les deux combinées »** utilise FlightAware pour les deux prochains jours et le statut en direct, AeroDataBox pour les vols plus
lointains et pour la porte, le terminal, l'enregistrement et le tapis à bagages. Si une source tombe en panne, l'autre prend le relais. Un vol que FlightAware classe sous le numéro d'une autre compagnie que celui de la réservation est retrouvé par son avion le dernier jour avant le départ (app et serveur).

**Crédit IA :** l'IA ne sert qu'à une seule chose : lire les nouveaux e-mails de voyage (vols, hébergements, voitures de location, trains)
et les PDF partagés. La vérification des e-mails en arrière-plan ne lit que les nouveaux e-mails qui ressemblent à du voyage ; sans e-mails de ce genre, elle ne coûte
rien. Sans clé IA, seuls les vols sont reconnus, gratuitement. Les plans de voyage et les listes de bagages ne sont pas faits par une IA
dans l'app ; c'est à cela que sert le [connecteur](#connecteur-pour-assistants-ia).

**Boîte mail Microsoft :** « Se connecter avec Microsoft » fonctionne sans aucune configuration ; l'app embarque sa propre inscription
(un ID client public, pas de secret). Si tu compiles l'app sous ton propre bundle ID, il te faut ta propre inscription :
[entra.microsoft.com](https://entra.microsoft.com) → Inscriptions d'applications → Nouvelle inscription → type de compte « comptes
Microsoft personnels » → plateforme « iOS/macOS » avec ton bundle ID → autorisations `Mail.Read`, `User.Read` → saisis
l'ID client dans l'app.

## Ton propre serveur push (facultatif)

Sans serveur, Awaymate se met à jour quand l'app est ouverte ou quand iOS la laisse tourner en arrière-plan
(« mode voyage »). Avec ton propre serveur, les notifications arrivent tout de suite, même sur un iPhone verrouillé, et l'Activité
en direct se met à jour toute seule.

- Tourne **gratuitement sur Cloudflare Workers** (ou comme conteneur Docker n'importe où).
- Écrit les notifications dans la langue de l'iPhone (allemand, anglais, français, italien, espagnol).
- Données en direct pour la page de statut : d'abord les réseaux gratuits (par indicatif, code transpondeur et immatriculation), plus
  la position que l'app elle-même voit à ce moment ; si rien n'est trouvé, le serveur demande à FlightAware la position
  des vols partagés au plus toutes les 5 min (chaque requête coûte un peu de ton propre crédit).
- Sert aussi la **page de statut** (`/s/<random code>`) et la **page de voyage** (`/t/<random code>`) pour la famille et
  les amis, et stocke le document pour la **synchronisation entre tes propres appareils** (`/data`, seulement avec le mot de passe du serveur).
- Utilise **ta propre** clé FlightAware ; sans clé, il signale le décollage et l'atterrissage via ADS-B.
- Les notifications partent vers Apple par un **relais** géré par l'éditeur de l'app (Apple ne les accepte que de
  l'éditeur). Le relais ne voit ni les clés ni les listes de vols.

En bref : fais un fork du projet → compte Cloudflare → quatre secrets dans ton fork
(`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `SERVER_TOKEN`, `RELAY_URL`) → lance le workflow
« Deploy push server » → saisis l'adresse et le mot de passe dans Awaymate sous *Réglages → Push en temps réel*.

**Un nom à toi pour le serveur (facultatif) :** mets n'importe quel nom dans le secret `SERVER_NAME` (minuscules, chiffres et
traits d'union). Le workflow fait alors tourner ton serveur sous ce nom ; l'adresse n'apparaît nulle part dans le projet
public et est masquée dans le journal de build. Si un serveur tourne déjà sous le nom par défaut, il transmet tout
(appareils, invitations, connecteur, données synchronisées) puis ne fait plus qu'indiquer la nouvelle adresse à tes
téléphones et à tes invités ; l'app demande avant de la reprendre (n'accepte que si tu as déménagé le serveur toi-même). Ensuite : ajoute à nouveau le connecteur dans ton assistant avec
la nouvelle adresse (elle figure dans l'app). Les liens partagés auparavant fonctionnent tant que l'ancien serveur existe.
Changer à nouveau le nom plus tard fonctionne de la même manière : le workflow trouve le serveur réellement utilisé et
déménage à partir de là.

Pas à pas : dans l'app sous *Réglages → Push en temps réel → Comment configurer le serveur*.
Détails techniques et Docker : [`server/README.md`](server/README.md). Adresse du relais : voir [Relais](#relais).

## Fraîcheur des données

| Phase | Les données de vol sont interrogées |
|---|---|
| plus de 24 h avant le départ | toutes les 12 h |
| de 24 h à 4 h | toutes les 2 h |
| de 4 h à 75 min | toutes les 15 min |
| de 75 min avant le départ jusqu'au décollage | toutes les 5 min (aussi après l'heure prévue, et pendant le roulage) |
| en vol | toutes les 15 min, toutes les 5 min dans les 40 dernières minutes |
| après l'atterrissage | toutes les 10 min jusqu'à ce que le tapis à bagages soit connu (max. 1 h) |

À cela s'ajoute la position en direct gratuite chaque minute dès que le vol est en l'air. Les requêtes échouées sont relancées
à intervalles croissants ; un quota épuisé ne met en pause que la source concernée. Un vol typique demande environ 15 à 40 requêtes
payantes. Avec ton propre serveur push, le serveur vérifie chaque minute.

**Ce qui est conservé entre deux lancements.** Ce qui ne change pas à la minute est demandé une fois puis gardé sur
l'iPhone : l'emplacement d'un hébergement sur la carte (jusqu'à ce que son nom ou son adresse change), les temps de
trajet entre les étapes d'un voyage (deux semaines), les prévisions pour un hébergement (trois heures), la position
d'une ville, les lieux du plan de voyage et les derniers taux de change. iOS peut vider ce stockage quand la place
manque ; il se remplit alors simplement à nouveau.

## Où se trouve l'IA

L'app elle-même n'utilise une IA que pour une seule chose : lire toute seule les nouveaux e-mails de voyage et les PDF partagés, pour que les réservations apparaissent
sans que personne ne le demande. Tout ce qui relève de la conversation – un plan de voyage, une liste de bagages adaptée au voyage, remplir
le profil, saisir une réservation à partir d'un document – est fait par ton propre assistant (Claude, ChatGPT) via le
connecteur, avec l'abonnement que tu as déjà.

## Confidentialité

- Choisis le calendrier de destination en activant la synchronisation. Les personnes qui y ont accès voient les dates, heures et lieux. Les notes et les références de réservation sont exclues. Vérifie les anciens événements sans marque de l’app, qui restent inchangés.
- **Mets tous les appareils à jour avant la prochaine synchronisation.** Les anciennes versions peuvent perdre tes coches et notes personnelles en récupérant une version plus récente du voyage.
- Les articles personnels de chaque liste de bagages restent sur l’appareil. La synchronisation du profil partage le modèle pour les prochaines listes. Chaque appareil peut partager son profil séparément.
- Mets à jour ton serveur pour créer des liens en direct. Chaque appareil peut partager cinq voyages de 60 entrées chacun. Le lien peut être partagé après confirmation du serveur.
- Les vols, les voyages, les réservations, les documents et toutes les clés sont stockés **par défaut sur l’iPhone**. Les
  clés API, le mot de passe du serveur, un code d'invitation, le profil personnel et les données du formulaire
  d'indemnisation (nom, adresse, coordonnées bancaires) sont dans le trousseau de l'iPhone, pas dans le fichier de
  réglages. Il n'y a ni compte ni serveur central.
- Les requêtes vont directement de l'appareil aux services dont tu as saisi les clés.
- Pour la détection par IA, le texte des e-mails de voyage est envoyé au fournisseur d'IA que tu as choisi – tel quel,
  y compris un code de porte si le mail en contient un.
- Une boîte mail IMAP est lue directement depuis l'iPhone ; son mot de passe est conservé dans le trousseau et envoyé uniquement au fournisseur
  de messagerie. Les e-mails ne sont ni modifiés ni marqués comme lus.
- Ton propre serveur push reçoit les vols à venir, les vols pour lesquels tu as partagé un lien, le fuseau horaire du
  téléphone et, si elles sont saisies, tes clés FlightAware et AeroDataBox. Une clé que tu retires dans l'app est
  retirée du serveur à la prochaine synchronisation.
- Ton serveur conserve les vols, voyages et réservations sans codes d’accès en clair. La synchronisation du profil est désactivée par défaut sur chaque appareil. Si tu la désactives, cet appareil retire le profil à la prochaine synchronisation réussie. Un autre appareil autorisé peut le renvoyer.
- Toute personne disposant du lien de statut voit le vol. Le lien de voyage affiche jusqu’à 60 entrées avec les vols et les noms, villes et dates des hébergements. Les adresses, codes de réservation et notes d’accès restent cachés. La carte charge les tuiles d’OpenStreetMap et la bibliothèque d’unpkg.com.
- Les réponses du profil de voyage et la liste « Va sur chaque liste de bagages » qui en est tirée restent sur l'iPhone, dans le
  trousseau (et sur ton propre serveur seulement avec « Synchroniser aussi le profil personnel »). La parole est
  transformée en texte sur l'appareil quand l'iPhone le permet pour la langue ; sinon, la reconnaissance vocale d'Apple
  est utilisée et l'enregistrement part chez Apple. L'app n'envoie le profil à aucun fournisseur d'IA.
- **Localisation :** l'app utilise la position approximative le jour du voyage pour garder les données de vol à jour, et la position
  exacte quand tu enregistres une nuit en camping-car ou que tu demandes un itinéraire ou une course. Une nuit enregistrée stocke sa position avec la
  réservation. La recherche d'une adresse ou d'un itinéraire en voiture envoie l'adresse ou les deux positions au service de cartes d'Apple.
- **Notes d'accès** (codes de porte) : elles sont dans le trousseau de l'iPhone, pas dans le fichier des réservations ni
  sur ton serveur : la synchronisation des appareils ne les envoie jamais, et le serveur retire ce champ de chaque envoi
  et des anciennes copies. Avec le trousseau iCloud activé, Apple les transmet à tes autres appareils. Un assistant
  peut en enregistrer une, mais jamais en lire une.
- **Carte à gratter :** les pays marqués à la main sont conservés uniquement sur cet iPhone. Un export de Vos trajets de Google Maps est lu sur
  le téléphone, seuls les pays trouvés sont conservés, et le fichier lui-même n'est ni stocké ni envoyé où que ce soit.
- Les vols et les recherches d'un invité passent par le serveur de la personne qui l'a invité, et par les clés de cette personne.
- Quand le connecteur pour assistants IA est activé, un assistant qui s'est connecté avec le mot de passe du connecteur lit
  les vols, les voyages, les réservations et les listes depuis ton serveur, et les modifie si tu l'as autorisé. Il est désactivé par défaut.
- Les données font partie de la sauvegarde normale de l'iPhone ; il y a aussi l'export JSON (les vols sans codes de
  réservation ni liens de partage).

## Compiler l'app toi-même

Avec un Mac et Xcode :

```
brew install xcodegen
cd skylog && xcodegen generate && open Skylog.xcodeproj
```

Choisis ta propre équipe sous *Signing & Capabilities*. Si tu utilises ton propre bundle ID, change-le dans `project.yml`
(app, widget, groupe d'apps) ; le serveur push a alors besoin de **ta propre** clé push Apple à la place du relais
(voir `server/README.md`).

Sans Mac : le projet se compile avec GitHub Actions et s'envoie sur TestFlight (voir [Build](#build)).
Il te faut un compte Apple Developer.

## Organisation du code

Les chemins sont relatifs au dossier `skylog/` (l'app), sauf indication contraire. Les textes sources dans le code sont en
allemand ; les autres langues sont générées à partir de `l10n/`.

| Où | Quoi |
|---|---|
| `Skylog/Models.swift` | vol, extrémités, statut, avion à l'arrivée, horaires détaillés |
| `Skylog/FlightStore.swift` | stockage, actualisation selon la phase du vol, doublons, correspondances, avion à l'arrivée |
| `Skylog/FlightAware.swift`, `API.swift` | sources de données et la requête combinée |
| `Skylog/LiveADSB.swift` | données en direct gratuites (décollage, position, atterrissage) |
| `Skylog/MailAI.swift`, `OutlookMail.swift`, `MailWatcher.swift` | import d'e-mails avec IA, modifications de réservation et annulations |
| `Skylog/LiveFlight.swift`, `SkylogWidgets/` | Activité en direct et widgets |
| `Skylog/PushClient.swift`, `/server/`, `/relay/` | ton propre serveur push et le relais |
| `/server/guides.mjs`, `/docs/ASSISTANT-SETUP.md` | guides de configuration pour assistants IA ; la page est générée à partir du module (`node server/make-guide.mjs > docs/ASSISTANT-SETUP.md`, `node server/make-guide.mjs site > site/public/setup.md`) |
| `Skylog/DeviceSync.swift` | synchronisation entre tes propres appareils via ton propre serveur |
| `Skylog/CalendarSync.swift` | inscrire les vols et les hôtels dans le calendrier ; importer des vols depuis le calendrier |
| `Skylog/DiagLog.swift` | journal de diagnostic sur l'appareil |
| `Skylog/AccessVault.swift` | codes de porte (notes d'accès) dans le trousseau |
| `Skylog/CodeLock.swift` | Face ID avant d'afficher un code de porte |
| `Skylog/AccessSeal.swift` | paire de clés et ouverture des notes d'accès enregistrées par un assistant |
| `Skylog/Secrets.swift` | clés et données personnelles dans le trousseau |
| `Skylog/Safe.swift` | petites protections pour les valeurs venues de l'extérieur |
| `Skylog/Kept.swift` | ce qui a été recherché une fois et reste conservé entre les démarrages (emplacements des hébergements, temps de trajet, prévisions) |
| `Skylog/Trips.swift`, `Bookings.swift`, `HotelRoute.swift` | voyages ; réservations et les règles qui fusionnent les doublons ; localiser un hébergement (adresse seulement, rue et numéro confirmés), chemin vers l'hébergement, quand partir |
| `Skylog/CampLog.swift` | journal de camping-car : localisation ponctuelle, enregistrer une nuit, trajet entre les lieux, terminer un voyage |
| `Skylog/TimelineImport.swift` | lecture d'un export de Vos trajets de Google Maps pour en tirer les pays |
| `Skylog/Maps.swift` | l'app de cartes choisie (Google Maps ou Apple Plans) pour les itinéraires et les lieux |
| `Skylog/Invite.swift`, `IMAPMail.swift` | invitations ; lecture d'une boîte mail via IMAP |
| `Skylog/TripExtras.swift`, `TripPrep.swift`, `TravelProfile.swift` | remarques de voyage, infos sur les pays, fichier calendrier ; checklist avant le départ, PDF de la checklist, adresse du connecteur ; profil de voyage et dictée |
| `Skylog/Views/` | toutes les vues ; `TripTimeline.swift` (chronologie du voyage, étapes, lien de voyage, courses), `BookingManage.swift` (éditeur de réservation, liens de gestion), `KeyGuides.swift` (les guides dans l'app), `SimpleMode.swift` (mode simple et mode nerd, page de bienvenue) |
| `Skylog/Views/StatsBoard.swift`, `StatsView.swift`, `StatsExtras.swift`, `YearReview.swift` | statistiques dans le style du tableau : composants, chiffres pour les vols et les hébergements, l'image de la rétrospective, la rétrospective de l'année |
| `Skylog/Views/DotMap.swift`, `AllFlightsMapView.swift` | la carte du monde en points et la carte à gratter construite dessus |
| `Skylog/Views/TripExtrasViews.swift` | remarques de voyage, carte d'adresse, infos pays, carte d'accès, la carte « Maintenant » et son action Raccourcis |
| `/site/worker.mjs` | renvoie les requêtes http du site web vers https |
| `Skylog/*.lproj/` | traductions (clé = texte allemand) |
| `l10n/` | traductions en JSON, un vérificateur et le générateur des fichiers `.lproj` |
| `design/icon.svg` | source vectorielle de l'icône de l'app |

Base de données des aéroports : [mwgg/Airports](https://github.com/mwgg/Airports) (MIT, voir `Skylog/Resources/airports-LICENSE.txt`).

## Limites

**Hors de Suisse.** Les heures suivent le réglage 12 ou 24 heures de l'iPhone (aussi dans les notifications de ton
serveur), les distances et températures ses unités (miles et °F là où il les utilise), le taux de change sa monnaie
(modifiable dans les réglages). Prises et tension sont comparées à ton propre pays (celui de ton aéroport de domicile,
sinon la région de l'iPhone). Les langues que l'app n'a pas passent à l'anglais. La carte train et bus utilise l'horaire
suisse et n'apparaît que pour les personnes qui vivent en Suisse. La lettre d'indemnisation est en anglais, sauf si
l'app est en allemand. Les mails sont aussi lus en français, italien, espagnol et portugais, et les dates américaines
(mois/jour) sont reconnues.

- **Infos pays :** les numéros d'urgence et les usages en matière de pourboire sont une indication approximative, non vérifiée auprès d'une source officielle.
- **Remarques par voyage :** l'app ne connaît pas les horaires de la réception ; elle signale les arrivées après 22:00 et avant 10:00.
- **Connecteur pour assistants IA :** les étapes pour ajouter un connecteur personnalisé diffèrent d'un assistant à l'autre et changent
  avec le temps ; ce qu'un assistant modifie n'arrive sur le téléphone qu'à sa prochaine synchronisation.
- **Statut d'embarquement :** avec une clé AeroDataBox, « Embarquement » et « Porte fermée » viennent du flux de l'aéroport dans la dernière
  heure avant le départ (toutes les 6 min), là où l'aéroport les publie. Sinon, « Embarquement (est.) » est une
  estimation à partir de l'heure de départ.
- **Les portes** viennent des sources de données et peuvent être fausses ou dépassées ; c'est l'affichage à l'aéroport qui compte.
- **Les prédictions** (comme dans les apps commerciales) et les statistiques de ponctualité de vols individuels ne sont pas incluses ; elles
  demanderaient des contrats de données coûteux.
- **Arrière-plan sans serveur :** iOS décide à quelle fréquence l'app peut tourner. Les mises à jour immédiates ne sont fiables qu'avec
  ton propre serveur push.
- Les données en direct gratuites sont prévues pour un usage privé et non commercial et viennent de récepteurs bénévoles ; certaines régions
  sont peu couvertes (p. ex. certaines parties de l'Asie). Sans clé FlightAware, il n'y a là-bas que la position estimée.
- **Les retards d'aéroport** ne sont pas fournis par FlightAware pour tous les aéroports ; hors des États-Unis, l'affichage reste souvent sur
  « aucun retard ».
- **Apps de VTC :** seul Uber reçoit le lieu de prise en charge et la destination déjà remplis, et la destination seulement quand la carte confirme
  la rue et le numéro de l'adresse de l'hébergement ; sinon, l'adresse est dans le presse-papiers. Bolt, Cabify et
  FREE NOW sont toujours ouverts avec l'adresse de destination dans le presse-papiers. Vérifie la destination affichée dans l'app de
  VTC avant de commander.
- **Journal de camping-car :** les kilomètres sont l'itinéraire que la carte propose entre deux lieux enregistrés, pas la distance parcourue.
- **Carte à gratter :** les très petits pays sont trop petits pour un point ; ils comptent mais ne sont pas allumés. Les contours sont
  simplifiés, donc un lieu situé juste à une frontière peut être attribué au pays voisin. Les marques faites à la main ne sont pas synchronisées
  entre les appareils. « 195 pays » est le nombre habituel d'États souverains ; les territoires atteints par un vol comptent en plus.
- **Import Google Maps :** le format de l'export n'est pas documenté par Google et a déjà changé ; le lecteur accepte
  les variantes connues (iPhone, Android, anciens fichiers Takeout). Les noms des menus dans Google Maps peuvent différer.
- **Statistiques en voyage :** un hébergement ne vaut que ce que vaut son e-mail. Les hébergements n'ont pas de pays, seulement une ville, donc les pays
  viennent des vols et des nuits en camping-car enregistrées. L'app ne sait pas distinguer un hôtel d'un appartement, seulement la plateforme de réservation.
- **La carte « Maintenant » par secousse** ne fonctionne que lorsque l'app est à l'écran ; depuis ailleurs, utilise l'action Raccourcis.
- **Gérer la réservation :** les compagnies n'ont pas de format de lien commun, donc l'app ouvre une recherche web de la page de la compagnie.
- **Les traductions** sont faites par machine et vérifiées automatiquement pour leur complétude et leurs paramètres, mais pas relues par des
  locuteurs natifs. Pour en corriger une : modifie `l10n/tr_<language>.json`, puis lance `python3 l10n/validate.py <language>`
  et `python3 l10n/write_strings.py . en fr it es`.
- **Les noms des compagnies** viennent des sources de données et peuvent être dépassés quand un code de compagnie a été réattribué ; les cas
  connus sont dans une petite liste de corrections (`Models.swift`, `airlineNameFixes`).
- **Une seule échelle de retard :** moins de 5 min à l'heure (vert), à partir de 5 min orange, à partir de 15 min rouge.

## Build

- Chaque push qui touche le dossier `skylog/` compile l'app et l'envoie sur TestFlight
  (`.github/workflows/testflight.yml`). Les changements dans `server/` ou `relay/` ne font que redéployer le serveur.
- Secrets du dépôt requis : `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`
  (clé API App Store Connect avec le rôle Admin).
- Les bundle ID, les capacités, le certificat et les profils sont configurés via l'API (`.github/scripts/`).
- Le numéro de build est `100 + run number` du workflow.
- L'app est compilée sur le runner `xcode-27` de GitHub avec Xcode 27 et le SDK iOS 27 (Apple exige ce SDK pour
  les envois à partir d'avril 2027). Un push pendant qu'un build tourne annule ce build ; ses changements sont dans le suivant.
- Le certificat de signature est gardé dans le cache d'Actions, et GitHub vide un cache que personne n'a lu pendant sept
  jours. `keep-signing.yml` le lit donc tous les trois jours, pour qu'une semaine calme ne coûte pas l'un des deux
  certificats qu'Apple autorise.
- Il n'y a pas de toolchain Swift en dehors du build : la compilation sur le runner est la seule vérification du code de l'app.
  Le serveur (`server/*.mjs`) est testé en local avec Node.
- Si tu fais un fork du projet et que tu veux le distribuer toi-même, il te faut ton propre compte Apple Developer, tes propres
  bundle ID (dans `skylog/project.yml` et `.github/scripts/`) et ta propre fiche d'app dans App Store Connect.

| Où | Quoi |
|---|---|
| `skylog/` | l'app (projet XcodeGen, `project.yml`), widgets, traductions |
| `server/` | serveur push (Cloudflare Workers ou Docker), voir [`server/README.md`](server/README.md) |
| `relay/` | relais qui transmet les notifications à Apple (seulement pour l'éditeur de l'app) |
| `site/` | le site web (statique, en cinq langues) ; `.github/workflows/site.yml` le déploie sur Cloudflare |
| `.github/workflows/` | `testflight.yml` (app), `keep-signing.yml` (conserve le certificat), `server.yml` (serveur et relais), `l10n.yml` (collecte des textes), `ios.yml` (build de test non signé) |

## Relais

Apple n'accepte les notifications pour une app que de son éditeur. C'est pourquoi il y a un petit relais (`relay/`) qui
transmet à Apple les notifications toutes prêtes des serveurs des utilisateurs. Il ne voit ni les clés de données de vol ni les listes de vols
et n'envoie qu'à l'app Awaymate.

**Adresse du relais (`RELAY_URL`) :** `https://skylog-relay.ranobody.workers.dev`

Secrets de l'éditeur pour le relais et pour le serveur de l'éditeur : `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
`APNS_KEY_ID`, `APNS_KEY_P8`, `APPLE_TEAM_ID`, `SERVER_TOKEN`.

## Sécurité

- **Les liens d'invitation demandent d'abord.** Un lien seul ne change rien : l'app montre à quel serveur tes vols
  iraient et attend ton accord. Une invitation vaut pour trois téléphones au plus. Une nouvelle adresse annoncée par un
  serveur ne s'applique jamais qu'à ce même serveur, et seulement après ton accord.
- **Les mails ne peuvent pas simplement supprimer ou modifier.** Un code de réservation ne compte que s'il figure dans
  le mail lui-même. Un mail d'annulation n'annule un vol ou ne retire un hébergement que s'il cite le code de cette
  réservation, et un hébergement avec une note d'accès est marqué comme annulé, jamais retiré. Un mail de changement ne
  remplace un vol qu'avec le code de réservation complet et identique ; un mail ultérieur ne modifie un hébergement
  enregistré qu'avec le code identique. On dit à l'IA que le texte d'un mail est un matériau et jamais une instruction,
  et l'annonce d'une annulation ou d'une modification n'est crue que si elle vient d'un mail qu'elle a lu séparément.
- **Connecteur :** seules comptent les connexions que le serveur a lui-même délivrées. Dix mots de passe erronés depuis
  une adresse bloquent cette adresse pendant 15 minutes. Modifier ou supprimer exige le nom exact du voyage ou son
  identifiant. Sans « partager les codes », un assistant ne peut ni lire ni écraser les codes de réservation, les notes,
  le programme ou le profil.
- **Les invités** n'atteignent que les recherches de vols que l'app fait elle-même ; tes clés ne quittent jamais le serveur.
- **Le relais push** ne transmet que des notifications simples et des mises à jour de l'activité en direct, et seulement d'un expéditeur qui possède le laissez-passer du téléphone. Le relais envoie ce laissez-passer au téléphone lui-même par une notification silencieuse (personne d'autre ne le reçoit) ; l'app le remet à son propre serveur. Un laissez-passer faux est toujours refusé, un manquant aussi (`REQUIRE_TICKET` dans `relay/wrangler.toml`). Un serveur avec sa propre clé push Apple envoie directement à Apple et n'a pas besoin de laissez-passer. Une activité en direct a son propre laissez-passer, que le relais n'envoie qu'au téléphone auquel elle appartient. Un laissez-passer que le relais n'accepte plus (augmenter `RELAY_EPOCH` les retire tous) est remplacé tout seul. Les laissez-passer sont gardés dans le trousseau du téléphone, et les réglages montrent s'il est arrivé.
- **Les liens partagés se terminent pour de bon.** Désactiver le lien d'un voyage ou d'un vol (ou « Désactiver tous les liens partagés » dans les réglages) le retire sur le serveur même ; un autre appareil qui le connaît encore ne peut pas le republier. Chaque lien a aussi une fin ; un lien sans aucune date n'affiche rien. En supprimant la copie du serveur, on peut désactiver tous les liens du même coup. Supprimer un vol ou un voyage met fin à son lien de la même manière. Si le serveur est injoignable à ce moment-là, l'app dit que les liens sont encore actifs et y met fin à sa prochaine ouverture.
- **Les codes d'accès ne vont jamais dans un fichier.** Si le trousseau refuse un code un instant, il attend seulement en mémoire, est réessayé à chaque ouverture de l'app, et l'hébergement affiche un avertissement. Un fichier de réservations illisible ne supprime rien du trousseau. Le téléphone ne reprend jamais une note d'accès depuis la copie sur le serveur, et un appareil qui a encore une note plus ancienne n'en écrase pas une plus récente. Désactiver la protection Face ID demande Face ID, et le champ d'accès est masqué dès que tu quittes l'app.
- **Les connexions du connecteur** sont gardées sous forme d'empreinte ; le mot de passe du connecteur avec PBKDF2 (les anciens sont convertis à la prochaine connexion). Un assistant sans autorisation pour les données personnelles ne peut ni voir ni modifier les éléments personnels d'une liste. Les messages d'erreur du service d'IA ne sont pas conservés (ils pourraient citer un e-mail).
- **Build et serveur :** l'étape de signature ne révoque que les certificats qu'elle a créés ; le serveur Node ne démarre pas sur un fichier d'état illisible. Une requête qui s'interrompt n'arrête jamais le serveur Node, et quand quelque chose n'a pas pu être écrit sur le disque, le téléphone en est informé au lieu de recevoir un « ok ».
- **Lancée avant le premier déverrouillage :** iOS peut lancer l'app en arrière-plan avant que le téléphone ait été déverrouillé après l'allumage. Ses fichiers ne peuvent alors pas être lus. Dans cet état, l'app ne modifie et n'envoie rien, et elle les lit dès qu'elle le peut ; elle ne prend jamais les listes vides pour la vérité.
- **Connexions chiffrées uniquement :** le serveur push et le relais refusent le http non chiffré (le serveur push
  renvoie les pages vers https), et le site web redirige vers https. `/health` ne répond sur les deux que `{"ok":true}`.
- **Les clés sont dans le trousseau.** Les clés API, le mot de passe du serveur, un code d'invitation, le profil
  personnel (texte libre, réponses et liste « Va sur chaque liste de bagages ») et les données du formulaire d'indemnisation sont
  conservés dans le trousseau de
  l'iPhone, pas dans le fichier de réglages de l'app. Une clé supprimée a disparu ; une mise à jour déplace d'elle-même
  celles qui existent. La sauvegarde des réglages dans le trousseau ne contient plus de clés et n'est restaurée que lors
  d'une nouvelle installation.
- **Retirer la copie du serveur :** Réglages → push en temps réel → « Supprimer la copie sur le serveur » retire de ton
  serveur les vols, voyages et réservations synchronisés et désactive la synchronisation sur cet appareil ; le téléphone garde tout.
- L’export JSON exclut les notes, les sièges, les références de réservation et les liens partagés. Le PDF du vol exclut les notes. Le fichier calendrier exclut les références de réservation.
- **Un code venant d'un assistant exige ton accord.** Ce qu'un assistant enregistre comme note d'accès ne remplace ni ne
  supprime rien tout seul : le téléphone te prévient, l'hébergement montre la nouvelle note à côté de l'ancienne, et seul
  « Accepter » (puis l'enregistrement de l'hébergement) la valide ; « Rejeter » l'écarte. Un assistant ne peut jamais
  lire une note.
- **Supprimé reste supprimé :** une fois la copie retirée du serveur, aucun autre appareil ne la renvoie de lui-même ; chacun
  désactive sa synchronisation et le signale. Le serveur lui-même refuse les envois tant qu'un appareil ne relance pas
  volontairement la synchronisation : en la réactivant ou avec « synchroniser maintenant ».
- **Codes de porte tirés des mails :** avec une clé d'IA, l'app trouve l'accès d'un hébergement (code de porte, boîte à clés) dans le
  mail de réservation. Un mail n'enregistre et ne remplace jamais rien : la note attend, verrouillée, comme proposition jusqu'à ce que tu la confirmes sur l'hébergement.
  Le texte du mail part, code compris, vers le fournisseur d'IA que tu as choisi. Les notes des listes ne sont visibles pour
  un assistant qu'avec « partager les codes ».
- **Le profil contient des données sensibles comme les médicaments et les allergies.** Avec ton accord il est lisible sur ton serveur par les autres appareils et les assistants autorisés. Pour le retirer, désactive la synchronisation du profil sur tous les appareils et vérifie que la synchronisation a réussi.
- **Les liens partagés expirent d'eux-mêmes :** celui d'un vol un jour après l'atterrissage, celui d'un voyage un jour après le voyage.
- **La note d'accès ne peut pas être sélectionnée comme texte ;** « Copier l'accès » la garde sur le téléphone et l'efface
  après dix minutes. Les coordonnées bancaires du formulaire d'indemnisation sont aussi dans le trousseau.
- **Données privées dans le presse-papiers :** un code de réservation copié reste sur ce téléphone et disparaît après dix minutes.
- Pas de clés, de jetons ni de mots de passe dans le dépôt ; tout est dans les secrets GitHub ou sur l'appareil.
- Si tu trouves un bug lié à la sécurité, signale-le via un avis de sécurité GitHub privé plutôt que publiquement.

## Soutenir

Awaymate est gratuit. Si l'app t'a facilité un voyage et que tu souhaites m'offrir un café :

| Monnaie | Réseau | Adresse |
|---|---|---|
| Bitcoin (BTC) | Bitcoin | `39hKZ6vuYk7YbibkGUgfWoT7Ujivf2qUUR` |
| Tether (USDT) | Ethereum (ERC-20) | `0xa8Ef0Ead11Fc24B5A94a313201EE084A0971fb83` |

Merci d'envoyer chaque monnaie uniquement par le réseau indiqué à côté ; par un autre réseau, elle n'arrive pas.

## Licence

Awaymate est publié sous la [PolyForm Noncommercial License 1.0.0](LICENSE.md). Le texte anglais de la licence fait foi.

- **Autorisé :** lire le code, le copier, le modifier et l'utiliser pour toi – y compris faire tourner ton propre serveur
  et compiler l'app pour tes propres appareils – ainsi que d'autres usages non commerciaux.
- **Interdit :** tout usage commercial : vendre l'app ou une version dérivée, la proposer comme service payant ou
  l'intégrer à un produit.
- **Conserver la mention :** les copies doivent contenir la licence et la ligne de [`NOTICE`](NOTICE).
- Pour une licence commerciale, adresse-toi au titulaire des droits.

Le code source est consultable, mais ce n'est pas une licence « open source » au sens strict, car elle exclut l'usage
commercial. La base de données des aéroports (MIT) et les contours des pays (Natural Earth, domaine public) gardent
leurs propres conditions.

