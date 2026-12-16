# Cube Scrambler

A scramble generator for the 3x3 and 2x2, as a native macOS app. It exists because
`scramble.cubing.net` does the first half of the job well and the second half badly: the
notation is right, but the picture never tells you **which way** a face is supposed to
turn. `L` and `L'` look almost identical, and you end up guessing.

This is a scrambler only. No timer, no solver, no solve history.

## What it does differently

Every turn is shown four ways at once, and all four are generated from the same rotation,
so they cannot contradict each other:

**A sentence, not a symbol.** `L'` on its own is the problem, so the notation is never
shown alone. Every instruction follows standard notation word for word - a letter alone is
**clockwise**, a prime (`'`) is **counterclockwise**, a `2` is a half turn, always as you see
it looking straight at the side being turned - so `L'` reads *"LEFT side counterclockwise"*.
Underneath, a second line says what that looks like from where you stand: *"Counterclockwise
looking straight at the left side: the front of that side rolls up and over the top, away
from you"*. Beside it, a tile in the colour of that side's centre shows the turn as if you
were looking straight at it - a bold clockwise or counterclockwise loop.

**Your hold.** Pick how you hold the cube before you start - blue facing you with white
on the bottom (the default), or the WCA's green front, white up - and the colours on
screen and in the instructions follow it. The moves don't change: notation is relative to
the holder, so holding the cube differently is just a relabelling of the same positions.

**A curved arrow on the actual face**, wrapping the layer that is about to move, pointing
the real direction. It is centred on the exact row or column the sentence names, so the
arrowhead lands where the words say the stickers are going.

**The turning layer lights up and everything else dims**, so you can't grab the wrong one.

**The cube on screen is held the way you hold yours** - front face toward you, top up,
right on the right - and it stays that way. The camera never swings round to the back or
underneath, so left and right never swap on you. Front, top and right turns get the curved
arrow on their own face. Back, left and bottom turns can't be seen from the front, so their
arrows run along the edge of the turning layer on the faces you *can* see: for `B`, the
back row of the top slides left and the back column of the right side rises, exactly what
you watch happen on the cube in your hands. Seen from the front, those turns run the
opposite way to their name - `B'` is counterclockwise looking at the back, so from the front
it looks clockwise - and the instruction says so in as many words rather than leaving it to
look like a mistake. Drag to look around; the next turn brings the view back to the front.

**Smooth stepping.** The dimming and the arrow fade in and out instead of snapping, the
arrow clears as the layer starts to turn, and the instruction panel keeps one height so the
cube never jumps as you step.

**Click any move** in the scramble to see it: the cube jumps to the position just before
that turn, with its arrow on the cube and its instruction below. Click it again to make it.

**Every scramble is numbered**, the way a game of solitaire has a deal number. There is a
finite number of them, so each one can be named by an integer - and typing that integer
back in brings the same scramble back. The sidebar shows which deal you are on, steps to
the one either side, and takes a number you type.

**One turn at a time.** A new scramble sits solved and does nothing until you press. `->`
plays one turn, `<-` takes it back. It's meant to be followed with a cube in your hands,
not watched. The **speed slider** next to the play controls sets how fast turns
animate, from a quarter of normal speed to double, and remembers your choice.

## Scrambles

Both puzzles use **uniform random state** - every position equally likely - which is the
standard competitions use. A fixed number of random turns is not the same thing and
clusters around certain positions.

| Puzzle | Positions (= deal numbers) | How | Typical scramble |
| --- | --- | --- | --- |
| 3x3 | 43,252,003,274,489,856,000 | Kociemba's two-phase search, solution inverted | 19-21 turns |
| 2x2 | 3,674,160 | Exhaustive breadth-first search, optimal solution inverted | 8-11 turns |

The 2x2 is small enough to solve *perfectly*: one search from solved measures the exact
distance to all 3.67 million positions, so its scrambles are provably the shortest that
reach the position. The 3x3 is not - 43 quintillion positions rules that out - so it uses
the two-phase algorithm, which is why scrambles come out around 20 turns instead of the 60
a layer-by-layer solve would give.

### Deal numbers

A deal number is not looked up anywhere - it *is* the position, written as one integer.
The number is an odometer over the four things that make up a state, and the two rules a
cube obeys (total twist divides by three; corner and edge permutations share a parity) are
built into the ranges rather than checked afterwards, so every number in range is a real
cube and every cube has exactly one number. Drawing a random number is therefore the same
thing as drawing a random position, and uniformity is unaffected.

The 3x3 count is larger than a 64-bit integer holds, so deals are `UInt128`, which is why
the app now needs macOS 15.

The same number always gives the same scramble, turn for turn. That takes a solver that
does not depend on the clock: the 3x3 search gives up looking for something shorter after a
fixed number of positions examined rather than after a fixed number of seconds, so a busy
machine cannot change the answer. Worst case is about a second; typical scrambles come out
at 19-21 turns either way.

Generating a 3x3 scramble takes roughly a third of a second, so the next one is always
being worked out in the background while you step through the current one.

Nothing here should be used to scramble an official WCA competition; that requires the
official scrambling program.

## Keyboard

| | |
| --- | --- |
| `->` | Next turn |
| `<-` | Previous turn |
| `Space` | Play the rest of the scramble |
| `Home` / `End` | Jump to solved / scrambled |
| `R` or `Cmd-N` | New scramble |
| `Cmd-1` / `Cmd-2` | 3x3 / 2x2 |

Dragging in the cube view turns it round by hand.

## Building

```
./build.sh
```

Builds in release, assembles the `.app` around it, and installs to `/Applications`. Always
build this way - `swift build` alone leaves a bare executable and the installed copy
silently falls behind.

## Data

```
~/Library/Application Support/CubeScrambler/
```

- `history.json` - the last 50 scrambles, newest first, each with its deal number
- `settings.json` - last puzzle used, how you hold the cube, and the view lock
- `pruning-333-v1.bin`, `distances-222-v1.bin` - the generated search tables

The two `.bin` files are derived data and safe to delete; the first launch after that
spends about a second rebuilding them. Everything else decodes field by field with
fallbacks, so adding a setting later cannot wipe the file.

## Tests

```
swift test
```

The interesting ones are the cross-checks, because the parts they compare were written
independently:

- **Cube model vs. plain geometry.** The permutation tables are Kociemba's, entered by
  hand, and the sticker-to-screen mapping is also by hand. A third model in the test target
  does nothing but rotate stickers in 3D. All 18 turns have to agree. When they didn't, it
  was three transposed sticker indices and six unpainted centres.
- **Round trip.** Generate a random position, scramble for it, apply the scramble to a
  solved cube, and require the result to be that exact position.
- **Deal numbering.** Number a cube, unpack the number, and require the same cube back -
  and the other way round, from number to cube to number. Every deal must come out a legal
  cube, and the scramble a deal hands you must reach that exact position, on both puzzles.
- **The 2x2 depth histogram** has to match the published counts - 1, 9, 54, 321, 1847,
  9992, 50136, 227536, 870072, 1887748, 623800, 2644 - which it will not if any coordinate
  or move table is subtly wrong.
- **Arrow vs. sentence.** The drawn arrow and the English sentence are worked out
  separately; the test requires the arrow to point the way the words say, and to sit over
  the row the words name.
