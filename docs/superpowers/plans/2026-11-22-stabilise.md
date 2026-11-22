# Stabilise Awaymate Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A build that can be left alone for testing: no data loss, no repeated AI cost, and the features added in builds 182–187 behave as described.

**Architecture:** No new features and nothing removed. Each task fixes one finding of the five code reviews of 2026-11-22 in the file that owns the behaviour.

**Tech Stack:** SwiftUI / iOS 17 (Swift 5 mode, XcodeGen), Cloudflare Worker + Node server (`server/*.mjs`).

**Spec:** the owner approved "step 1: fix data and cost bugs, step 2: repair the new features" in the session of 2026-11-22; the findings are listed per task below.

## Global Constraints

- No Swift toolchain here: Swift changes are verified by the TestFlight build in CI and by reading; server changes by `node` scripts against `createEngine`.
- German source strings; every new string goes through `skylog/l10n` (`validate.py`, `write_strings.py . en fr it es`).
- Stored JSON must stay readable by this and the previous build: new fields are optional.
- Push with `git push https://github.com/Nobody430/awaymate HEAD:main`.

## Review Focus

- Two devices syncing while one of them adds or deletes a flight: nothing disappears, nothing deleted returns.
- A mail the AI cannot read: paid for at most twice, and the other mails of the batch are kept.
- Two different bookings sharing one booking code on different days: both stay.
- Phone offline in the air: the flight is not marked as landed.
- Connector switched off on one device: the address stops working and stays off.

---

### Task 1: Mail check does not pay twice
**Files:** `skylog/Skylog/MailWatcher.swift`, `skylog/Skylog/Views/ImportView.swift`
- [ ] Mails read successfully are marked processed and `lastCheck` moves even when others failed; a failed mail is retried once (fail count per mail id in UserDefaults `mailFailures`), then given up.
- [ ] The manual scan writes the ids it read into the same processed set.
- [ ] "Bisherige Flüge vorher löschen" deletes only when the import is confirmed.

### Task 2: Device sync cannot lose or resurrect
**Files:** `skylog/Skylog/DeviceSync.swift`
- [ ] After the upload, merge the uploaded document with the stores as they are *now* before writing back; tombstones are united, never assigned.
- [ ] A tombstone always wins for its id.
- [ ] `Document.version` (optional Int, this build writes 2): when the remote version is higher, download only.
- [ ] When two copies of one flight are folded, notes, seat and booking reference of the dropped copy are kept if the kept one has none.

### Task 3: Bookings are only merged when they are the same stay
**Files:** `skylog/Skylog/Bookings.swift`
- [ ] Same code counts only with a start at most one day apart; the name rule also needs the same city when both have one.

### Task 4: Flight status
**Files:** `skylog/Skylog/LiveADSB.swift`, `skylog/Skylog/FlightStore.swift`, `skylog/Skylog/Views/ManualFlightView.swift`, `skylog/Skylog/LiveFlight.swift`, `skylog/SkylogWidgets/SkylogWidgets.swift`
- [ ] A failed ADS-B request is not "aircraft not seen": no landing is derived from it.
- [ ] Status never steps backwards (order Expected < CheckIn < Boarding < GateClosed < Taxiing < Departed/EnRoute < Arrived), except Departed → Taxiing.
- [ ] A refresh keeps the stored arrival airport.
- [ ] Manual flight: arrival not after departure → next day is added by itself.
- [ ] Live Activity: remembered as started only after it started.
- [ ] Widget compares against `entry.date`, not `.now`.

### Task 5: Trips created from flights
**Files:** `skylog/Skylog/Trips.swift`, `skylog/Skylog/Views/TravelViews.swift`
- [ ] A group of flights that continues an open trip (trip does not end where it started or at home; group starts within 21 days after its end) extends that trip instead of creating a second one.
- [ ] The id of an automatic trip is derived from its key (SHA-256 → UUID), so two devices create the same trip.
- [ ] Creating the checklist for home when a trip is opened does not change `modified`.

### Task 6: Reminders, dictation, small trip fixes
**Files:** `skylog/Skylog/TripPrep.swift`, `skylog/Skylog/TravelProfile.swift`, `skylog/Skylog/Views/TravelQuizView.swift`, `skylog/Skylog/TripExtras.swift`, `skylog/Skylog/Views/PackingListView.swift`, `skylog/Skylog/Views/PrepListView.swift`, `skylog/Skylog/Views/TripTimeline.swift`, `skylog/Skylog/Views/FlightDetailView.swift`
- [ ] Trip reminders: every pending request whose id starts with `trip-` is removed before scheduling.
- [ ] Dictation: a callback of an earlier recording cannot stop the current one; nothing starts after the view left; `stop()` does nothing when never started; recognition stays on the device when the phone supports it, and the text says so truthfully; no tap on an input without a sample rate.
- [ ] Calendar file: day arithmetic with `Calendar`, `\r` escaped. Hints: two bookings with identical dates are not an overlap; overnight train, bus and ferry count as a place to sleep.
- [ ] Add rows: borderless buttons. Stay weather reloads when dates or city change. A cancelled future flight keeps its booking card visible.

### Task 7: Connector and server
**Files:** `server/core.mjs`, `server/mcp.mjs`, `server/worker.mjs`, `server/server.mjs`, `skylog/Skylog/TripPrep.swift`, `skylog/Skylog/PushClient.swift`, `skylog/Skylog/Views/PrepListView.swift`, `server/README.md`
- [ ] Authenticated `POST /mcp-config {secret, codes, changedAt}`; the server keeps the newest `changedAt`. `/sync` carries the same object. The app calls `/mcp-config` on every change and shows the address only after a 200.
- [ ] Without `codes`, notes and plan text are left out as well.
- [ ] `mcp.mjs` survives `params: null`, a malformed document and an empty `trip` argument.
- [ ] `/__tick` is not reachable from outside; unknown paths under `/.well-known/` answer 404; request bodies are read as UTF-8 in one piece on Node; airport codes are escaped before they reach the map marker.
- [ ] `node` script: off → 404; on → tools answer; older `changedAt` is ignored; notes absent without `codes`.

## Not in this round

Onboarding and hosted keys for non-technical users, fewer settings and share paths, look of statistics and map, calendar-sync details, surname matching for hotel mails, persistent "cancelled by mail".
