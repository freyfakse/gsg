# Writ and Blood

A grand strategy game about commanding a Chartered Order: a few hundred
Vael-bonded supersoldiers defending the Severed Reach. You manage the order's
people, its Vael strain, its standing under the Charter of Arms, and where its
cohorts fight.

The design doc lives in the project's Claude Docs ("Supersoldier chapter
strategy game: design doc").

## Running it

1. Install [Godot 4.6](https://godotengine.org/download) (standard build, no .NET needed).
2. Open Godot, choose **Import**, and select this folder's `project.godot`.
3. Press **F5** (Run Project).

## Playing the skeleton

- **Setup:** name the order, pick its colours, home world, and a preset or the
  three start settings (Strength, Vael strain, Situation).
- **Map:** click a world to select it. Squares are worlds; their colour shows
  the threat (orange raiders, violet Vashari, green Bloom). Small squares in
  your colours under a world are your cohorts. Solid lanes are gates (1 month),
  dashed lanes use ships' own drives (slower).
- **Order tab:** pick a cohort, then **Send to** the selected world. Cohorts
  stationed at a threatened world push the threat back, and sometimes take
  losses. **Promote veterans** moves veterans into the First Cohort.
- **Recruitment tab:** set how harsh the trials are and bond candidates using
  Vael cultures. Survivors spend 2 to 4 years as novices before joining a cohort.
- **End month** (or Space) advances time. The Chronicle tab records what happened.

Battles are abstracted for now. Autoresolved battles with reports are the next milestone.

## Project layout

| Path | What it holds |
| --- | --- |
| `data/sector.json` | Worlds, lanes and starting threats. Edit this to change the map. |
| `scripts/core/` | Game rules with no UI: `game_state.gd` runs the monthly turn and holds the balance numbers at the top. |
| `scripts/ui/` | Setup screen, game screen and the sector map drawing. |
| `tests/` | Headless tests. |

## Tests

```sh
godot --headless --path . --import            # first time only, registers classes
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/ui_smoke.gd
```
