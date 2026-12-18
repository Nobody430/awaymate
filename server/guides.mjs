// Setup guides for AI assistants. One source for two uses: the connector hands them out topic by topic
// (get_setup_guide), and docs/ASSISTANT-SETUP.md is generated from them (node server/make-guide.mjs).

export const RULES = `You are helping someone set up Awaymate, a flight and travel app for iPhone. Rules:
- Talk to the person in their own language. The app exists in German, English, French, Italian and Spanish; names of buttons below are the German ones with the English in brackets.
- Ask first what they want to use. Most people need very little: the app works without any setup ("simple mode").
- One step at a time. Wait until the person says a step worked before giving the next one.
- NEVER ask for a key, token or password in the chat, and tell the person not to paste one. Keys are typed into the app or into GitHub secrets only. If someone pastes one anyway, tell them to delete it at the provider and make a new one.
- Menus of other companies (FlightAware, RapidAPI, Cloudflare, GitHub, Google) change. If a button is not where described, say so and help the person look for it instead of insisting.
- Costs: say what each step costs before the person signs up for anything.`;

export const GUIDES = {
  install: { title: "Getting the app onto the iPhone", text: `Awaymate is in public testing and is installed through Apple's TestFlight app. It is free. It needs an iPhone with iOS 17 or newer; there is no Android version.
1. On the iPhone, install "TestFlight" from the App Store (by Apple, free).
2. On the iPhone, open https://testflight.apple.com/join/daXXhRkg and tap "Accept", then "Install".
3. Open Awaymate. The welcome screens ask for notifications and, later, the calendar and the location – each can be allowed or refused, the app works either way.
4. That is all for simple mode: add a flight with + (flight number and date, or by hand), make a trip, and the packing list, checklist, weather and reminders work.
Updates arrive through TestFlight on their own. A test version expires after 90 days unless it is updated. No Awaymate account is needed. Trips can be managed locally. Explain what leaves the device before setting up any optional service.
After installing, ask whether the person wants more than simple mode, and if so continue with the topic overview.` },
  overview: { title: "What needs setting up at all", text: `Awaymate has two modes.

Simple mode (default after installing): nothing to set up. Flights are entered by hand or taken from the iPhone calendar. Take-off, position and landing come from free networks. Trips, packing list, checklist for home, country info, weather, reminders, the camper diary and the statistics all work.

Nerd mode adds, each optional and independent:
1. flight-data: look flights up by number; gates, delays, baggage belt. Needs a key (free tier available).
2. mailbox: find flights and bookings in emails. Free.
3. ai-key: also recognise stays, rental cars and trains in emails. Costs cents per use.
4. calendar: write flights and stays into the iPhone calendar. Free.
5. push-server: instant notifications on a locked phone, status links, sync between devices, invitations, the connector. Free on Cloudflare, about 20 minutes, best done at a computer.
6. device-sync, invitations, connector: need the push server.
7. shortcut: open the "Now" card from anywhere with a double tap on the back of the phone.

Someone invited by a friend or relative needs none of this: opening the invitation link switches flight search and live status on through the inviter's server.

Good order for most people: flight-data → mailbox → (ai-key) → stop. The push server is for people who enjoy tinkering.` },

  "flight-data": { title: "Flight data: FlightAware and AeroDataBox", text: `Two sources; the app works best with both ("Beide kombiniert" / "Both combined"): FlightAware for the next two days and live status, AeroDataBox for flights further ahead and for gate, terminal, check-in and baggage belt.

AeroDataBox (free plan with few queries per month):
1. Open https://rapidapi.com/aedbx-aedbx/api/aerodatabox and sign up (Google, GitHub or email).
2. Tap "Pricing" (or "Change plan") and subscribe to "Basic" (0 $).
3. Open https://rapidapi.com/developer/apps → "default-application" → "Authorization" → copy the "Application Key".
4. In Awaymate: Einstellungen (Settings) → Flugdaten (Flight data) → choose the source → paste the key.
5. Test: in the flight list tap +, enter a flight number (e.g. LX1612) and search.

FlightAware AeroAPI (free monthly credit, then per query):
1. Open https://www.flightaware.com/aeroapi/portal/ and sign in or create an account.
2. Choose the tier "Personal" and accept the terms. A credit card may be required.
3. Under "Billing" set a monthly limit of 5 $, so nothing can ever be charged beyond it.
4. Under "API Keys" tap "Create API Key", description "Awaymate", copy the key.
5. In Awaymate: Einstellungen → Flugdaten → paste the key.

The app has the same guides next to each field ("So kommst du an den Key").` },

  mailbox: { title: "Mailbox: find flights and bookings in emails", text: `Einstellungen → E-Mail-Import.

Microsoft account (Outlook, Hotmail, MSN, Live): tap "Mit Outlook anmelden" (Sign in with Outlook) and sign in. Nothing else to set up.

Any other mailbox, over IMAP: enter address and password. Gmail, iCloud and Yahoo do not accept the normal password here; they need an "app password" made in the account's security settings:
- Gmail: Google Account → Security → 2-Step Verification must be on → "App passwords".
- iCloud: account.apple.com → Sign-In and Security → "App-Specific Passwords".
- Yahoo: Account security → "Generate app password".
The app fills in the server for known providers; otherwise the IMAP server name is needed (e.g. imap.gmail.com, port 993).

Mails are only read, never changed or marked as read. With the person's name entered under Einstellungen (name as on the ticket), only their own bookings are taken.

Without an AI key only flights are found. To check right away: the mail button on the Flights or Trips tab.` },

  "ai-key": { title: "AI key: recognise stays, cars and trains in emails", text: `Optional. The app uses an AI for one thing only: reading new travel emails and shared PDFs. A ChatGPT or Claude subscription does NOT include this; API use is billed separately, usually cents.

Claude (Anthropic): https://console.anthropic.com/ → create an account → "Billing": add credit (e.g. 5 $) → "API Keys" → "Create Key", name "Awaymate" → copy it (shown once).
OpenAI: https://platform.openai.com/ → "Billing": add credit → "API keys" → "Create new secret key" → copy it.

In Awaymate: Einstellungen → KI-Erkennung (AI recognition) → choose the provider → paste the key.
The text of travel emails is then sent to that provider as it is – including a door code, if the mail contains one. From a booking mail the app also finds a stay's way in (door code, key box), but never enters it by itself: it waits on the stay as a proposal until the owner has looked at it and confirmed it there ("Hinweis eintragen"); a mail never replaces a note that is there.` },

  calendar: { title: "Calendar", text: `Einstellungen → "Flüge & Hotels in den Kalender eintragen" (Write flights & hotels into the calendar). iOS asks for full calendar access. Choose a destination calendar when enabling calendar sync. Anyone who can read it can see travel dates, times and locations. Notes and booking references are excluded. Review older events yourself after an update. Events without an app marker are left alone.

Import the other way: flight list → + → from the calendar. Entries with a flight number are offered.` },

  "push-server": { title: "Your own push server (Cloudflare, free)", text: `What it brings: notifications arrive at once even on a locked iPhone, the Live Activity updates itself, status links and trip links for family, sync between iPhone and iPad, invitations, the connector for AI assistants. Without it the app works normally. About 20 minutes, best at a computer.

Part 1 – copy the project: sign in to GitHub, open https://github.com/Nobody430/awaymate and tap "Fork".
Part 2 – Cloudflare: create a free account at https://dash.cloudflare.com/sign-up (no credit card). Open "Workers & Pages" once (this creates the workers.dev address) and copy the "Account ID" shown there. Then Profile → "API Tokens" → "Create Token" → template "Edit Cloudflare Workers" → "Continue to summary" → "Create Token"; copy the token (shown once).
Part 3 – secrets, in the person's OWN fork on GitHub (browser, not the GitHub app): Settings → Secrets and variables → Actions → "New repository secret". Four secrets:
  CLOUDFLARE_API_TOKEN = the token from part 2
  CLOUDFLARE_ACCOUNT_ID = the account ID from part 2
  SERVER_TOKEN = a long password the person makes up (at least 24 letters and digits); needed again in the app
  RELAY_URL = https://skylog-relay.ranobody.workers.dev
Part 4 – start: in the fork open "Actions" (enable workflows the first time) → "Deploy push server" → "Run workflow". After 1–2 minutes a green tick; the summary shows the server's address (…workers.dev).
Part 5 – connect: Awaymate → Einstellungen → "Echtzeit-Pushs (eigener Server)" (Real-time pushes): enter the address from part 4 and the password from secret 3, then "Verbindung testen" (Test connection). A test notification should arrive.

Red cross instead of a green tick: almost always a misspelt secret name. The secret values are typed into GitHub by the person; never ask for them in the chat.
Update your own server for new live links. Each device can share up to five trips of 60 entries each. Sharing becomes available once the server confirms publication.
The flight-data keys from the app are sent to this server (the person's own) so it can query gates and delays.` },

  "device-sync": { title: "Sync between your own devices", text: `Needs the push server. On each device: Einstellungen → Echtzeit-Pushs → same server address and password → switch on "Geräte abgleichen (iPhone, iPad)" (Sync devices). Flights, trips and bookings are then the same everywhere. This sync excludes documents, API keys and plaintext access notes. Encrypted proposals can travel between devices. Push registration sends the flight data keys separately.
The personal profile (with health details) is synced only if "Persönliches Profil mit abgleichen" (Sync the personal profile too) is switched on. It is off by default and is set on each device; turning it off requests removal on the next sync. Personal items on individual packing lists stay local. Profile sync shares the template for new lists. This permission is per device. Another device can still share its own profile.
"Kopie auf dem Server löschen" (Delete the copy on the server) removes the synced copy and switches the sync off on that device. Other devices do not upload it again by themselves: they switch their sync off and say so. It only comes back when the sync is switched on again or "Jetzt abgleichen" (Sync now) is tapped.
The sync is also what the connector for AI assistants works on.` },

  invitations: { title: "Invite family and friends", text: `Needs the push server. Einstellungen → Echtzeit-Pushs → Einladungen (Invitations): give the invitation a name and a monthly limit of paid lookups, then share the link. The invited person installs Awaymate and opens the link. The app asks first: it shows which server the flights would go to and waits for a yes. After that their app searches flights and shows live status through the owner's server and keys – nothing to set up on their side. One invitation works on up to three phones. An invitation can be changed or taken back at any time. Never hand out the server password itself.` },

  connector: { title: "Connector for AI assistants", text: `Needs the push server and the device sync. Einstellungen → connector for AI assistants: switch it on, set a connector password (different from the server password), choose whether the assistant may change things ("Schreiben erlauben") and whether it may see booking codes, notes, the day plan and the profile ("Persönliches mitgeben"). Addresses are always visible. The profile is only reachable if the device sync also has "Persönliches Profil mit abgleichen" (Sync the personal profile too) switched on.
A stay's access note (door code) can be stored by the assistant but is never shown to it; it is stored encrypted for the owner's devices, which needs the phone to have synced once with a current build. A stored code does not take effect by itself: the phone sends a notification, the stay shows the proposal next to the current note, and the person taps "Übernehmen" (Accept) and saves the stay, or "Verwerfen" (Discard). Tell the person to do that after you stored a code.
The page shows the address to add as a custom connector / MCP server in the assistant (it ends in /mcp). The assistant then opens a sign-in page that asks for the connector password.

After the app gained new connector abilities: disconnect and reconnect the connector in the assistant and start a new chat, because assistants remember the list of tools.
"Alle abmelden" (Sign all out) or a new password ends every assistant's access. Allowing more (writing, personal details) signs all assistants out too; each signs in again, and the sign-in page names the rights.` },

  shortcut: { title: 'Open the "Now" card from anywhere', text: `Shaking the phone shows the "Now" card only while Awaymate is open. For everywhere else: Shortcuts app → + → search "Awaymate" → action "Jetzt anzeigen" (Show now) → save. Then iPhone Settings → Accessibility → Touch → Back Tap → Double Tap → choose that shortcut. On iPhones with an Action Button: Settings → Action Button → Shortcut.` },
};

