# Awaymate ✈️

**English** · [Deutsch](README.de.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md)

**Website:** <https://awaymate.ranobody.workers.dev> · **Try it:** [TestFlight](https://testflight.apple.com/join/daXXhRkg)

A flight and travel companion for iPhone (SwiftUI, iOS 17+). No subscription and no central service: everyone uses
their own API keys and can manage trips locally. If you like, you can also run your own small push server.

The app is available in German, English, French, Italian and Spanish.

> **About the name:** the app used to be called *Skylog*. Folders, the Xcode target, the bundle ID
> (`com.nobody430.skylog`) and the server addresses (`skylog-push`, `skylog-relay`) keep the old name so that
> existing installations and data keep working.

- [The app at a glance](#the-app-at-a-glance)
- [Flights](#flights)
- [Notifications, Live Activity and widgets](#notifications-live-activity-and-widgets)
- [Trips](#trips)
- [Stays and other bookings](#stays-and-other-bookings)
- [Getting there: routes and rides](#getting-there-routes-and-rides)
- [The "Now" card](#the-now-card)
- [Camper diary](#camper-diary)
- [Statistics](#statistics)
- [The scratch map](#the-scratch-map)
- [Email import](#email-import)
- [Sharing with family and friends](#sharing-with-family-and-friends)
- [Connector for AI assistants](#connector-for-ai-assistants)
- [Settings](#settings)
- [Getting started](#getting-started)
- [Keys and services](#keys-and-services)
- [Your own push server](#your-own-push-server-optional)
- [How fresh is the data?](#how-fresh-is-the-data)
- [Where the AI is](#where-the-ai-is)
- [Privacy](#privacy)
- [Building it yourself](#building-it-yourself)
- [Code layout](#code-layout)
- [Limits](#limits)
- [Build](#build)
- [Relay](#relay)
- [Security](#security)
- [Support](#support)
- [License](#license)

## The app at a glance

Awaymate has four tabs at the bottom:

| Tab | What it is for |
|---|---|
| **Trips** | flights, stays and rides that belong together, as one timeline per trip, with packing list, checklist for home and country info. If a trip is going on today, it opens straight away. |
| **Flights** | every flight, upcoming first, with live status. Tap one for its page. The **+** adds a flight. |
| **Statistics** | what all of it adds up to, in the look of a departure board, with the scratch map of the countries you have been to. |
| **Settings** | data sources and keys, mailbox, notifications, sharing, connector, profile, data export. |

Two things work from anywhere in the app: **shaking the phone** opens the ["Now" card](#the-now-card), and files
shared to Awaymate from other apps (PDFs, images, Wallet passes) are attached to a flight or read as a booking.

The app has two modes. **Simple mode** needs no setup and no keys; **nerd mode** adds live data from paid sources,
the email import and the server features. See [Getting started](#getting-started).

## Flights

### Adding a flight

- **By flight number and date** (nerd mode, or with an invitation): the app looks the flight up. A number that is
  flown in several legs on one day (e.g. ZRH→GRU and GRU→EZE) shows every leg to choose from.
- **By hand** (always): type the city, pick the airport, enter the times. German city names are understood
  ("Mailand", "Genf").
- **From the iPhone calendar:** entries that contain a flight number are offered for import. An entry with both
  airports is taken over as it is; others are checked against the flight data source.
- **From emails:** see [Email import](#email-import).
- **From pasted text or a PDF:** booking confirmations are read the same way as emails.
- **From a JSON export** of this app.

Two entries for the same flight are recognised and folded into one; notes, seat and booking code are kept.

### The flight page

The page shows what matters in the current phase and keeps the rest behind "Show more":

| Phase | What is on top |
|---|---|
| Before the travel day | times, booking, documents, the trip it belongs to |
| On the travel day | when to leave, terminal, gate, check-in desk, the inbound aircraft, conditions at the airport |
| In the air | live position on the map, estimated arrival, altitude and speed |
| After landing | baggage belt, the way to the stay |

Always shown: status, delay, and scheduled / expected / actual times in the **airport's local time**.

Details on the page:

- **Status** with a separate "Taxiing" between leaving the gate and take-off; "Departed" only after lift-off. A
  status never moves backwards because a slower source still reports the earlier one.
- **Gate, terminal, check-in desk, baggage belt.** Gates are checked against a second source shortly before
  departure; a note appears when the sources disagree.
- **"Times in detail":** left the gate, taxi, take-off, landing, at the gate, flight time.
- **"Where is my plane?":** the inbound flight and the flights before it, with an estimate of whether there is
  enough time for the turnaround. A tap on the card shows that aircraft live on a map, with the distance still to fly to your airport (free position networks, refreshed every 20 seconds).
- **Connection card** with the transfer time and a warning when it gets tight.
- **Live position.** Implausible positions (far off the route, or the 0°/0° placeholder) are not drawn; the plane is
  then shown at its estimated place while altitude and speed stay visible.
- **Change log** per flight: every gate, time and status change with its time.
- **"Manage booking":** copies the booking code and opens a search for the airline's booking page.
- **Documents:** boarding pass, booking confirmation, any PDF or image. On the travel day they appear on top as
  "Open boarding pass". They are kept on the phone only and go with the flight when you delete it; when a flight is re-booked,
  they move along to the new flight.
- **Destination info:** local time, time difference, weather on arrival, exchange rate, power sockets. The
  exchange rate is shown from your own currency: the one of the iPhone's region, or the one chosen in Settings → Home.
- **Conditions at the departure airport:** weather at departure time and reported delays (minor / major, with reason).
- **Train and bus** from and to your home stop (Switzerland).
- **Compensation under EU 261/2004:** an assessment and a claim text in German or English. If the flight distance is not known, the app names the range (250 to 600 €) instead of one amount.
- **Re-bookings:** when a new email replaces a flight, the app asks "replaces flight … – replace?".
- **A wrong cancellation** can be undone on the flight page: ⋯ → "Not cancelled after all" asks the data source again.
  If the flight data lists a flight as scheduled again that counted as cancelled, the app tells you instead of
  bringing it back silently.

## Notifications, Live Activity and widgets

- **Changes:** gate change, new departure time (including creeping delays and those the flight data show only in the arrival time), inbound aircraft departed / landed / late,
  take-off, landing, baggage belt, cancellation.
- **Reminders:** 3 h and 45 min before departure (the second waits while your aircraft is still on its way in), 20 min before landing, "on to the stay" after landing, and "time to
  leave for the airport" 20 minutes before you have to go (once the way from the stay is known).
- **Three days before a trip** a reminder names what is still open on the packing list and the checklist for home.
- **Reminders follow the plan.** Deleting a flight removes all of its reminders, including the two about the stay.
  Adding, changing or deleting a stay plans the stay reminders of all coming flights afresh, so none names a stay
  that is gone. At every start the app removes reminders whose flight no longer exists, is over or was cancelled;
  how many it removed is in the diagnostic log.
- **Live Activity** on the lock screen and in the Dynamic Island: countdown, gate, delay per airport, inbound aircraft.
  It can start by itself four hours before departure.
- **Widgets:** home screen (small, medium) and lock screen (a line above the clock, a block below it). Two of them: **Next flight** (countdown, gate, status) and **Trip countdown** – how many days until the next trip, and while one is under way, which day of it ("Day 17 of 42") with a progress bar; on the lock screen also as a small round gauge.

Without your own server, updates arrive while the app is open or when iOS lets it run in the background ("travel
mode"). With [your own push server](#your-own-push-server-optional) they arrive at once.

## Trips

A trip is a period with a name. Every flight, stay and ride whose dates fall into it belongs to it; nothing has to be
assigned by hand.

- **Trips create themselves.** Flights that belong together become a trip: a new flight extends the open trip when it
  departs where the last one landed. Further suggestions are listed on top of the Trips tab; the **+** creates a trip
  by hand. A trip you delete does not come back by itself; only a new flight makes one again.
- **The timeline** ("Ablauf") shows flight, stay, flight, stay … in order. Between two stops it shows the way from the
  last one (airport → stay, stay → stay, stay → airport) with public transport, taxi and walking times. During a trip, what is already behind you is folded away ("Show past entries" brings it back), and the page scrolls to what comes next.
- **Hints:** nights without a stay, overlapping stays, another airport for the next flight, very late or early
  arrivals, a passport that runs out within six months. Trains, buses and ferries count as cover for a night. Tick a hint once you have read it and it disappears; "Show read hints" brings them back.
- **Notes:** free text per trip, folded by default, with bold, italics and links.
- **Trip plan and places:** a day-by-day plan of sights, food and activities. Your assistant writes it through the
  connector with the name and address of every place; you can also add places yourself by searching for them.
  - **Today on top:** the items of today, the nearest first, each with the distance from where you are and buttons for
    **Uber**, a **route** there and **Look** (opens Google Maps on that place). "Today" on any other item pulls it into today; a swipe moves it to another day or
    deletes it. Done items are ticked off and sink to the end.
  - **Where a place is comes from the map, never from the assistant.** The phone looks every item up by name and
    address, close to the stay of that day or, without one, in the same part of the world; a few at a time, so a
    long plan fills in over a few seconds. The line under the item shows what the map found; that is what a ride goes to.
    A place the map does not know gets no ride button but "Place not found – tap to search", where you pick the right hit.
  - **Not everything is a place.** The plan also holds things to do and reminders (kind "task" or "note", added by the
    assistant or with "Add task"). They are ticked off and moved like the rest but are not looked up on the map. Only
    an item with an address, or a sight, a meal, a shop or a night out is searched for.
  - When the assistant rewrites the plan, items that keep their title keep their tick and their place.
  - The ["Now" card](#the-now-card) lists today's open places with an Uber button each; tapping the name opens the place in Google Maps, and the circle in front ticks it off (as in the plan; tap again to undo).
- **Packing list:** grouped by category (documents, health, tech, clothes, hygiene, other), with progress. Items
  marked "per day" are counted for the length of the trip. "All packed" ticks everything in one tap. A printable PDF
  has boxes to tick. New trips start with your personal list from the travel profile.
- **Before leaving:** a checklist for home (mail, plants, freezer, standing orders …) in three groups (early, in the
  week before, on the day). It grows with the length of the trip and with trips abroad; also as a PDF.
- **Country info:** per country of the trip, emergency numbers, power sockets, currency and rate, time difference,
  tipping. Everything except the rate works offline.
- **Trip length** in days and nights, for counting medication and clothes. The first and last day of a trip are calendar days: they stay the same when you fly into another time zone. A flight belongs to the trip on whose days it departs – counted is the day at the departure airport.
- **Travel-day plan:** be at the airport, bag drop, boarding, departure, landing, baggage, with an automatic buffer.
- **Sharing:** a live trip page (with your own server) and a calendar file (.ics) for people who do not use the app. The trip page shows where you are now (on the day of a move the old stay counts until the flight has left, without a flight until noon) and how far into the trip, the numbers at a glance, the shared flights on a map (loaded only when the visitor taps it, since the map comes from other hosts; the same on a single flight's page) and the trip day by day; what is over is folded away piece by piece (also today's flight once it has landed and the stay you have left). It shows a stay's name and city, never its address or door code. It appears in the language of the visitor's browser (English when that language is not one of the five), and a row at the foot switches the language.
- **Talk it over with an assistant:** a button on the trip page opens Claude, ChatGPT or Gemini (your choice) with a short summary of the trip: dates, flights, names and places of the bookings, never codes, addresses or notes. The chat runs in the assistant's own app with your login there; Awaymate needs no key for it. Claude and ChatGPT get the summary as the first message, for Gemini it is on the clipboard to paste. You can store the chat's link per trip, so the button opens the same chat again (kept on that phone only).

### Travel profile

Ten questions about medication, allergies, aids, devices and what must never be missing, answered by typing or by
voice. From the answers comes the list of things that go on every packing list; chargers and cables are added for
the devices named. The profile also holds the passport's expiry date and a free text "about me". It can be filled in
by hand or by your assistant through the connector.

## Stays and other bookings

A booking is a stay (hotel, flat), a rental car, a train, a bus, a ferry or an activity. Bookings come from emails,
from a shared PDF, from your assistant, or are entered by hand in a trip ("Add stay or booking").

- **Editing:** tap a booking for its page: name, place, address, dates, booking code, platform, link to the booking.
  Swipe to delete.
- **One booking, entered twice:** the app folds duplicates into one. Two entries are the same when they share a
  booking code and their dates touch, when name and place match with a check-in at most a day apart, or when a stay
  has the very same check-in and check-out in the same city and the names share a telling word (one mail carries the
  listing's original title, another a translated one). Two different booking codes are two bookings (two nights booked one after the other, a ticket out and one back) –
  except for a stay with the very same nights: a hotel's own number next to the portal's. When a later mail moves a stay or a rental car to entirely different dates, the existing entry moves along instead of a second one appearing – if the mail names the booking code and exactly one entry fits.
- **Access note:** how to get in – door code, key box, the host's note. It is shown in large letters on the booking
  page and on the ["Now" card](#the-now-card). It is never part of the shared trip page. It is kept in the iPhone's
  keychain, not in the app's bookings file and not on the push server. The text cannot be selected; "Copy access"
  copies it so that it stays on this phone and is gone after ten minutes. The code itself appears only after Face ID (or the iPhone's passcode) and stays visible for five minutes or until you leave the app; this can be switched off in Settings. On an iPhone without a passcode the code stays covered and the app says why.
- **Address card:** name and address in large letters to hold up to a driver; works without a connection.
- **Weather:** for each stay the forecast of its days in words ("16 to 29 degrees, hardly any rain") and day by day.
- **Calendar:** stays and flights can be written into the iPhone calendar and are kept up to date there. When two of your
  devices write into the same calendar, the second takes the entry that is already there instead of adding a double.

## Getting there: routes and rides

Every route and every ride starts **where the phone is right now**, not where the plan says you should be.

- **Map app:** Google Maps or Apple Maps, chosen in the settings; Google Maps is the default when it is installed.
- **Route:** from a stay's page, from the timeline, or from the "Now" card.
- **Uber:** the destination is filled in only when it is certain. For a stay with an address, flat and floor
  ("Depto 808") are removed, the street address is looked up, and the result is used only if the map returns that very
  street and house number. Otherwise Uber opens without a destination, the address is on the clipboard, and a
  notification says to paste it. A stay without an address offers no ride at all. The diagnostic log notes
  whether the map confirmed the destination, not the address itself.
- **Bolt, Cabify, DiDi, inDrive, FREE NOW:** opened with the destination address on the clipboard. Tapping a way on the timeline (to the airport, to the stay) offers the route and all ride apps as well; a flight that only carries airport codes gets the airport's place from the bundled list, or, for an airport not on it, from the live flight data (FlightAware or AeroDataBox, once per airport).
- **The taxi button** in the trip plan, on the "Now" card and in a stay's menu offers all of them; Uber gets the destination
  filled in, the others the address to paste.
- **When to leave** for the airport: departure minus your chosen time at the airport, minus the way from the stay,
  minus ten minutes in reserve.
- **A look at the place:** "Look" on a place in the plan, or "Look at it in Google Maps" in a stay's menu (long press),
  opens Google Maps on that place – photos, opening hours, reviews.

## The "Now" card

Shake the phone while the app is open, and a card shows what is on right now:

| Situation | The card shows |
|---|---|
| A flight within the next 24 hours | departure time, gate and terminal in large letters, status |
| A flight in the air | landing time, baggage belt if known |
| Landed within the last four hours | baggage belt in large letters, and the stay you check into after this flight |
| No flight, but a stay today | today's stay |

For a stay the card shows the access note in large letters (with "Copy access"), the address, and buttons for Uber and for a route from
where you are. If nothing is on, a shake does nothing.

iOS lets no app notice a shake while it is not on screen. For that there is the action **"Jetzt anzeigen"** in the
Shortcuts app: put it on the Action Button or on a double tap on the back of the phone
(Settings → Accessibility → Touch → Back Tap) and the card opens from anywhere. The link `awaymate://now` does the same.

## Camper diary

For travelling by camper van, where there are no booking emails to read.

- **"Tonight here"** (Trips → **+** → "Tonight here (camping)"; once the first night is logged, a large button on top of
  the Trips tab): the app takes the phone's position, suggests place and name, and stores the night as a campsite, a
  camper pitch or wild camping, with an optional note.
- **Staying on:** if the phone is still within 300 metres of last night's place, the entry is extended by a night
  instead of creating a new one.
- **The drive:** from the previous place to the new one the app asks the map for the driving route and stores
  kilometres and time. This is the route the map suggests, not the one actually driven; detours are not included.
- **Start of the trip:** the first night of a trip asks where you set off from, so the first leg counts. The place is
  remembered for the next trip.
- **The trip:** nights belong to the trip that covers the day; if there is none, the app creates one ("Unterwegs
  November 2026") and stretches it night by night.
- **Ending a trip:** "End camping trip" closes the trip with the last logged night; the next night logged starts a
  new trip. A trip also simply ends when no more nights are logged.
- **In the trip:** a section "Camping" sums up nights, places and kilometres, lists every place to open and change,
  deletes with a swipe, and adds a night by hand for a past day.
- **In the statistics:** nights per kind of place, countries, kilometres driven, longest and average leg.

Nights added by hand have no stored position: no drive is calculated for them and they light no country on the map.

## Statistics

The Statistics tab has two parts, switched at the top, in the look of a departure board. Year chips and "count
planned ones" apply to both.

**Flights**

| Section | What it shows |
|---|---|
| Count | number of flights on split flaps |
| Scratch map | see [The scratch map](#the-scratch-map) |
| Distance | kilometres, time in the air, times round the Earth, share of the way to the Moon |
| Records | longest and shortest flight, northernmost / southernmost / easternmost / westernmost airport, most flights in one day, longest delay |
| Countries | country codes as stamps, airports, and – with a year chosen – the countries new in that year |
| Habits | favourite weekday, share of departures in the morning / daytime / evening / night, flights per month of the year |
| Most frequent | airlines, airports, routes |
| Punctuality | share of arrivals less than 15 minutes late, time lost to delays, the most punctual airline (flown at least three times) |
| Aircraft | number of types, the same aircraft (by registration) flown more than once, most frequent types |
| Review | a picture of the main figures to share |

Cancelled flights never count. A flight belongs to the year at its departure airport. Flights without known times
are estimated from the distance for the time in the air.

**On the road**

| Section | What it shows |
|---|---|
| Count | nights away on split flaps |
| Stays | number, share of the chosen year, average length, longest stay, nights per month |
| Booked through | nights per booking platform |
| Cities | cities by nights |
| By camper | see [Camper diary](#camper-diary) |
| Trips | number of trips, longest trip |
| On the ground | train rides, bus rides, ferries, rental car days |
| What is counted | every counted entry, to open and correct or delete |

Only stays and rides that **lie within one of your trips** are counted. Emails also bring bookings of other people or
ones never taken; outside a trip they were invisible and could not be corrected, so they no longer count.

**The year in review**

From 1 December a banner "Your travel year …" stands at the top of the Statistics tab. In January it shows the year
that has just ended, and for any earlier year it appears as soon as you pick that year's chip. It opens a series of
cards, full screen, to tap through: tap right for the next one, left for the previous one, wipe down to close.

| Card | What it shows |
|---|---|
| Start | the year, first and last flight |
| Flights | number of flights, how many are still planned, busiest month, most flights in one day, flights per month |
| Distance | kilometres, time in the air, average per flight, kilometres per day of the year, flights over 4000 km |
| Put another way | the distance in comparisons: laps round the Earth, on foot, by bike, the space station, the Moon or marathons |
| Routes | the routes and airports of the year on the map of dots |
| Above the clouds | the time in the air in football matches, feature films, nights of sleep and as a share of the year |
| Countries | number of countries, their codes as stamps, the countries new in that year, continents |
| Time travel | by how many hours the clock was put forward and back, the biggest jump, what is left all in all |
| Records | longest and shortest flight, northernmost / southernmost / easternmost / westernmost airport, longest delay |
| Oddities | earliest and latest departure, longest break on the ground, departures before 7 a.m., night flights, weekend, Friday the 13th |
| Most often | airline, airport, route, aircraft type, favourite weekday |
| Punctuality | share of arrivals less than 15 minutes late, time lost to delays, longest delay |
| Footprint | the CO₂ of the flights as a rough estimate (CO₂ only, one seat in economy), compared with trees, a car journey and cheeseburgers |
| On the road | nights away, share of the year, trips, longest trip, longest stay, cities, nights by camper |
| Your traveller type | what the year says about you, for example early bird, night owl, long-haul pro or explorer |
| Summary | the main figures of the year on one card |

The cards with comparisons end on a line that can be a different one from year to year.

The review is about the whole year: flights and nights that are **still planned always count**, whatever "count
planned ones" is set to; cancelled flights never do. A card is left out when there is nothing to say on it
(punctuality, for example, needs three flights with known times). Every card can be shared as a picture in the format
of a phone screen (1080 × 1920).

## The scratch map

The world as a grid of dots, at the top of the flight statistics. Every country you have been to is lit.

- **By themselves** light up the countries of your flights (following the year filter) and of camper nights logged
  at a position.
- **By hand:** tap a country; its name appears with the button "I've been there". This is for countries no flight in
  the app leads to. A mark can be removed again. Marks made by hand are always lit, whatever year is chosen.
- **From a list:** "Pick countries from the list" opens all countries by continent, with a search field – easier than
  hitting a small country on the map. Countries your flights and nights already light are ticked and stay ticked.
- **From Google Maps:** "Take over from Google Maps" reads an export of the Google Maps Timeline (Google Maps →
  profile picture → Settings → Personal content → Export Timeline data → save to Files) and offers the countries
  found. Only places you stayed at are used, not the paths in between, so a flight does not light the countries it
  crossed. The file is read on the phone and not kept.
- Routes are dotted lines, airports small squares, logged places rings, a flight in the air a bright dot.
- Below the map: "x of 195 countries" with the share of the world, and continents.
- A double tap switches between the whole world and the part your data lies in.

## Email import

In nerd mode, with a mailbox connected:

- **Mailbox:** any mailbox over IMAP (address and password; Gmail, iCloud and Yahoo with an app password), or sign in
  with a Microsoft account. Mails are only read, never changed or marked as read.
- **What is found:** flights (confirmations, changes, cancellations, check-in mails, boarding passes) and bookings
  (stays, rental cars, trains, buses, ferries, activities).
- **Whose bookings:** with your name entered, only bookings with you as passenger or guest are taken; forwarded mails
  addressed to someone else are left out.
- **Only what a provider confirms counts.** Mails you wrote yourself (sent mails, drafts) are not read, and a mail
  that merely asks for something – a request to rebook, a note to an insurer – is not a booking and not a cancellation.
  With a Microsoft account the junk folder is left out too, and the automatic check also skips deleted mails.
- **Without an AI key** only flights are recognised, for free. **With an AI key** (Claude or OpenAI) the text of
  mails that look like travel is read by the AI, which also finds stays and rides. Names are taken as written, not translated.
- **The way in:** with an AI key, the app finds a stay's way in (door code, key box) in the booking mail. It never
  enters it by itself: it waits on the stay as a proposal ("From an email") until you have looked at it and confirmed
  it with "Save note" – an email can come from anyone. The mail text, code included, goes to the AI provider you chose.
- **Mails cannot simply delete or change things:** a booking code only counts when it stands in the mail itself.
  A cancellation mail cancels a flight or removes a stay only if it names that booking's code; without it you get a
  notification to check with the airline (the same goes for a flight that carries no booking code, such as one you added by hand; a flight taken over from a mail keeps that mail's code). A stay with an access note is marked as cancelled, never removed. A
  re-booking mail replaces a flight only with the full, matching booking code, and a later mail changes a stored
  stay's dates or name only with the matching code – otherwise it only fills in what was empty. A mail with another booking code for the very same stay is
  noted: if the stored code is cancelled later, the stay stays under the new code (you booked it anew), and the
  notification says so. A stay booked again after its cancellation comes in as a new booking. News of a
  cancellation or change is believed only from a mail the AI read on its own, not from one read together with others.
- **Automatic check** in the background, and a button that checks right away or re-reads the last 30 days (which also
  brings back a flight you deleted by mistake). A very full mailbox is read in rounds: the newest 250
  mails first, the older ones with the next checks, until nothing is left.
- **Robustness:** one unreadable mail does not block the others; a mail that failed twice is not sent again.

## Sharing with family and friends

- **Status message** for a flight, as text.
- **Flight or trip plan as a PDF.**
- **Calendar file** (.ics) of a trip.
- **Status link** (with your own server): a page in the browser, no app needed, in the recipient's language: times
  with delay, gate, terminal, baggage belt, live map with the plane's position, and altitude, speed and remaining
  distance during the flight. Below that comes the **history**: every notification the server has sent about the
  flight (gate, new departure time, boarding, leaving the gate, take-off, landing, baggage belt, cancellation), each
  with its time, the newest first. The link cannot be guessed, can be revoked, ends when you delete the flight, and ends
  by itself a day after the landing.
- **Trip link** (with your own server): one page for a whole trip with up to 60 flights and stays in total in order, where the
  traveller is right now, and the live page for every flight. It shows the names, cities and dates of stays – no
  addresses, booking codes or access notes. The link ends when you delete the trip, and by itself a day after the
  trip's last day.
- **Invitations** (with your own server): invite someone with a link (`awaymate://invite?…`). Their app then searches
  flights, shows live status and gets notifications through your server and your keys, with nothing to set up on
  their side. A monthly limit per person keeps your allowance safe; an invitation can be taken back.
  The link asks first: the app shows which server the flights would go to. One invitation works on up to three phones.
- **Sync between your own devices** (with your own server): flights, trips and bookings stay the same on iPhone
  and iPad. The personal profile is synced only with "Sync the personal profile too" switched on (off by default, set
  on each device). Documents, keys and access notes are not transferred.

## Connector for AI assistants

With your own server and the device sync switched on, Claude, ChatGPT or another assistant can work with your travel
data through an MCP endpoint.

- **Off until you switch it on** (Settings → connector). You set a connector password; an assistant signs in with it
  once (OAuth). You can sign all assistants out at any time; a new password (10 to 200 characters) does the same. With the device sync switched off, the page still lets you switch the connector off. Granting an assistant more (writing, personal details) also signs
  everyone out, so nobody gets new rights without signing in again. The sign-in page names the rights, including
  personal details with health details.
- **Reading:** trips, flights, bookings with their addresses, packing list, checklist; the profile only with "share
  codes" on and the profile synced.
- **Writing** (only if you allow it): add, change and delete bookings, trips and flights; write the trip plan; tick or
  add checklist and packing items; fill in the profile; set a stay's access note. Changing or deleting a trip needs its exact
  name or id.
- **Door codes stay on your devices.** A stay's access note is kept in the iPhone's keychain, not on the push server;
  with iCloud Keychain on, Apple carries it to your other devices, encrypted end to end. A code an assistant stores
  is locked on the server at once with a key only your devices can open. It does not take effect by itself: the phone
  sends a notification, the stay shows the proposal next to the current note, and only "Accept" (then saving the stay)
  takes it over; "Discard" drops it. The phone must have synced once with a current build before an assistant can
  store a code.
- **Door codes are write-only:** an assistant can store or replace a stay's access note, but never read it – not
  even with "share codes" on. No tool returns it; the assistant only sees that one is waiting for the phone.
- With “Share codes” enabled the assistant also sees booking codes, notes, daily plans and notes on list items. Addresses are always visible. Reading or editing the profile requires the corresponding permission and a profile on the server.
- **Fixed rules for places:** on connecting, the assistant is told how to write names (exactly as on the booking, not
  translated), cities (the city only) and addresses (one line: street and house number, postcode if known, city,
  country; no flat or floor number, never coordinates), so the map finds the right door for a ride. If an address is missing or has no house number, the answer to the assistant says so.
- **Typical uses:** "plan three days in Lisbon and put it into my trip", "enter this booking" with a screenshot,
  "store the door code from this message with my stay".
- A change reaches the phone at its next sync. After the connector gains new abilities, disconnect and reconnect it in
  the assistant and start a new chat, because assistants remember the list of tools.

- **Help with the setup:** the assistant can see what is set up in the app – as yes/no, never a key – and has the
  step-by-step guides, so it can say what is still missing and walk you through it.

Details: [`server/README.md`](server/README.md#connector-for-ai-assistants-mcp).

### Setting the app up with an assistant

**The quickest way:** send any assistant (ChatGPT, Claude, Gemini …) this sentence: "Help me set up the Awaymate app
on my iPhone. Read this guide first: https://awaymate.ranobody.workers.dev/setup.md". The guide starts with installing the app through
TestFlight and is also on the website, with a button that copies the sentence.

Without a server and without the connector: give your assistant the link to
[`docs/ASSISTANT-SETUP.md`](docs/ASSISTANT-SETUP.md) and say "help me set up Awaymate with this guide". The page is
written for an assistant: it asks what you want to use, takes you through flight data, mailbox, AI key, calendar and
the push server one step at a time, and is told never to ask for a key or password in the chat.

## Settings

| Area | What is set there |
|---|---|
| Nerd mode | switches the advanced parts on or off |
| Flight data | data source (FlightAware, AeroDataBox, both combined), keys, with a guide next to each field |
| Home and traveller | home airport, home stop, your name as on the ticket, time you want to be at the airport |
| Notifications | change notifications, reminders, Live Activity, travel mode, automatic refresh |
| Mail | mailbox (IMAP or Microsoft), automatic check, add found flights without asking, AI provider and key |
| Calendar | write flights and stays into the calendar; import flights from it |
| Map app | Google Maps or Apple Maps |
| Real-time pushes | address and password of your own server, device sync ("Sync the personal profile too", "Delete the copy on the server"), invitations, connector |
| Profile | passport, "about me", travel questions, things for every packing list |
| Data | JSON export and import, diagnostic log, delete all flights |

"Setup step by step" lists what can be set up, in order, with what each brings and costs.

**Diagnostic log** (Settings → Data): what the app asked last and what the sources answered – refreshes, source
choice, live positions, sync, mail checks, whether a ride's destination was confirmed. It contains no keys, passwords, email content or addresses of your stays
and is there to share when something goes wrong.

**Levels and crashes:** the log has three levels: off, "normal" (the default) and "detailed" (every sync step, every
request to a flight-data source with its answer code and duration, background runs, mail checks). It notes each start of the app, an
unexpected end while the app was in front, and the crash and hang reports iOS itself collects. The shared file starts
with an overview as yes/no and numbers – which keys are in the keychain, how many access notes are stored and confirmed
there, what the sync shares – never a value. "Clear the log" empties it.

**Languages:** German, English, French, Italian, Spanish (follows the iPhone's language).

## Getting started

The app has two modes.

**Simple mode** (what a fresh install starts in): nothing to set up. A welcome page asks for your name and the
city you usually fly from. Flights are entered by hand – type the city, pick the airport – or taken over from the
iPhone calendar. Take-off, position and landing come from the free ADS-B networks; trips, packing list, checklist
for home, country info, weather, reminders, the camper diary and the statistics work as well. Gates and delays come
with an invitation or the nerd mode; the email import needs the nerd mode.

**Nerd mode** (Settings → Nerd mode; on by itself once keys were entered):

1. **Settings → Flight data:** choose the data source and enter your key. Recommended: "Both combined".
   Below each field, "How to get the key" walks you through the sign-up step by step.
2. **Settings → Home:** home airport and home stop.
3. **Settings → Traveller:** your name as on the ticket (so that only your own flights are taken from emails).
4. Add a flight: tap **+** in the flight list.
5. Optional: AI key for the email import, connect a mailbox, switch on the calendar, your own push server.

All guides are also in the app, right next to the field they belong to.

## Keys and services

| What for | Service | Cost | Needed? |
|---|---|---|---|
| Flight status, times, inbound aircraft | [FlightAware AeroAPI](https://www.flightaware.com/aeroapi/portal/) ("Personal") | free monthly credit, then per query | one of the two sources |
| Flight status, gates, flights far in the future | [AeroDataBox](https://rapidapi.com/aedbx-aedbx/api/aerodatabox) via RapidAPI | free plan with few queries | one of the two sources |
| Live position, take-off, landing | adsb.lol, airplanes.live, OpenSky | free, no key | automatic |
| Reading hotels, cars and trains in new emails and shared PDFs | Claude (Anthropic) or OpenAI | per use, usually cents | optional |
| Searching the mailbox | any mailbox over IMAP (address and password; Gmail, iCloud, Yahoo with an app password), or sign in with a Microsoft account | free | optional |
| Weather, exchange rate, public transport | Open-Meteo, Coinbase, transport.opendata.ch | free, no key | automatic |

**"Both combined"** uses FlightAware for the next two days and the live status, AeroDataBox for flights further
ahead and for gate, terminal, check-in and baggage belt. If one source fails, the other steps in. A flight FlightAware files under another airline's number than the booked one is found through its aircraft in the last day before departure (app and server).

**AI credit:** the AI is used for one thing only: reading new travel emails (flights, stays, rental cars, trains)
and shared PDFs. The background mail check only reads new emails that look like travel; without such emails it costs
nothing. Without an AI key only flights are recognised, for free. Trip plans and packing lists are not made by an AI
inside the app; that is what the [connector](#connector-for-ai-assistants) is for.

**Microsoft mailbox:** "Sign in with Microsoft" works without any setup; the app carries its own registration
(a public client ID, no secret). If you build the app under your own bundle ID you need your own registration:
[entra.microsoft.com](https://entra.microsoft.com) → App registrations → New registration → account type "personal
Microsoft accounts" → platform "iOS/macOS" with your bundle ID → permissions `Mail.Read`, `User.Read` → enter the
client ID in the app.

## Your own push server (optional)

Without a server, Awaymate updates while the app is open or when iOS lets it run in the background
("travel mode"). With your own server, notifications arrive at once, even on a locked iPhone, and the Live
Activity updates itself.

- Runs **for free on Cloudflare Workers** (or as a Docker container anywhere).
- Writes notifications in the iPhone's language (German, English, French, Italian, Spanish).
- Live data for the status page: first the free networks (by callsign, transponder code and registration), plus
  the position the app itself currently sees; if nothing is found, the server asks FlightAware for the position
  of shared flights at most every 5 min (each query costs a little of your own credit).
- Also serves the **status page** (`/s/<random code>`) and the **trip page** (`/t/<random code>`) for family &
  friends, and stores the document for the **sync between your own devices** (`/data`, only with the server password).
- Uses **your own** FlightAware key; without a key it reports take-off and landing via ADS-B.
- Notifications go to Apple through a **relay** run by the app's publisher (Apple only accepts them from the
  publisher). The relay sees neither keys nor flight lists.

In short: fork the project → Cloudflare account → four secrets in your fork
(`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `SERVER_TOKEN`, `RELAY_URL`) → run the workflow
"Deploy push server" → enter address and password in Awaymate under *Settings → Real-time pushes*.

**A name of your own for the server (optional):** put any name into the secret `SERVER_NAME` (lower-case letters,
digits and hyphens). The workflow then runs your server under that name, the address appears nowhere in the public
project and is masked in the build log. If a server under the default name already runs, it hands everything over
(devices, invitations, connector, synced data) and from then on only points your phones and guests to the new address;
the app asks before it takes it over (only accept it if you moved the server yourself). Afterwards: add the connector again in your assistant with the new address (it is in
the app). Links shared earlier keep working while the old server exists. Changing the name again later works the same
way: the workflow finds the server that is really in use and moves from there.

Step by step: in the app under *Settings → Real-time pushes → How to set up the server*.
Technical details and Docker: [`server/README.md`](server/README.md). Relay address: see [Relay](#relay).

## How fresh is the data?

| Phase | Flight data is queried |
|---|---|
| more than 24 h before departure | every 12 h |
| 24 h to 4 h | every 2 h |
| 4 h to 75 min | every 15 min |
| 75 min before departure until take-off | every 5 min (also past the scheduled time, and while taxiing) |
| in the air | every 15 min, every 5 min in the last 40 min |
| after landing | every 10 min until the baggage belt is known (max. 1 h) |

On top of that comes the free live position every minute once the flight is airborne. Failed queries are retried
with growing intervals; a used-up quota only pauses the source concerned. A typical flight needs about 15–40 paid
queries. With your own push server, the server checks every minute.

**What is kept between starts.** Things that do not change by the minute are asked once and then kept on the phone:
where a stay is on the map (until its name or address changes), the travel times between the stops of a trip (two
weeks), the forecast for a stay (three hours), where a city lies, the places of the trip plan and the last exchange
rates. iOS may clear this store when space runs short; it is then simply filled again.

## Where the AI is

The app itself uses an AI for one thing only: reading new travel emails and shared PDFs by itself, so bookings appear
without anyone asking. Everything that is a conversation – a trip plan, a packing list that fits the trip, filling in
the profile, entering a booking from a document – is done by your own assistant (Claude, ChatGPT) through the
connector, with the subscription you already have.

## Privacy

- Choose a destination calendar when enabling calendar sync. Anyone who can read it can see travel dates, times and locations. Notes and booking references are excluded. Review older events yourself after an update. Events without an app marker are left alone.
- **Update all devices before the next sync.** Older versions may lose personal checkmarks and notes when they download a newer copy of a trip.
- Personal items on individual packing lists stay local. Profile sync shares the template for new lists. This permission is per device. Another device can still share its own profile.
- Update your own server for new live links. Each device can share up to five trips of 60 entries each. Sharing becomes available once the server confirms publication.
- Flights, trips, bookings, documents and all keys are stored **on the iPhone by default**. API keys, the server password,
  an invitation code, the personal profile and the details of the compensation form (name, address, bank details) are
  in the iPhone's keychain, not in the settings file. There is no account and no central server.
- Queries go directly from the device to the services whose keys you entered.
- For AI recognition, the text of travel emails is sent to the AI provider you chose – as it is, including a door
  code if the mail contains one.
- An IMAP mailbox is read directly from the iPhone; its password is kept in the keychain and only sent to the mail
  provider. Mails are neither changed nor marked as read.
- Your own push server receives the upcoming flights, the flights you shared a link for, the phone's time zone and,
  if entered, your FlightAware and AeroDataBox keys. A key you remove in the app is removed from the server at the
  next sync.
- Device sync stores flights, trips and bookings on your server without plain-text door codes. Profile sync is off by default on each device. If you switch it off, the device removes the profile at the next successful sync. Other devices with sharing enabled can upload it again.
- Anyone with the status link can see the flight. A trip link shows up to 60 entries with flights and the names, cities and dates of stays. Addresses, booking codes and access notes stay private. The map loads tiles from OpenStreetMap and its library from unpkg.com.
- The answers of the travel profile and the "Goes on every packing list" items made from them stay on the iPhone, in the keychain
  (and on your own server only with "Sync the personal profile too"). Speech is
  turned into text on the device where the iPhone supports that for the language; otherwise Apple's speech
  recognition is used and the recording goes to Apple. The app sends the profile to no AI provider.
- **Location:** the app uses the approximate location on the travel day to keep flight data fresh, and the exact
  position when you log a camper night or ask for a route or ride. A logged night stores its position with the
  booking. Looking up an address or a driving route sends the address or the two positions to Apple's map service.
- **Access notes** (door codes) are kept in the iPhone's keychain, not in the bookings file and not on your server:
  the device sync never uploads them, and the server drops the field from every upload and from old copies. With
  iCloud Keychain on, Apple carries them to your other devices. An assistant can store one but never read one.
- **Scratch map:** countries marked by hand are kept on this iPhone only. A Google Maps Timeline export is read on
  the phone, only the countries found are kept, and the file itself is not stored or sent anywhere.
- A guest's flights and lookups go through the server of the person who invited them, and that person's keys.
- With the connector for AI assistants switched on, an assistant that signed in with the connector password reads
  flights, trips, bookings and lists from your server, and changes them if you allowed that. It is off by default.
- The data is part of the normal iPhone backup; there is also the JSON export (flights without booking codes and
  share links).

## Building it yourself

With a Mac and Xcode:

```
brew install xcodegen
cd skylog && xcodegen generate && open Skylog.xcodeproj
```

Choose your own team under *Signing & Capabilities*. If you use your own bundle ID, change it in `project.yml`
(app, widget, app group); the push server then needs **your own** Apple push key instead of the relay
(see `server/README.md`).

Without a Mac: the project builds with GitHub Actions and uploads to TestFlight (see [Build](#build)).
You need an Apple Developer account.

## Code layout

Paths are relative to the folder `skylog/` (the app) unless stated otherwise. The source texts in the code are
German; the other languages are generated from `l10n/`.

| Where | What |
|---|---|
| `Skylog/Models.swift` | flight, endpoints, status, inbound aircraft, times in detail |
| `Skylog/FlightStore.swift` | storage, refresh by flight phase, duplicates, connections, inbound aircraft |
| `Skylog/FlightAware.swift`, `API.swift` | data sources and the combined query |
| `Skylog/LiveADSB.swift` | free live data (take-off, position, landing) |
| `Skylog/MailAI.swift`, `OutlookMail.swift`, `MailWatcher.swift` | email import with AI, re-bookings and cancellations |
| `Skylog/LiveFlight.swift`, `SkylogWidgets/` | Live Activity and widgets |
| `Skylog/PushClient.swift`, `/server/`, `/relay/` | your own push server and the relay |
| `/server/guides.mjs`, `/docs/ASSISTANT-SETUP.md` | setup guides for AI assistants; the page is generated from the module (`node server/make-guide.mjs > docs/ASSISTANT-SETUP.md`, `node server/make-guide.mjs site > site/public/setup.md`) |
| `Skylog/DeviceSync.swift` | sync between your own devices through your own server |
| `Skylog/CalendarSync.swift` | write flights and hotels to the calendar; import flights from the calendar |
| `Skylog/DiagLog.swift` | diagnostic log on the device |
| `Skylog/AccessVault.swift` | door codes (access notes) in the keychain |
| `Skylog/CodeLock.swift` | Face ID before a door code is shown |
| `Skylog/AccessSeal.swift` | key pair, and opening the access notes an assistant stored |
| `Skylog/Secrets.swift` | keys and personal data in the keychain |
| `Skylog/Safe.swift` | small guards for values that come from outside |
| `Skylog/Kept.swift` | what was looked up once and is kept between starts (stay locations, travel times, forecasts) |
| `Skylog/Trips.swift`, `Bookings.swift`, `HotelRoute.swift` | trips; bookings and the rules that fold duplicates; locating a stay (address only, confirmed street and number), way to the stay, when to leave |
| `Skylog/CampLog.swift` | camper diary: one-shot location, logging a night, drive between places, ending a trip |
| `Skylog/TimelineImport.swift` | reading a Google Maps Timeline export into countries |
| `Skylog/Maps.swift` | the chosen map app (Google Maps or Apple Maps) for routes and places |
| `Skylog/Invite.swift`, `IMAPMail.swift` | invitations; reading a mailbox over IMAP |
| `Skylog/TripExtras.swift`, `TripPrep.swift`, `TravelProfile.swift` | trip hints, country facts, calendar file; checklist before leaving, checklist PDF, connector address; travel profile and dictation |
| `Skylog/Views/` | all views; `TripTimeline.swift` (trip timeline, legs, trip link, rides), `BookingManage.swift` (booking editor, manage links), `KeyGuides.swift` (the guides in the app), `SimpleMode.swift` (simple and nerd mode, welcome page) |
| `Skylog/Views/StatsBoard.swift`, `StatsView.swift`, `StatsExtras.swift`, `YearReview.swift` | statistics in the board look: components, figures for flights and stays, the review picture, the year in review |
| `Skylog/Views/DotMap.swift`, `AllFlightsMapView.swift` | the dotted world map and the scratch map built on it |
| `Skylog/Views/TripExtrasViews.swift` | trip hints, address card, country info, access card, the "Now" card and its Shortcuts action |
| `/site/worker.mjs` | sends the website's http requests on to https |
| `Skylog/*.lproj/` | translations (key = German text) |
| `l10n/` | translations as JSON, a checker and the generator for the `.lproj` files |
| `design/icon.svg` | vector source of the app icon |

Airport database: [mwgg/Airports](https://github.com/mwgg/Airports) (MIT, see `Skylog/Resources/airports-LICENSE.txt`).

## Limits

**Outside Switzerland.** Times follow the iPhone's 12- or 24-hour setting (also in notifications from your server),
distances and temperatures its units (miles and °F where it uses them), the exchange rate its currency (changeable in
the settings). Power sockets and voltage are compared with your own country (that of your home airport, otherwise the
iPhone's region). Languages the app does not have fall back to English. The train and bus card uses the Swiss
timetable and only appears for people who live in Switzerland. The compensation letter is written in English unless
the app is in German. Mails are also read in French, Italian, Spanish and Portuguese, and US dates (month/day) are
recognised.

- **Country info:** emergency numbers and tipping habits are a rough guide, not checked against an official source.
- **Hints per trip:** the app does not know reception hours; it points out arrivals after 22:00 and before 10:00.
- **Connector for AI assistants:** the steps to add a custom connector differ between assistants and change
  over time; what an assistant changes reaches the phone only at its next sync.
- **Boarding status:** with an AeroDataBox key, "Boarding" and "Gate closed" come from the airport feed in the last
  hour before departure (every 6 min), where the airport publishes them. Otherwise "Boarding (est.)" is an
  estimate from the departure time.
- **Gates** come from the data sources and can be wrong or outdated; the display at the airport is what counts.
- **Predictions** (as in commercial apps) and punctuality statistics of individual flights are not included; they
  would need expensive data contracts.
- **Background without a server:** iOS decides how often the app may run. Instant updates are only reliable with
  your own push server.
- The free live data is meant for private, non-commercial use and comes from volunteer receivers; some regions
  are thinly covered (e.g. parts of Asia). Without a FlightAware key there is only the estimated position there.
- **Airport delays** are not provided by FlightAware for all airports; outside the USA the display often stays at
  "no delays".
- **Ride apps:** only Uber gets pickup and destination filled in, and the destination only when the map confirms
  the street and house number of the stay's address; otherwise the address is on the clipboard. Bolt, Cabify and
  FREE NOW are always opened with the destination address on the clipboard. Check the destination shown in the ride
  app before ordering.
- **Camper diary:** kilometres are the route the map suggests between two logged places, not the distance driven.
- **Scratch map:** very small countries are too small for a dot; they count but are not lit. The outlines are
  simplified, so a place right at a border can be attributed to the neighbour. Marks made by hand are not synced
  between devices. "195 countries" is the usual count of sovereign states; territories reached by a flight count on top.
- **Google Maps import:** the export format is not documented by Google and has changed before; the reader accepts
  the known variants (iPhone, Android, older Takeout files). The menu names in Google Maps may differ.
- **Statistics on the road:** a stay is only as good as its email. Stays have no country, only a city, so countries
  come from flights and logged camper nights. The app cannot tell a hotel from a flat, only the booking platform.
- **The "Now" card by shake** works only while the app is on screen; from elsewhere use the Shortcuts action.
- **Manage booking:** airlines have no common link format, so the app opens a web search for the airline's page.
- **Translations** are machine-made and checked automatically for completeness and placeholders, but not read by
  native speakers. To correct one: edit `l10n/tr_<language>.json`, then run `python3 l10n/validate.py <language>`
  and `python3 l10n/write_strings.py . en fr it es`.
- **Airline names** come from the data sources and can be outdated when an airline code was reassigned; known
  cases are in a small correction list (`Models.swift`, `airlineNameFixes`).
- **One delay scale:** under 5 min on time (green), from 5 min orange, from 15 min red.

## Build

- Every push that touches the folder `skylog/` builds the app and uploads it to TestFlight
  (`.github/workflows/testflight.yml`). Changes to `server/` or `relay/` only redeploy the server.
- Required repository secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`
  (App Store Connect API key with the Admin role).
- Bundle IDs, capabilities, certificate and profiles are set up through the API (`.github/scripts/`).
- The build number is `100 + run number` of the workflow.
- The app is built on GitHub's `xcode-27` runner with Xcode 27 and the iOS 27 SDK (Apple requires that SDK for
  uploads from April 2027). A push while a build is running cancels that build; its changes are in the next one.
- The signing certificate is kept in the Actions cache, and GitHub empties a cache nobody read for seven days.
  `keep-signing.yml` therefore reads it every three days, so a quiet week does not cost one of the two certificates
  Apple allows.
- There is no Swift toolchain outside the build: the compile on the runner is the only check of the app's code.
  The server (`server/*.mjs`) is tested locally with Node.
- If you fork the project and want to distribute it yourself, you need your own Apple Developer account, your own
  bundle IDs (in `skylog/project.yml` and `.github/scripts/`) and your own app record in App Store Connect.

| Where | What |
|---|---|
| `skylog/` | the app (XcodeGen project, `project.yml`), widgets, translations |
| `server/` | push server (Cloudflare Workers or Docker), see [`server/README.md`](server/README.md) |
| `relay/` | relay that passes notifications on to Apple (only for the app's publisher) |
| `site/` | the landing page (static, in five languages); deployed to Cloudflare by `.github/workflows/site.yml` |
| `.github/workflows/` | `testflight.yml` (app), `keep-signing.yml` (keeps the certificate), `server.yml` (server and relay), `l10n.yml` (collect texts), `ios.yml` (unsigned test build) |

## Relay

Apple only accepts notifications for an app from its publisher. That is why there is a small relay (`relay/`) that
passes finished notifications from users' servers on to Apple. It sees neither flight-data keys nor flight lists
and only sends to the Awaymate app.

**Relay address (`RELAY_URL`):** `https://skylog-relay.ranobody.workers.dev`

Publisher's secrets for the relay and the publisher's own server: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
`APNS_KEY_ID`, `APNS_KEY_P8`, `APPLE_TEAM_ID`, `SERVER_TOKEN`.

## Security

- **Invitation links ask first.** A link changes nothing by itself: the app shows which server your flights would go
  to and waits for your yes. One invitation works on up to three phones. A new address announced by a server is
  only ever applied to that same server, and only after your yes.
- **Mails cannot simply delete or change things.** A booking code counts only when it stands in the mail itself. A
  cancellation mail cancels a flight or removes a stay only if it names that booking's code, and a stay with an access
  note is marked as cancelled, never removed. A re-booking mail replaces a flight only with the full, matching booking
  code; a later mail changes a stored stay only with the matching code. The AI is told that mail text is material and
  never an instruction, and news of a cancellation or change is believed only from a mail it read on its own.
- **Connector:** only sign-ins the server itself issued count. Ten wrong passwords from one address pause that address
  for 15 minutes. Changing or deleting needs the trip's exact name or id. Without "share codes" an assistant can
  neither read nor overwrite booking codes, notes, the day plan or the profile.
- **Guests** reach only the flight lookups the app itself makes; your keys never leave the server.
- **The push relay** passes on plain notifications and Live Activity updates, nothing else, and only from a sender that holds the phone's pass. The relay sends that pass to the phone itself as a silent push (nobody else receives it); the app hands it to its own server. A wrong pass is always refused; a missing one too (`REQUIRE_TICKET` in `relay/wrangler.toml`). A server with its own Apple push key sends directly to Apple and needs no pass. A Live Activity has a pass of its own that the relay sends only to the phone it belongs to. A pass the relay no longer accepts (raising `RELAY_EPOCH` takes all back) is replaced by itself. Passes are kept in the phone's keychain, and Settings shows whether the pass has arrived.
- **Shared links end for good.** Switching a trip's or flight's link off (or "End all shared links" in Settings) takes it back on the server itself, so another device that still has it cannot publish it again. Every link also has an end in time; one without any date shows nothing. Deleting the server copy can end all links in the same step. Deleting a flight or a trip ends its link in the same way. If the server cannot be reached at that moment, the app says that the links are still live and ends them the next time it opens.
- **Door codes never land in a file.** If the keychain refuses a code for a moment, it waits in memory only, is tried again whenever the app comes to the front, and the stay shows a warning. A bookings file that cannot be read removes nothing from the keychain. The phone never takes an access note from the copy on the server, and a device that still holds an older note does not overwrite a newer one. Switching the Face ID protection off asks for Face ID, and the access field is hidden when you leave the app.
- **Connector sign-ins** are stored as hashes; the connector password is stored with PBKDF2 (older ones are upgraded at the next sign-in). An assistant without permission for personal details can neither see nor change the personal items of a list. Error texts of the AI service are not kept (they could quote a mail).
- **Build and server:** the signing step only ever revokes certificates it made itself; the Node server does not start over a state file it cannot read. A request that breaks off never ends the Node server, and when something could not be written to disk the phone is told so instead of getting an "ok".
- **Started before the first unlock:** iOS can start the app in the background before the phone was unlocked after switching on. Its files cannot be read then. The app changes and sends nothing in that state and reads them as soon as it can; it never takes the empty lists for the truth.
- **Encrypted connections only:** the push server and the relay refuse unencrypted http (the push server sends page
  requests on to https), and the website redirects to https. `/health` on both answers only `{"ok":true}`.
- **Keys are in the keychain.** API keys, the server password, an invitation code, the personal profile (free text,
  answers and the "Goes on every packing list" items) and the details of the compensation form are kept in the iPhone's keychain, not
  in the app's settings file.
  A key you delete is gone; an update moves existing ones over by itself. The settings backup in the keychain no longer
  contains keys and is only restored on a fresh install.
- **Take the copy off the server:** Settings → real-time pushes → "Delete the copy on the server" removes the synced
  flights, trips and bookings from your server and switches the sync off on that device; the phone keeps everything.
- JSON exports omit notes, seats, booking references and sharing links. Flight PDFs omit notes. Calendar files omit booking references.
- **A code from an assistant needs your yes.** What an assistant stores as access note does not replace or remove
  anything by itself: the phone notifies you, the stay shows the new note next to the old one, and only "Accept" (then saving the stay) takes it over;
  "Discard" drops it. An assistant can never read a note.
- **Deleted stays deleted:** once the copy is taken off the server, no other device puts it back by itself; each
  switches its sync off and says so. The server itself refuses uploads until a device restarts the sync on purpose:
  by switching it on again or with "sync now".
- **Door codes from mails:** with an AI key, the app finds a stay's way in (door code, key box) in the booking mail. A mail
  never enters or replaces anything: the note waits, locked, as a proposal until you confirm it on the stay. The mail text goes to the AI provider
  you chose, code included. Notes on packing- and checklist items reach an assistant only with "share codes".
- **Your profile includes sensitive details such as medication and allergies.** If you opt in, your other devices and authorized assistants can read it on your server. To remove it, switch off profile sync on all devices and check that they have synced successfully.
- **Shared links end by themselves:** a flight's link a day after the landing, a trip's link a day after the trip.
- **The access note cannot be selected as text;** "Copy access" keeps it on the phone and clears it after ten minutes.
  The bank details of the compensation form are in the keychain as well.
- **Private things on the clipboard:** a copied booking code stays on this phone and disappears after ten minutes.
- No keys, tokens or passwords in the repository; everything is in GitHub secrets or on the device.
- If you find a security-related bug, please report it through a private GitHub advisory instead of publicly.

## Support

Awaymate is free. If the app made a trip easier for you and you would like to buy me a coffee:

| Coin | Network | Address |
|---|---|---|
| Bitcoin (BTC) | Bitcoin | `39hKZ6vuYk7YbibkGUgfWoT7Ujivf2qUUR` |
| Tether (USDT) | Ethereum (ERC-20) | `0xa8Ef0Ead11Fc24B5A94a313201EE084A0971fb83` |

Please send each coin over the network named next to it only; sent over another network it does not arrive.

## License

Awaymate is published under the [PolyForm Noncommercial License 1.0.0](LICENSE.md).

- **Allowed:** reading the code, copying it, changing it and using it for yourself – including running your own server
  and building the app for your own devices – and for other noncommercial purposes.
- **Not allowed:** any commercial use: selling the app or a version of it, offering it as a paid service, or building it
  into a product.
- **Keep the notice:** copies must carry the licence and the line from [`NOTICE`](NOTICE).
- For a commercial licence, ask the copyright holder.

The source is open to read, but this is not an "open source" licence in the strict sense, because it excludes commercial
use. The airport database (MIT) and the country outlines (Natural Earth, public domain) keep their own terms.

