# Trip plan with places, rides and a movable "today"

## Why
The traveller wants to pick what to do today from the sights of a trip and order a ride there from where they are.
A plan with fixed days is worthless once illness or weather shifts the trip.

## Approaches considered
1. Fixed days: every plan item gets a place; open today's day. Least work, but rigid.
2. One pool without days: pick each morning. Flexible, but the assistant's day planning is lost.
3. Days as a suggestion, "today" as a choice (chosen): the assistant still writes days; on the phone any item can be
   pulled into today, moved to another day, ticked off or deleted.

## Design
- Plan and places are one list. An item has title, time, description, kind, optional address, and what the phone
  adds: place found on the map (coordinates and the map's own line), "searched, not found", done.
- Where a place is comes from the phone's map search (name and address, near the stay of that day, at most 150 km
  from it), never from the assistant. The line under an item shows what was found. No place, no ride button; a tap
  opens a search where the traveller picks the hit. Own places are added the same way.
- Today's items come first, open ones sorted by distance from the phone, done ones last; each with Uber and route.
- Edits by the traveller mark the trip as changed; places found by the app are stored without doing so, so they never
  override a plan the assistant rewrote in the meantime.
- A rewrite by the assistant keeps the tick and the found place of items whose title is unchanged; a changed address
  makes the phone look the place up again.
- The "Now" card lists today's open, located places with an Uber button each.

## Not part of it
Prices and opening hours; an optimised order of visits; estimated driving times per item (distance only).
