# Endless Hell Labyrinth helper

A [KoLmafia](https://github.com/kolmafia/kolmafia) relay override for Crimbo
2026's Endless Hell Labyrinth (`crimbo26.php`). It adds two things to the
page's **Accessible Mode** list view:

- **how far away every room is**, with the list sortable by distance, grouped
  into sheets, and a filter for zones whose name matches your own;
- **two buttons that work down the Gem Veins or the Gem Piles for you**, a
  given number of turns at a time, instead of four clicks and two page loads
  per adventure.

Nothing here touches Map Mode, and nothing changes the game's own page except
by adding a row of controls and a few colours to the list.

## Installing

Drop the five files into your KoLmafia `relay/` folder:

```
relay/crimbo26.ash
relay/crimbo26_dist.js
relay/crimbo26_dist.css
relay/crimbo26_mine.js
relay/crimbo26_mine.css
```

`crimbo26.ash` is self-contained — it imports nothing, so there is nothing to
put in `scripts/`. Reload the labyrinth page after installing or updating.

## What the distance half does

The list view names every room you can reach and says where it is — "The Gem
Vein at 99, -77" — and leaves the arithmetic to you. `crimbo26_dist.js` does
it: the straight-line distance from the entrance appears on every row, coloured
in bands (green over 100, blue over 200, blueviolet over 300, a rainbow over
400), and the list can be sorted by it.

Also on that row: a sheet size, so a heading with two hundred rooms under it
can be read a page at a time; **Collapse all** / **Expand all**; and **Filter
names**, which keeps the zones sharing two of their three initials with your
own, since the game generates zone names from the letters of your character's
name.

Rooms that appear while you are looking get a pale yellow band, because that is
a fact about your visit rather than about the room.

## What the gathering half does

A number box and a button for each kind, plus an element menu and a Stop:

| | budget | order | |
|---|---|---|---|
| **Gem Vein** | turns | the list's own | 1 adventure each |
| **Gem Pile** | turns | farthest from the entrance first | 1 adventure each |

**Farthest first** for the piles is about contention, not cost: a point of
interest is reached by its coordinates and not walked to, so distance costs
nothing — but the labyrinth is shared and dug outward from one entrance, so the
near piles are the ones everybody else is standing next to.

**The Filter box picks which veins get mined.** Whatever you type into the
page's own Filter box narrows the veins the button works down, and not just the
ones it draws -- so to mine one kind of vein, type the words its rows start
with and press Mine. The button says which while a filter is on ("Mine 20 turns
of veins matching “diamond”"), and a filter nothing matches refuses
rather than quietly mining something else. The box takes text or a regular
expression, exactly as the list does, because it is the list's own matcher
doing the work.

The piles ignore the box: the element menu beside the buttons already chooses
which piles, off each pile's own title rather than off its row.

**The element menu** takes piles of one element at a time, and is filled from
the pile groups the page is actually showing rather than from a list in the
code.

**A pile you have no protection for is skipped, and the game decides.** A pile
of hot gems says "You're going to need some hot protection to pick them up" and
states no number, and a relay asset cannot ask KoLmafia for your resistances.
So the test is the one used for everything else here: ask for the pile, and if
the game does not offer the button, leave it. A pass costs no adventure — the
turn goes on the button, not on the asking.

### What keeps it from doing something stupid

- **Nothing is spent on the strength of the list.** The labyrinth is shared and
  a room listed a moment ago may have been taken since, so each point is
  fetched and its own page read for a form whose button says it does the job.
  The choice number, the option number and the password hash all come off that
  form; none is hardcoded.
- **It stops at the first thing it does not understand.** Visiting a point of
  interest puts you *in* a choice adventure, and an unanswered choice blocks the
  rest of the game — so a point that opens some other choice stops the run and
  names the choice number, rather than leaving you several choices deep.
- It also stops on a point that still offers the same button after submitting,
  on a reply with no gain in it, and on any HTTP error. The game's own words go
  in the status line.
- 900 ms between points. The two requests it makes are the two a click makes.
- **Stop** finishes the one in hand and does no more. A second run picks up
  where the first left off.

## How it finds the rooms

Through `window.c26acc()`, the page's own accessor for its room data — not off
the rendered HTML. Two reasons: the list is written by the page's own
JavaScript out of data fetched separately through `action=rooms`, so the page a
relay override is handed holds three empty containers and not one row; and a
closed heading draws no rows at all, so anything reading the DOM would see
nothing until you opened the group first.

## Status

The gathering half has been checked against the game's real choice markup and
against the page's own data, but **has not yet been watched through a long run
in a browser**. Start it with a small number and keep an eye on it.

One thing is still unconfirmed: whether the game hides the "Pick them Up"
button when you lack an element's protection, or offers it and refuses. The
skip path is right either way, but a refusal stops the run rather than passing
over.

## Checks

```
python3 .github/check.py
```

Parses every JavaScript file, confirms every asset the override asks for
exists, and confirms nothing in the tree points outside this repository. Needs
`node` on the path.

## Licence

MIT. See `LICENSE`.
