# Writ and Blood

A grand strategy game about commanding a Chartered Order: a few hundred
Vael-bonded supersoldiers defending the Severed Reach. You manage the order's
people, its Vael strain, its standing under the Charter of Arms, and where its
cohorts fight.

The design doc lives in the project's Claude Docs ("Supersoldier chapter
strategy game: design doc").

## Running it

1. Install [Godot 4.8](https://godotengine.org/download) (standard build, no .NET needed).
2. Open Godot, choose **Import**, and select this folder's `project.godot`.
3. Press **F5** (Run Project).

## Playing the skeleton

- **Planet or fleet:** a planet-based order starts with 1 to 3 ships (by
  starting strength) and its home world adds materiel and doubles its
  recruits (a placeholder benefit). A fleet-based order has a ship for every
  cohort, and its cohorts start embarked.
- **Setup:** name the order, pick its colours, home world, and a preset or the
  three start settings (Strength, Vael strain, Situation). You can also load a
  saved campaign from here.
- **Map:** left-click a world to inspect it; its details show on the right.
  Cohorts only travel by ship: board them onto a ship in orbit (world card or
  Fleet page), left-click the ship (or a cohort aboard it), then right-click a
  world to send it (hovering shows the travel time). Unload on arrival; only
  cohorts on the ground fight. Worlds are
  procedurally drawn planets (`shaders/planet.gdshader`, looks picked per world
  type in `scripts/ui/planet_look.gd`). The arc around a world shows its
  threat (orange raiders, violet Vashari, green Bloom, which also spreads
  across the planet's surface). Banners in your colours under a world are cohorts on the ground; small
  arrowheads around a world are your ships in orbit, with a pip per cohort aboard.
  Solid lanes are gates (1 month), dashed lanes use ships' own drives (slower).
- **Top banner:** the order's resources at a glance (hover for details) and
  buttons that open management pages:
  - **HQ:** monthly ledger, Vael, strength of every cohort, raising new cohorts.
  - **Army:** every cohort, where it is, and its warriors; promote veterans
    into the First Cohort.
  - **Fleet:** every ship, its cargo, boarding and unloading, building ships.
  - **Recruitment:** trials, bonding candidates with Vael cultures, the novitiate.
  - **Diplomacy:** how the Assembly, Levy, Gatewrights, Techguilds, sister
    orders and Vashari feel about the order, and what each wants.
  - **Charter:** standing, each clause of the Charter of Arms, and what keeping
    or breaking it does.
  - **Chronicle:** everything that has happened.
- **End month** (or Space) advances time.
- **Esc** closes the open page, or opens the menu: resume, save, load, new
  campaign, exit. Saves are stored in Godot's user folder under `saves/`.

Battles are abstracted for now: cohorts stationed at a threatened world push
the threat back and sometimes take losses. Autoresolved battles with reports
are the next milestone.

## Project layout

| Path | What it holds |
| --- | --- |
| `data/sector.json` | Worlds, lanes and starting threats. Edit this to change the map. |
| `scripts/core/` | Game rules with no UI: `game_state.gd` runs the monthly turn and holds the balance numbers at the top; `save_system.gd` handles save files. |
| `scripts/ui/` | Setup screen, game screen (banner, pages, world card), Escape menu and the sector map drawing. |
| `tests/` | Headless tests. |

## Tests

```sh
godot --headless --path . --import            # first time only, registers classes
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/ui_smoke.gd
```
