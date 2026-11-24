# Statistics and map in the look of a departure board

## Why
The statistics and the globe were found ugly twice. Three directions were shown as mock-ups
(flat atlas, glowing globe, departure board); the departure board was chosen.

## Goals
- Statistics in the board look: amber on black, monospaced, split-flap figures, one row per fact.
- Two parts, switched at the top: flights, and time on the road (stays, trips, rides).
- New figures from data the app already holds; nothing the traveller has to enter in addition.
- Second step: the map as a flat grid of dots in the same look.

## Not part of it
- The rest of the app keeps its look for now.
- No CO₂ estimate, no spending, steps or photos.
- No split of stays into hotel and flat: the app only knows the booking platform.
- No countries by nights: a stay only knows its city.

## Approaches considered
1. Flat drawn atlas with large quiet figures.
2. Drawn, glowing globe with tiles of different sizes.
3. Departure board with a grid of dots (chosen: the most character, and one colour keeps it calm).

## Flights
Split-flap count; distance (km, time in the air, times round the Earth, share of the way to the Moon);
records (longest, shortest, the four outermost airports, most flights in a day, longest delay);
countries as stamps with continents and the ones new in the chosen year; habits (weekday, time of day,
flights per month of the year); most frequent airlines, airports, routes; punctuality (share on time,
time lost, most punctual airline); aircraft (types, the same aircraft more than once); a picture to share.

Dropped: the small globe inside the statistics, the duplicate list of aircraft types, the airline count.

## On the road
Split-flap nights away; stays (count, share of the year, average, longest, nights per month);
nights per booking platform; cities by nights; trips (count, longest); rides (train, bus, ferry, rental car days).

## Filters
Year chips and "count planned ones" apply to both parts.
