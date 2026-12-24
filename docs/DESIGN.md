# One More Goat: design

You row a quffa, the round basket boat of the old Tigris, from Mosul to Basra. Seat everybody who comes along, keep the boat level, get them to their stop.

## Rules (`rules/river.gd` is the truth)

- Seven seats. Lean = weight x distance from the middle. Past the limit the boat tips and the journey ends.
- Three wait at every stop. Take **any** of them, give them a free seat, and the boat sails one stop. When every seat is taken it sails on without a new passenger.
- The number on a passenger is how many stops they stay. At 0 they get off, **and the balance changes**.
- Fare = weight of everybody who gets off x how many get off together. Five together also win a bead back.
- A town every 12 stops. Everybody gets off there. The next leg brings something new and a lower limit.
- Goat eats cabbage, wolf eats goat and hen, if they sit side by side. A meal costs a bead; without a bead it ends the journey.
- Sending somebody away costs a bead, and cannot be done without one. Three beads.
- A melon rolls one seat to the low side after every stop, if that seat is free.
- One way back per journey, to the last moment from which at least three more stops were possible. It is the only thing an ad may ever pay for.
- Basra comes after 72 stops and opens higher water: every limit one lower, up to three times.

| Leg from | Mosul | Tikrit | Samarra | Baghdad | Kut | Amara |
|---|---|---|---|---|---|---|
| Limit | 9 | 8 | 8 | 7 | 7 | 6 |
| Numbers | 2-4 | 3-6 | 3-7 | 4-8 | 4-9 | 5-10 |
| New | cabbage 1, hen 1, goat 2 | wolf 3 | melon 2 | buffalo 5 | | |
| Seconds until the storm | 120 | 120 | 105 | 90 | 75 | 60 |

The figure beside a passenger is the weight. Everybody who will ever come is lined up by the seed before the first move, and nothing the player or an ad does changes it. A test checks that.

The first journey on every phone is the same (seed 14141): goat for 4 stops, hen for 3, cabbage for 2. Taken in that order they get off together at stop 4.

## Something to beat

The best journey for each level of water, and the fullest purse ever seen at each of the five towns on the way. The ferryman names it on arrival: `BEST HERE: 46`, or `RICHEST HERE YET: 52`. Nothing on a first visit, and nothing when the great record falls in the same moment. Nobody can lose one.

## The storm

A wall of dust follows the boat. If it gets there, the journey ends. `rules/river.gd` holds the numbers, `main.gd` keeps the clock, because the rules know no time.

- **It moves only while the river is in sight.** Not while a move is played back, not in a menu, not in the background. The menu covers the boat and leaving the app opens the menu, so neither is a free place to think.
- **A town is shelter.** Every leg starts afresh with the seconds in the table, and ten more for each level of high water.
- **Planning wins time.** Two who get off together push it back 5 seconds, three 15, four or more 30. Not in a town, where everybody gets off anyway. Whoever is chosen shows beside the clock what joining their number would win: `+15 SEC`. Without that the storm would be hurry and no choice.
- **A lead is worth something.** In town every ten seconds on the clock become a coin and count for the record. So the clock matters to quick players too.
- **One second is one pixel of river**, and the seconds stand on a plate at the upper left. Its edge is always in the picture, or quick players would only ever see a number. In the last ten seconds the plate is red and larger, ticks and buzzes. Somebody already chosen may still be seated for two seconds, and a finger on SAIL ON has the same two.
- **Every turn begins with at least 3 seconds.** Time to look and to move, not to think. Whoever keeps moving that fast is never caught; whoever stops once is.
- **Not for beginners, and not for everybody.** None until the journey after somebody first reached Tikrit. That stretch already brings wolves, a lower limit and longer numbers, and the way back brings no storm into it either. The first storm then comes at the first stop, among hens, goats and cabbages. A switch in the menu turns it off; then there are no coins for a lead either. Switched on again in the middle of a leg, it is no further away than the rest of the leg deserves. Whoever was caught is told about the switch at the next start.
- It never adapts to the player, like everybody on the dock.
- The way back gives at least 20 seconds, or the share of the leg that is left. Losing at the pier itself does not bring the time of the next leg, and a landing that sinks the boat wins none.

The seconds are a guess until people have played. The menu shows SECONDS PER MOVE.

## Touch

- Drag somebody to a seat, or tap them and then the seat. The finger can stay below the boat, so it hides nothing.
- Before letting go the boat already leans, and the ferryman says what will happen: the game has tried the move out first.
- A move that would end the journey never happens the first time. The passenger stays in the air: TAP AGAIN TO DO IT. A quick tap also asks where it would cost a bead or a passenger.
- Touches during a playback cut it short and then count.
- The end panel, LEAVE THIS JOURNEY? and SAIL ON ignore touches for the first half second, so a double tap answers no question.
- Back gesture: menu, then leave. The journey is written to disk after every move, before anything is shown. If the file is ever found broken, the copy from the last start takes its place.

## Look

- At least 180x320 world pixels, whole-number zoom, more screen shows more river. Camera hole and gesture bar push the bars inwards.
- `art_src/palette.txt`, one ink outline, flat light. One sky per town; at night the moon lights the water behind the boat. The boat leans by moving pixel columns; nothing is rotated.
- Never colour alone: the victim shakes and the words say who eats whom, the last number is a 1, switches say ON and OFF.
- Real things only: the quffa, seven towns with their landmarks, reed houses, date palms, blue beads.
- Sound, vibration, calm motion and language are switches. Language and calm motion start with what the phone says.
- An ordinary stretch of river measures about -18 LUFS, the usual loudness for a phone, and no peak comes closer than 2 dB to the limit. The last ten seconds of the storm are louder than a button.

## Left out on purpose

Shop, second currency, energy, login rewards, story, accounts, analytics, server. A storm that adapts, or time for sale.

Waiting for people to ask for it: the river of the day, sharing, more passengers. Waiting for a musician: music.
