# mani

![the opening](screenshots/opening.png)

Prayer wheels on a Himalayan hillside. Eight wheels stand in the niches of
a mani wall, and above each one hangs a bell that the wheel's arm strikes
once a turn. Spin a wheel and it rings, quickly at first, then slower and
softer as its bearing takes the speed away, until it stops. Spin a few and
their bells drift apart and come together again, each wheel slowing at its
own pace. Pilgrims come by, walking the kora and spinning every wheel as
they pass. Below, the stream turns a wheel of its own in a little hut,
ringing as steadily as the water runs; on the hill, the wind turns another
and makes the prayer flags stream and snap. At dawn and at dusk the long
horns sound from the monastery on the ridge. The day goes by, and the
hillside plays on its own; you can leave it on.

## Install

- **norns-js**: open the scripts store (the bag button, top right), find it on the *made for
  norns-js* shelf, press **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/mani`,
  then SYSTEM > RESTART once so its engine is loaded.

## Play

| | |
|---|---|
| E1 | choose a wheel |
| E2 | turn it: clockwise pushes it on, the other way holds it back |
| E3 | the wind, from calm to a gale |
| K2 | a pilgrim walks by, spinning each wheel in turn |
| K3 | push the wheel hard; hold it to keep your hand on it |
| K1 + E1 | page: the hillside, the wheels |
| K1 + E2 | the stream, low or in spate |
| K1 + E3 | the hour |
| K1 + K2 | call the horns from the monastery |
| K1 + K3 | stop every wheel |

**The hillside page** is the first one. You see the wall of eight wheels
with a pilgrim walking along it, the hut over the stream, the flags and the
monastery on the ridge.

![the hillside by day, a pilgrim at the wheels](screenshots/hillside.png)

The hour (K1 + E3) shows in the sky: the sun by day, then at night the moon
and stars, and the butter lamps lit in the monastery's windows.

![at night: the moon, the butter lamps in the monastery's windows](screenshots/night.png)

**The wheels page** shows each wheel as a dial, its arms going round and
its bell lighting up as it is struck, with its turns a minute: the wall's
eight, the water wheel and the wind wheel. On the screen, the small square
on top of each dial is its bell, and it flashes when the bell is struck.
The brighter circle is the wheel you have chosen with E1. The number under a
dial is its turns a minute, or a dash when it has stopped. The water and
wind wheels carry their names. The hour and the wind show at the top right.

![the wheels page: each wheel's arm going round, its turns a minute](screenshots/wheels.png)

## How it plays

A wheel is a heavy drum on an axle. A push gives it speed; its bearing
takes speed away, a little in proportion to the speed (the grease) and a
little all the time (the dry rub), so a wheel slows smoothly and then stops
for good. A big wheel is heavy: a push moves it less, but it turns for
longer. Its arm strikes the bell as hard as the wheel is turning, so a
spinning wheel rings bright and a dying one only nudges the clapper. With
*strikes a turn* set to two or three, each wheel has more arms.

The pilgrims walk the kora clockwise, as pilgrims do, keeping the wheels on
their right hand: here they come from the right and go off to the left,
and turn each wheel clockwise as they pass, now and then missing one. They
come now and then by themselves (or often, or never), fewer at night.

The water wheel turns at the stream's pace, lurching with its eddies; its
paddles slap the water eight times a turn. The wind is never steady: it
wanders around the strength you give it, and now and then a stronger gust
sweeps over the ridge. The wind wheel needs a breeze to start.

**The sound.** Each bell rings with five inharmonic modes, and each mode
of a round bell is really a pair, split by the bell's slight unevenness,
so the bell beats: the slow wavering of Himalayan bronze. A bell struck
again keeps ringing, as a real one does. *With the horns*, each bell rings
a harmonic of the horns' note, so the bells and the far drone agree; *as
cast*, each is a little off, as a smith leaves it. The stream is made of
its bubbles: each one rings at the frequency its size gives it (Minnaert's:
about 3.3 kHz for a bubble a millimetre across, lower for bigger ones),
damped and rising a little in pitch as it floats up. The horns are two
dungchen, the long copper horns of Tibetan monasteries: a lip buzzing in a
long tube, rough and very low, played in a pair that breathe in turn so the
sound never stops, one leaping up to its upper note near the end. The
valley echoes it all back.

**Grid** (optional; 64, 128 or 256): a row for each wall wheel, its arm
going round across the row (two rows on a 256: the arm goes along the first
and comes back by the second). Press along the row to push the wheel
(further right, harder), hold the last key to keep your hand on it.

**MIDI**: a note pushes a wheel (the note's place in the octave chooses
which, how hard it is played how hard the push); the mod wheel (CC 1) is
the wind, CC 2 the stream. Every bell can go out as a note (*midi out*), so
the hillside can play a synth.

## Parameters

- **the hillside** — the wind, the stream, the hour, how long a day lasts
  (from five minutes to a whole day, or still), the pilgrims, when the
  horns sound
- **the bells** — tuned with the horns or as cast, the horns' note, strikes
  a turn
- **the sound** — the bells, the water, the wind, the horns, the
  footsteps, the valley's echo, level
- **midi** — devices, channels, the bells out

The hour and the settings are kept when the script stops.

## Licence

MIT. The engine and the images (drawn by `tools/mani/scene.py`) are this
script's own.
