# Awaymate ✈️

[English](README.md) · [Deutsch](README.de.md) · [Français](README.fr.md) · **Italiano** · [Español](README.es.md)

**Sito:** <https://awaymate.ranobody.workers.dev> · **Provala:** [TestFlight](https://testflight.apple.com/join/daXXhRkg)

Un compagno di volo e di viaggio per iPhone (SwiftUI, iOS 17+). Niente abbonamento e nessun servizio centrale: ognuno
usa le proprie chiavi API e può gestire i viaggi sul dispositivo. Se vuoi, puoi anche gestire un tuo piccolo server push.

L'app è disponibile in tedesco, inglese, francese, italiano e spagnolo.

> **A proposito del nome:** l'app si chiamava *Skylog*. Le cartelle, il target Xcode, il bundle ID
> (`com.nobody430.skylog`) e gli indirizzi dei server (`skylog-push`, `skylog-relay`) mantengono il vecchio nome,
> così le installazioni e i dati esistenti continuano a funzionare.

- [L'app in breve](#lapp-in-breve)
- [Voli](#voli)
- [Notifiche, Attività in tempo reale e widget](#notifiche-attività-in-tempo-reale-e-widget)
- [Viaggi](#viaggi)
- [Alloggi e altre prenotazioni](#alloggi-e-altre-prenotazioni)
- [Come arrivare: percorsi e corse](#come-arrivare-percorsi-e-corse)
- [La scheda "Adesso"](#la-scheda-adesso)
- [Diario del camper](#diario-del-camper)
- [Statistiche](#statistiche)
- [La mappa da grattare](#la-mappa-da-grattare)
- [Importazione e-mail](#importazione-e-mail)
- [Condividere con famiglia e amici](#condividere-con-famiglia-e-amici)
- [Connettore per assistenti IA](#connettore-per-assistenti-ia)
- [Impostazioni](#impostazioni)
- [Per iniziare](#per-iniziare)
- [Chiavi e servizi](#chiavi-e-servizi)
- [Il tuo server push](#il-tuo-server-push-facoltativo)
- [Quanto sono aggiornati i dati?](#quanto-sono-aggiornati-i-dati)
- [Dove si trova l'IA](#dove-si-trova-lia)
- [Privacy](#privacy)
- [Compilarla da te](#compilarla-da-te)
- [Struttura del codice](#struttura-del-codice)
- [Limiti](#limiti)
- [Build](#build)
- [Relay](#relay)
- [Sicurezza](#sicurezza)
- [Sostenere](#sostenere)
- [Licenza](#licenza)

## L'app in breve

Awaymate ha quattro schede in basso:

| Scheda | A cosa serve |
|---|---|
| **Viaggi** | voli, alloggi e spostamenti che vanno insieme, in un'unica sequenza per viaggio, con lista bagagli, checklist per la casa e info sul paese. Se oggi è in corso un viaggio, si apre subito. |
| **Voli** | tutti i voli, prima quelli in arrivo, con lo stato in tempo reale. Toccane uno per aprire la sua pagina. Il **+** aggiunge un volo. |
| **Statistiche** | la somma di tutto quanto, nello stile di un tabellone delle partenze, con la mappa da grattare dei paesi in cui sei stato. |
| **Impostazioni** | fonti di dati e chiavi, casella di posta, notifiche, condivisione, connettore, profilo, esportazione dei dati. |

Due cose funzionano da qualsiasi punto dell'app: **scuotendo il telefono** si apre la [scheda "Adesso"](#la-scheda-adesso), e i
file condivisi con Awaymate da altre app (PDF, immagini, pass di Wallet) vengono allegati a un volo o letti come prenotazione.

L'app ha due modalità. La **modalità semplice** non richiede né configurazione né chiavi; la **modalità nerd** aggiunge
i dati in tempo reale da fonti a pagamento, l'importazione e-mail e le funzioni del server. Vedi [Per iniziare](#per-iniziare).

## Voli

### Aggiungere un volo

- **Con numero di volo e data** (modalità nerd, oppure con un invito): l'app cerca il volo. Un numero che in un
  giorno viene volato in più tratte (ad es. ZRH→GRU e GRU→EZE) mostra tutte le tratte tra cui scegliere.
- **A mano** (sempre): scrivi la città, scegli l'aeroporto, inserisci gli orari. I nomi tedeschi delle città vengono
  capiti ("Mailand", "Genf").
- **Dal calendario dell'iPhone:** le voci che contengono un numero di volo vengono proposte per l'importazione. Una voce
  con entrambi gli aeroporti viene ripresa così com'è; le altre vengono verificate con la fonte dei dati di volo.
- **Dalle e-mail:** vedi [Importazione e-mail](#importazione-e-mail).
- **Da un testo incollato o da un PDF:** le conferme di prenotazione vengono lette come le e-mail.
- **Da un'esportazione JSON** di questa app.

Due voci per lo stesso volo vengono riconosciute e unite in una sola; note, posto e codice di prenotazione restano.

### La pagina del volo

La pagina mostra ciò che conta nella fase attuale e tiene il resto dietro "Mostra altro":

| Fase | Cosa c'è in alto |
|---|---|
| Prima del giorno del viaggio | orari, prenotazione, documenti, il viaggio a cui appartiene |
| Il giorno del viaggio | quando partire, terminal, gate, banco check-in, l'aereo in arrivo, la situazione in aeroporto |
| In volo | posizione in tempo reale sulla mappa, arrivo stimato, altitudine e velocità |
| Dopo l'atterraggio | nastro bagagli, il tragitto fino all'alloggio |

Sempre visibili: stato, ritardo e orari programmato / previsto / effettivo nell'**ora locale dell'aeroporto**.

Dettagli della pagina:

- **Stato** con un "Rullaggio" a parte tra l'uscita dal gate e il decollo; "Decollato" solo dopo il distacco da terra.
  Uno stato non torna mai indietro perché una fonte più lenta riporta ancora quello precedente.
- **Gate, terminal, banco check-in, nastro bagagli.** I gate vengono verificati con una seconda fonte poco prima
  della partenza; se le fonti non concordano compare un avviso.
- **"Orari in dettaglio":** uscita dal gate, rullaggio, decollo, atterraggio, arrivo al gate, durata del volo.
- **"Dov’è il mio aereo?":** il volo in arrivo e quelli che lo precedono, con una stima se il tempo basta
  per la rotazione. Un tocco sulla scheda mostra quell'aereo in tempo reale su una mappa, con la distanza che gli resta fino al tuo aeroporto (reti di posizione gratuite, aggiornamento ogni 20 secondi).
- **Scheda della coincidenza** con il tempo di cambio e un avviso quando i tempi si fanno stretti.
- **Posizione in tempo reale.** Le posizioni non plausibili (molto fuori rotta, o il segnaposto 0°/0°) non vengono
  disegnate; l'aereo viene allora mostrato nel punto stimato, mentre altitudine e velocità restano visibili.
- **Registro delle modifiche** per ogni volo: ogni cambio di gate, orario e stato con la relativa ora.
- **"Gestisci prenotazione":** copia il codice di prenotazione e apre una ricerca della pagina prenotazioni della compagnia.
- **Documenti:** carta d'imbarco, conferma di prenotazione, qualsiasi PDF o immagine. Il giorno del viaggio compaiono
  in alto come "Apri carta d’imbarco". Restano solo sull'iPhone e spariscono con il volo quando lo elimini; se un volo viene
  riprenotato, passano al nuovo volo.
- **Info sulla destinazione:** ora locale, differenza di fuso, meteo all'arrivo, tasso di cambio, prese elettriche. Il
  tasso di cambio parte dalla tua valuta: quella della regione dell'iPhone, o quella scelta in Impostazioni → Casa.
- **Situazione all'aeroporto di partenza:** meteo all'ora della partenza e ritardi segnalati (lievi / forti, con il motivo).
- **Treno e autobus** da e verso la tua fermata di casa (Svizzera).
- **Risarcimento secondo il regolamento UE 261/2004:** una valutazione e un testo di richiesta in tedesco o in inglese. Se la distanza del volo non è nota, l'app indica l'intervallo (da 250 a 600 €) invece di un importo fisso.
- **Riprenotazioni:** quando una nuova e-mail sostituisce un volo, l'app chiede "sostituisce il volo … – sostituire?".
- **Una cancellazione sbagliata** si annulla nella pagina del volo: ⋯ → "Non è stato cancellato" interroga di nuovo
  la fonte dei dati. Se i dati di volo riportano di nuovo in programma un volo che risultava cancellato, l'app te lo dice invece di
  farlo tornare in silenzio.

## Notifiche, Attività in tempo reale e widget

- **Modifiche:** cambio di gate, nuovo orario di partenza (compresi i ritardi che crescono poco a poco e quelli che i dati di volo mostrano solo nell'orario di arrivo), aereo in arrivo
  decollato / atterrato / in ritardo, decollo, atterraggio, nastro bagagli, cancellazione.
- **Promemoria:** 3 h e 45 min prima della partenza (il secondo aspetta finché il tuo aereo è ancora in arrivo), 20 min prima dell'atterraggio, "verso l'alloggio" dopo l'atterraggio,
  e "è ora di partire per l'aeroporto" 20 minuti prima di doverti muovere (quando il tragitto dall'alloggio è noto).
- **Tre giorni prima di un viaggio** un promemoria elenca cosa è ancora aperto nella lista bagagli e nella checklist per la casa.
- **I promemoria seguono il piano.** Eliminando un volo spariscono tutti i suoi promemoria, compresi i due
  sull'alloggio. Aggiungendo, modificando o eliminando un alloggio, l'app ripianifica i promemoria sull'alloggio di tutti
  i voli in arrivo, così nessuno nomina un alloggio che non c'è più. A ogni avvio l'app rimuove i promemoria il cui volo
  non esiste più, è passato o è stato cancellato; quanti erano è scritto nel registro di diagnosi.
- **Attività in tempo reale** sulla schermata di blocco e nella Dynamic Island: conto alla rovescia, gate, ritardo per
  aeroporto, aereo in arrivo. Può avviarsi da sola quattro ore prima della partenza.
- **Widget:** schermata Home (piccolo, medio) e schermata di blocco (una riga sopra l'orologio, un blocco sotto). Sono due: **Prossimo volo** (conto alla rovescia, gate, stato) e **Conto alla rovescia del viaggio** – quanti giorni mancano al prossimo viaggio e, durante un viaggio, a che giorno sei («Giorno 17 di 42») con una barra di avanzamento; sulla schermata di blocco anche come piccolo anello.

Senza un tuo server, gli aggiornamenti arrivano mentre l'app è aperta o quando iOS la lascia lavorare in background
("modalità viaggio"). Con [il tuo server push](#il-tuo-server-push-facoltativo) arrivano subito.

## Viaggi

Un viaggio è un periodo con un nome. Ogni volo, alloggio e spostamento le cui date vi rientrano ne fa parte; non
bisogna assegnare nulla a mano.

- **I viaggi si creano da soli.** I voli che vanno insieme diventano un viaggio: un nuovo volo prolunga il viaggio aperto
  se parte da dove è atterrato l'ultimo. Altre proposte sono elencate in cima alla scheda Viaggi; il **+** crea un
  viaggio a mano. Un viaggio che elimini non torna da solo; solo un nuovo volo ne crea di nuovo uno.
- **La sequenza** ("Programma") mostra volo, alloggio, volo, alloggio … in ordine. Tra due tappe mostra il tragitto
  dall'ultima (aeroporto → alloggio, alloggio → alloggio, alloggio → aeroporto) con i tempi di mezzi pubblici, taxi e a piedi. Durante il viaggio ciò che è già passato è ripiegato («Mostra voci passate» lo riporta), e la pagina scorre fino a ciò che viene dopo.
- **Avvisi:** notti senza alloggio, alloggi che si sovrappongono, un altro aeroporto per il volo successivo, arrivi
  molto tardi o molto presto, un passaporto che scade entro sei mesi. Treni, autobus e traghetti contano come copertura di una notte. Spunta un avviso letto e sparisce; «Mostra gli avvisi letti» lo riporta.
- **Note:** testo libero per ogni viaggio, chiuso per impostazione predefinita, con grassetto, corsivo e link.
- **Piano di viaggio e luoghi:** un piano giorno per giorno di visite, pasti e attività. Il tuo assistente lo scrive
  tramite il connettore, con nome e indirizzo di ogni luogo; puoi anche aggiungere luoghi tu stesso cercandoli.
  - **Oggi in alto:** le voci di oggi, la più vicina per prima, ognuna con la distanza da dove ti trovi e i pulsanti
    **Uber**, **Percorso** e **Guarda** (apre Google Maps su quel luogo). «Oggi» su qualsiasi altra voce la porta a oggi; con uno scorrimento la sposti a un altro
    giorno o la elimini. Le voci fatte vengono spuntate e scendono in fondo.
  - **Dove si trova un luogo lo dice la mappa, mai l'assistente.** L'iPhone cerca ogni voce per nome e indirizzo vicino
    all'alloggio di quel giorno o, se non c'è, nella stessa parte del mondo; poche alla volta, quindi un piano lungo si
    riempie in qualche secondo. La riga sotto la voce mostra che cosa ha trovato la mappa; è lì che va la corsa. Un
    luogo che la mappa non conosce non ha il pulsante Uber ma «Luogo non trovato – tocca per cercare», dove scegli il
    risultato giusto.
  - **Non tutto è un luogo.** Il piano contiene anche cose da fare e promemoria (tipo «task» o «note», aggiunti
    dall'assistente o con «Aggiungi attività»). Si spuntano e si spostano come il resto ma non vengono cercati sulla
    mappa. Viene cercato solo ciò che ha un indirizzo, oppure è una visita, un pasto, un negozio o una serata.
  - Quando l'assistente riscrive il piano, le voci che mantengono il titolo mantengono la spunta e il luogo.
  - La [scheda "Adesso"](#la-scheda-adesso) elenca i luoghi di oggi ancora da fare, ognuno con un pulsante Uber; toccando il nome si apre il luogo in Google Maps, e il cerchio davanti lo spunta (come nel programma; toccare di nuovo annulla).
- **Lista bagagli:** raggruppata per categoria (documenti, salute, tecnologia, abbigliamento, igiene, altro), con
  l'avanzamento. Le voci segnate "al giorno" vengono calcolate sulla durata del viaggio. "Tutto in valigia" spunta tutto
  con un tocco. Un PDF stampabile ha le caselle da spuntare. I nuovi viaggi partono dalla tua lista personale del profilo di viaggio.
- **Prima della partenza:** una checklist per la casa (posta, piante, congelatore, ordini permanenti …) in tre gruppi (per
  tempo, nella settimana prima, il giorno stesso). Cresce con la durata del viaggio e con i viaggi all'estero; anche in PDF.
- **Info paese:** per ogni paese del viaggio, numeri di emergenza, prese elettriche, valuta e cambio, differenza di fuso,
  mancia. Tutto tranne il cambio funziona offline.
- **Durata del viaggio** in giorni e notti, per contare medicinali e vestiti. Il primo e l'ultimo giorno di un viaggio sono giorni di calendario: restano gli stessi anche quando voli in un altro fuso orario. Un volo fa parte del viaggio nei cui giorni decolla – conta il giorno all'aeroporto di partenza.
- **Piano del giorno del viaggio:** essere in aeroporto, consegna bagagli, imbarco, partenza, atterraggio, bagagli, con un margine automatico.
- **Condivisione:** una pagina live del viaggio (con il tuo server) e un file calendario (.ics) per chi non usa l'app. La pagina del viaggio mostra dove sei (nel giorno di un cambio di alloggio vale quello vecchio finché il volo è partito, senza volo fino a mezzogiorno) e a che punto è il viaggio, i numeri a colpo d'occhio, i voli condivisi su una mappa (caricata solo quando la si tocca, perché viene da altri fornitori; lo stesso sulla pagina di un singolo volo) e il viaggio giorno per giorno; ciò che è passato viene ripiegato pezzo per pezzo (anche il volo di oggi dopo l'atterraggio e l'alloggio che hai lasciato). Di un alloggio mostra nome e città, mai l'indirizzo o il codice della porta. Compare nella lingua del browser (in inglese se non è una delle cinque); in fondo si può cambiare lingua.
- **Parlarne con un assistente:** un pulsante nella pagina del viaggio apre Claude, ChatGPT o Gemini (a scelta) con un breve riepilogo del viaggio: date, voli, nomi e luoghi delle prenotazioni, mai codici, indirizzi o note. La chat si svolge nell'app dell'assistente con il tuo accesso lì; Awaymate non ha bisogno di alcuna chiave. Claude e ChatGPT ricevono il riepilogo come primo messaggio, per Gemini è negli appunti, da incollare. Puoi salvare il link della chat per ogni viaggio: il pulsante riapre così la stessa chat (resta solo su questo telefono).

### Profilo di viaggio

Dieci domande su medicinali, allergie, ausili, dispositivi e ciò che non deve mai mancare, a cui rispondi scrivendo o a
voce. Dalle risposte nasce l'elenco delle cose che finiscono in ogni lista bagagli; per i dispositivi indicati vengono
aggiunti caricatori e cavi. Il profilo contiene anche la data di scadenza del passaporto e un testo libero "su di me".
Può essere compilato a mano o dal tuo assistente tramite il connettore.

## Alloggi e altre prenotazioni

Una prenotazione è un alloggio (hotel, appartamento), un'auto a noleggio, un treno, un autobus, un traghetto o un'attività.
Le prenotazioni arrivano dalle e-mail, da un PDF condiviso, dal tuo assistente, oppure le inserisci a mano in un viaggio ("Aggiungi alloggio o prenotazione").

- **Modifica:** tocca una prenotazione per aprire la sua pagina: nome, località, indirizzo, date, codice di prenotazione,
  piattaforma, link alla prenotazione. Scorri per eliminare.
- **Una prenotazione inserita due volte:** l'app unisce i doppioni in uno solo. Due voci sono la stessa quando hanno lo
  stesso codice di prenotazione e le date si toccano, quando nome e località coincidono con un check-in distante al massimo
  un giorno, oppure quando un alloggio ha esattamente lo stesso check-in e check-out nella stessa città e i nomi hanno in
  comune una parola significativa (un'e-mail riporta il titolo originale dell'annuncio, un'altra quello tradotto). Due codici
  di prenotazione diversi sono due prenotazioni (due notti prenotate una dopo l'altra, un biglietto di andata e uno di
  ritorno) – tranne per un alloggio con esattamente le stesse notti: il numero proprio dell'hotel accanto a quello del portale. Se una mail successiva sposta un alloggio o un'auto a noleggio a date del tutto diverse, la voce esistente si sposta invece di crearne una seconda – se la mail cita il codice di prenotazione e vi corrisponde una sola voce.
- **Nota di accesso:** come si entra – codice della porta, cassetta delle chiavi, il messaggio dell'host. Viene mostrata
  in grande nella pagina della prenotazione e nella [scheda "Adesso"](#la-scheda-adesso). Non fa mai parte della pagina del viaggio condivisa.
  È conservata nel portachiavi dell'iPhone, non nel file delle prenotazioni dell'app e non sul server push. Il testo non
  si può selezionare; «Copia l'accesso» lo copia in modo che resti su questo telefono e sparisca dopo dieci minuti. Il codice stesso compare solo dopo Face ID (o il codice dell'iPhone) e resta visibile cinque minuti o finché lasci l'app; si può disattivare nelle Impostazioni. Su un iPhone senza codice resta coperto e l'app spiega perché.
- **Scheda dell'indirizzo:** nome e indirizzo in grande da mostrare a un autista; funziona senza connessione.
- **Meteo:** per ogni alloggio la previsione dei suoi giorni a parole ("da 16 a 29 gradi, quasi niente pioggia") e giorno per giorno.
- **Calendario:** alloggi e voli possono essere scritti nel calendario dell'iPhone e lì vengono tenuti aggiornati. Se due dei tuoi
  dispositivi scrivono nello stesso calendario, il secondo riprende la voce già presente invece di crearne un doppione.

## Come arrivare: percorsi e corse

Ogni percorso e ogni corsa parte da **dove si trova il telefono in questo momento**, non da dove dovresti essere secondo il piano.

- **App di mappe:** Google Maps o Mappe di Apple, a scelta nelle impostazioni; Google Maps è quella predefinita se è installata.
- **Percorso:** dalla pagina di un alloggio, dalla sequenza del viaggio o dalla scheda "Adesso".
- **Uber:** la destinazione viene compilata solo quando è certa. Per un alloggio con indirizzo, appartamento e piano
  ("Depto 808") vengono tolti, l'indirizzo viene cercato sulla mappa e il risultato viene usato solo se la mappa restituisce
  proprio quella via e quel numero civico. Altrimenti Uber si apre senza destinazione, l'indirizzo è negli appunti e una
  notifica ti dice di incollarlo. Un alloggio senza indirizzo non offre alcuna corsa. Il registro diagnostico annota
  se la mappa ha confermato la destinazione, non l'indirizzo stesso.
- **Bolt, Cabify, DiDi, inDrive, FREE NOW:** si aprono con l'indirizzo di destinazione negli appunti. Toccando un tragitto nella sequenza (verso l'aeroporto, verso l'alloggio) si hanno anche il percorso e tutte le app di trasporto; un volo che ha solo i codici degli aeroporti riceve la posizione dell'aeroporto dalla lista integrata o, se manca, dai dati di volo in tempo reale (FlightAware o AeroDataBox, una volta per aeroporto).
- **Il pulsante Taxi** nel programma, sulla scheda "Adesso" e nel menu di un alloggio li offre tutti; Uber riceve la
  destinazione, gli altri l'indirizzo da incollare.
- **Quando partire** per l'aeroporto: partenza meno il tempo che hai scelto di passare in aeroporto, meno il tragitto
  dall'alloggio, meno dieci minuti di riserva.
- **Uno sguardo al luogo:** «Guarda» su un luogo del programma, o «Guarda in Google Maps» nel menu di un alloggio
  (pressione prolungata), apre Google Maps su quel luogo – foto, orari, recensioni.

## La scheda "Adesso"

Scuoti il telefono mentre l'app è aperta e una scheda mostra cosa c'è adesso:

| Situazione | La scheda mostra |
|---|---|
| Un volo nelle prossime 24 ore | orario di partenza, gate e terminal in grande, stato |
| Un volo in aria | orario di atterraggio, nastro bagagli se noto |
| Atterrato nelle ultime quattro ore | nastro bagagli in grande, e l'alloggio in cui fai il check-in dopo questo volo |
| Nessun volo, ma un alloggio oggi | l'alloggio di oggi |

Per un alloggio la scheda mostra la nota di accesso in grande (con «Copia l'accesso»), l'indirizzo e i pulsanti per Uber e per un percorso da
dove ti trovi. Se non c'è niente in programma, scuotere non fa nulla.

iOS non permette a nessuna app di accorgersi di una scossa quando non è sullo schermo. Per questo c'è l'azione **"Mostra adesso"**
nell'app Comandi Rapidi: assegnala al tasto Azione o a un doppio tocco sul retro del telefono
(Impostazioni → Accessibilità → Tocco → Tocco posteriore) e la scheda si apre da ovunque. Il link `awaymate://now` fa lo stesso.

## Diario del camper

Per chi viaggia in camper, dove non ci sono e-mail di prenotazione da leggere.

- **"Stanotte qui"** (Viaggi → **+** → "Stanotte qui (campeggio)"; una volta registrata la prima notte, un grande pulsante in
  cima alla scheda Viaggi): l'app prende la posizione del telefono, propone località e nome e salva la notte come campeggio,
  area di sosta o sosta libera, con una nota facoltativa.
- **Restare ancora:** se il telefono è ancora entro 300 metri dal posto della notte scorsa, la voce viene prolungata di
  una notte invece di crearne una nuova.
- **Il tragitto:** dal posto precedente a quello nuovo l'app chiede alla mappa il percorso in auto e salva
  chilometri e tempo. È il percorso che la mappa propone, non quello realmente fatto; le deviazioni non sono comprese.
- **Inizio del viaggio:** la prima notte di un viaggio chiede da dove sei partito, così conta anche la prima tappa. Il luogo
  viene ricordato per il viaggio successivo.
- **Il viaggio:** le notti appartengono al viaggio che copre quel giorno; se non ce n'è nessuno, l'app ne crea uno ("In viaggio
  novembre 2026") e lo allunga notte dopo notte.
- **Terminare un viaggio:** "Termina il viaggio in campeggio" chiude il viaggio con l'ultima notte registrata; la notte
  registrata dopo ne apre uno nuovo. Un viaggio finisce anche semplicemente quando non vengono più registrate notti.
- **Nel viaggio:** una sezione "Campeggio" riassume notti, posti e chilometri, elenca ogni posto da aprire e modificare,
  elimina con uno scorrimento e aggiunge a mano una notte per un giorno passato.
- **Nelle statistiche:** notti per tipo di posto, paesi, chilometri percorsi, tappa più lunga e tappa media.

Le notti aggiunte a mano non hanno una posizione salvata: per loro non viene calcolato alcun tragitto e non accendono nessun paese sulla mappa.

## Statistiche

La scheda Statistiche ha due parti, che si cambiano in alto, nello stile di un tabellone delle partenze. I chip degli anni
e "Conta i pianificati" valgono per entrambe.

**Voli**

| Sezione | Cosa mostra |
|---|---|
| Numero | numero di voli su palette a scatto |
| Mappa da grattare | vedi [La mappa da grattare](#la-mappa-da-grattare) |
| Distanza | chilometri, tempo in volo, giri intorno alla Terra, quota del tragitto fino alla Luna |
| Record | volo più lungo e più breve, aeroporto più a nord / a sud / a est / a ovest, più voli in un giorno, ritardo maggiore |
| Paesi | codici dei paesi come timbri, aeroporti e – con un anno selezionato – i paesi nuovi di quell'anno |
| Abitudini | giorno della settimana preferito, quota di partenze al mattino / di giorno / di sera / di notte, voli per mese dell'anno |
| Più spesso | compagnie, aeroporti, tratte |
| Puntualità | quota di arrivi con meno di 15 minuti di ritardo, tempo perso per i ritardi, la compagnia più puntuale (volata almeno tre volte) |
| Aerei | numero di modelli, lo stesso aereo (per marche di immatricolazione) volato più di una volta, modelli più frequenti |
| Riepilogo | un'immagine con le cifre principali da condividere |

I voli cancellati non contano mai. Un volo appartiene all'anno in corso all'aeroporto di partenza.
Per i voli senza orari noti il tempo in volo viene stimato dalla distanza.

**In viaggio**

| Sezione | Cosa mostra |
|---|---|
| Numero | notti fuori casa su palette a scatto |
| Alloggi | numero, quota dell'anno scelto, durata media, soggiorno più lungo, notti per mese |
| Prenotato tramite | notti per piattaforma di prenotazione |
| Città | città per numero di notti |
| In camper | vedi [Diario del camper](#diario-del-camper) |
| Viaggi | numero di viaggi, viaggio più lungo |
| A terra | viaggi in treno, viaggi in autobus, traghetti, giorni di noleggio auto |
| Cosa viene contato | ogni voce contata, da aprire e correggere o eliminare |

Vengono contati solo gli alloggi e gli spostamenti che **rientrano in uno dei tuoi viaggi**. Le e-mail portano anche prenotazioni
di altre persone o mai utilizzate; fuori da un viaggio erano invisibili e non si potevano correggere, quindi non contano più.

**Il riepilogo dell'anno**

Dal 1º dicembre in cima alla scheda Statistiche c'è un banner "Il tuo anno di viaggi …". A gennaio mostra l'anno appena
concluso, e per ogni anno precedente compare non appena scegli il chip di quell'anno. Apre una serie di schede a tutto
schermo da sfogliare: tocca a destra per la successiva, a sinistra per la precedente, scorri verso il basso per chiudere.

| Scheda | Cosa mostra |
|---|---|
| Inizio | l'anno, primo e ultimo volo |
| Voli | numero di voli, quanti sono ancora in programma, mese più intenso, più voli in un giorno, voli per mese |
| Distanza | chilometri, tempo in volo, media per volo, chilometri per giorno dell'anno, voli oltre 4000 km |
| In altre parole | la distanza in paragoni: giri della Terra, a piedi, in bici, la stazione spaziale, la Luna o maratone |
| Tratte | le tratte e gli aeroporti dell'anno sulla mappa a punti |
| Sopra le nuvole | il tempo in volo in partite di calcio, film, notti di sonno e come quota dell'anno |
| Paesi | numero di paesi, i loro codici come timbri, i paesi nuovi in quell'anno, continenti |
| Viaggio nel tempo | di quante ore l'orologio è stato spostato avanti e indietro, il salto più grande, cosa resta in totale |
| Record | volo più lungo e più corto, aeroporto più a nord / a sud / a est / a ovest, ritardo maggiore |
| Curiosità | partenza più mattiniera e più tarda, pausa più lunga a terra, partenze prima delle 7, voli notturni, fine settimana, venerdì 13 |
| Più spesso | compagnia, aeroporto, tratta, tipo di aereo, giorno preferito |
| Puntualità | quota di arrivi con meno di 15 minuti di ritardo, tempo perso per i ritardi, ritardo maggiore |
| Impronta | la CO₂ dei voli come stima approssimativa (solo CO₂, un posto in economy), paragonata ad alberi, un viaggio in auto e cheeseburger |
| In viaggio | notti fuori casa, quota dell'anno, viaggi, viaggio più lungo, soggiorno più lungo, città, notti in camper |
| Il tuo tipo di viaggiatore | cosa dice l'anno di te, per esempio mattiniero, nottambulo, professionista del lungo raggio o esploratore |
| Riassunto | le cifre principali dell'anno su un'unica scheda |

Le schede con i paragoni finiscono con una frase che può cambiare di anno in anno.

Il riepilogo riguarda l'anno intero: i voli e le notti **ancora in programma contano sempre**, comunque sia impostato
"Conta i pianificati"; i voli cancellati mai. Una scheda viene omessa quando non c'è nulla da dire (la puntualità, per
esempio, richiede tre voli con orari noti). Ogni scheda si può condividere come immagine nel formato di uno schermo di
telefono (1080 × 1920).

## La mappa da grattare

Il mondo come una griglia di punti, in cima alle statistiche dei voli. Ogni paese in cui sei stato è acceso.

- **Da soli** si accendono i paesi dei tuoi voli (seguendo il filtro dell'anno) e delle notti in camper registrate
  con una posizione.
- **A mano:** tocca un paese; compare il suo nome con il pulsante "Ci sono stato". Serve per i paesi a cui non porta nessun
  volo nell'app. Un segno si può togliere di nuovo. I segni messi a mano sono sempre accesi, qualunque anno sia scelto.
- **Da un elenco:** «Scegli i paesi dall'elenco» apre tutti i paesi per continente, con un campo di ricerca – più facile
  che centrare un paese piccolo sulla mappa. I paesi già accesi dai tuoi voli e pernottamenti sono spuntati e restano tali.
- **Da Google Maps:** "Importa da Google Maps" legge un'esportazione degli Spostamenti (Timeline) di Google Maps (Google Maps →
  foto del profilo → Impostazioni → Contenuti personali → Esporta i dati degli Spostamenti → salva in File) e propone i paesi
  trovati. Vengono usati solo i luoghi in cui ti sei fermato, non i percorsi in mezzo, così un volo non accende i paesi che
  ha sorvolato. Il file viene letto sul telefono e non viene conservato.
- Le tratte sono linee punteggiate, gli aeroporti piccoli quadrati, i posti registrati anelli, un volo in aria un punto luminoso.
- Sotto la mappa: "x su 195 paesi" con la quota del mondo, e i continenti.
- Un doppio tocco passa dal mondo intero alla parte in cui si trovano i tuoi dati e viceversa.

## Importazione e-mail

In modalità nerd, con una casella di posta collegata:

- **Casella:** qualsiasi casella via IMAP (indirizzo e password; Gmail, iCloud e Yahoo con una password per app), oppure
  accedi con un account Microsoft. Le e-mail vengono solo lette, mai modificate né segnate come lette.
- **Cosa viene trovato:** voli (conferme, modifiche, cancellazioni, e-mail di check-in, carte d'imbarco) e prenotazioni
  (alloggi, auto a noleggio, treni, autobus, traghetti, attività).
- **Le prenotazioni di chi:** se hai inserito il tuo nome, vengono prese solo le prenotazioni in cui sei passeggero o ospite;
  le e-mail inoltrate indirizzate a qualcun altro vengono tralasciate.
- **Conta solo ciò che un fornitore conferma.** Le e-mail scritte da te (inviate, bozze) non vengono lette, e una
  e-mail che chiede soltanto qualcosa – una richiesta di cambio, un messaggio all'assicurazione – non è né una
  prenotazione né una cancellazione.
  Con un account Microsoft viene tralasciata anche la cartella della posta indesiderata, e il controllo automatico
  salta anche le e-mail eliminate.
- **Senza una chiave IA** vengono riconosciuti solo i voli, gratis. **Con una chiave IA** (Claude o OpenAI) il testo delle
  e-mail che sembrano di viaggio viene letto dall'IA, che trova anche alloggi e spostamenti. I nomi vengono presi come sono scritti, non tradotti.
- **L'accesso:** con una chiave IA, l'app trova l'accesso di un alloggio (codice della porta, cassetta delle chiavi) nella
  mail di prenotazione. Non lo salva mai da sola: resta in attesa sull'alloggio come proposta («Da un'e-mail») finché
  non l'hai guardato e confermato con «Salva la nota» – un'e-mail può arrivare da chiunque. Il testo della mail va,
  codice compreso, al fornitore di IA che hai scelto.
- **Le mail non possono semplicemente cancellare o modificare:** un codice di prenotazione conta solo se sta nella mail
  stessa. Una mail di cancellazione cancella un volo o rimuove un alloggio solo se cita il codice di quella prenotazione;
  senza quel codice ricevi una notifica che ti dice di verificare con la compagnia (vale anche per un volo senza codice di prenotazione salvato, ad esempio inserito a mano; un volo ripreso da un'e-mail conserva il codice di quell'e-mail). Un alloggio con una nota di accesso
  viene segnato come cancellato, mai rimosso. Una mail di cambio sostituisce un volo solo con il codice di prenotazione
  completo e uguale, e una mail successiva modifica le date o il nome di un alloggio salvato solo con il codice uguale –
  altrimenti riempie soltanto ciò che era vuoto. Un'e-mail con un altro codice di prenotazione per lo stesso identico
  alloggio viene annotata: se in seguito il codice salvato viene cancellato, l'alloggio resta con il nuovo codice (hai
  prenotato di nuovo), e la notifica lo dice. Un alloggio prenotato di nuovo dopo la cancellazione arriva come nuova
  prenotazione. La notizia di una cancellazione o di una modifica viene creduta solo
  se arriva da una mail che l'IA ha letto singolarmente, non da una letta insieme ad altre.
- **Controllo automatico** in background, e un pulsante che controlla subito o rilegge gli ultimi 30 giorni (cosa che
  fa tornare anche un volo che hai eliminato per sbaglio). Una casella molto piena viene letta a tappe: prima le
  250 e-mail più recenti, le più vecchie ai controlli successivi, finché non resta più nulla.
- **Robustezza:** un'e-mail illeggibile non blocca le altre; un'e-mail fallita due volte non viene inviata di nuovo.

## Condividere con famiglia e amici

- **Messaggio di stato** di un volo, come testo.
- **Piano di volo o di viaggio in PDF.**
- **File calendario** (.ics) di un viaggio.
- **Link di stato** (con il tuo server): una pagina nel browser, senza bisogno dell'app, nella lingua di chi la riceve: orari
  con ritardo, gate, terminal, nastro bagagli, mappa live con la posizione dell'aereo, e altitudine, velocità e distanza
  rimanente durante il volo. Sotto c'è la **cronologia**: ogni notifica che il server ha inviato per questo volo (gate,
  nuovo orario di partenza, imbarco, uscita dal gate, decollo, atterraggio, nastro bagagli, cancellazione), con il suo
  orario, la più recente in alto. Il link non si può indovinare, può essere revocato, finisce quando elimini il volo e
  scade da solo un giorno dopo l'atterraggio.
- **Link del viaggio** (con il tuo server): una pagina per un intero viaggio con un massimo di 60 voli e alloggi in totale in ordine, dove
  si trova il viaggiatore in questo momento e la pagina live di ogni volo. Mostra nomi, città e date degli alloggi – niente
  indirizzi, codici di prenotazione o note di accesso. Il link finisce quando elimini il viaggio, e scade da solo un
  giorno dopo l'ultimo giorno del viaggio.
- **Inviti** (con il tuo server): invita qualcuno con un link (`awaymate://invite?…`). La sua app cerca poi i voli,
  mostra lo stato in tempo reale e riceve le notifiche tramite il tuo server e le tue chiavi, senza dover configurare nulla
  dalla sua parte. Un limite mensile per persona protegge il tuo credito; un invito può essere ritirato.
  Il link chiede prima: l'app mostra a quale server andrebbero i voli. Un invito vale per tre telefoni al massimo.
- **Sincronizzazione tra i tuoi dispositivi** (con il tuo server): voli, viaggi e prenotazioni restano uguali su iPhone e
  iPad. Il profilo personale si sincronizza solo con «Sincronizza anche il profilo personale» attivo (disattivato per
  impostazione predefinita, si imposta su ogni dispositivo). Documenti, chiavi e note di accesso non vengono trasferiti.

## Connettore per assistenti IA

Con il tuo server e la sincronizzazione dei dispositivi attivata, Claude, ChatGPT o un altro assistente può lavorare con i
tuoi dati di viaggio tramite un endpoint MCP.

- **Spento finché non lo attivi** (Impostazioni → connettore). Imposti una password del connettore; un assistente accede con
  quella una sola volta (OAuth). Puoi disconnettere tutti gli assistenti in qualsiasi momento; una nuova password (da 10 a 200 caratteri) fa lo stesso. Anche con la sincronizzazione dei dispositivi disattivata, da questa pagina puoi disattivare il connettore. Anche concedere di più a un assistente (scrittura, dati personali) disconnette
  tutti: nessuno ottiene nuovi diritti senza accedere di nuovo. La pagina di accesso elenca i diritti, compresi i dati
  personali con i dati sanitari.
- **Lettura:** viaggi, voli, prenotazioni con i loro indirizzi, lista bagagli, checklist; il profilo solo con "Includi i
  codici di prenotazione" attivo e se il profilo viene sincronizzato.
- **Scrittura** (solo se lo consenti): aggiungere, modificare ed eliminare prenotazioni, viaggi e voli; scrivere il piano di
  viaggio; spuntare o aggiungere voci della checklist e della lista bagagli; compilare il profilo; impostare la nota di accesso di un alloggio.
  Per modificare o eliminare un viaggio serve il suo nome esatto o il suo id.
- **I codici della porta restano sui tuoi dispositivi.** La nota di accesso di un alloggio è nel portachiavi dell'iPhone,
  non sul server push; con il portachiavi iCloud attivo, Apple la porta sugli altri tuoi dispositivi, cifrata end-to-end.
  Un codice salvato da un assistente viene subito cifrato sul server con una chiave che solo i tuoi dispositivi possono
  aprire. Non vale da solo: il telefono manda una notifica, l'alloggio mostra la proposta accanto alla nota attuale, e
  solo «Accetta» (e poi il salvataggio dell'alloggio) la riprende; «Scarta» la elimina. Prima che un assistente possa
  salvare un codice, il telefono deve aver sincronizzato una volta con una versione recente.
- **Codici della porta in sola scrittura:** un assistente può salvare o sostituire la nota di accesso di un alloggio,
  ma mai leggerla – nemmeno con "Includi i codici di prenotazione" attivo. Nessuno strumento la restituisce; l'assistente vede solo
  che una nota aspetta il telefono.
- Con «Includi i codici di prenotazione» l’assistente vede anche i codici di prenotazione, le note, i programmi giornalieri e le note delle liste. Vede sempre gli indirizzi. Per leggere o modificare il profilo servono il relativo permesso e una copia del profilo sul server.
- **Regole fisse per i luoghi:** al collegamento l'assistente viene istruito su come scrivere nomi (esattamente come sulla
  prenotazione, non tradotti), città (solo la città) e indirizzi (una riga: via e numero civico, CAP se noto, città,
  paese; niente numero di appartamento o di piano, mai coordinate), così la mappa trova la porta giusta per una corsa. Se manca un indirizzo o il numero civico, la risposta all'assistente lo dice.
- **Usi tipici:** "pianifica tre giorni a Lisbona e mettili nel mio viaggio", "inserisci questa prenotazione" con uno screenshot,
  "salva nel mio alloggio il codice della porta di questo messaggio".
- Una modifica arriva sul telefono alla sincronizzazione successiva. Quando il connettore acquisisce nuove capacità, scollegalo
  e ricollegalo nell'assistente e avvia una nuova chat, perché gli assistenti ricordano l'elenco degli strumenti.

- **Aiuto con la configurazione:** l'assistente può vedere che cosa è configurato nell'app – come sì/no, mai una
  chiave – e ha le guide passo per passo, quindi può dirti che cosa manca ancora e accompagnarti.

Dettagli: [`server/README.md`](server/README.md#connector-for-ai-assistants-mcp).

### Configurare l'app con un assistente

**Il modo più rapido:** invia a un assistente qualsiasi (ChatGPT, Claude, Gemini …) questa frase: «Aiutami a configurare
l'app Awaymate sul mio iPhone. Leggi prima questa guida: https://awaymate.ranobody.workers.dev/setup.md». La guida inizia con
l'installazione tramite TestFlight ed è anche sul sito, con un pulsante che copia la frase.

Senza server e senza il connettore: dai al tuo assistente il link a
[`docs/ASSISTANT-SETUP.md`](docs/ASSISTANT-SETUP.md) e digli «aiutami a configurare Awaymate con questa guida». La
pagina è scritta per un assistente: chiede che cosa vuoi usare, ti guida tra dati dei voli, casella di posta, chiave
IA, calendario e server push un passo alla volta, e ha l'istruzione di non chiedere mai una chiave o una password in chat.

## Impostazioni

| Area | Cosa si imposta |
|---|---|
| Modalità nerd | attiva o disattiva le parti avanzate |
| Dati di volo | fonte dei dati (FlightAware, AeroDataBox, entrambe combinate), chiavi, con una guida accanto a ogni campo |
| Casa e viaggiatore | aeroporto di casa, fermata di casa, il tuo nome come sul biglietto, con quanto anticipo vuoi essere in aeroporto |
| Notifiche | notifiche delle modifiche, promemoria, Attività in tempo reale, modalità viaggio, aggiornamento automatico |
| E-mail | casella (IMAP o Microsoft), controllo automatico, aggiungere i voli trovati senza chiedere, fornitore e chiave IA |
| Calendario | scrivere voli e alloggi nel calendario; importarne i voli |
| App di mappe | Google Maps o Mappe di Apple |
| Notifiche push in tempo reale | indirizzo e password del tuo server, sincronizzazione dei dispositivi («Sincronizza anche il profilo personale», «Elimina la copia sul server»), inviti, connettore |
| Profilo | passaporto, "su di me", domande di viaggio, cose per ogni lista bagagli |
| Dati | esportazione e importazione JSON, registro diagnostico, eliminare tutti i voli |

"Configurazione passo per passo" elenca in ordine ciò che si può configurare, con ciò che ogni cosa offre e quanto costa.

**Registro diagnostico** (Impostazioni → Dati): cosa ha chiesto l'app per ultimo e cosa hanno risposto le fonti – aggiornamenti,
scelta della fonte, posizioni live, sincronizzazione, controlli della posta, se la destinazione di una corsa è stata confermata. Non contiene chiavi,
password, contenuti delle e-mail né indirizzi dei tuoi alloggi e serve da condividere quando qualcosa non funziona.

**Livelli e arresti anomali:** il registro ha tre livelli: disattivato, «normale» (predefinito) e «dettagliato» (ogni
passo della sincronizzazione, ogni richiesta a una fonte di dati di volo con codice di risposta e durata, le esecuzioni in
background, i controlli della posta). Annota ogni avvio dell'app, una chiusura inattesa in primo piano e i rapporti di crash e blocco raccolti da
iOS. Il file condiviso inizia con un riepilogo in sì/no e numeri – quali chiavi sono nel portachiavi, quante note di
accesso sono salvate e confermate, cosa condivide la sincronizzazione – mai un valore. «Svuota il registro» lo svuota.

**Lingue:** tedesco, inglese, francese, italiano, spagnolo (segue la lingua dell'iPhone).

## Per iniziare

L'app ha due modalità.

**Modalità semplice** (quella con cui parte una nuova installazione): niente da configurare. Una pagina di benvenuto ti
chiede il nome e la città da cui parti di solito. I voli si inseriscono a mano – scrivi la città, scegli l'aeroporto – oppure
si riprendono dal calendario dell'iPhone. Decollo, posizione e atterraggio arrivano dalle reti ADS-B gratuite; funzionano
anche viaggi, lista bagagli, checklist per la casa, info paese, meteo, promemoria, diario del camper e statistiche. Gate e
ritardi arrivano con un invito o con la modalità nerd; l'importazione e-mail richiede la modalità nerd.

**Modalità nerd** (Impostazioni → Modalità nerd; si attiva da sola una volta inserite delle chiavi):

1. **Impostazioni → Dati di volo:** scegli la fonte dei dati e inserisci la tua chiave. Consigliato: "Entrambe combinate".
   Sotto ogni campo, "Come ottenere la chiave" ti guida passo per passo nella registrazione.
2. **Impostazioni → Casa:** aeroporto di casa e fermata di casa.
3. **Impostazioni → Viaggiatore:** il tuo nome come sul biglietto (così dalle e-mail vengono presi solo i tuoi voli).
4. Aggiungi un volo: tocca **+** nell'elenco dei voli.
5. Facoltativo: chiave IA per l'importazione e-mail, collegare una casella di posta, attivare il calendario, il tuo server push.

Tutte le guide sono anche nell'app, proprio accanto al campo a cui si riferiscono.

## Chiavi e servizi

| A cosa serve | Servizio | Costo | Necessario? |
|---|---|---|---|
| Stato del volo, orari, aereo in arrivo | [FlightAware AeroAPI](https://www.flightaware.com/aeroapi/portal/) ("Personal") | credito mensile gratuito, poi a richiesta | una delle due fonti |
| Stato del volo, gate, voli molto in là nel tempo | [AeroDataBox](https://rapidapi.com/aedbx-aedbx/api/aerodatabox) tramite RapidAPI | piano gratuito con poche richieste | una delle due fonti |
| Posizione live, decollo, atterraggio | adsb.lol, airplanes.live, OpenSky | gratis, senza chiave | automatico |
| Leggere hotel, auto e treni nelle nuove e-mail e nei PDF condivisi | Claude (Anthropic) o OpenAI | a consumo, di solito centesimi | facoltativo |
| Cercare nella casella di posta | qualsiasi casella via IMAP (indirizzo e password; Gmail, iCloud, Yahoo con una password per app), oppure accesso con un account Microsoft | gratis | facoltativo |
| Meteo, tasso di cambio, mezzi pubblici | Open-Meteo, Coinbase, transport.opendata.ch | gratis, senza chiave | automatico |

**"Entrambe combinate"** usa FlightAware per i prossimi due giorni e per lo stato in tempo reale, AeroDataBox per i voli più
lontani e per gate, terminal, check-in e nastro bagagli. Se una fonte non risponde, subentra l'altra. Un volo che FlightAware registra con il numero di un'altra compagnia rispetto a quello prenotato viene trovato tramite il suo aereo nell'ultimo giorno prima della partenza (app e server).

**Credito IA:** l'IA viene usata per una cosa sola: leggere le nuove e-mail di viaggio (voli, alloggi, auto a noleggio, treni)
e i PDF condivisi. Il controllo della posta in background legge solo le nuove e-mail che sembrano di viaggio; senza e-mail del
genere non costa nulla. Senza una chiave IA vengono riconosciuti solo i voli, gratis. Piani di viaggio e liste bagagli non
vengono creati da un'IA dentro l'app; per questo c'è il [connettore](#connettore-per-assistenti-ia).

**Casella Microsoft:** "Accedi con Microsoft" funziona senza alcuna configurazione; l'app ha una propria registrazione
(un client ID pubblico, nessun segreto). Se compili l'app con un tuo bundle ID ti serve una tua registrazione:
[entra.microsoft.com](https://entra.microsoft.com) → Registrazioni app → Nuova registrazione → tipo di account "account
Microsoft personali" → piattaforma "iOS/macOS" con il tuo bundle ID → autorizzazioni `Mail.Read`, `User.Read` → inserisci il
client ID nell'app.

## Il tuo server push (facoltativo)

Senza un server, Awaymate si aggiorna mentre l'app è aperta o quando iOS la lascia lavorare in background
("modalità viaggio"). Con il tuo server le notifiche arrivano subito, anche su un iPhone bloccato, e l'Attività in tempo
reale si aggiorna da sola.

- Funziona **gratis su Cloudflare Workers** (o come container Docker ovunque).
- Scrive le notifiche nella lingua dell'iPhone (tedesco, inglese, francese, italiano, spagnolo).
- Dati live per la pagina di stato: prima le reti gratuite (per nominativo, codice transponder e marche di immatricolazione),
  più la posizione che l'app stessa vede in quel momento; se non si trova nulla, il server chiede a FlightAware la posizione
  dei voli condivisi al massimo ogni 5 min (ogni richiesta costa un po' del tuo credito).
- Fornisce anche la **pagina di stato** (`/s/<random code>`) e la **pagina del viaggio** (`/t/<random code>`) per famiglia e
  amici, e conserva il documento per la **sincronizzazione tra i tuoi dispositivi** (`/data`, solo con la password del server).
- Usa la **tua** chiave FlightAware; senza chiave segnala decollo e atterraggio tramite ADS-B.
- Le notifiche arrivano ad Apple attraverso un **relay** gestito dall'editore dell'app (Apple le accetta solo
  dall'editore). Il relay non vede né chiavi né elenchi di voli.

In breve: fai un fork del progetto → account Cloudflare → quattro secret nel tuo fork
(`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `SERVER_TOKEN`, `RELAY_URL`) → avvia il workflow
"Deploy push server" → inserisci indirizzo e password in Awaymate in *Impostazioni → Notifiche push in tempo reale*.

**Un nome tuo per il server (facoltativo):** inserisci un nome qualsiasi nel segreto `SERVER_NAME` (lettere minuscole, cifre e
trattini). Il workflow gestisce allora il tuo server con quel nome; l'indirizzo non compare da nessuna parte nel progetto
pubblico ed è oscurato nel registro di build. Se un server gira già con il nome predefinito, consegna tutto (dispositivi,
inviti, connettore, dati sincronizzati) e da quel momento indica solo il nuovo indirizzo ai tuoi telefoni e ospiti; l'app chiede
prima di riprenderlo (accetta solo se hai trasferito il server tu). Poi aggiungi di nuovo il connettore nel tuo assistente con il nuovo indirizzo (si trova nell'app). I link
condivisi prima continuano a funzionare finché esiste il vecchio server. Cambiare di nuovo il nome in seguito funziona
allo stesso modo: il workflow trova il server davvero in uso e fa il trasferimento da lì.

Passo per passo: nell'app in *Impostazioni → Notifiche push in tempo reale → Come configurare il server*.
Dettagli tecnici e Docker: [`server/README.md`](server/README.md). Indirizzo del relay: vedi [Relay](#relay).

## Quanto sono aggiornati i dati?

| Fase | I dati di volo vengono richiesti |
|---|---|
| più di 24 h prima della partenza | ogni 12 h |
| da 24 h a 4 h | ogni 2 h |
| da 4 h a 75 min | ogni 15 min |
| da 75 min prima della partenza fino al decollo | ogni 5 min (anche oltre l'orario programmato, e durante il rullaggio) |
| in volo | ogni 15 min, ogni 5 min negli ultimi 40 min |
| dopo l'atterraggio | ogni 10 min finché il nastro bagagli non è noto (max. 1 h) |

A questo si aggiunge la posizione live gratuita ogni minuto, una volta che il volo è in aria. Le richieste fallite vengono
ripetute a intervalli crescenti; una quota esaurita mette in pausa solo la fonte interessata. Un volo tipico richiede circa
15–40 richieste a pagamento. Con il tuo server push, il server controlla ogni minuto.

**Che cosa resta tra un avvio e l'altro.** Ciò che non cambia di minuto in minuto viene chiesto una volta e poi tenuto
sull'iPhone: dove si trova un alloggio sulla mappa (finché non cambiano nome o indirizzo), i tempi di percorrenza tra le
tappe di un viaggio (due settimane), le previsioni per un alloggio (tre ore), dove si trova una città, i luoghi del
piano di viaggio e gli ultimi tassi di cambio. iOS può svuotare questo archivio quando lo spazio scarseggia; allora si
riempie semplicemente di nuovo.

## Dove si trova l'IA

L'app in sé usa un'IA per una cosa sola: leggere da sola le nuove e-mail di viaggio e i PDF condivisi, così le prenotazioni
compaiono senza che nessuno lo chieda. Tutto ciò che è una conversazione – un piano di viaggio, una lista bagagli adatta al
viaggio, compilare il profilo, inserire una prenotazione da un documento – lo fa il tuo assistente (Claude, ChatGPT) tramite
il connettore, con l'abbonamento che hai già.

## Privacy

- Scegli il calendario di destinazione quando attivi la sincronizzazione. Chi può leggerlo vede date, orari e luoghi. Note e codici di prenotazione sono esclusi. Controlla i vecchi eventi senza il contrassegno dell’app, che restano invariati.
- **Aggiorna tutti i dispositivi prima della prossima sincronizzazione.** Le versioni precedenti possono perdere le spunte e le note personali quando scaricano una versione più recente del viaggio.
- Gli elementi personali di ciascuna lista bagagli restano sul dispositivo. La sincronizzazione del profilo condivide il modello per le nuove liste. Ogni dispositivo può condividere il proprio profilo separatamente.
- Aggiorna il server per creare nuovi link in tempo reale. Ogni dispositivo può condividere fino a cinque viaggi con 60 voci ciascuno. Puoi condividere il link dopo la conferma del server.
- Voli, viaggi, prenotazioni, documenti e tutte le chiavi sono salvati **di norma sull'iPhone**. Le chiavi API, la password
  del server, un codice d'invito, il profilo personale e i dati del modulo di risarcimento (nome, indirizzo, coordinate
  bancarie) sono nel portachiavi dell'iPhone, non nel file delle impostazioni. Non c'è nessun account e nessun server
  centrale.
- Le richieste vanno direttamente dal dispositivo ai servizi di cui hai inserito le chiavi.
- Per il riconoscimento con l'IA, il testo delle e-mail di viaggio viene inviato al fornitore di IA che hai scelto – così
  com'è, compreso un codice della porta se la mail ne contiene uno.
- Una casella IMAP viene letta direttamente dall'iPhone; la sua password è conservata nel portachiavi e inviata solo al
  fornitore di posta. Le e-mail non vengono né modificate né segnate come lette.
- Il tuo server push riceve i prossimi voli, i voli per cui hai condiviso un link, il fuso orario del telefono e, se le
  hai inserite, le tue chiavi FlightAware e AeroDataBox. Una chiave che togli nell'app viene tolta dal server alla
  sincronizzazione successiva.
- Il server conserva voli, viaggi e prenotazioni senza codici di accesso in chiaro. La sincronizzazione del profilo è disattivata per impostazione predefinita su ogni dispositivo. Se la disattivi, il dispositivo rimuove il profilo alla prossima sincronizzazione riuscita. Un altro dispositivo autorizzato può caricarlo di nuovo.
- Chi ha il link di stato vede il volo. Il link del viaggio mostra fino a 60 voci con voli e nomi, città e date degli alloggi. Non mostra indirizzi, codici di prenotazione o note di accesso. La mappa carica le tessere di OpenStreetMap e la libreria di unpkg.com.
- Le risposte del profilo di viaggio e la lista «Va su ogni lista bagagli» che ne deriva restano sull'iPhone, nel portachiavi
  (e sul tuo server solo con «Sincronizza anche il profilo personale»). La voce
  viene trasformata in testo sul dispositivo dove l'iPhone lo supporta per quella lingua; altrimenti viene usato il
  riconoscimento vocale di Apple e la registrazione va ad Apple. L'app non invia il profilo a nessun fornitore di IA.
- **Posizione:** l'app usa la posizione approssimativa nel giorno del viaggio per tenere aggiornati i dati di volo, e la
  posizione esatta quando registri una notte in camper o chiedi un percorso o una corsa. Una notte registrata salva la sua
  posizione con la prenotazione. La ricerca di un indirizzo o di un percorso in auto invia l'indirizzo o le due posizioni al servizio di mappe di Apple.
- **Note di accesso** (codici delle porte): sono nel portachiavi dell'iPhone, non nel file delle prenotazioni e non sul
  tuo server: la sincronizzazione dei dispositivi non le carica mai, e il server toglie il campo da ogni caricamento e
  dalle vecchie copie. Con il portachiavi iCloud attivo, Apple le porta sugli altri tuoi dispositivi. Un assistente può
  salvarne una, ma mai leggerne una.
- **Mappa da grattare:** i paesi segnati a mano restano solo su questo iPhone. Un'esportazione degli Spostamenti di Google Maps
  viene letta sul telefono, vengono tenuti solo i paesi trovati e il file in sé non viene salvato né inviato da nessuna parte.
- I voli e le ricerche di un ospite passano dal server di chi l'ha invitato, e dalle chiavi di quella persona.
- Con il connettore per assistenti IA attivo, un assistente che ha effettuato l'accesso con la password del connettore legge
  voli, viaggi, prenotazioni e liste dal tuo server, e li modifica se lo hai consentito. Per impostazione predefinita è spento.
- I dati fanno parte del normale backup dell'iPhone; c'è inoltre l'esportazione JSON (i voli senza codici di
  prenotazione né link di condivisione).

## Compilarla da te

Con un Mac e Xcode:

```
brew install xcodegen
cd skylog && xcodegen generate && open Skylog.xcodeproj
```

Scegli il tuo team in *Signing & Capabilities*. Se usi un tuo bundle ID, cambialo in `project.yml`
(app, widget, app group); il server push ha allora bisogno di una **tua** chiave push Apple al posto del relay
(vedi `server/README.md`).

Senza un Mac: il progetto viene compilato con GitHub Actions e caricato su TestFlight (vedi [Build](#build)).
Ti serve un account Apple Developer.

## Struttura del codice

I percorsi sono relativi alla cartella `skylog/` (l'app), salvo diversa indicazione. I testi sorgente nel codice sono in
tedesco; le altre lingue vengono generate da `l10n/`.

| Dove | Cosa |
|---|---|
| `Skylog/Models.swift` | volo, estremi della tratta, stato, aereo in arrivo, orari in dettaglio |
| `Skylog/FlightStore.swift` | archiviazione, aggiornamento per fase del volo, doppioni, coincidenze, aereo in arrivo |
| `Skylog/FlightAware.swift`, `API.swift` | fonti dei dati e la richiesta combinata |
| `Skylog/LiveADSB.swift` | dati live gratuiti (decollo, posizione, atterraggio) |
| `Skylog/MailAI.swift`, `OutlookMail.swift`, `MailWatcher.swift` | importazione e-mail con IA, riprenotazioni e cancellazioni |
| `Skylog/LiveFlight.swift`, `SkylogWidgets/` | Attività in tempo reale e widget |
| `Skylog/PushClient.swift`, `/server/`, `/relay/` | il tuo server push e il relay |
| `/server/guides.mjs`, `/docs/ASSISTANT-SETUP.md` | guide di configurazione per assistenti IA; la pagina è generata dal modulo (`node server/make-guide.mjs > docs/ASSISTANT-SETUP.md`, `node server/make-guide.mjs site > site/public/setup.md`) |
| `Skylog/DeviceSync.swift` | sincronizzazione tra i tuoi dispositivi tramite il tuo server |
| `Skylog/CalendarSync.swift` | scrivere voli e hotel nel calendario; importare voli dal calendario |
| `Skylog/DiagLog.swift` | registro diagnostico sul dispositivo |
| `Skylog/AccessVault.swift` | codici della porta (note di accesso) nel portachiavi |
| `Skylog/CodeLock.swift` | Face ID prima di mostrare un codice della porta |
| `Skylog/AccessSeal.swift` | coppia di chiavi e apertura delle note di accesso salvate da un assistente |
| `Skylog/Secrets.swift` | chiavi e dati personali nel portachiavi |
| `Skylog/Safe.swift` | piccole protezioni per i valori che arrivano da fuori |
| `Skylog/Kept.swift` | ciò che è stato cercato una volta e resta tra un avvio e l'altro (posizioni degli alloggi, tempi di percorrenza, previsioni) |
| `Skylog/Trips.swift`, `Bookings.swift`, `HotelRoute.swift` | viaggi; prenotazioni e le regole che uniscono i doppioni; localizzazione di un alloggio (solo indirizzo, via e numero confermati), tragitto fino all'alloggio, quando partire |
| `Skylog/CampLog.swift` | diario del camper: posizione una tantum, registrazione di una notte, tragitto tra i posti, fine di un viaggio |
| `Skylog/TimelineImport.swift` | lettura di un'esportazione degli Spostamenti di Google Maps per ricavarne i paesi |
| `Skylog/Maps.swift` | l'app di mappe scelta (Google Maps o Mappe di Apple) per percorsi e luoghi |
| `Skylog/Invite.swift`, `IMAPMail.swift` | inviti; lettura di una casella via IMAP |
| `Skylog/TripExtras.swift`, `TripPrep.swift`, `TravelProfile.swift` | avvisi del viaggio, dati sui paesi, file calendario; checklist prima della partenza, PDF della checklist, indirizzo del connettore; profilo di viaggio e dettatura |
| `Skylog/Views/` | tutte le viste; `TripTimeline.swift` (sequenza del viaggio, tappe, link del viaggio, corse), `BookingManage.swift` (editor delle prenotazioni, link di gestione), `KeyGuides.swift` (le guide nell'app), `SimpleMode.swift` (modalità semplice e nerd, pagina di benvenuto) |
| `Skylog/Views/StatsBoard.swift`, `StatsView.swift`, `StatsExtras.swift`, `YearReview.swift` | statistiche nello stile tabellone: componenti, cifre per voli e alloggi, l'immagine di riepilogo, il riepilogo dell'anno |
| `Skylog/Views/DotMap.swift`, `AllFlightsMapView.swift` | la mappa del mondo a punti e la mappa da grattare costruita su di essa |
| `Skylog/Views/TripExtrasViews.swift` | avvisi del viaggio, scheda dell'indirizzo, info paese, scheda di accesso, la scheda "Adesso" e la sua azione di Comandi Rapidi |
| `/site/worker.mjs` | manda su https le richieste http al sito web |
| `Skylog/*.lproj/` | traduzioni (chiave = testo tedesco) |
| `l10n/` | traduzioni in JSON, uno strumento di controllo e il generatore dei file `.lproj` |
| `design/icon.svg` | sorgente vettoriale dell'icona dell'app |

Database degli aeroporti: [mwgg/Airports](https://github.com/mwgg/Airports) (MIT, vedi `Skylog/Resources/airports-LICENSE.txt`).

## Limiti

**Fuori dalla Svizzera.** Gli orari seguono l'impostazione 12 o 24 ore dell'iPhone (anche nelle notifiche del tuo server),
distanze e temperature le sue unità (miglia e °F dove le usa), il tasso di cambio la sua valuta (modificabile nelle
impostazioni). Prese e tensione sono confrontate con il tuo paese (quello dell'aeroporto di casa, altrimenti la regione
dell'iPhone). Le lingue che l'app non ha passano all'inglese. La scheda treno e bus usa l'orario svizzero e compare solo
per chi vive in Svizzera. La lettera di risarcimento è in inglese, a meno che l'app sia in tedesco. Le mail vengono lette
anche in francese, italiano, spagnolo e portoghese, e le date statunitensi (mese/giorno) vengono riconosciute.

- **Info paese:** numeri di emergenza e abitudini sulla mancia sono un'indicazione di massima, non verificata con una fonte ufficiale.
- **Avvisi per viaggio:** l'app non conosce gli orari della reception; segnala gli arrivi dopo le 22:00 e prima delle 10:00.
- **Connettore per assistenti IA:** i passaggi per aggiungere un connettore personalizzato cambiano da un assistente all'altro
  e nel tempo; ciò che un assistente modifica arriva sul telefono solo alla sincronizzazione successiva.
- **Stato dell'imbarco:** con una chiave AeroDataBox, "Imbarco" e "Gate chiuso" arrivano dal feed dell'aeroporto nell'ultima
  ora prima della partenza (ogni 6 min), dove l'aeroporto li pubblica. Altrimenti "Imbarco (stim.)" è una
  stima basata sull'orario di partenza.
- **I gate** arrivano dalle fonti dei dati e possono essere sbagliati o non aggiornati; fa fede il tabellone in aeroporto.
- **Le previsioni** (come nelle app commerciali) e le statistiche di puntualità dei singoli voli non sono comprese;
  richiederebbero costosi contratti per i dati.
- **Background senza server:** è iOS a decidere quanto spesso l'app può lavorare. Gli aggiornamenti immediati sono affidabili
  solo con il tuo server push.
- I dati live gratuiti sono pensati per un uso privato e non commerciale e provengono da ricevitori di volontari; alcune
  regioni sono poco coperte (ad es. parti dell'Asia). Senza una chiave FlightAware lì c'è solo la posizione stimata.
- **I ritardi negli aeroporti** non vengono forniti da FlightAware per tutti gli aeroporti; fuori dagli USA l'indicazione
  resta spesso su "nessun ritardo".
- **App per le corse:** solo Uber riceve partenza e destinazione già compilate, e la destinazione solo quando la mappa conferma
  la via e il numero civico dell'indirizzo dell'alloggio; altrimenti l'indirizzo è negli appunti. Bolt, Cabify e
  FREE NOW si aprono sempre con l'indirizzo di destinazione negli appunti. Controlla la destinazione mostrata nell'app
  della corsa prima di ordinare.
- **Diario del camper:** i chilometri sono il percorso che la mappa propone tra due posti registrati, non la distanza percorsa.
- **Mappa da grattare:** i paesi molto piccoli sono troppo piccoli per un punto; contano ma non si accendono. I contorni sono
  semplificati, quindi un luogo proprio sul confine può essere attribuito al paese vicino. I segni messi a mano non vengono
  sincronizzati tra i dispositivi. "195 paesi" è il conteggio abituale degli stati sovrani; i territori raggiunti con un volo contano in più.
- **Importazione da Google Maps:** il formato dell'esportazione non è documentato da Google ed è già cambiato in passato; il
  lettore accetta le varianti note (iPhone, Android, vecchi file di Takeout). I nomi dei menu in Google Maps possono essere diversi.
- **Statistiche in viaggio:** un alloggio è preciso quanto la sua e-mail. Gli alloggi non hanno un paese, solo una città,
  quindi i paesi vengono dai voli e dalle notti in camper registrate. L'app non distingue un hotel da un appartamento, solo la piattaforma di prenotazione.
- **La scheda "Adesso" con la scossa** funziona solo mentre l'app è sullo schermo; da altrove usa l'azione di Comandi Rapidi.
- **Gestisci prenotazione:** le compagnie non hanno un formato di link comune, quindi l'app apre una ricerca web della pagina della compagnia.
- **Le traduzioni** sono fatte a macchina e controllate automaticamente per completezza e segnaposto, ma non sono state
  lette da madrelingua. Per correggerne una: modifica `l10n/tr_<language>.json`, poi esegui `python3 l10n/validate.py <language>`
  e `python3 l10n/write_strings.py . en fr it es`.
- **I nomi delle compagnie** arrivano dalle fonti dei dati e possono essere superati quando un codice è stato riassegnato;
  i casi noti sono in un piccolo elenco di correzioni (`Models.swift`, `airlineNameFixes`).
- **Un'unica scala dei ritardi:** sotto i 5 min in orario (verde), da 5 min arancione, da 15 min rosso.

## Build

- Ogni push che tocca la cartella `skylog/` compila l'app e la carica su TestFlight
  (`.github/workflows/testflight.yml`). Le modifiche a `server/` o `relay/` ridistribuiscono solo il server.
- Secret del repository necessari: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`
  (chiave API di App Store Connect con il ruolo Admin).
- Bundle ID, capability, certificato e profili vengono configurati tramite l'API (`.github/scripts/`).
- Il numero di build è `100 + run number` del workflow.
- L'app viene compilata sul runner `xcode-27` di GitHub con Xcode 27 e l'SDK di iOS 27 (Apple richiede questo SDK per i
  caricamenti da aprile 2027). Un push mentre una build è in corso la annulla; le sue modifiche finiscono nella successiva.
- Il certificato di firma è conservato nella cache di Actions, e GitHub svuota una cache che nessuno ha letto per sette
  giorni. Per questo `keep-signing.yml` la legge ogni tre giorni, così una settimana tranquilla non costa uno dei due
  certificati che Apple consente.
- Fuori dalla build non c'è una toolchain Swift: la compilazione sul runner è l'unica verifica del codice dell'app.
  Il server (`server/*.mjs`) viene testato in locale con Node.
- Se fai un fork del progetto e vuoi distribuirlo tu, ti servono un tuo account Apple Developer, i tuoi
  bundle ID (in `skylog/project.yml` e `.github/scripts/`) e una tua scheda dell'app in App Store Connect.

| Dove | Cosa |
|---|---|
| `skylog/` | l'app (progetto XcodeGen, `project.yml`), widget, traduzioni |
| `server/` | server push (Cloudflare Workers o Docker), vedi [`server/README.md`](server/README.md) |
| `relay/` | relay che inoltra le notifiche ad Apple (solo per l'editore dell'app) |
| `site/` | il sito web (statico, in cinque lingue); `.github/workflows/site.yml` lo pubblica su Cloudflare |
| `.github/workflows/` | `testflight.yml` (app), `keep-signing.yml` (conserva il certificato), `server.yml` (server e relay), `l10n.yml` (raccolta dei testi), `ios.yml` (build di prova non firmata) |

## Relay

Apple accetta le notifiche per un'app solo dal suo editore. Per questo c'è un piccolo relay (`relay/`) che
inoltra ad Apple le notifiche già pronte provenienti dai server degli utenti. Non vede né le chiavi dei dati di volo né
gli elenchi di voli e invia solo all'app Awaymate.

**Indirizzo del relay (`RELAY_URL`):** `https://skylog-relay.ranobody.workers.dev`

Secret dell'editore per il relay e per il server dell'editore: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
`APNS_KEY_ID`, `APNS_KEY_P8`, `APPLE_TEAM_ID`, `SERVER_TOKEN`.

## Sicurezza

- **I link d'invito chiedono prima.** Un link da solo non cambia nulla: l'app mostra a quale server andrebbero i tuoi
  voli e aspetta il tuo sì. Un invito vale per tre telefoni al massimo. Un nuovo indirizzo annunciato da un server
  viene applicato sempre e solo a quello stesso server, e solo dopo il tuo sì.
- **Le mail non possono semplicemente cancellare o modificare.** Un codice di prenotazione conta solo se sta nella mail
  stessa. Una mail di cancellazione cancella un volo o rimuove un alloggio solo se cita il codice di quella prenotazione,
  e un alloggio con una nota di accesso viene segnato come cancellato, mai rimosso. Una mail di cambio sostituisce un
  volo solo con il codice di prenotazione completo e uguale; una mail successiva modifica un alloggio salvato solo con
  il codice uguale. All'IA viene detto che il testo di una mail è materiale e mai un'istruzione, e la notizia di una
  cancellazione o di una modifica viene creduta solo se arriva da una mail che ha letto singolarmente.
- **Connettore:** contano solo gli accessi rilasciati dal server stesso. Dieci password sbagliate da un indirizzo
  bloccano quell'indirizzo per 15 minuti. Per modificare o eliminare serve il nome esatto del viaggio o il suo id.
  Senza "Includi i codici di prenotazione" un assistente non può né leggere né sovrascrivere codici di prenotazione,
  note, programma o profilo.
- **Gli ospiti** raggiungono solo le ricerche di voli che fa l'app stessa; le tue chiavi non lasciano mai il server.
- **Il relay push** inoltra solo notifiche semplici e aggiornamenti dell'attività in tempo reale, e solo da un mittente che ha il lasciapassare del telefono. Il relay invia questo lasciapassare al telefono stesso con una notifica silenziosa (nessun altro lo riceve); l'app lo passa al proprio server. Un lasciapassare sbagliato è sempre rifiutato, anche uno mancante (`REQUIRE_TICKET` in `relay/wrangler.toml`). Un server con la propria chiave push Apple invia direttamente ad Apple e non ha bisogno del lasciapassare. Un'attività in tempo reale ha un proprio lasciapassare, che il relay invia solo al telefono a cui appartiene. Un lasciapassare che il relay non accetta più (aumentare `RELAY_EPOCH` li ritira tutti) viene sostituito da solo. I lasciapassare stanno nel portachiavi del telefono, e le impostazioni mostrano se è arrivato.
- **I link condivisi finiscono per sempre.** Disattivare il link di un viaggio o di un volo (o «Disattiva tutti i link condivisi» nelle impostazioni) lo ritira sul server stesso; un altro dispositivo che lo conosce ancora non può ripubblicarlo. Ogni link ha anche una fine; uno senza alcuna data non mostra nulla. Eliminando la copia sul server si possono disattivare tutti i link insieme. Eliminare un volo o un viaggio fa finire il suo link allo stesso modo. Se in quel momento il server non è raggiungibile, l'app dice che i link sono ancora attivi e li termina alla prossima apertura.
- **I codici della porta non finiscono mai in un file.** Se il portachiavi rifiuta un codice per un momento, aspetta solo in memoria, viene ritentato a ogni apertura dell'app e l'alloggio mostra un avviso. Un file delle prenotazioni illeggibile non elimina nulla dal portachiavi. Il telefono non prende mai una nota di accesso dalla copia sul server, e un dispositivo che ha ancora una nota più vecchia non ne sovrascrive una più recente. Disattivare la protezione Face ID richiede Face ID, e il campo di accesso è coperto non appena lasci l'app.
- **Gli accessi del connettore** sono conservati solo come impronta; la password del connettore con PBKDF2 (quelle vecchie vengono convertite al prossimo accesso). Un assistente senza permesso per i dati personali non può né vedere né modificare le voci personali di una lista. I testi di errore del servizio di IA non vengono conservati (potrebbero citare una mail).
- **Build e server:** il passaggio di firma revoca solo i certificati che ha creato; il server Node non si avvia su un file di stato illeggibile. Una richiesta che si interrompe non ferma mai il server Node, e quando qualcosa non si è potuto scrivere su disco il telefono viene avvisato invece di ricevere un «ok».
- **Avviata prima del primo sblocco:** iOS può avviare l'app in background prima che il telefono sia stato sbloccato dopo l'accensione. In quel momento i suoi file non si possono leggere. In quello stato l'app non modifica e non invia nulla, e li legge appena può; non prende mai le liste vuote per la verità.
- **Solo connessioni cifrate:** il server push e il relay rifiutano l'http non cifrato (il server push manda le pagine
  su https), e il sito web reindirizza a https. `/health` risponde su entrambi solo `{"ok":true}`.
- **Le chiavi sono nel portachiavi.** Le chiavi API, la password del server, un codice d'invito, il profilo personale
  (testo libero, risposte e la lista «Va su ogni lista bagagli») e i dati del modulo di risarcimento sono nel portachiavi
  dell'iPhone, non nel file delle
  impostazioni dell'app. Una chiave eliminata non c'è più; un aggiornamento sposta da solo quelle esistenti. Il backup
  delle impostazioni nel portachiavi non contiene più chiavi e viene ripristinato solo con una nuova installazione.
- **Togliere la copia dal server:** Impostazioni → push in tempo reale → «Elimina la copia sul server» rimuove dal tuo
  server voli, viaggi e prenotazioni sincronizzati e disattiva la sincronizzazione su questo dispositivo; sul telefono resta tutto.
- L’esportazione JSON esclude note, posti, codici di prenotazione e link condivisi. Il PDF del volo esclude le note. Il file calendario esclude i codici di prenotazione.
- **Un codice da un assistente richiede il tuo sì.** Ciò che un assistente salva come nota di accesso non sostituisce né
  rimuove nulla da solo: il telefono ti avvisa, l'alloggio mostra la nuova nota accanto alla precedente, e vale solo con «Accetta»
  (e poi il salvataggio dell'alloggio); «Scarta» la elimina. Un assistente non può mai leggere una nota.
- **Eliminato resta eliminato:** tolta la copia dal server, nessun altro dispositivo la ricarica da solo; ciascuno disattiva
  la propria sincronizzazione e lo dice. Il server stesso rifiuta i caricamenti finché un dispositivo non riavvia di
  proposito la sincronizzazione: riattivandola o con «sincronizza ora».
- **Codici della porta dalle mail:** con una chiave IA, l'app trova l'accesso di un alloggio (codice della porta, cassetta delle chiavi)
  nella mail di prenotazione. Una mail non salva e non sostituisce mai nulla: la nota resta in attesa, chiusa, come proposta finché non la confermi
  sull'alloggio. Il testo della mail va, codice compreso, al fornitore di IA che hai scelto. Le note delle liste
  sono visibili a un assistente solo con "Includi i codici di prenotazione".
- **Il profilo contiene dati sensibili come farmaci e allergie.** Con il tuo consenso è leggibile sul server dagli altri dispositivi e dagli assistenti autorizzati. Per rimuoverlo disattiva la sincronizzazione del profilo su tutti i dispositivi e controlla che la sincronizzazione sia riuscita.
- **I link condivisi scadono da soli:** quello di un volo un giorno dopo l'atterraggio, quello di un viaggio un giorno dopo il viaggio.
- **La nota di accesso non si può selezionare come testo;** «Copia l'accesso» la tiene sul telefono e la cancella dopo dieci
  minuti. Anche le coordinate bancarie del modulo di risarcimento sono nel portachiavi.
- **Dati privati negli appunti:** un codice di prenotazione copiato resta su questo telefono e sparisce dopo dieci minuti.
- Nessuna chiave, token o password nel repository; tutto si trova nei secret di GitHub o sul dispositivo.
- Se trovi un bug che riguarda la sicurezza, segnalalo tramite un advisory privato di GitHub invece che pubblicamente.

## Sostenere

Awaymate è gratuito. Se l'app ti ha reso più semplice un viaggio e vuoi offrirmi un caffè:

| Moneta | Rete | Indirizzo |
|---|---|---|
| Bitcoin (BTC) | Bitcoin | `39hKZ6vuYk7YbibkGUgfWoT7Ujivf2qUUR` |
| Tether (USDT) | Ethereum (ERC-20) | `0xa8Ef0Ead11Fc24B5A94a313201EE084A0971fb83` |

Invia ogni moneta solo attraverso la rete indicata accanto; attraverso un'altra rete non arriva.

## Licenza

Awaymate è pubblicato con la [PolyForm Noncommercial License 1.0.0](LICENSE.md). Fa fede il testo inglese della licenza.

- **Consentito:** leggere il codice, copiarlo, modificarlo e usarlo per te – compreso gestire il tuo server e compilare
  l'app per i tuoi dispositivi – e altri scopi non commerciali.
- **Non consentito:** qualsiasi uso commerciale: vendere l'app o una sua variante, offrirla come servizio a pagamento o
  integrarla in un prodotto.
- **Mantieni la nota:** le copie devono contenere la licenza e la riga di [`NOTICE`](NOTICE).
- Per una licenza commerciale rivolgiti al titolare dei diritti.

Il codice sorgente è consultabile, ma non è una licenza «open source» in senso stretto, perché esclude l'uso
commerciale. Il database degli aeroporti (MIT) e i contorni dei paesi (Natural Earth, pubblico dominio) mantengono le
proprie condizioni.

