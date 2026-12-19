# Awaymate ✈️

[English](README.md) · **Deutsch** · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md)

**Website:** <https://awaymate.ranobody.workers.dev> · **Ausprobieren:** [TestFlight](https://testflight.apple.com/join/daXXhRkg)

Ein Flug- und Reisebegleiter fürs iPhone (SwiftUI, iOS 17+). Kein Abo und kein zentraler Dienst: Alle verwenden
ihre eigenen API-Keys, und können Reisen lokal verwalten. Wenn du magst, kannst du auch einen eigenen kleinen Push-Server betreiben.

Die App gibt es auf Deutsch, Englisch, Französisch, Italienisch und Spanisch.

> **Zum Namen:** Die App hiess früher *Skylog*. Ordner, das Xcode-Target, die Bundle-ID
> (`com.nobody430.skylog`) und die Server-Adressen (`skylog-push`, `skylog-relay`) behalten den alten Namen, damit
> bestehende Installationen und Daten weiter funktionieren.

- [Die App im Überblick](#die-app-im-überblick)
- [Flüge](#flüge)
- [Mitteilungen, Live-Aktivität und Widgets](#mitteilungen-live-aktivität-und-widgets)
- [Reisen](#reisen)
- [Unterkünfte und andere Buchungen](#unterkünfte-und-andere-buchungen)
- [Hinkommen: Routen und Fahrten](#hinkommen-routen-und-fahrten)
- [Die „Jetzt“-Karte](#die-jetzt-karte)
- [Camper-Tagebuch](#camper-tagebuch)
- [Statistik](#statistik)
- [Die Rubbelkarte](#die-rubbelkarte)
- [E-Mail-Import](#e-mail-import)
- [Teilen mit Familie und Freunden](#teilen-mit-familie-und-freunden)
- [Connector für KI-Assistenten](#connector-für-ki-assistenten)
- [Einstellungen](#einstellungen)
- [Erste Schritte](#erste-schritte)
- [Keys und Dienste](#keys-und-dienste)
- [Dein eigener Push-Server](#dein-eigener-push-server-optional)
- [Wie aktuell sind die Daten?](#wie-aktuell-sind-die-daten)
- [Wo die KI steckt](#wo-die-ki-steckt)
- [Datenschutz](#datenschutz)
- [Selber bauen](#selber-bauen)
- [Aufbau des Codes](#aufbau-des-codes)
- [Grenzen](#grenzen)
- [Build](#build)
- [Relay](#relay)
- [Sicherheit](#sicherheit)
- [Unterstützen](#unterstützen)
- [Lizenz](#lizenz)

## Die App im Überblick

Awaymate hat unten vier Tabs:

| Tab | Wofür er da ist |
|---|---|
| **Reisen** | Flüge, Unterkünfte und Fahrten, die zusammengehören, als ein Ablauf pro Reise, mit Packliste, Checkliste für zu Hause und Landesinfo. Läuft gerade eine Reise, öffnet sie sich direkt. |
| **Flüge** | alle Flüge, die kommenden zuerst, mit Live-Status. Tippe einen an, um seine Seite zu öffnen. Mit dem **+** fügst du einen Flug hinzu. |
| **Statistik** | was das alles zusammen ergibt, im Stil einer Abflugtafel, mit der Rubbelkarte der Länder, in denen du schon warst. |
| **Einstellungen** | Datenquellen und Keys, Postfach, Mitteilungen, Teilen, Connector, Profil, Datenexport. |

Zwei Dinge gehen überall in der App: **Das Handy schütteln** öffnet die [„Jetzt“-Karte](#die-jetzt-karte), und Dateien,
die aus anderen Apps an Awaymate geteilt werden (PDFs, Bilder, Wallet-Pässe), werden an einen Flug gehängt oder als Buchung gelesen.

Die App hat zwei Modi. Der **einfache Modus** braucht keine Einrichtung und keine Keys; der **Nerd-Modus** bringt Live-Daten aus kostenpflichtigen Quellen,
den E-Mail-Import und die Server-Funktionen dazu. Siehe [Erste Schritte](#erste-schritte).

## Flüge

### Einen Flug hinzufügen

- **Mit Flugnummer und Datum** (Nerd-Modus oder mit einer Einladung): Die App schlägt den Flug nach. Bei einer Nummer, die
  an einem Tag in mehreren Abschnitten geflogen wird (z.B. ZRH→GRU und GRU→EZE), stehen alle Abschnitte zur Auswahl.
- **Von Hand** (immer): Stadt eintippen, Flughafen wählen, Zeiten eingeben. Deutsche Städtenamen werden verstanden
  („Mailand“, „Genf“).
- **Aus dem iPhone-Kalender:** Einträge, die eine Flugnummer enthalten, werden zum Importieren angeboten. Ein Eintrag mit beiden
  Flughäfen wird so übernommen, wie er ist; andere werden mit der Flugdatenquelle abgeglichen.
- **Aus E-Mails:** siehe [E-Mail-Import](#e-mail-import).
- **Aus eingefügtem Text oder einem PDF:** Buchungsbestätigungen werden gleich gelesen wie E-Mails.
- **Aus einem JSON-Export** dieser App.

Zwei Einträge für denselben Flug werden erkannt und zu einem zusammengelegt; Notizen, Sitzplatz und Buchungscode bleiben erhalten.

### Die Flugseite

Die Seite zeigt, was in der aktuellen Phase zählt, und hält den Rest hinter „Mehr anzeigen“ bereit:

| Phase | Was oben steht |
|---|---|
| Vor dem Reisetag | Zeiten, Buchung, Dokumente, die Reise, zu der der Flug gehört |
| Am Reisetag | wann du los musst, Terminal, Gate, Check-in-Schalter, das ankommende Flugzeug, Lage am Flughafen |
| In der Luft | Live-Position auf der Karte, voraussichtliche Ankunft, Höhe und Geschwindigkeit |
| Nach der Landung | Gepäckband, der Weg zur Unterkunft |

Immer zu sehen: Status, Verspätung sowie geplante / erwartete / tatsächliche Zeiten in der **Ortszeit des Flughafens**.

Details auf der Seite:


- **Status** mit einem eigenen „Rollen“ zwischen dem Verlassen des Gates und dem Start; „Gestartet“ erst nach dem Abheben. Ein
  Status geht nie zurück, nur weil eine langsamere Quelle noch den früheren meldet.
- **Gate, Terminal, Check-in-Schalter, Gepäckband.** Gates werden kurz vor dem Abflug mit einer zweiten Quelle
  abgeglichen; ein Hinweis erscheint, wenn sich die Quellen widersprechen.
- **„Zeiten im Detail“:** Gate verlassen, Rollen, Start, Landung, am Gate, Flugzeit.
- **„Wo ist mein Flugzeug?“:** der Zubringerflug und die Flüge davor, mit einer Einschätzung, ob die Zeit
  für die Abfertigung am Boden reicht. Ein Tipp auf die Karte zeigt dieses Flugzeug live auf einer Landkarte, mit der Strecke, die es bis zu deinem Flughafen noch fliegt (kostenlose Positionsdienste, alle 20 Sekunden neu).
- **Anschlusskarte** mit der Umsteigezeit und einer Warnung, wenn es knapp wird.
- **Live-Position.** Unglaubwürdige Positionen (weit neben der Strecke oder der Platzhalter 0°/0°) werden nicht gezeichnet; das Flugzeug
  wird dann an seinem geschätzten Ort gezeigt, Höhe und Geschwindigkeit bleiben sichtbar.
- **Änderungsprotokoll** pro Flug: jede Änderung von Gate, Zeit und Status mit ihrer Uhrzeit.
- **„Buchung verwalten“:** kopiert den Buchungscode und öffnet eine Suche nach der Buchungsseite der Airline.
- **Dokumente:** Bordkarte, Buchungsbestätigung, beliebige PDFs oder Bilder. Am Reisetag erscheinen sie zuoberst als
  „Bordkarte öffnen“. Sie liegen nur auf dem iPhone und verschwinden mit dem Flug, wenn du ihn löschst; wird ein Flug
  umgebucht, wandern sie zum neuen Flug mit.
- **Infos zum Ziel:** Ortszeit, Zeitunterschied, Wetter bei Ankunft, Wechselkurs, Steckdosen. Der
  Wechselkurs gilt ab deiner eigenen Währung: der der iPhone-Region oder der unter Einstellungen → Zuhause gewählten.
- **Lage am Abflughafen:** Wetter zur Abflugzeit und gemeldete Verspätungen (leichte / grössere, mit Grund).
- **Zug und Bus** von und zu deiner Heimat-Haltestelle (Schweiz).
- **Entschädigung nach EU 261/2004:** eine Einschätzung und ein Antragstext auf Deutsch oder Englisch. Ist die Flugdistanz nicht bekannt, nennt die App die Spanne (250 bis 600 €) statt eines festen Betrags.
- **Umbuchungen:** Wenn eine neue E-Mail einen Flug ersetzt, fragt die App „Umbuchung: ersetzt … vom … . Ersetzen?“.
- **Eine falsche Annullierung** lässt sich auf der Flugseite zurücknehmen: ⋯ → „Doch nicht annulliert“ fragt die
  Datenquelle neu ab. Führen die Flugdaten einen Flug wieder als geplant, der als annulliert galt, sagt dir die App das, statt
  ihn still zurückzuholen.

## Mitteilungen, Live-Aktivität und Widgets

- **Änderungen:** Gate-Wechsel, neue Abflugzeit (auch schleichende Verspätungen und solche, die die Flugdaten erst an der Ankunftszeit zeigen), Zubringer gestartet / gelandet / verspätet,
  Start, Landung, Gepäckband, Annullierung.
- **Erinnerungen:** 3 h und 45 Min. vor dem Abflug (die zweite wartet, solange dein Flugzeug noch im Anflug ist), 20 Min. vor der Landung, „weiter zur Unterkunft“ nach der Landung und „Zeit,
  zum Flughafen aufzubrechen“ 20 Minuten bevor du los musst (sobald der Weg von der Unterkunft bekannt ist).
- **Drei Tage vor einer Reise** nennt eine Erinnerung, was auf der Packliste und der Checkliste für zu Hause noch offen ist.
- **Erinnerungen folgen dem Plan.** Wird ein Flug gelöscht, verschwinden alle seine Erinnerungen, auch die zwei zur
  Unterkunft. Wird eine Unterkunft hinzugefügt, geändert oder gelöscht, plant die App die Unterkunfts-Erinnerungen aller
  kommenden Flüge neu, damit keine eine Unterkunft nennt, die es nicht mehr gibt. Bei jedem Start entfernt die App
  Erinnerungen, deren Flug nicht mehr existiert, vorbei ist oder annulliert wurde; wie viele es waren, steht im
  Diagnoseprotokoll.
- **Live-Aktivität** auf dem Sperrbildschirm und in der Dynamic Island: Countdown, Gate, Verspätung pro Flughafen, Zubringer.
  Sie kann vier Stunden vor dem Abflug von selbst starten.
- **Widgets:** Home-Bildschirm (klein, mittel) und Sperrbildschirm (eine Zeile über der Uhr, ein Block darunter). Es gibt zwei: **Nächster Flug** (Countdown, Gate, Status) und **Countdown zur Reise** – wie viele Tage es noch bis zur nächsten Reise sind, und während einer Reise, der wievielte Tag es ist («Tag 17 von 42») mit Fortschrittsbalken; auf dem Sperrbildschirm auch als kleiner runder Ring.

Ohne eigenen Server kommen Aktualisierungen, solange die App offen ist oder wenn iOS sie im Hintergrund laufen lässt
(„Reisemodus“). Mit [deinem eigenen Push-Server](#dein-eigener-push-server-optional) kommen sie sofort.

## Reisen

Eine Reise ist ein Zeitraum mit einem Namen. Jeder Flug, jede Unterkunft und jede Fahrt, deren Daten hineinfallen, gehört dazu; nichts muss
von Hand zugeordnet werden.

- **Reisen entstehen von selbst.** Flüge, die zusammengehören, werden zu einer Reise: Ein neuer Flug verlängert die offene Reise, wenn er
  dort abfliegt, wo der letzte gelandet ist. Weitere Vorschläge stehen oben im Tab Reisen; mit dem **+** legst du eine Reise
  von Hand an. Eine Reise, die du löschst, kommt nicht von selbst zurück; erst ein neuer Flug lässt wieder eine entstehen.
- **Der Ablauf** zeigt Flug, Unterkunft, Flug, Unterkunft … in der richtigen Reihenfolge. Zwischen zwei Stationen zeigt er den Weg von der
  letzten (Flughafen → Unterkunft, Unterkunft → Unterkunft, Unterkunft → Flughafen) mit den Zeiten für ÖV, Taxi und zu Fuss. Während der Reise ist Vergangenes eingeklappt («vergangene Einträge zeigen» holt es zurück), und die Seite springt zu dem, was als Nächstes kommt.
- **Hinweise:** Nächte ohne Unterkunft, sich überschneidende Unterkünfte, ein anderer Flughafen für den nächsten Flug, sehr späte oder frühe
  Ankünfte, ein Pass, der innerhalb von sechs Monaten abläuft. Züge, Busse und Fähren gelten als Abdeckung für eine Nacht. Einen gelesenen Hinweis hakst du ab, dann verschwindet er; «Gelesene einblenden» zeigt ihn wieder.
- **Notizen:** freier Text pro Reise, standardmässig eingeklappt, mit Fett, Kursiv und Links.
- **Reiseplan und Orte:** ein Tag-für-Tag-Plan mit Sehenswürdigkeiten, Essen und Aktivitäten. Dein Assistent schreibt
  ihn über den Connector, mit Name und Adresse jedes Ortes; eigene Orte fügst du per Suche selbst hinzu.
  - **Heute zuoberst:** die Punkte von heute, der nächste zuerst, jeweils mit der Entfernung von deinem Standort und
    Knöpfen für **Uber**, eine **Route** dorthin und **Ansehen** (öffnet Google Maps an diesem Ort). „Heute“ bei jedem anderen Punkt holt ihn auf heute; mit Wischen
    verschiebst du ihn auf einen anderen Tag oder löschst ihn. Erledigtes wird abgehakt und rutscht ans Ende.
  - **Wo ein Ort liegt, bestimmt die Karte, nie der Assistent.** Das iPhone sucht jeden Punkt mit Name und Adresse, nahe
    bei der Unterkunft dieses Tages oder, wenn es keine gibt, im selben Teil der Welt; jeweils ein paar auf einmal, ein
    langer Plan füllt sich also über einige Sekunden. Die Zeile unter dem Punkt zeigt, was die Karte gefunden hat; dorthin geht die
    Fahrt. Ein Ort, den die Karte nicht kennt, bekommt keinen Uber-Knopf, sondern „Ort nicht gefunden – antippen zum
    Suchen“, wo du den richtigen Treffer auswählst.
  - **Nicht alles ist ein Ort.** Im Plan stehen auch Aufgaben und Erinnerungen (Art „task“ oder „note“, vom Assistenten
    eingetragen oder über „Aufgabe hinzufügen“). Sie werden abgehakt und verschoben wie der Rest, aber nicht auf der
    Karte gesucht. Gesucht wird nur, was eine Adresse hat oder eine Sehenswürdigkeit, ein Essen, ein Laden oder ein
    Abend im Ausgang ist.
  - Schreibt der Assistent den Plan neu, behalten Punkte mit gleichem Titel ihren Haken und ihren Ort.
  - Die [„Jetzt“-Karte](#die-jetzt-karte) zeigt die offenen Orte von heute mit je einem Uber-Knopf; ein Tipp auf den Namen öffnet den Ort in Google Maps, der Kreis davor hakt ihn ab (wie im Plan; nochmals tippen macht es rückgängig).
- **Packliste:** nach Kategorie gruppiert (Dokumente, Gesundheit, Technik, Kleidung, Hygiene, Sonstiges), mit Fortschritt. Dinge
  mit der Angabe „pro Tag“ werden für die Länge der Reise hochgerechnet. „Alles eingepackt“ hakt mit einem Tippen alles ab. Ein druckbares PDF
  hat Kästchen zum Abhaken. Neue Reisen beginnen mit deiner persönlichen Liste aus dem Reiseprofil.
- **Vor der Abreise:** eine Checkliste für zu Hause (Post, Pflanzen, Tiefkühler, Daueraufträge …) in drei Gruppen (früh erledigen, in der
  Woche davor, am Abreisetag). Sie wächst mit der Länge der Reise und bei Reisen ins Ausland; auch als PDF.
- **Landesinfo:** pro Land der Reise Notrufnummern, Steckdosen, Währung und Kurs, Zeitunterschied,
  Trinkgeld. Alles ausser dem Kurs geht auch ohne Internet.
- **Reisedauer** in Tagen und Nächten, um Medikamente und Kleider abzuzählen. Erster und letzter Tag einer Reise sind Kalendertage: sie bleiben dieselben, auch wenn du in eine andere Zeitzone fliegst. Ein Flug gehört zu der Reise, an deren Tagen er abfliegt – gezählt wird der Tag am Abflughafen.
- **Plan für den Reisetag:** am Flughafen sein, Gepäckaufgabe, Boarding, Abflug, Landung, Gepäck, mit automatischem Puffer.
- **Teilen:** eine Live-Seite der Reise (mit eigenem Server) und eine Kalenderdatei (.ics) für Leute, die die App nicht verwenden. Die Reiseseite zeigt, wo du gerade bist (am Tag eines Umzugs gilt die alte Unterkunft, bis der Flug gestartet ist, ohne Flug bis zum Mittag) und wie weit die Reise ist, die Zahlen auf einen Blick, die geteilten Flüge auf einer Karte (erst auf Antippen geladen, weil die Karte von anderen Anbietern kommt; ebenso auf der Seite eines einzelnen Flugs) und die Reise Tag für Tag; was vorbei ist, wird Stück für Stück eingeklappt (auch der heutige Flug nach der Landung und die Unterkunft, die du verlassen hast). Von einer Unterkunft zeigt sie Name und Stadt, nie Adresse oder Türcode. Sie erscheint in der Sprache des Browsers (Englisch, wenn es keine der fünf ist); unten lässt sich die Sprache wechseln.
- **Mit einem Assistenten besprechen:** ein Knopf auf der Reiseseite öffnet Claude, ChatGPT oder Gemini (du wählst) mit einer kurzen Zusammenfassung der Reise: Daten, Flüge, Namen und Orte der Buchungen, nie Codes, Adressen oder Notizen. Der Chat läuft in der App des Assistenten mit deinem Login dort; Awaymate braucht dafür keinen Schlüssel. Claude und ChatGPT bekommen die Zusammenfassung als erste Nachricht, bei Gemini liegt sie zum Einfügen in der Zwischenablage. Den Link des Chats kannst du pro Reise hinterlegen, dann öffnet der Knopf wieder denselben Chat (bleibt nur auf diesem Telefon).

### Reiseprofil

Zehn Fragen zu Medikamenten, Allergien, Hilfsmitteln, Geräten und dem, was nie fehlen darf, beantwortet durch Tippen oder per
Sprache. Aus den Antworten entsteht die Liste der Dinge, die auf jede Packliste kommen; Ladegeräte und Kabel werden für
die genannten Geräte ergänzt. Das Profil enthält auch das Ablaufdatum des Passes und einen freien Text „Über mich“. Du kannst es
von Hand ausfüllen oder von deinem Assistenten über den Connector ausfüllen lassen.

## Unterkünfte und andere Buchungen

Eine Buchung ist eine Unterkunft (Hotel, Wohnung), ein Mietwagen, ein Zug, ein Bus, eine Fähre oder eine Aktivität. Buchungen kommen aus E-Mails,
aus einem geteilten PDF, von deinem Assistenten oder werden in einer Reise von Hand eingetragen („Unterkunft oder Buchung hinzufügen“).

- **Bearbeiten:** Tippe eine Buchung an, um ihre Seite zu öffnen: Name, Ort, Adresse, Daten, Buchungscode, Plattform, Link zur Buchung.
  Zum Löschen wischen.
- **Eine Buchung, zweimal erfasst:** Die App legt Doppelte zu einer zusammen. Zwei Einträge gelten als dieselbe Buchung, wenn sie denselben
  Buchungscode haben und ihre Daten sich berühren, wenn Name und Ort übereinstimmen und der Check-in höchstens einen Tag auseinanderliegt, oder wenn eine Unterkunft
  genau denselben Check-in und Check-out in derselben Stadt hat und die Namen ein aussagekräftiges Wort gemeinsam haben (eine E-Mail enthält den
  Originaltitel des Inserats, eine andere einen übersetzten). Zwei verschiedene Buchungscodes sind zwei Buchungen (zwei Nächte, die nacheinander gebucht wurden, ein Ticket hin
  und eines zurück) – ausser bei einer Unterkunft mit genau denselben Nächten: der eigenen Nummer des Hotels neben der des Portals. Verschiebt eine spätere Mail eine Unterkunft oder einen Mietwagen auf ganz andere Daten, wandert der bestehende Eintrag mit, statt dass ein zweiter entsteht – wenn die Mail den Buchungscode nennt und genau ein Eintrag dazu passt.
- **Zugangshinweis:** wie du hineinkommst – Türcode, Schlüsselbox, der Hinweis des Gastgebers. Er steht in grosser Schrift auf der Buchungsseite
  und auf der [„Jetzt“-Karte](#die-jetzt-karte). Er ist nie Teil der geteilten Reiseseite. Er liegt im Schlüsselbund des
  iPhones, nicht in der Buchungsdatei der App und nicht auf dem Push-Server. Der Text lässt sich nicht markieren;
  «Zugang kopieren» kopiert ihn so, dass er auf diesem Telefon bleibt und nach zehn Minuten weg ist. Den Code selbst zeigt die App erst nach Face ID (oder dem Code des iPhones); danach bleibt er fünf Minuten sichtbar oder bis du die App verlässt. Das lässt sich in den Einstellungen ausschalten. Auf einem iPhone ohne Code bleibt er verdeckt, und die App sagt, warum.
- **Adresskarte:** Name und Adresse in grosser Schrift, um sie einem Fahrer hinzuhalten; geht auch ohne Verbindung.
- **Wetter:** für jede Unterkunft die Vorhersage für ihre Tage in Worten („16 bis 29 Grad, kaum Regen“) und Tag für Tag.
- **Kalender:** Unterkünfte und Flüge können in den iPhone-Kalender eingetragen werden und bleiben dort aktuell. Schreiben zwei
  deiner Geräte in denselben Kalender, übernimmt das zweite den Eintrag, der schon da ist, statt einen doppelten anzulegen.

## Hinkommen: Routen und Fahrten

Jede Route und jede Fahrt beginnt **dort, wo das Handy gerade ist**, nicht dort, wo du laut Plan sein solltest.

- **Karten-App:** Google Maps oder Apple Karten, wählbar in den Einstellungen; Google Maps ist die Vorgabe, wenn es installiert ist.
- **Route:** von der Seite einer Unterkunft, aus dem Ablauf oder von der „Jetzt“-Karte.
- **Uber:** Das Ziel wird nur ausgefüllt, wenn es sicher ist. Bei einer Unterkunft mit Adresse werden Wohnung und Stockwerk
  („Depto 808“) entfernt, die Strassenadresse wird nachgeschlagen, und das Ergebnis wird nur verwendet, wenn die Karte genau diese
  Strasse und Hausnummer zurückgibt. Sonst öffnet sich Uber ohne Ziel, die Adresse liegt in der Zwischenablage, und eine
  Mitteilung sagt, dass du sie einfügen sollst. Eine Unterkunft ohne Adresse bietet gar keine Fahrt an. Im Diagnose-Protokoll steht,
  ob die Karte das Ziel bestätigt hat, nicht die Adresse selbst.
- **Bolt, Cabify, DiDi, inDrive, FREE NOW:** werden mit der Zieladresse in der Zwischenablage geöffnet. Ein Tipp auf einen Weg im Ablauf (zum Flughafen, zur Unterkunft) bietet ebenfalls Route und alle Fahrdienste; ein Flug, der nur Flughafen-Codes hat, bekommt den Ort des Flughafens aus der mitgelieferten Liste oder, wenn er dort fehlt, aus den Live-Flugdaten (FlightAware oder AeroDataBox, einmal pro Flughafen).
- **Der Taxi-Knopf** im Reiseplan, auf der „Jetzt“-Karte und im Menü einer Unterkunft bietet alle an; Uber bekommt das Ziel
  eingetragen, die anderen die Adresse zum Einfügen.
- **Wann du los musst** zum Flughafen: Abflug minus die von dir gewählte Zeit am Flughafen, minus der Weg von der Unterkunft,
  minus zehn Minuten Reserve.
- **Ein Blick auf den Ort:** «Ansehen» bei einem Ort im Plan oder «In Google Maps ansehen» im Menü einer Unterkunft (lange
  drücken) öffnet Google Maps an diesem Ort – Fotos, Öffnungszeiten, Bewertungen.

## Die „Jetzt“-Karte

Schüttle das Handy, während die App offen ist, und eine Karte zeigt, was gerade ansteht:

| Situation | Die Karte zeigt |
|---|---|
| Ein Flug in den nächsten 24 Stunden | Abflugzeit, Gate und Terminal in grosser Schrift, Status |
| Ein Flug in der Luft | Landezeit, Gepäckband, falls bekannt |
| In den letzten vier Stunden gelandet | Gepäckband in grosser Schrift und die Unterkunft, in die du nach diesem Flug eincheckst |
| Kein Flug, aber heute eine Unterkunft | die Unterkunft von heute |

Bei einer Unterkunft zeigt die Karte den Zugangshinweis in grosser Schrift (mit «Zugang kopieren»), die Adresse sowie Knöpfe für Uber und für eine Route von
deinem Standort. Wenn nichts ansteht, passiert beim Schütteln nichts.

iOS lässt keine App ein Schütteln bemerken, solange sie nicht auf dem Bildschirm ist. Dafür gibt es die Aktion **„Jetzt anzeigen“** in der
App Kurzbefehle: Lege sie auf die Aktionstaste oder auf ein Doppeltippen auf die Rückseite des Handys
(Einstellungen → Bedienungshilfen → Tippen → Auf Rückseite tippen), und die Karte öffnet sich von überall. Der Link `awaymate://now` macht dasselbe.

## Camper-Tagebuch

Für Reisen mit dem Camper, bei denen es keine Buchungs-E-Mails zu lesen gibt.

- **„Heute Nacht hier“** (Reisen → **+** → „Heute Nacht hier (Camping)“; sobald die erste Nacht eingetragen ist, ein grosser Knopf oben im
  Tab Reisen): Die App nimmt die Position des Handys, schlägt Ort und Namen vor und speichert die Nacht als Campingplatz,
  Stellplatz oder „Frei stehen“, mit einer Notiz, wenn du willst.
- **Länger bleiben:** Ist das Handy noch höchstens 300 Meter vom Platz der letzten Nacht entfernt, wird der Eintrag um eine Nacht verlängert,
  statt dass ein neuer entsteht.
- **Die Fahrt:** Vom vorherigen Platz zum neuen fragt die App die Karte nach der Autoroute und speichert
  Kilometer und Zeit. Das ist die Route, die die Karte vorschlägt, nicht die tatsächlich gefahrene; Umwege sind nicht dabei.
- **Start der Reise:** Bei der ersten Nacht einer Reise fragt die App, wo ihr losgefahren seid, damit die erste Etappe mitzählt. Der Ort wird
  für die nächste Reise gemerkt.
- **Die Reise:** Nächte gehören zu der Reise, die den Tag abdeckt; gibt es keine, legt die App eine an („Unterwegs
  November 2026“) und verlängert sie Nacht für Nacht.
- **Eine Reise beenden:** „Camping-Reise beenden“ schliesst die Reise mit der letzten eingetragenen Nacht ab; die nächste eingetragene Nacht beginnt eine
  neue Reise. Eine Reise endet auch einfach, wenn keine Nächte mehr eingetragen werden.
- **In der Reise:** Ein Abschnitt „Camping“ fasst Nächte, Plätze und Kilometer zusammen, listet jeden Platz zum Öffnen und Ändern auf,
  löscht durch Wischen und fügt von Hand eine Nacht für einen vergangenen Tag hinzu.
- **In der Statistik:** Nächte pro Art des Platzes, Länder, gefahrene Kilometer, längste und durchschnittliche Etappe.

Von Hand hinzugefügte Nächte haben keine gespeicherte Position: Für sie wird keine Fahrt berechnet, und sie lassen kein Land auf der Karte aufleuchten.

## Statistik

Der Tab Statistik hat zwei Teile, zwischen denen du oben wechselst, im Stil einer Abflugtafel. Die Jahres-Chips und „Geplante
mitzählen“ gelten für beide.

**Flüge**

| Abschnitt | Was er zeigt |
|---|---|
| Anzahl | Anzahl Flüge auf Fallblättern |
| Rubbelkarte | siehe [Die Rubbelkarte](#die-rubbelkarte) |
| Strecke | Kilometer, Zeit in der Luft, wie oft um die Erde, Anteil des Wegs zum Mond |
| Rekorde | längster und kürzester Flug, nördlichster / südlichster / östlichster / westlichster Flughafen, meiste Flüge an einem Tag, grösste Verspätung |
| Länder | Ländercodes als Stempel, Flughäfen und – wenn ein Jahr gewählt ist – die in diesem Jahr neuen Länder |
| Gewohnheiten | liebster Wochentag, Anteil der Abflüge am Morgen / tagsüber / am Abend / nachts, Flüge pro Monat des Jahres |
| Am häufigsten | Airlines, Flughäfen, Strecken |
| Pünktlichkeit | Anteil der Ankünfte mit weniger als 15 Minuten Verspätung, durch Verspätung verlorene Zeit, die pünktlichste Airline (mindestens dreimal geflogen) |
| Flugzeuge | Anzahl Typen, dasselbe Flugzeug (nach Kennzeichen) mehrmals geflogen, häufigste Typen |
| Rückblick | ein Bild der wichtigsten Zahlen zum Teilen |

Annullierte Flüge zählen nie. Ein Flug gehört zu dem Jahr, das am Abflughafen gilt.
Bei Flügen ohne bekannte Zeiten wird die Zeit in der Luft aus der Distanz geschätzt.

**Unterwegs**

| Abschnitt | Was er zeigt |
|---|---|
| Anzahl | Nächte auswärts auf Fallblättern |
| Unterkünfte | Anzahl, Anteil am gewählten Jahr, durchschnittliche Dauer, längster Aufenthalt, Nächte pro Monat |
| Wo gebucht | Nächte pro Buchungsplattform |
| Städte | Städte nach Nächten |
| Mit dem Camper | siehe [Camper-Tagebuch](#camper-tagebuch) |
| Reisen | Anzahl Reisen, längste Reise |
| Am Boden | Zugfahrten, Busfahrten, Fähren, Mietwagentage |
| Was gezählt wird | jeder gezählte Eintrag, zum Öffnen und Korrigieren oder Löschen |

Gezählt werden nur Unterkünfte und Fahrten, die **innerhalb einer deiner Reisen liegen**. E-Mails bringen auch Buchungen anderer Leute oder
solche, die nie angetreten wurden; ausserhalb einer Reise waren sie unsichtbar und liessen sich nicht korrigieren, darum zählen sie nicht mehr.

**Der Jahresrückblick**

Ab dem 1. Dezember steht zuoberst im Tab Statistik ein Banner „Dein Reisejahr …“. Im Januar zeigt es das eben zu Ende gegangene
Jahr, und für jedes frühere Jahr erscheint es, sobald du den Chip dieses Jahres wählst. Es öffnet eine Folge von Karten im
Vollbild zum Durchtippen: rechts tippen für die nächste, links für die vorherige, nach unten wischen zum Schliessen.

| Karte | Was sie zeigt |
|---|---|
| Start | das Jahr, erster und letzter Flug |
| Flüge | Anzahl Flüge, wie viele noch geplant sind, stärkster Monat, meiste Flüge an einem Tag, Flüge pro Monat |
| Strecke | Kilometer, Zeit in der Luft, Schnitt pro Flug, Kilometer pro Tag des Jahres, Flüge über 4000 km |
| Anders gesagt | die Strecke in Vergleichen: Runden um die Erde, zu Fuss, mit dem Velo, die Raumstation, der Mond oder Marathons |
| Strecken | die Strecken und Flughäfen des Jahres auf der Punktekarte |
| Über den Wolken | die Zeit in der Luft in Fussballspielen, Spielfilmen, Nächten Schlaf und als Anteil des Jahres |
| Länder | Anzahl Länder, ihre Codes als Stempel, die in diesem Jahr neuen Länder, Kontinente |
| Zeitreise | um wie viele Stunden die Uhr vor- und zurückgestellt wurde, der grösste Sprung, was unter dem Strich bleibt |
| Rekorde | längster und kürzester Flug, nördlichster / südlichster / östlichster / westlichster Flughafen, grösste Verspätung |
| Kurios | frühester und spätester Abflug, längste Pause am Boden, Abflüge vor 7 Uhr, Nachtflüge, Wochenende, Freitag der 13. |
| Am häufigsten | Airline, Flughafen, Strecke, Flugzeugtyp, liebster Wochentag |
| Pünktlichkeit | Anteil der Ankünfte mit weniger als 15 Minuten Verspätung, durch Verspätung verlorene Zeit, grösste Verspätung |
| Fussabdruck | das CO₂ der Flüge als grobe Schätzung (nur CO₂, ein Platz in der Economy), verglichen mit Bäumen, Autofahrt und Cheeseburgern |
| Unterwegs | Nächte auswärts, Anteil des Jahres, Reisen, längste Reise, längster Aufenthalt, Städte, Nächte mit dem Camper |
| Dein Reisetyp | was das Jahr über dich sagt, zum Beispiel Frühaufsteher, Nachteule, Langstrecken-Profi oder Entdecker |
| Zusammenfassung | die wichtigsten Zahlen des Jahres auf einer Karte |

Die Karten mit Vergleichen enden auf einem Satz, der von Jahr zu Jahr ein anderer sein kann.

Der Rückblick gilt dem ganzen Jahr: Flüge und Nächte, die **noch geplant sind, zählen immer mit**, egal wie „Geplante
mitzählen“ steht; annullierte Flüge nie. Eine Karte entfällt, wenn es zu ihr nichts zu sagen gibt (die Pünktlichkeit zum
Beispiel braucht drei Flüge mit bekannten Zeiten). Jede Karte lässt sich als Bild im Format eines Handy-Bildschirms teilen
(1080 × 1920).

## Die Rubbelkarte

Die Welt als Raster aus Punkten, zuoberst in der Flugstatistik. Jedes Land, in dem du schon warst, leuchtet.

- **Von selbst** leuchten die Länder deiner Flüge (gemäss dem Jahresfilter) und der Camper-Nächte, die an
  einer Position eingetragen wurden.
- **Von Hand:** Tippe ein Land an; sein Name erscheint mit dem Knopf „War ich schon“. Das ist für Länder gedacht, in die kein Flug
  in der App führt. Eine Markierung lässt sich wieder entfernen. Von Hand gesetzte Markierungen leuchten immer, egal welches Jahr gewählt ist.
- **Aus einer Liste:** «Länder aus der Liste wählen» öffnet alle Länder nach Kontinent, mit Suchfeld – einfacher, als ein
  kleines Land auf der Karte zu treffen. Länder, die deine Flüge und Übernachtungen schon zum Leuchten bringen, sind angehakt und bleiben es.
- **Aus Google Maps:** „Aus Google Maps übernehmen“ liest einen Export der Google-Maps-Zeitachse (Google Maps →
  Profilbild → Einstellungen → Persönliche Inhalte → Zeitachsendaten exportieren → in Dateien sichern) und bietet die gefundenen
  Länder an. Verwendet werden nur Orte, an denen du dich aufgehalten hast, nicht die Wege dazwischen; ein Flug lässt also die überflogenen
  Länder nicht aufleuchten. Die Datei wird auf dem Handy gelesen und nicht aufbewahrt.
- Strecken sind gepunktete Linien, Flughäfen kleine Quadrate, eingetragene Plätze Ringe, ein Flug in der Luft ein heller Punkt.
- Unter der Karte: „x von 195 Ländern“ mit dem Anteil an der Welt, dazu die Kontinente.
- Ein Doppeltippen wechselt zwischen der ganzen Welt und dem Ausschnitt, in dem deine Daten liegen.

## E-Mail-Import

Im Nerd-Modus, mit einem verbundenen Postfach:

- **Postfach:** jedes Postfach über IMAP (Adresse und Passwort; Gmail, iCloud und Yahoo mit einem App-Passwort) oder Anmeldung
  mit einem Microsoft-Konto. E-Mails werden nur gelesen, nie verändert oder als gelesen markiert.
- **Was gefunden wird:** Flüge (Bestätigungen, Änderungen, Annullierungen, Check-in-Mails, Bordkarten) und Buchungen
  (Unterkünfte, Mietwagen, Züge, Busse, Fähren, Aktivitäten).
- **Wessen Buchungen:** Ist dein Name eingetragen, werden nur Buchungen übernommen, bei denen du Passagier oder Gast bist; weitergeleitete E-Mails,
  die an jemand anderen gerichtet sind, werden ausgelassen.
- **Nur was ein Anbieter bestätigt, zählt.** Mails, die du selbst geschrieben hast (Gesendet, Entwürfe), werden nicht
  gelesen, und eine Mail, die nur um etwas bittet – eine Anfrage zur Umbuchung, eine Nachricht an die Versicherung –,
  ist weder eine Buchung noch eine Stornierung.
  Bei einem Microsoft-Konto wird auch der Junk-Ordner ausgelassen, und die automatische Prüfung überspringt auch
  gelöschte Mails.
- **Ohne KI-Key** werden nur Flüge erkannt, gratis. **Mit einem KI-Key** (Claude oder OpenAI) wird der Text von
  E-Mails, die nach Reise aussehen, von der KI gelesen, die auch Unterkünfte und Fahrten findet. Namen werden so übernommen, wie sie dastehen, nicht übersetzt.
- **Der Zugang:** Mit einem KI-Key findet die App den Zugang einer Unterkunft (Türcode, Schlüsselbox) in der Buchungsmail. Sie
  trägt ihn nie von selbst ein: Er wartet bei der Unterkunft als Vorschlag («Aus einer Mail»), bis du ihn angesehen und
  mit «Hinweis eintragen» bestätigt hast – eine Mail kann von jedem kommen. Der Mailtext geht samt Code an den
  KI-Anbieter, den du gewählt hast.
- **Mails können nicht einfach löschen oder ändern:** Ein Buchungscode zählt nur, wenn er in der Mail selbst steht.
  Eine Storno-Mail annulliert einen Flug oder entfernt eine Unterkunft nur, wenn sie den Code dieser Buchung nennt; ohne
  ihn bekommst du eine Mitteilung, dass du es bei der Airline prüfen sollst (das gilt auch für einen Flug ohne gespeicherten Buchungscode, etwa einen von Hand erfassten; ein aus einer Mail übernommener Flug behält den Code dieser Mail). Eine Unterkunft mit Zugangshinweis wird als
  storniert markiert, nie entfernt. Eine Umbuchungs-Mail ersetzt einen Flug nur mit dem vollständigen, passenden
  Buchungscode, und eine spätere Mail ändert die Daten oder den Namen einer gespeicherten Unterkunft nur mit dem
  passenden Code – sonst ergänzt sie nur, was leer war. Eine Mail mit einem anderen Buchungscode für genau dieselbe Unterkunft wird
  vermerkt: Wird der gespeicherte Code später storniert, bleibt die Unterkunft unter dem neuen Code bestehen (du hast neu
  gebucht), und die Mitteilung sagt das. Eine Unterkunft, die nach ihrer Stornierung wieder gebucht wird, kommt als neue
  Buchung herein. Die Nachricht von einer Stornierung oder Änderung wird nur einer
  Mail geglaubt, die die KI einzeln gelesen hat, nicht einer, die zusammen mit anderen gelesen wurde.
- **Automatische Prüfung** im Hintergrund und ein Knopf, der sofort prüft oder die letzten 30 Tage erneut liest (das
  holt auch einen Flug zurück, den du aus Versehen gelöscht hast). Ein sehr volles Postfach wird in Runden gelesen: zuerst
  die neuesten 250 Mails, die älteren bei den nächsten Prüfungen, bis nichts mehr offen ist.
- **Robustheit:** Eine unlesbare E-Mail blockiert die anderen nicht; eine E-Mail, die zweimal fehlgeschlagen ist, wird nicht nochmals gesendet.

## Teilen mit Familie und Freunden

- **Statusmeldung** zu einem Flug, als Text.
- **Flug- oder Reiseplan als PDF.**
- **Kalenderdatei** (.ics) einer Reise.
- **Status-Link** (mit eigenem Server): eine Seite im Browser, ohne App, in der Sprache der Empfängerin oder des Empfängers: Zeiten
  mit Verspätung, Gate, Terminal, Gepäckband, Live-Karte mit der Position des Flugzeugs sowie Höhe, Geschwindigkeit und verbleibende
  Distanz während des Flugs. Darunter steht der **Verlauf**: jede Mitteilung, die der Server zu diesem Flug verschickt hat
  (Gate, neue Abflugzeit, Boarding, Gate verlassen, Start, Landung, Gepäckband, Annullierung), mit ihrer Zeit, die neueste
  zuoberst. Der Link lässt sich nicht erraten, kann widerrufen werden, endet, wenn du den Flug löschst,
  und endet von selbst einen Tag nach der Landung.
- **Reise-Link** (mit eigenem Server): eine Seite für eine ganze Reise mit bis zu 60 Flügen und Unterkünften insgesamt in der richtigen Reihenfolge, mit dem Ort, an dem
  die reisende Person gerade ist, und der Live-Seite zu jedem Flug. Sie zeigt Namen, Städte und Daten der Unterkünfte – keine
  Adressen, Buchungscodes oder Zugangshinweise. Der Link endet, wenn du die Reise löschst, und von selbst einen Tag nach
  dem letzten Tag der Reise.
- **Einladungen** (mit eigenem Server): Lade jemanden mit einem Link ein (`awaymate://invite?…`). Dessen App sucht dann
  Flüge, zeigt den Live-Status und bekommt Mitteilungen über deinen Server und deine Keys, ohne dass auf der anderen Seite
  etwas eingerichtet werden muss. Eine monatliche Obergrenze pro Person schont dein Kontingent; eine Einladung lässt sich zurücknehmen.
  Der Link fragt zuerst: Die App zeigt, an welchen Server die Flüge gehen würden. Eine Einladung gilt für höchstens drei Telefone.
- **Abgleich zwischen deinen eigenen Geräten** (mit eigenem Server): Flüge, Reisen und Buchungen bleiben auf iPhone und iPad
  gleich. Das persönliche Profil wird nur abgeglichen, wenn «Persönliches Profil mit abgleichen» eingeschaltet ist
  (standardmässig aus, pro Gerät einzustellen). Dokumente, Keys und Zugangshinweise werden nicht übertragen.

## Connector für KI-Assistenten

Mit eigenem Server und eingeschaltetem Geräteabgleich können Claude, ChatGPT oder ein anderer Assistent über einen MCP-Endpunkt
mit deinen Reisedaten arbeiten.

- **Aus, bis du ihn einschaltest** (Einstellungen → Connector). Du legst ein Connector-Passwort fest; ein Assistent meldet sich damit
  einmal an (OAuth). Du kannst jederzeit alle Assistenten abmelden; ein neues Passwort (10 bis 200 Zeichen) bewirkt dasselbe. Auch bei ausgeschaltetem Geräte-Abgleich lässt sich der Connector auf dieser Seite ausschalten. Wenn du einem Assistenten mehr erlaubst (Schreiben, Persönliches), werden ebenfalls
  alle abgemeldet: Niemand bekommt neue Rechte, ohne sich neu anzumelden. Die Anmeldeseite nennt die Rechte, auch
  Persönliches mit Gesundheitsangaben.
- **Lesen:** Reisen, Flüge, Buchungen mit ihren Adressen, Packliste, Checkliste; das Profil nur mit „Persönliches
  mitgeben“ und wenn das Profil abgeglichen wird.
- **Schreiben** (nur wenn du es erlaubst): Buchungen, Reisen und Flüge hinzufügen, ändern und löschen; den Reiseplan schreiben; Punkte auf Checkliste
  und Packliste abhaken oder ergänzen; das Profil ausfüllen; den Zugangshinweis einer Unterkunft setzen. Eine Reise ändern oder
  löschen braucht ihren genauen Namen oder ihre ID.
- **Türcodes bleiben auf deinen Geräten.** Der Zugangshinweis einer Unterkunft liegt im Schlüsselbund des iPhones, nicht auf
  dem Push-Server; mit eingeschaltetem iCloud-Schlüsselbund bringt Apple ihn Ende-zu-Ende-verschlüsselt auf deine anderen
  Geräte. Ein Code, den ein Assistent hinterlegt, wird auf dem Server sofort verschlüsselt – mit einem Schloss, das nur deine
  Geräte öffnen können. Er gilt nicht von selbst: Das Telefon schickt eine Mitteilung, die Unterkunft zeigt den Vorschlag
  neben dem bisherigen Hinweis, und erst «Übernehmen» (und danach das Sichern der Unterkunft) setzt ihn ein; «Verwerfen»
  lässt ihn fallen. Bevor ein Assistent einen Code hinterlegen kann, muss das Telefon einmal mit einer aktuellen
  Version abgeglichen haben.
- **Türcodes nur speichern, nie lesen:** Ein Assistent kann den Zugangshinweis einer Unterkunft hinterlegen oder ersetzen,
  aber nie auslesen – auch nicht mit „Persönliches mitgeben“. Kein Tool gibt ihn zurück; der Assistent sieht nur, dass einer auf das
  Telefon wartet.
- Mit „Persönliches mitgeben“ sieht der Assistent auch Buchungscodes, Notizen, Tagespläne und Notizen zu Listenpunkten. Adressen sieht er immer. Das Profil kann er nur lesen oder bearbeiten, wenn zusätzlich ein Profil auf dem Server liegt und die jeweilige Berechtigung aktiv ist.
- **Feste Regeln für Orte:** Beim Verbinden erfährt der Assistent, wie er Namen (genau wie auf der Buchung, nicht übersetzt),
  Städte (nur die Stadt) und Adressen (eine Zeile: Strasse und Hausnummer, Postleitzahl falls bekannt, Stadt, Land; keine
  Wohnungs- oder Stockwerknummer, nie Koordinaten) schreiben muss, damit die Karte für eine Fahrt die richtige Tür
  findet. Fehlt eine Adresse oder die Hausnummer, steht das in der Antwort an den Assistenten.
- **Typische Anwendungen:** „Plane drei Tage in Lissabon und trag sie in meine Reise ein“, „Trag diese Buchung ein“ mit einem Bildschirmfoto,
  „Speichere den Türcode aus dieser Nachricht bei meiner Unterkunft“.
- Eine Änderung erreicht das Handy beim nächsten Abgleich. Wenn der Connector neue Fähigkeiten bekommen hat, trenne ihn im Assistenten, verbinde ihn
  neu und beginne einen neuen Chat, denn Assistenten merken sich die Liste der Tools.

- **Hilfe bei der Einrichtung:** Der Assistent sieht, was in der App eingerichtet ist – als Ja/Nein, nie einen Key – und hat die
  Schritt-für-Schritt-Anleitungen; so kann er sagen, was noch fehlt, und dich hindurchführen.

Details: [`server/README.md`](server/README.md#connector-for-ai-assistants-mcp).

### Die App mit einem Assistenten einrichten

**Am schnellsten:** Schick irgendeinem Assistenten (ChatGPT, Claude, Gemini …) diesen Satz: „Hilf mir, die App Awaymate
auf meinem iPhone einzurichten. Lies zuerst diese Anleitung: https://awaymate.ranobody.workers.dev/setup.md“. Die Anleitung beginnt mit dem
Installieren über TestFlight und steht auch auf der Webseite, mit einem Knopf, der den Satz kopiert.

Ohne Server und ohne Connector: Gib deinem Assistenten den Link zu
[`docs/ASSISTANT-SETUP.md`](docs/ASSISTANT-SETUP.md) und sag „Hilf mir, Awaymate mit dieser Anleitung einzurichten“. Die Seite ist
für einen Assistenten geschrieben: Er fragt, was du verwenden willst, führt dich Schritt für Schritt durch Flugdaten, Postfach, KI-Key, Kalender und
den Push-Server und hat die Anweisung, im Chat nie nach einem Key oder Passwort zu fragen.

## Einstellungen

| Bereich | Was dort eingestellt wird |
|---|---|
| Nerd-Modus | schaltet die erweiterten Teile ein oder aus |
| Flugdaten | Datenquelle (FlightAware, AeroDataBox, beide kombiniert), Keys, mit einer Anleitung neben jedem Feld |
| Zuhause und Reisender | Heimat-Flughafen, Heimat-Haltestelle, dein Name wie auf dem Ticket, wie früh du am Flughafen sein willst |
| Mitteilungen | Mitteilungen bei Änderungen, Erinnerungen, Live-Aktivität, Reisemodus, automatisches Aktualisieren |
| E-Mail | Postfach (IMAP oder Microsoft), automatische Prüfung, gefundene Flüge ohne Nachfrage hinzufügen, KI-Anbieter und Key |
| Kalender | Flüge und Unterkünfte in den Kalender eintragen; Flüge daraus importieren |
| Karten-App | Google Maps oder Apple Karten |
| Echtzeit-Pushs | Adresse und Passwort deines eigenen Servers, Geräteabgleich («Persönliches Profil mit abgleichen», «Kopie auf dem Server löschen»), Einladungen, Connector |
| Profil | Pass, „Über mich“, Reisefragen, Dinge für jede Packliste |
| Daten | JSON-Export und -Import, Diagnose-Protokoll, alle Flüge löschen |

„Einrichtung Schritt für Schritt“ listet der Reihe nach auf, was sich einrichten lässt, mit dem, was es jeweils bringt und kostet.

**Diagnose-Protokoll** (Einstellungen → Daten): was die App zuletzt abgefragt hat und was die Quellen geantwortet haben – Aktualisierungen, Wahl
der Quelle, Live-Positionen, Abgleich, Mail-Prüfungen, ob das Ziel einer Fahrt bestätigt wurde. Es enthält keine Keys, Passwörter, E-Mail-Inhalte oder Adressen deiner Unterkünfte
und ist zum Teilen da, wenn etwas schiefgeht.

**Stufen und Abstürze:** Das Protokoll hat drei Stufen: aus, «Normal» (die Vorgabe) und «Ausführlich» (jeder
Abgleich-Schritt, jede Anfrage an eine Flugdaten-Quelle mit Antwortcode und Dauer, Hintergrundläufe, Mail-Prüfungen). Es hält jeden Start der
App fest, ein unerwartetes Ende im Vordergrund und die Absturz- und Hänger-Berichte, die iOS selbst sammelt. Die geteilte
Datei beginnt mit einer Übersicht in Ja/Nein und Zahlen – welche Schlüssel im Schlüsselbund liegen, wie viele Zugangshinweise
hinterlegt und dort bestätigt sind, was der Abgleich mitgibt – nie ein Wert. «Protokoll leeren» leert es.

**Sprachen:** Deutsch, Englisch, Französisch, Italienisch, Spanisch (richtet sich nach der Sprache des iPhones).

## Erste Schritte

Die App hat zwei Modi.

**Einfacher Modus** (damit beginnt eine frische Installation): nichts einzurichten. Eine Willkommensseite fragt nach deinem Namen und der
Stadt, von der du meistens abfliegst. Flüge werden von Hand eingetragen – Stadt eintippen, Flughafen wählen – oder aus dem
iPhone-Kalender übernommen. Start, Position und Landung kommen aus den kostenlosen ADS-B-Netzwerken; Reisen, Packliste, Checkliste
für zu Hause, Landesinfo, Wetter, Erinnerungen, das Camper-Tagebuch und die Statistik funktionieren ebenfalls. Gates und Verspätungen gibt es
mit einer Einladung oder dem Nerd-Modus; der E-Mail-Import braucht den Nerd-Modus.

**Nerd-Modus** (Einstellungen → Nerd-Modus; schaltet sich von selbst ein, sobald Keys eingetragen wurden):

1. **Einstellungen → Flugdaten:** Datenquelle wählen und deinen Key eintragen. Empfohlen: „Beide kombiniert“.
   Unter jedem Feld führt dich „So bekommst du den Key“ Schritt für Schritt durch die Anmeldung.
2. **Einstellungen → Zuhause:** Heimat-Flughafen und Heimat-Haltestelle.
3. **Einstellungen → Reisender:** dein Name wie auf dem Ticket (damit aus E-Mails nur deine eigenen Flüge übernommen werden).
4. Einen Flug hinzufügen: in der Flugliste auf **+** tippen.
5. Wenn du willst: KI-Key für den E-Mail-Import, ein Postfach verbinden, den Kalender einschalten, dein eigener Push-Server.

Alle Anleitungen stehen auch in der App, direkt neben dem Feld, zu dem sie gehören.

## Keys und Dienste

| Wofür | Dienst | Kosten | Nötig? |
|---|---|---|---|
| Flugstatus, Zeiten, Zubringer | [FlightAware AeroAPI](https://www.flightaware.com/aeroapi/portal/) („Personal“) | monatliches Gratis-Guthaben, danach pro Abfrage | eine der beiden Quellen |
| Flugstatus, Gates, Flüge weit in der Zukunft | [AeroDataBox](https://rapidapi.com/aedbx-aedbx/api/aerodatabox) über RapidAPI | Gratis-Tarif mit wenigen Abfragen | eine der beiden Quellen |
| Live-Position, Start, Landung | adsb.lol, airplanes.live, OpenSky | gratis, kein Key | automatisch |
| Hotels, Autos und Züge in neuen E-Mails und geteilten PDFs lesen | Claude (Anthropic) oder OpenAI | pro Nutzung, meist Rappenbeträge | freiwillig |
| Das Postfach durchsuchen | jedes Postfach über IMAP (Adresse und Passwort; Gmail, iCloud, Yahoo mit einem App-Passwort) oder Anmeldung mit einem Microsoft-Konto | gratis | freiwillig |
| Wetter, Wechselkurs, ÖV | Open-Meteo, Coinbase, transport.opendata.ch | gratis, kein Key | automatisch |

**„Beide kombiniert“** verwendet FlightAware für die nächsten zwei Tage und den Live-Status, AeroDataBox für Flüge, die weiter
in der Zukunft liegen, und für Gate, Terminal, Check-in und Gepäckband. Fällt eine Quelle aus, springt die andere ein. Führt FlightAware einen Flug unter der Nummer einer anderen Airline als der gebuchten, wird er am letzten Tag vor dem Abflug über sein Flugzeug gefunden (App und Server).

**KI-Guthaben:** Die KI wird nur für eines gebraucht: neue Reise-E-Mails (Flüge, Unterkünfte, Mietwagen, Züge)
und geteilte PDFs zu lesen. Die Mail-Prüfung im Hintergrund liest nur neue E-Mails, die nach Reise aussehen; ohne solche E-Mails kostet sie
nichts. Ohne KI-Key werden nur Flüge erkannt, gratis. Reisepläne und Packlisten macht keine KI
in der App; dafür ist der [Connector](#connector-für-ki-assistenten) da.

**Microsoft-Postfach:** „Mit Microsoft anmelden“ funktioniert ohne jede Einrichtung; die App bringt ihre eigene Registrierung mit
(eine öffentliche Client-ID, kein Geheimnis). Wenn du die App unter deiner eigenen Bundle-ID baust, brauchst du eine eigene Registrierung:
[entra.microsoft.com](https://entra.microsoft.com) → App-Registrierungen → Neue Registrierung → Kontotyp „persönliche
Microsoft-Konten“ → Plattform „iOS/macOS“ mit deiner Bundle-ID → Berechtigungen `Mail.Read`, `User.Read` → die
Client-ID in der App eintragen.

## Dein eigener Push-Server (optional)

Ohne Server aktualisiert sich Awaymate, solange die App offen ist oder wenn iOS sie im Hintergrund laufen lässt
(„Reisemodus“). Mit deinem eigenen Server kommen Mitteilungen sofort, auch auf einem gesperrten iPhone, und die
Live-Aktivität aktualisiert sich von selbst.

- Läuft **gratis auf Cloudflare Workers** (oder als Docker-Container irgendwo).
- Schreibt Mitteilungen in der Sprache des iPhones (Deutsch, Englisch, Französisch, Italienisch, Spanisch).
- Live-Daten für die Statusseite: zuerst die kostenlosen Netzwerke (nach Rufzeichen, Transpondercode und Kennzeichen), dazu
  die Position, die die App selbst gerade sieht; wird nichts gefunden, fragt der Server FlightAware höchstens alle 5 Min. nach der Position
  geteilter Flüge (jede Abfrage kostet ein wenig von deinem eigenen Guthaben).
- Liefert auch die **Statusseite** (`/s/<random code>`) und die **Reiseseite** (`/t/<random code>`) für Familie &
  Freunde aus und speichert das Dokument für den **Abgleich zwischen deinen eigenen Geräten** (`/data`, nur mit dem Server-Passwort).
- Verwendet **deinen eigenen** FlightAware-Key; ohne Key meldet er Start und Landung über ADS-B.
- Mitteilungen gehen über ein **Relay**, das der Herausgeber der App betreibt, an Apple (Apple nimmt sie nur vom
  Herausgeber an). Das Relay sieht weder Keys noch Fluglisten.

Kurz gesagt: Projekt forken → Cloudflare-Konto → vier Secrets in deinem Fork
(`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `SERVER_TOKEN`, `RELAY_URL`) → den Workflow
"Deploy push server" ausführen → Adresse und Passwort in Awaymate unter *Einstellungen → Echtzeit-Pushs* eintragen.

**Ein eigener Name für den Server (optional):** Leg im Geheimnis `SERVER_NAME` einen beliebigen Namen ab (Kleinbuchstaben,
Ziffern und Bindestriche). Der Ablauf betreibt deinen Server dann unter diesem Namen; die Adresse steht nirgends im
öffentlichen Projekt und wird im Build-Protokoll geschwärzt. Läuft schon ein Server unter dem Standardnamen, übergibt er
alles (Geräte, Einladungen, Connector, abgeglichene Daten) und zeigt deinen Telefonen und Gästen danach nur noch den Weg zur
neuen Adresse; die App fragt, bevor sie sie übernimmt (nur bestätigen, wenn du den Server selbst umgezogen hast). Danach den Connector im Assistenten mit der neuen Adresse neu eintragen (sie
steht in der App). Früher geteilte Links funktionieren weiter, solange der alte Server besteht. Den Namen später nochmals
zu ändern geht genauso: Der Ablauf findet den Server, der wirklich in Gebrauch ist, und zieht von dort aus um.

Schritt für Schritt: in der App unter *Einstellungen → Echtzeit-Pushs → So richtest du den Server ein*.
Technische Details und Docker: [`server/README.md`](server/README.md). Relay-Adresse: siehe [Relay](#relay).

## Wie aktuell sind die Daten?

| Phase | Flugdaten werden abgefragt |
|---|---|
| mehr als 24 h vor dem Abflug | alle 12 h |
| 24 h bis 4 h | alle 2 h |
| 4 h bis 75 Min. | alle 15 Min. |
| 75 Min. vor dem Abflug bis zum Start | alle 5 Min. (auch über die geplante Zeit hinaus und während des Rollens) |
| in der Luft | alle 15 Min., in den letzten 40 Min. alle 5 Min. |
| nach der Landung | alle 10 Min., bis das Gepäckband bekannt ist (max. 1 h) |

Dazu kommt jede Minute die kostenlose Live-Position, sobald der Flug in der Luft ist. Fehlgeschlagene Abfragen werden
in wachsenden Abständen wiederholt; ein aufgebrauchtes Kontingent pausiert nur die betroffene Quelle. Ein typischer Flug braucht etwa 15–40 kostenpflichtige
Abfragen. Mit deinem eigenen Push-Server prüft der Server jede Minute.

**Was zwischen den Starts erhalten bleibt.** Was sich nicht im Minutentakt ändert, wird einmal abgefragt und dann auf dem
iPhone behalten: wo eine Unterkunft auf der Karte liegt (bis sich Name oder Adresse ändern), die Reisezeiten zwischen den
Stationen einer Reise (zwei Wochen), die Vorhersage für eine Unterkunft (drei Stunden), wo eine Stadt liegt, die Orte
des Reiseplans und die letzten Wechselkurse. iOS darf diesen Speicher bei Platzmangel leeren; er füllt sich dann einfach
wieder.

## Wo die KI steckt

Die App selbst braucht eine KI nur für eines: neue Reise-E-Mails und geteilte PDFs von selbst zu lesen, damit Buchungen erscheinen,
ohne dass jemand danach fragt. Alles, was ein Gespräch ist – ein Reiseplan, eine Packliste, die zur Reise passt, das Ausfüllen
des Profils, das Eintragen einer Buchung aus einem Dokument – erledigt dein eigener Assistent (Claude, ChatGPT) über den
Connector, mit dem Abo, das du schon hast.

## Datenschutz

- Für den Kalenderabgleich wählst du einen Zielkalender. Alle mit Leserechten sehen dort Reisedaten, Orte und Zeiten. Notizen und Buchungsreferenzen werden ausgelassen. Ältere Termine ohne App-Markierung bleiben bestehen. Prüfe diese nach einem Update selbst.
- **Vor dem nächsten Abgleich alle Geräte aktualisieren.** Ältere Versionen können persönliche Häkchen und Notizen verlieren, wenn sie eine neuere Reise vom Server übernehmen.
- Persönliche Punkte einer einzelnen Packliste bleiben lokal. Beim Profilabgleich wird die Vorlage für neue Listen geteilt. Die Freigabe gilt pro Gerät. Ein anderes Gerät kann sein Profil weiterhin teilen.
- Für neue Live-Links den eigenen Server aktualisieren. Pro Gerät sind bis zu fünf freigegebene Reisen mit je 60 Einträgen möglich. Erst nach der Bestätigung des Servers kann der Link geteilt werden.
- Flüge, Reisen, Buchungen, Dokumente und alle Keys werden **standardmässig auf dem iPhone** gespeichert. API-Keys, das
  Server-Passwort, ein Einladungscode, das persönliche Profil und die Angaben des Entschädigungsformulars (Name, Adresse,
  Bankverbindung) liegen im Schlüsselbund des iPhones, nicht in der Einstellungsdatei. Es gibt kein Konto und keinen
  zentralen Server.
- Abfragen gehen direkt vom Gerät an die Dienste, deren Keys du eingetragen hast.
- Für die KI-Erkennung wird der Text von Reise-E-Mails an den von dir gewählten KI-Anbieter gesendet – so, wie er ist,
  samt Türcode, falls die Mail einen enthält.
- Ein IMAP-Postfach wird direkt vom iPhone gelesen; sein Passwort liegt im Schlüsselbund und wird nur an den
  Mail-Anbieter gesendet. E-Mails werden weder verändert noch als gelesen markiert.
- Dein eigener Push-Server erhält die kommenden Flüge, die Flüge, für die du einen Link geteilt hast, die Zeitzone des
  Telefons und, falls eingetragen, deine Keys für FlightAware und AeroDataBox. Ein Key, den du in der App entfernst,
  wird beim nächsten Abgleich vom Server entfernt.
- Beim Geräteabgleich speichert dein Server Flüge, Reisen und Buchungen ohne Türcodes im Klartext. Der Profilabgleich ist pro Gerät standardmässig aus. Schaltest du ihn aus, entfernt dieses Gerät das Profil beim nächsten erfolgreichen Abgleich. Andere Geräte mit aktiver Freigabe können es wieder hochladen.
- Ein Status-Link zeigt den Flug allen, die den Link haben. Ein Reise-Link zeigt bis zu 60 Einträge mit Flügen und den Namen, Städten und Daten der Unterkünfte. Adressen, Buchungscodes und Zugangshinweise bleiben verborgen. Für die Karte werden Kacheln von OpenStreetMap und die Kartenbibliothek von unpkg.com geladen.
- Die Antworten des Reiseprofils und die daraus erstellte Liste «Kommt auf jede Packliste» bleiben auf dem iPhone, im
  Schlüsselbund (und auf deinem eigenen Server nur mit «Persönliches Profil mit abgleichen»). Sprache wird
  auf dem Gerät in Text umgewandelt, wo das iPhone das für die Sprache unterstützt; sonst wird die Spracherkennung von Apple
  verwendet, und die Aufnahme geht an Apple. Die App sendet das Profil an keinen KI-Anbieter.
- **Standort:** Die App verwendet am Reisetag den ungefähren Standort, um die Flugdaten aktuell zu halten, und die genaue
  Position, wenn du eine Camper-Nacht einträgst oder eine Route oder Fahrt verlangst. Eine eingetragene Nacht speichert ihre Position bei der
  Buchung. Beim Nachschlagen einer Adresse oder einer Autoroute werden die Adresse oder die beiden Positionen an den Kartendienst von Apple gesendet.
- **Zugangshinweise** (Türcodes) liegen im Schlüsselbund des iPhones, nicht in der Buchungsdatei und nicht auf deinem
  Server: Der Geräteabgleich lädt sie nie hoch, und der Server streicht das Feld aus jedem Upload und aus alten Kopien.
  Mit eingeschaltetem iCloud-Schlüsselbund bringt Apple sie auf deine anderen Geräte. Ein Assistent kann einen
  hinterlegen, aber nie einen lesen.
- **Rubbelkarte:** Von Hand markierte Länder bleiben nur auf diesem iPhone. Ein Export der Google-Maps-Zeitachse wird auf
  dem Handy gelesen, nur die gefundenen Länder werden behalten, und die Datei selbst wird nirgends gespeichert oder hingesendet.
- Die Flüge und Abfragen eines Gastes laufen über den Server der Person, die ihn eingeladen hat, und über deren Keys.
- Ist der Connector für KI-Assistenten eingeschaltet, liest ein Assistent, der sich mit dem Connector-Passwort angemeldet hat,
  Flüge, Reisen, Buchungen und Listen von deinem Server und ändert sie, wenn du das erlaubt hast. Standardmässig ist er aus.
- Die Daten sind Teil des normalen iPhone-Backups; dazu gibt es den JSON-Export (Flüge ohne Buchungscodes und
  Freigabelinks).

## Selber bauen

Mit einem Mac und Xcode:

```
brew install xcodegen
cd skylog && xcodegen generate && open Skylog.xcodeproj
```

Wähle unter *Signing & Capabilities* dein eigenes Team. Wenn du eine eigene Bundle-ID verwendest, ändere sie in `project.yml`
(App, Widget, App Group); der Push-Server braucht dann **deinen eigenen** Apple-Push-Key statt des Relays
(siehe `server/README.md`).

Ohne Mac: Das Projekt wird mit GitHub Actions gebaut und zu TestFlight hochgeladen (siehe [Build](#build)).
Du brauchst ein Apple-Developer-Konto.

## Aufbau des Codes

Pfade beziehen sich auf den Ordner `skylog/` (die App), wenn nichts anderes angegeben ist. Die Ausgangstexte im Code sind
deutsch; die anderen Sprachen werden aus `l10n/` erzeugt.

| Wo | Was |
|---|---|
| `Skylog/Models.swift` | Flug, Endpunkte, Status, Zubringer, Zeiten im Detail |
| `Skylog/FlightStore.swift` | Speicherung, Aktualisierung nach Flugphase, Doppelte, Anschlüsse, Zubringer |
| `Skylog/FlightAware.swift`, `API.swift` | Datenquellen und die kombinierte Abfrage |
| `Skylog/LiveADSB.swift` | kostenlose Live-Daten (Start, Position, Landung) |
| `Skylog/MailAI.swift`, `OutlookMail.swift`, `MailWatcher.swift` | E-Mail-Import mit KI, Umbuchungen und Annullierungen |
| `Skylog/LiveFlight.swift`, `SkylogWidgets/` | Live-Aktivität und Widgets |
| `Skylog/PushClient.swift`, `/server/`, `/relay/` | dein eigener Push-Server und das Relay |
| `/server/guides.mjs`, `/docs/ASSISTANT-SETUP.md` | Einrichtungsanleitungen für KI-Assistenten; die Seite wird aus dem Modul erzeugt (`node server/make-guide.mjs > docs/ASSISTANT-SETUP.md`, `node server/make-guide.mjs site > site/public/setup.md`) |
| `Skylog/DeviceSync.swift` | Abgleich zwischen deinen eigenen Geräten über deinen eigenen Server |
| `Skylog/CalendarSync.swift` | Flüge und Hotels in den Kalender eintragen; Flüge aus dem Kalender importieren |
| `Skylog/DiagLog.swift` | Diagnose-Protokoll auf dem Gerät |
| `Skylog/AccessVault.swift` | Türcodes (Zugangshinweise) im Schlüsselbund |
| `Skylog/CodeLock.swift` | Face ID, bevor ein Türcode erscheint |
| `Skylog/AccessSeal.swift` | Schlüsselpaar und das Öffnen der Zugangshinweise, die ein Assistent hinterlegt hat |
| `Skylog/Secrets.swift` | Keys und persönliche Daten im Schlüsselbund |
| `Skylog/Safe.swift` | kleine Schutzfunktionen für Werte, die von aussen kommen |
| `Skylog/Kept.swift` | was einmal nachgeschlagen wurde und zwischen den Starts erhalten bleibt (Orte der Unterkünfte, Reisezeiten, Vorhersagen) |
| `Skylog/Trips.swift`, `Bookings.swift`, `HotelRoute.swift` | Reisen; Buchungen und die Regeln, die Doppelte zusammenlegen; eine Unterkunft orten (nur Adresse, bestätigte Strasse und Hausnummer), Weg zur Unterkunft, wann du los musst |
| `Skylog/CampLog.swift` | Camper-Tagebuch: einmalige Standortabfrage, eine Nacht eintragen, Fahrt zwischen Plätzen, eine Reise beenden |
| `Skylog/TimelineImport.swift` | einen Export der Google-Maps-Zeitachse in Länder einlesen |
| `Skylog/Maps.swift` | die gewählte Karten-App (Google Maps oder Apple Karten) für Routen und Orte |
| `Skylog/Invite.swift`, `IMAPMail.swift` | Einladungen; ein Postfach über IMAP lesen |
| `Skylog/TripExtras.swift`, `TripPrep.swift`, `TravelProfile.swift` | Hinweise zur Reise, Länderfakten, Kalenderdatei; Checkliste vor der Abreise, Checklisten-PDF, Connector-Adresse; Reiseprofil und Diktat |
| `Skylog/Views/` | alle Ansichten; `TripTimeline.swift` (Ablauf der Reise, Etappen, Reise-Link, Fahrten), `BookingManage.swift` (Buchung bearbeiten, Links zum Verwalten), `KeyGuides.swift` (die Anleitungen in der App), `SimpleMode.swift` (einfacher Modus und Nerd-Modus, Willkommensseite) |
| `Skylog/Views/StatsBoard.swift`, `StatsView.swift`, `StatsExtras.swift`, `YearReview.swift` | Statistik im Tafel-Stil: Bausteine, Zahlen zu Flügen und Unterkünften, das Rückblick-Bild, der Jahresrückblick |
| `Skylog/Views/DotMap.swift`, `AllFlightsMapView.swift` | die gepunktete Weltkarte und die darauf aufgebaute Rubbelkarte |
| `Skylog/Views/TripExtrasViews.swift` | Hinweise zur Reise, Adresskarte, Landesinfo, Zugangskarte, die „Jetzt“-Karte und ihre Kurzbefehle-Aktion |
| `/site/worker.mjs` | leitet http-Anfragen an die Webseite auf https um |
| `Skylog/*.lproj/` | Übersetzungen (Schlüssel = deutscher Text) |
| `l10n/` | Übersetzungen als JSON, ein Prüfprogramm und der Generator für die `.lproj`-Dateien |
| `design/icon.svg` | Vektorvorlage des App-Icons |

Flughafen-Datenbank: [mwgg/Airports](https://github.com/mwgg/Airports) (MIT, siehe `Skylog/Resources/airports-LICENSE.txt`).

## Grenzen

**Ausserhalb der Schweiz.** Uhrzeiten folgen der 12- oder 24-Stunden-Einstellung des iPhones (auch in den Mitteilungen
deines Servers), Distanzen und Temperaturen seinen Einheiten (Meilen und °F, wo es diese nutzt), der Wechselkurs seiner
Währung (in den Einstellungen änderbar). Steckdosen und Spannung werden mit deinem eigenen Land verglichen (dem deines
Heimat-Flughafens, sonst der iPhone-Region). Sprachen, die die App nicht hat, fallen auf Englisch zurück. Die Zug- und
Bus-Karte nutzt den Schweizer Fahrplan und erscheint nur für Leute, die in der Schweiz wohnen. Der Entschädigungsbrief
ist englisch, ausser die App ist auf Deutsch. Mails werden auch auf Französisch, Italienisch, Spanisch und Portugiesisch
gelesen, und US-Daten (Monat/Tag) werden erkannt.

- **Landesinfo:** Notrufnummern und Trinkgeld-Gewohnheiten sind eine grobe Orientierung und nicht mit einer amtlichen Quelle abgeglichen.
- **Hinweise pro Reise:** Die App kennt keine Rezeptionszeiten; sie weist auf Ankünfte nach 22:00 und vor 10:00 Uhr hin.
- **Connector für KI-Assistenten:** Die Schritte, um einen eigenen Connector hinzuzufügen, sind je nach Assistent verschieden und ändern sich
  mit der Zeit; was ein Assistent ändert, erreicht das Handy erst beim nächsten Abgleich.
- **Boarding-Status:** Mit einem AeroDataBox-Key kommen „Boarding“ und „Gate geschlossen“ in der letzten
  Stunde vor dem Abflug (alle 6 Min.) aus den Daten des Flughafens, wo dieser sie veröffentlicht. Sonst ist „Boarding (gesch.)“ eine
  Schätzung aus der Abflugzeit.
- **Gates** kommen aus den Datenquellen und können falsch oder veraltet sein; massgebend ist die Anzeige am Flughafen.
- **Prognosen** (wie in kommerziellen Apps) und Pünktlichkeitsstatistiken einzelner Flüge sind nicht enthalten; sie
  würden teure Datenverträge erfordern.
- **Hintergrund ohne Server:** iOS entscheidet, wie oft die App laufen darf. Sofortige Aktualisierungen sind nur mit
  deinem eigenen Push-Server verlässlich.
- Die kostenlosen Live-Daten sind für den privaten, nicht kommerziellen Gebrauch gedacht und stammen von freiwillig betriebenen Empfängern; manche Regionen
  sind dünn abgedeckt (z.B. Teile Asiens). Ohne FlightAware-Key gibt es dort nur die geschätzte Position.
- **Verspätungen an Flughäfen** liefert FlightAware nicht für alle Flughäfen; ausserhalb der USA bleibt die Anzeige oft bei
  „keine Verspätungen“.
- **Fahrdienst-Apps:** Nur bei Uber werden Abholort und Ziel ausgefüllt, und das Ziel nur, wenn die Karte
  Strasse und Hausnummer der Adresse der Unterkunft bestätigt; sonst liegt die Adresse in der Zwischenablage. Bolt, Cabify und
  FREE NOW werden immer mit der Zieladresse in der Zwischenablage geöffnet. Prüfe das in der Fahrdienst-App angezeigte Ziel,
  bevor du bestellst.
- **Camper-Tagebuch:** Die Kilometer sind die Route, die die Karte zwischen zwei eingetragenen Plätzen vorschlägt, nicht die gefahrene Strecke.
- **Rubbelkarte:** Sehr kleine Länder sind zu klein für einen Punkt; sie zählen, leuchten aber nicht. Die Umrisse sind
  vereinfacht, darum kann ein Ort direkt an einer Grenze dem Nachbarland zugeschlagen werden. Von Hand gesetzte Markierungen werden nicht
  zwischen Geräten abgeglichen. „195 Länder“ ist die übliche Zahl der souveränen Staaten; Gebiete, die du mit einem Flug erreicht hast, zählen zusätzlich.
- **Import aus Google Maps:** Das Exportformat ist von Google nicht dokumentiert und hat sich schon geändert; das Leseprogramm akzeptiert
  die bekannten Varianten (iPhone, Android, ältere Takeout-Dateien). Die Menünamen in Google Maps können abweichen.
- **Statistik „Unterwegs“:** Eine Unterkunft ist nur so gut wie ihre E-Mail. Unterkünfte haben kein Land, nur eine Stadt, darum kommen Länder
  aus Flügen und eingetragenen Camper-Nächten. Die App kann ein Hotel nicht von einer Wohnung unterscheiden, nur die Buchungsplattform.
- **Die „Jetzt“-Karte durch Schütteln** geht nur, solange die App auf dem Bildschirm ist; von anderswo nimmst du die Kurzbefehle-Aktion.
- **Buchung verwalten:** Airlines haben kein gemeinsames Link-Format, darum öffnet die App eine Websuche nach der Seite der Airline.
- **Übersetzungen** sind maschinell erstellt und werden automatisch auf Vollständigkeit und Platzhalter geprüft, aber nicht von
  Muttersprachlern gelesen. Um eine zu korrigieren: `l10n/tr_<language>.json` bearbeiten, dann `python3 l10n/validate.py <language>`
  und `python3 l10n/write_strings.py . en fr it es` ausführen.
- **Airline-Namen** kommen aus den Datenquellen und können veraltet sein, wenn ein Airline-Code neu vergeben wurde; bekannte
  Fälle stehen in einer kleinen Korrekturliste (`Models.swift`, `airlineNameFixes`).
- **Eine einzige Skala für Verspätungen:** unter 5 Min. pünktlich (grün), ab 5 Min. orange, ab 15 Min. rot.

## Build

- Jeder Push, der den Ordner `skylog/` berührt, baut die App und lädt sie zu TestFlight hoch
  (`.github/workflows/testflight.yml`). Änderungen an `server/` oder `relay/` spielen nur den Server neu aus.
- Benötigte Repository-Secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`
  (API-Key für App Store Connect mit der Rolle Admin).
- Bundle-IDs, Capabilities, Zertifikat und Profile werden über die API eingerichtet (`.github/scripts/`).
- Die Build-Nummer ist `100 + run number` des Workflows.
- Die App wird auf dem GitHub-Runner `xcode-27` mit Xcode 27 und dem iOS 27 SDK gebaut (Apple verlangt dieses SDK für
  Uploads ab April 2027). Ein Push während eines laufenden Builds bricht diesen Build ab; seine Änderungen sind im nächsten enthalten.
- Das Signierzertifikat liegt im Actions-Cache, und GitHub leert einen Cache, den sieben Tage lang niemand gelesen hat.
  `keep-signing.yml` liest ihn darum alle drei Tage, damit eine ruhige Woche nicht eines der zwei Zertifikate kostet,
  die Apple erlaubt.
- Ausserhalb des Builds gibt es keine Swift-Toolchain: Das Kompilieren auf dem Runner ist die einzige Prüfung des App-Codes.
  Der Server (`server/*.mjs`) wird lokal mit Node getestet.
- Wenn du das Projekt forkst und es selbst verteilen willst, brauchst du ein eigenes Apple-Developer-Konto, eigene
  Bundle-IDs (in `skylog/project.yml` und `.github/scripts/`) und einen eigenen App-Eintrag in App Store Connect.

| Wo | Was |
|---|---|
| `skylog/` | die App (XcodeGen-Projekt, `project.yml`), Widgets, Übersetzungen |
| `server/` | Push-Server (Cloudflare Workers oder Docker), siehe [`server/README.md`](server/README.md) |
| `relay/` | Relay, das Mitteilungen an Apple weiterreicht (nur für den Herausgeber der App) |
| `site/` | die Webseite (statisch, in fünf Sprachen); `.github/workflows/site.yml` spielt sie auf Cloudflare aus |
| `.github/workflows/` | `testflight.yml` (App), `keep-signing.yml` (bewahrt das Zertifikat), `server.yml` (Server und Relay), `l10n.yml` (Texte einsammeln), `ios.yml` (unsignierter Test-Build) |

## Relay

Apple nimmt Mitteilungen für eine App nur von deren Herausgeber an. Darum gibt es ein kleines Relay (`relay/`), das
fertige Mitteilungen von den Servern der Nutzerinnen und Nutzer an Apple weiterreicht. Es sieht weder Flugdaten-Keys noch Fluglisten
und sendet nur an die Awaymate-App.

**Relay-Adresse (`RELAY_URL`):** `https://skylog-relay.ranobody.workers.dev`

Secrets des Herausgebers für das Relay und den eigenen Server des Herausgebers: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
`APNS_KEY_ID`, `APNS_KEY_P8`, `APPLE_TEAM_ID`, `SERVER_TOKEN`.

## Sicherheit

- **Einladungslinks fragen zuerst.** Ein Link allein ändert nichts: Die App zeigt, an welchen Server deine Flüge
  gehen würden, und wartet auf dein Ja. Eine Einladung gilt für höchstens drei Telefone. Eine neue Adresse, die ein
  Server ankündigt, wird immer nur für genau diesen Server übernommen, und erst nach deinem Ja.
- **Mails können nicht einfach löschen oder ändern.** Ein Buchungscode zählt nur, wenn er in der Mail selbst steht. Eine
  Storno-Mail annulliert einen Flug oder entfernt eine Unterkunft nur, wenn sie den Code dieser Buchung nennt, und eine
  Unterkunft mit Zugangshinweis wird als storniert markiert, nie entfernt. Eine Umbuchungs-Mail ersetzt einen Flug nur
  mit dem vollständigen, passenden Buchungscode; eine spätere Mail ändert eine gespeicherte Unterkunft nur mit dem
  passenden Code. Der KI wird gesagt, dass der Text einer Mail Material ist und nie eine Anweisung, und die Nachricht
  von einer Stornierung oder Änderung wird nur einer Mail geglaubt, die sie einzeln gelesen hat.
- **Connector:** Es zählen nur Anmeldungen, die der Server selbst ausgestellt hat. Zehn falsche Passwörter von einer
  Adresse sperren diese Adresse für 15 Minuten. Ändern und Löschen braucht den genauen Namen der Reise oder ihre ID.
  Ohne «Persönliches mitgeben» kann ein Assistent Buchungscodes, Notizen, Tagesplan und Profil weder lesen noch überschreiben.
- **Gäste** erreichen nur die Flugabfragen, die die App selbst macht; deine Schlüssel verlassen den Server nie.
- **Die Push-Weiterleitung** gibt nur gewöhnliche Mitteilungen und Aktualisierungen der Live-Aktivität weiter, und nur von einem Absender mit dem Ausweis des Handys. Diesen Ausweis schickt das Relay dem Handy selbst als stille Mitteilung (niemand sonst bekommt ihn); die App gibt ihn ihrem eigenen Server. Ein falscher Ausweis wird immer abgewiesen, ein fehlender ebenfalls (`REQUIRE_TICKET` in `relay/wrangler.toml`). Ein Server mit eigenem Apple-Push-Schlüssel schickt direkt an Apple und braucht keinen Ausweis. Eine Live-Aktivität hat einen eigenen Ausweis, den das Relay nur dem Handy schickt, zu dem sie gehört. Ein Ausweis, den das Relay nicht mehr annimmt (ein höherer `RELAY_EPOCH` nimmt alle zurück), wird von selbst ersetzt. Die Ausweise liegen im Schlüsselbund des Handys, und die Einstellungen zeigen, ob er angekommen ist.
- **Geteilte Links enden endgültig.** Wer den Link einer Reise oder eines Flugs ausschaltet (oder in den Einstellungen «Alle geteilten Links beenden» wählt), nimmt ihn auf dem Server selbst zurück; ein anderes Gerät, das ihn noch kennt, kann ihn nicht wieder veröffentlichen. Jeder Link hat ausserdem ein Ende; einer ohne jedes Datum zeigt nichts. Beim Löschen der Server-Kopie lassen sich alle Links gleich mit beenden. Wer einen Flug oder eine Reise löscht, beendet den zugehörigen Link auf dieselbe Weise. Ist der Server in dem Moment nicht erreichbar, sagt die App, dass die Links noch laufen, und beendet sie beim nächsten Öffnen.
- **Türcodes landen nie in einer Datei.** Nimmt der Schlüsselbund einen Code kurz nicht an, wartet er nur im Speicher, wird bei jedem Öffnen der App erneut versucht, und die Unterkunft zeigt einen Hinweis. Eine unlesbare Buchungsdatei löscht nichts aus dem Schlüsselbund. Das Telefon übernimmt nie einen Zugangshinweis aus der Kopie auf dem Server, und ein Gerät, das noch einen älteren Hinweis hat, überschreibt keinen neueren. Den Face-ID-Schutz auszuschalten verlangt Face ID, und das Zugangsfeld ist verdeckt, sobald du die App verlässt.
- **Connector-Anmeldungen** liegen nur als Prüfsumme auf dem Server, das Connector-Passwort mit PBKDF2 (ältere werden beim nächsten Anmelden umgestellt). Ein Assistent ohne Freigabe für Persönliches kann persönliche Listeneinträge weder sehen noch ändern. Fehlertexte des KI-Dienstes werden nicht gespeichert (sie könnten eine Mail zitieren).
- **Build und Server:** Der Signierschritt widerruft nur Zertifikate, die er selbst erstellt hat; der Node-Server startet nicht über einer Zustandsdatei, die er nicht lesen kann. Eine Anfrage, die abbricht, beendet den Node-Server nie, und wenn etwas nicht auf die Festplatte geschrieben werden konnte, wird das dem Telefon gesagt, statt dass es ein «ok» bekommt.
- **Vor dem ersten Entsperren gestartet:** iOS kann die App im Hintergrund starten, bevor das Telefon nach dem Einschalten entsperrt wurde. Ihre Dateien lassen sich dann nicht lesen. Die App ändert und sendet in diesem Zustand nichts und liest sie, sobald sie kann; die leeren Listen hält sie nie für die Wahrheit.
- **Nur verschlüsselte Verbindungen:** Der Push-Server und das Relay lehnen unverschlüsseltes http ab (der Push-Server
  leitet Seitenaufrufe auf https um), und die Webseite leitet auf https um. `/health` antwortet bei beiden nur mit `{"ok":true}`.
- **Schlüssel liegen im Schlüsselbund.** API-Schlüssel, das Server-Passwort, ein Einladungscode, das persönliche Profil
  (Freitext, Antworten und die Liste «Kommt auf jede Packliste») und die Angaben des Entschädigungsformulars liegen im
  Schlüsselbund des iPhones, nicht in der
  Einstellungsdatei der App. Ein gelöschter Schlüssel ist weg; ein Update zieht vorhandene von selbst um. Die Sicherung
  der Einstellungen im Schlüsselbund enthält keine Schlüssel mehr und wird nur bei einer Neuinstallation zurückgespielt.
- **Kopie vom Server nehmen:** Einstellungen → Echtzeit-Pushs → «Kopie auf dem Server löschen» entfernt die abgeglichenen
  Flüge, Reisen und Buchungen von deinem Server und schaltet den Abgleich auf diesem Gerät aus; auf dem Telefon bleibt alles.
- Der JSON-Export enthält keine Notizen, Sitzplätze, Buchungsreferenzen oder Freigabelinks. Das Flug-PDF lässt Notizen weg. Die Kalenderdatei enthält keine Buchungsreferenzen.
- **Ein Code vom Assistenten braucht dein Ja.** Was ein Assistent als Zugangshinweis hinterlegt, ersetzt oder entfernt von
  selbst nichts: Das Telefon meldet es, die Unterkunft zeigt den neuen Hinweis neben dem bisherigen, und erst «Übernehmen» (und danach
  das Sichern der Unterkunft) gilt; «Verwerfen» lässt ihn fallen. Lesen kann ein Assistent einen Hinweis nie.
- **Gelöscht bleibt gelöscht:** Ist die Kopie vom Server genommen, lädt kein anderes Gerät sie von selbst wieder hoch; jedes
  schaltet seinen Abgleich aus und sagt das. Der Server selbst lehnt Uploads ab, bis ein Gerät den Abgleich bewusst neu
  startet: durch Wiedereinschalten oder mit «Jetzt abgleichen».
- **Türcodes aus Mails:** Mit KI-Schlüssel findet die App den Zugang einer Unterkunft (Türcode, Schlüsselbox) in der Buchungsmail. Eine Mail
  trägt nie etwas ein und ersetzt nie etwas: Der Hinweis wartet verschlossen als Vorschlag, bis du ihn bei der Unterkunft bestätigst. Der Mailtext geht
  dabei samt Code an den KI-Anbieter, den du gewählt hast. Notizen an Pack- und Checklistenpunkten sieht ein Assistent nur mit
  «Persönliches mitgeben».
- **Das Profil enthält sensible Angaben wie Medikamente und Allergien.** Mit deiner Zustimmung liegt es für andere Geräte und freigegebene Assistenten lesbar auf deinem Server. Für einen vollständigen Widerruf schalte den Profilabgleich auf allen Geräten aus und prüfe, ob der Abgleich erfolgreich war.
- **Freigabelinks enden von selbst:** der Link eines Flugs einen Tag nach der Landung, der Link einer Reise einen Tag nach der Reise.
- **Der Zugangshinweis lässt sich nicht als Text markieren;** «Zugang kopieren» behält ihn auf dem Telefon und löscht ihn nach
  zehn Minuten. Auch die Bankverbindung aus dem Entschädigungsformular liegt im Schlüsselbund.
- **Privates in der Zwischenablage:** Ein kopierter Buchungscode bleibt auf diesem Telefon und verschwindet nach zehn Minuten.
- Keine Keys, Tokens oder Passwörter im Repository; alles liegt in GitHub-Secrets oder auf dem Gerät.
- Wenn du einen sicherheitsrelevanten Fehler findest, melde ihn bitte über ein privates GitHub-Advisory statt öffentlich.

## Unterstützen

Awaymate ist kostenlos. Wenn dir die App eine Reise leichter gemacht hat und du mir einen Kaffee spendieren möchtest:

| Coin | Netzwerk | Adresse |
|---|---|---|
| Bitcoin (BTC) | Bitcoin | `39hKZ6vuYk7YbibkGUgfWoT7Ujivf2qUUR` |
| Tether (USDT) | Ethereum (ERC-20) | `0xa8Ef0Ead11Fc24B5A94a313201EE084A0971fb83` |

Bitte jeden Coin nur über das daneben genannte Netzwerk senden; über ein anderes Netz kommt er nicht an.

## Lizenz

Awaymate steht unter der [PolyForm Noncommercial License 1.0.0](LICENSE.md). Massgebend ist der englische Lizenztext.

- **Erlaubt:** den Code lesen, kopieren, verändern und für dich selbst nutzen – auch den eigenen Server betreiben und
  die App für die eigenen Geräte bauen – sowie andere nicht kommerzielle Zwecke.
- **Nicht erlaubt:** jede kommerzielle Nutzung: die App oder eine Abwandlung verkaufen, sie als bezahlten Dienst anbieten
  oder in ein Produkt einbauen.
- **Hinweis beibehalten:** Kopien müssen die Lizenz und die Zeile aus [`NOTICE`](NOTICE) enthalten.
- Für eine kommerzielle Lizenz wende dich an den Rechteinhaber.

Der Quellcode ist einsehbar, das ist aber keine „Open Source“-Lizenz im strengen Sinn, weil sie kommerzielle Nutzung
ausschliesst. Die Flughafen-Datenbank (MIT) und die Länderumrisse (Natural Earth, gemeinfrei) behalten ihre eigenen
Bedingungen.

