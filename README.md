# Always Tracking

A WoW Forever addon that keeps your tracking on: Find Herbs, Find Minerals, Find Treasure, Find Fish,
hunter tracks, or any other tracking spell your character knows.

- Checks every 5 minutes (configurable) and turns your chosen tracking back on if no tracking is active.
- Each character keeps its own choice. Until you pick one, a character keeps the first gathering
  tracking it knows, so an herbalist gets Find Herbs and a miner Find Minerals.
- With **Unlearned** ticked next to a tracking list, you can choose a gathering tracking the
  character hasn't learned yet, such as Find Minerals before learning Mining. It turns on as soon as the
  character learns it.
- Tracking that needs a form, such as a druid's Track Humanoids, turns on when you enter that form.
- A druid can keep another tracking on in each form, such as Track Humanoids in Cat Form and Find
  Herbs the rest of the time. It switches as you change form, without a chat message.
- **Alternate Tracking** switches between two trackings every few seconds while you ride, so herbs
  and ore both show on the minimap. When you dismount, it goes back to your main tracking. Each
  switch is a spell cast and takes the global cooldown, so it pauses in combat and while casting.
- Turns it back on 10 seconds after you are resurrected (time to buff up), and after login or `/reload`.
- Waits out combat, casting, flights and the global cooldown, then retries.
- Stays off in battlegrounds and arenas.
- Leaves another tracking you picked yourself alone (unless override is on). Choosing a tracking in
  the options or with `/at track` switches to it right away.
- Counts how many times it turned your tracking back on, for all your characters together and for
  this session. Turn **Show Count** on to see it in the chat message, the addon compartment tooltip,
  at the top of the options and with `/at`.

## Options

Click **Always Tracking** in the addon compartment (the button at the top of the minimap), type
`/at options`, or open Options > AddOns > Always Tracking. The panel has four sections, five for
druids:

- **Tracking**: on or off, and this character's tracking. The **Unlearned** box beside the list
  adds the gathering tracking the character hasn't learned yet.
- **Checks**: how often to check, how long to wait after resurrection, and whether to replace
  another tracking.
- **Alternating**: on or off for this character, the second tracking (with its own **Unlearned**
  box), seconds between switches, and whether to alternate only while mounted. The rest is greyed out
  while alternating is off.
- **Druid Forms** (druids only): pick a form, then the tracking to keep on in it, or **Main
  Tracking** to keep the one from the Tracking section.
- **Display**: the addon's language, the chat message, and whether to show the count.

## Commands

| Command | What it does |
| --- | --- |
| `/at` | Show status, and how many times tracking was turned back on |
| `/at options` | Open the options panel |
| `/at on` / `/at off` | Turn the addon on or off |
| `/at track <name>` | Choose this character's tracking: `herbs`, `minerals` (or `ore`), `treasure`, `fish`, or part of any tracking's name, such as `beasts`. With no name, lists the choices |
| `/at track auto` | Go back to the first gathering tracking this character knows |
| `/at form` | List the forms that have a tracking of their own |
| `/at form <form> <name>` | Keep this tracking on in a form, matched by part of its name: `/at form cat humanoids`. `main` goes back to the main tracking |
| `/at alternate` | Toggle alternating this character's tracking with a second one |
| `/at alternate <name>` | Alternate with this tracking, such as `ore` |
| `/at interval <minutes>` | How often to check (1-60) |
| `/at rezdelay <seconds>` | Wait after resurrection before tracking (0-120, default 10) |
| `/at now` | Check right away |
| `/at override` | Also replace another tracking that is on |
| `/at unlearned` | Toggle choosing gathering tracking this character hasn't learned yet |
| `/at unlearned alternate` | The same, for the second tracking when alternating |
| `/at language auto\|en\|fr\|de\|es\|pt\|ru` | The addon's language; `auto` follows the game |
| `/at quiet` | Toggle the chat message when tracking is turned back on |
| `/at count` | Toggle showing how many times tracking was turned back on |

`/alwaystracking` works too.

## Languages

The options, chat messages and help are in English, French, German, Spanish, Portuguese (from
Portugal) and Russian. They follow the game's
language unless you pick one under **Display > Language** (or with `/at language`). The change
applies right away, without a `/reload`.

Tracking names come from the game, so they match your client. When you pick a language other than
the game's, Find Herbs, Find Minerals, Find Treasure and Find Fish use the addon's translation, but
other tracking spells such as hunter tracks keep the game's name. `/at track` understands the
gathering words of every language (`/at track herbes`, `/at track erz`, `/at track руда`).

To add a language, copy the French block in [Locales.lua](Locales.lua), change the locale code
(such as `itIT`), translate the right-hand side of each line, and add the language to `LANGUAGES`
at the top of the file. Lines you leave out show in English.

## Key press mode

Some clients refuse to turn tracking on from a timer. If that happens, the addon says so in chat
and from then on turns tracking on with your next movement key or click instead.

## Development

Link the repository into the game's AddOns folder so changes show up after a `/reload`:

```powershell
New-Item -ItemType Junction -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\AlwaysTracking" -Target "E:\Projects\AlwaysTracking"
```

## Releasing

Pushing a version tag such as `v1.1.0` publishes the addon to CurseForge and GitHub. See
[RELEASING.md](RELEASING.md) for the steps, the setup and what to do when a release fails.

## License

MIT