/** What is still open, from the yes/no flags the app reports. */
export function nextSteps(setup) {
  const steps = [];
  if (!setup || !setup.at) return ["The app has not reported its setup yet. Ask the person to open Awaymate once (build 225 or newer) and try again."];
  if (!setup.flightaware && !setup.aerodatabox) steps.push("No flight-data key: flights can only be entered by hand. Guide: flight-data.");
  else if (!setup.flightaware) steps.push("Only AeroDataBox: adding FlightAware gives more exact times, baggage belt and the inbound aircraft. Guide: flight-data.");
  else if (!setup.aerodatabox) steps.push("Only FlightAware: adding AeroDataBox gives gates and flights further ahead. Guide: flight-data.");
  if (setup.mailbox === "none") steps.push("No mailbox connected: bookings are not found in emails. Guide: mailbox.");
  else if (!setup.aiKey) steps.push("Mailbox connected but no AI key: only flights are recognised in emails, no stays or trains. Guide: ai-key (optional, costs cents).");
  if (!setup.name) steps.push("No name entered: with the name as on the ticket, only the person's own bookings are taken from emails (Settings).");
  if (!setup.homeAirport) steps.push("No home airport entered (Settings): used to tell where trips start and for the way to the airport.");
  if (!setup.calendar) steps.push("Calendar is off (optional). Guide: calendar.");
  if (!setup.guests) steps.push("No invitations yet (optional): family can use flight search through this server. Guide: invitations.");
  if (!steps.length) steps.push("Everything that can be set up is set up.");
  return steps;
}
