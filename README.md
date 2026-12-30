# Writ and Blood

A grand strategy game about commanding a Chartered Order: a few hundred
Vael-bonded supersoldiers defending the Severed Reach. You manage the order's
people, its Vael strain, its standing under the Charter of Arms, and where its
cohorts fight.

The design doc lives in the project's Claude Docs ("Supersoldier chapter
strategy game: design doc").

The interface's look (colours, type, buttons, panels) is one theme in
`scripts/ui/ui_kit.gd`, with symbols and the order's crest in `assets/icons/`.
The fonts, Barlow and Alegreya SC, are in `assets/fonts/` under the SIL Open
Font License.

## Running it

1. Install [Godot 4.8](https://godotengine.org/download) (standard build, no .NET needed).
2. Open Godot, choose **Import**, and select this folder's `project.godot`.
3. Press **F5** (Run Project).

## Playing the skeleton

- **Setup:** name the order, pick its colours, whether its headquarters lies on a
  world or in space, and where. How generous the founding is and how dangerous
  the Reach is set the difficulty. You can also load a saved campaign from here.
- **The start:** you found a new order: one cohort of about 40 warriors, one
  frigate, and a headquarters with everything still to be built. The First Cohort
  is founded later, once 20 fit veterans are at home. A veteran has served 25
  years or made 10 kills.
- **Map:** left-click a world to inspect it; its details show on the right.
  Cohorts only travel by ship: board them onto a ship in orbit (world card or
  Fleet page), left-click the ship (or a cohort aboard it), then right-click a
  world to send it (hovering shows the travel time). Unload on arrival; only
  cohorts on the ground fight. Worlds are
  procedurally drawn planets (`shaders/planet.gdshader`, looks picked per world
  type in `scripts/ui/planet_look.gd`). The arc around a world shows its
  threat (orange raiders, violet Vashari, green Bloom, which also spreads
  across the planet's surface). Banners in your colours under a world are cohorts on the ground; the
  ships beside a world are yours in orbit, with a small banner per cohort aboard.
  Glowing lanes with traffic on them run between gates (1 month), dotted lanes
  use ships' own drives (slower). Ships take the quickest route and are drawn on it.
  A ship under way can be sent elsewhere the same way: it turns off at the world
  it is passing, or turns back on a long lane if that is quicker.
- **The gate network** is a tree. Its root is Sorrowgate, where the great gate to
  the Ecumene stands dead. From there it branches to the hubs of four sub-sectors
  (Halveth for the Hearthworlds, Brasshollow for the Brass Marches, Vey for the
  Vey Narrows, Tamsin's Hold for Tamsin's Verge), and from each hub to its key
  worlds. Lesser worlds have no gate. A few drive lanes link neighbouring
  sub-sectors without passing Sorrowgate. Worlds, lanes and sub-sectors are all
  in `data/sector.json`. The ship is drawn in `assets/ships/`, the sky in
  `shaders/starfield.gdshader`.
- **Top banner:** the order's resources at a glance (hover for details) and
  buttons that open management pages:
  - **HQ:** the headquarters and its rooms (see below), the monthly ledger,
    raising new cohorts.
  - **Army:** every cohort, where it is, its makeup and its warriors; promote
    veterans into the First Cohort; design squads (see below).
  - **Fleet:** every ship, its cargo, boarding and unloading, and the shipyard.
  - **Recruitment:** trials, bonding candidates with Vael cultures, the novitiate.
  - **Diplomacy:** the people of the Assembly, Levy, Navy, Gatewrights, Techguilds,
    sister orders and Vashari, and your dealings with them (see below).
  - **Charter:** standing, each clause of the Charter of Arms, and what keeping
    or breaking it does.
  - **Chronicle:** everything that has happened.
- **End month** (or Space) advances time.
- **Esc** closes the open page, or opens the menu: resume, save, load, new
  campaign, exit. Saves are stored in Godot's user folder under `saves/`.

### Headquarters

A cutaway of slots, each with space for one room. Click a slot to see what it does
or what can be built there.

- **On a world** it starts at ground level and grows any way you like, with no limit.
  Drag with the right mouse button to look around.
  - **Up:** a slot needs something under it. Every storey takes more materiel.
  - **Out:** cheap, but every step further from the start costs more credits, and a
    low city has fewer rooms next to each other.
  - **Down:** takes no materiel, but deeper slots cost more credits to dig, and their
    rooms more to keep.

  A home world also gives 10 materiel a month and twice the recruits.
- **In space** the order lives aboard a hearthship with ten slots, most of them
  wrecked. When it is full, dock more hulls beside it: an old freighter (cheap,
  mostly wrecked) or a new hull. Each costs upkeep and makes the next one dearer.
- **Rooms** cost credits, materiel and months to build, and credits to keep. Each can
  be raised to level 3, and does as much more with every level. Some do better next
  to certain others in the same hull, shown by a green light between them.

  | Room | Gives for each level | Better beside |
  | --- | --- | --- |
  | Great hall | 2 work crews, for one job each | |
  | Quarters | Berths for 60; a cohort can't be raised without them | |
  | Bonding chamber | 3 bondings a month | Infirmary |
  | Vael vault | 6 cultures a year | Bonding chamber |
  | Training ground | 12 novices at a time | Quarters |
  | Forge | 8 materiel a month | Forge, Shipyard |
  | Shipyard | Space to build, refit or repair 1 ship | |
  | Infirmary | 8 wounded at home heal twice as fast | Quarters |
  | Counting house | 35 credits a month | Great hall |

- **Not yet:** nobody attacks the headquarters, a hearthship can't move or cut hulls
  loose, and captured ships can't be docked.
- **Older saves** get a finished headquarters that fits their cohorts.
- **Tuning:** rooms and hulls are at the top of `scripts/core/hq.gd`, the foundings at the
  top of `scripts/core/game_state.gd`. Tests: `tests/hq_tests.gd`.

### People and factions

Each faction is three people, and its opinion of the order is theirs, weighted by
influence. Click one on the Diplomacy page to see their traits, their friends and
rivals, and what they remember about you.

- **Audiences:** two a month. Send a gift (100 credits), praise someone in public
  (5 renown), call in a debt, or take a side in a leadership contest (15 renown).
  Pleasing someone pleases their friends a little and annoys their rivals.
- **Letters:** people ask you to break a threat, garrison a world, send materiel,
  credits or Vael cultures, shun a rival, or leave a world to the Vashari. Keep
  your word and they owe you a debt. Breaking it costs far more than refusing.
- **Debts** buy what only that faction can give: Charter standing, fresh Levy
  regiments, a Navy sweep against raiders, faster travel, materiel, Vael cultures,
  or a secret truce with the Vashari, which the Charter forbids.
- **Their own lives:** rivals feud, ambitious people challenge their leaders, and
  everyone dies in the end. Successors are new people with traits of their own.
- **Consequences:** the Assembly's people move your Charter standing every month when
  they are friendly (over 60) or hostile (under 40). The Navy comes when
  called from an opinion of 50, and won't fight beside you under 40. The other
  factions don't act on their opinions yet.
- **Tuning:** the opening cast, their ties and their letters are in
  `data/characters.json`, the rules in `scripts/core/cast.gd`. Faces are drawn by
  `scripts/ui/portrait.gd`. Tests: `tests/cast_tests.gd`.

### Custom squads and cohorts

- **Squad designs** (Army page): pick a squad type, its weapons and an attached
  specialist, and name it. A Strainkeeper lets the squad heal instead of
  attacking, an Artificer adds armour, a Signal-Adept adds range, a Warden adds melee power. The specialist
  is one of the squad's eight.
- **Makeup** (Army page, Cohorts): plan how many squads of each design a cohort
  fields, up to 7 (14 for the First Cohort) beside its Captain. Without a plan,
  squads form by what each warrior is trained for, and Strainkeepers go one to
  a line squad.
- **Retraining:** warriors retrain to fit the plan, 4 a month per cohort, and
  novices join in the roles it lacks. Strainkeepers can't be retrained.
- **Weapons** cost materiel once per squad and then belong to the cohort. Until
  they are issued, a squad carries standard arms.
- **Tuning:** weapons and specialists are in `data/wargear.json`, mustering
  rules in `scripts/core/cohort_plan.gd`.

- **Transfers** (Army page): move any warriors between cohorts at the same world
  or aboard the same ship. The First Cohort only takes veterans.
- **Dissolving** a cohort (Army page, Cohorts) sends its warriors and weapons to
  the regular cohorts with it, which need the room. Its number goes to the next
  cohort raised.

### The shipyard

On the Fleet page. It takes a Shipyard at headquarters. **Ships** lists the fleet, where a selected ship can be refitted
or decommissioned; **Order a new ship** designs one from scratch. A new ship joins the
fleet at home when it is done.

- **Types:** a frigate, a cruiser or a Commandery. The type can't be changed later.

  | Type | Carries | Fittings | Bare hull | Drive lanes |
  | --- | --- | --- | --- | --- |
  | Frigate | 60 (one cohort) | 1 | 300 credits, 50 materiel, 3 months | 1 month |
  | Cruiser | 120 | 3 | 600 credits, 100 materiel, 6 months | 2 months |
  | Commandery | 240 | 5 | 1400 credits, 260 materiel, 12 months | 3 months |

  Gates take every ship through in a month. With a ship selected, the map shows
  how long each lane takes it.
- **Fittings:** each type has its number of slots, and the same fitting can be taken more
  than once. Each adds to the price and 2 months to the work. Extra stowage
  carries one more regular cohort (60 warriors). Drop pods land 3 squads per
  battle anywhere on the map. A Stormcraft bay (400 credits, 120 materiel, 3
  months) sends a Stormcraft into each battle its cohorts fight; if it is shot
  down, the bay goes too and has to be refitted. Torpedo tubes are for battles in orbit.
- **Refits:** a ship at home with nobody aboard can change its fittings. It is
  out of service meanwhile. Only added fittings cost anything; removed ones are
  not refunded.
- **Repairs:** damage from a battle in orbit stays until the ship is repaired at
  home with nobody aboard, for up to half its bare hull's materiel and months.
- **Decommissioning** a ship at home with nobody aboard gives back half its
  materiel.
- A new cohort of a fleet-based order comes with a frigate, built like any other ship.
- **Names** are picked at random, and no two ships of the fleet share one:
  frigates are named after small lights and quiet things, cruisers after vows and
  virtues, Commanderies after strongholds and the worlds they guard. Other factions
  have styles of their own in the fleet sandbox. All the lists are in
  `data/ship_names.json`, where `{world}` stands for any world of the sector.
- **Tuning:** ship types and fittings are at the top of `scripts/core/ship.gd`.

### Fleet sandbox

**Fleet sandbox** on the start screen is a test bench for battles between ships.
They are not part of the campaign yet.

- **Editing:** as in the combat sandbox. Order ships get the fittings picked under
  their brushes, as many as they have slots for. The mouse wheel (or Q and E)
  turns the ship under the pointer.
- **Moving:** left-click a ship, point at a blue dot, choose which way to face with
  the mouse wheel (or Q and E), and right-click. Ships fly ahead and turn 45° at a
  time, and both use up movement; big ships turn slowly.
- **Firing:** right-click a ringed enemy to fire every weapon that bears on it.
  Bow weapons fire ahead, broadsides to their own side, turrets all round.
  Each weapon fires once a turn, so other weapons can still fire at someone else.
  Firing ends a ship's movement.
- **Damage:** shields soak it up first and recharge every round, but torpedoes,
  Stormcraft and Bloom seeds go through them. Hits on the bow do 25% less, hits on
  the stern 50% more. At a third of its hull a ship is crippled: slower, and
  hitting less hard.
- **In the way:** asteroids are slow going but give cover, shields fail in nebulae,
  and planetoids block ships and fire.
- **Boarding:** the Order's specialty. A ship with squads aboard can board an enemy
  within 2 cells whose shields are down: use the button under **Boarding**. Drop
  pods and Stormcraft reach 5 cells and go through shields.
  - **Picking squads:** choose each squad's type and special weapons (free here), who goes and who stays,
    then place them as in a siege. Squads break in at the stern; each Drop pods
    fitting lands 3 anywhere on the ship, and brings squads to fill its pods if
    the ship has too few; a Stormcraft carries one, picked from its list, and fights
    alongside, where the decks are wide enough for it. Nothing is spent until you begin.
  - **Interiors** differ by faction and size, and in detail from ship to ship:
    a pillared hall with cells in Order ships, gun decks along the flanks in the
    Navy's, a cannon barrel splitting the dreadnought in two, a ring in Gatewright
    ships, loot-filled holds in raiders', one open curving space in Vashari ships,
    and caves of spores in the Bloom's. Small warships have a single passage. They
    are laid out in `scripts/space/ship_decks.gd`.
  - **The fight** is on the enemy's decks, by the rules of ground battles, but nothing
    flies or fires over walls. Indirect weapons don't work aboard, which leaves
    heavy squads only their melee unless you give them autocannons. Damage
    to a ship thins its crew, so soften it up first. Untick **Fight your boardings
    yourself** to send everyone and leave it to chance, as the AI always does.
  - **After it:** a ship you take joins your side, with the boarders as its crew.
    Humans can't fly Vashari or Bloom ships, so those are destroyed and the
    boarders return.
    If they fail they are lost, and the enemy's crew is weaker for the next
    attempt. Stormcraft can't take a ship alone, and one shot down costs its bay.
- **Size classes:** human ships of the same size share a class, whoever built them.
  Some types keep a name of their own, and show their class beside it.

  | Class | Order | Navy | Gatewrights | Raiders |
  | --- | --- | --- | --- | --- |
  | Frigate | Frigate | Navy frigate | Toll cutter | Raider cutter |
  | Cruiser | Cruiser | Navy cruiser | Anchor ship | Raider hulk |
  | Battleship | Commandery | Navy battleship | | |
  | Dreadnought | | Dreadnought | | |

- **The Order:** few guns for its size, but it boards. A ship whose squads are
  away is easier to take. Order ships placed as enemies are Oathbreakers.
- **Concord Navy:** the greatest naval power in the Reach, with frigates,
  cruisers, battleships, and dreadnoughts built around a cannon as long as the
  ship. Its ships fight in line: each does 15% more damage for every other Navy
  ship within 2 cells, up to 30%. Frigates and cruisers screen friends within 2
  cells from torpedoes, Stormcraft and boarders.
- **Gatewrights:** toll cutters, whose tethers slow a ship in its next turn, and
  anchor ships, in whose field no enemy can jump.
- **Raiders:** fast cutters, and hulks with heavy, short-ranged broadsides. They
  hunt in packs, doing 25% more to a ship another has hit in the same turn, and
  hide well in asteroids, which don't slow them.
- **Vashari:** hard to hit, and can jump every third round.
- **Bloom:** its acid eats armour for good. Spore-ships regrow, and launch a seed
  every third round that bursts against ships.
- **Place human ships as enemies** lets you fight the Navy, Gatewrights or Order.
- **Tuning:** ships, weapons and terrain are in `data/space.json`, the rules in
  `scripts/space/space_battle.gd`, and the decks in `scripts/space/boarding.gd`. Tests: `tests/space_tests.gd` and
  `tests/fleet_smoke.gd`.

### Combat sandbox

**Combat sandbox** on the start screen opens a test bench for the battle layer
(also runnable on its own: `scenes/combat_sandbox.tscn`, F6 in the editor).

- **Editing:** pick a scenario (Raider defence, Bloom purge, Vashari strike, Air raid,
  Empty field) or start from scratch. Pick a brush on the left and left-click
  or drag on the grid to paint terrain or place units for any side;
  right-click removes a unit. Order squads get the specialist picked under their
  brushes. Random terrain, resize, and save/load one layout.
- **Battle:** Start battle. The Order and Levy move first. Left-click a unit to see
  where it can move (blue) and which enemies it can attack (red ring, labelled
  with the figures it would kill, ✕ if it would wipe them out); right-click a
  cell to move there or a target to attack. Squads with a Strainkeeper heal a green-ringed ally on
  right-click. Space ends the turn. The AI plays the enemy by default; tick the
  second box to let it play your side too, or untick the first to play both
  sides by hand. "Back to editing" restores the layout.
- **Range and status:** the amber outline is the selected unit's weapon range
  (any unit's, enemies too), with cells it has no
  clear shot at darkened; point at a blue
  cell to see its range from there. The strip under a unit that has moved but
  not yet attacked turns amber if somebody is in reach, light grey if not. Units that are
  done go dark.
- **Rules (Advance Wars-like):** every unit is a squad of figures sharing a
  health pool (vehicles come in squadrons of 4). Damage kills figures, and a squad
  hits only as hard as the share of figures it has left. A defender that
  survives strikes back at once with its remaining strength. Damage is mostly
  predictable: weapon power, cut by cover, armour, range and Vashari evasion,
  with ±10% luck. Small arms do 30% to vehicles; anti-vehicle weapons do full
  damage. Every attack does at least 1. Each unit moves once (8 directions, terrain move cost) and then
  attacks or heals once. Ranged attacks need a clear line of fire: ruins,
  walls and units of the shooter's own team (Order and Levy alike) block it.
  Indirect weapons fire over everything.
- **Pinning:** a unit next to an enemy who can fight in melee can only fight
  hand to hand, and shoots at nobody until it steps away. Tanks and artillery
  have no melee attack, so they neither pin nor are pinned; next to one, a unit
  uses whichever weapon hurts it more.
- **Cohort:** the Order fights in squads of 8 figures; a full 60-strong
  cohort is 7 squads plus the Captain and their retinue of 4 (Bloom purge and
  Vashari strike field one). A Captain gives their own squads within 2 cells
  +15% damage. Each warrior has 6 health (scouts 5, the Captain's retinue 12),
  and Oathbreakers are as hardy as the warriors they once were. The Levy brings platoons of 25 frail troopers and squadrons of
  4 vehicles.
- **Veterans** (25 years of service or 10 kills) hit harder. A squad of nothing
  but veterans does 20% more damage, and a mixed one its share of that, set as
  it takes the field. This counts in sieges and in boardings you fight out. A
  boarding left to chance only counts squads. The bonus is `veteran_bonus` in
  `data/combat.json`.
- **Morale:** raiders at half strength and Vashari down to a third lose their
  nerve. Unless they see a good trade, they run for their own side, top or
  bottom edge under a white flag, and leave the field on the turn after they
  reach it. Once running they never rejoin the battle, but
  cornered, they fight. The Bloom never flees, nor do the Order and
  the Levy. The breaking point is `breaks_at` in `data/combat.json`.
- **Flyers** cross any terrain, but never get cover. Ground melee and indirect
  weapons can't hit them, walls don't hide them, and small arms do 30%
  to them (45% for the Order's), anti-vehicle weapons 60%. Spitcaps, Seeker
  rifles, Autocannons and Marksman rifles are anti-air and do full damage. **Levy gunships** hit everything on
  the ground hard and break easily. **Vashari skimmers** can split their move
  around their attack: strike, then slip away. Raiders and Vashari left with
  nobody they could ever harm flee.
- **Levy flak batteries** outrange and shred flyers, and do little to anyone
  else. **Bloom drifters** hang low: they grapple whatever is next to them, on
  the ground or in the air, and infantry can strike back at them. They shed
  spores on every cell around them each turn, and once more when they burst.
- **Stormcraft** are the Order's gunships and carry one squad. A squad next to
  one boards by right-clicking it, which ends its turn. The craft can set it
  down on a free cell beside it at any point in its own turn: right-click an
  amber cell, which show up once it has flown or with "Set down squad". A squad
  that lands can attack at once, unless it boarded that same turn. If the craft
  is shot down, half the squad aboard is lost, or all of it over walls or water.
- **Cover** cuts ranged damage. A unit larger than one cell only gets as much as
  its most exposed cell; the unit panel shows what it gets where it stands and
  on a cell it could move to.
- **Vehicles** cover 2×2 cells and cannot squeeze through one-cell gaps. **Levy
  artillery** fires indirectly over walls at range 5 to 20, cannot fire after
  moving, and is never counterattacked.
- **Bloom spores** choke anyone not Vael-bonded, heal the Bloom, and spore
  nodes spread them every turn. Bracketback brutes, its shock troops, are tough,
  hit hard hand to hand and burst into spores when wiped out. Spitcap gunners
  spit acid from an arm grown into a gun. Cannoncaps are living artillery whose
  spore balls also leave spores where they land.
- **Looks:** squads are drawn as groups of figures in their side's colour, each
  unit type with its own drawing; the fallen leave dark marks. Your side faces
  right, the enemy left. Drawings are SVG files in `assets/units/`, named after
  the unit's id in `data/combat.json`. Pure magenta (`#ff00ff`, light `#ff80ff`,
  dark `#800080`) marks the parts that take the side's colour. A unit type
  without a drawing falls back to its race's plain shape. The ground is
  `shaders/battlefield.gdshader`; in a siege it takes the world's land colours.
- **Animations:** units walk their path, then shots, blows and casualties play
  out one after another. Clicking the field skips ahead; "Show animations" turns
  them off. A weapon's `effect` in the data files picks how its shots look.
- **Tuning:** every unit and terrain number lives in `data/combat.json`.

### Battles in orbit

- **Enemy fleets:** every threat has ships over the world, shown on the map to the
  left of it. The fleet grows when the threat passes 40, 60 and 80. Destroyed
  ships don't come back, and damaged ones stay damaged.
- **While they hold the orbit** no cohort can land, board a ship or join a siege
  from orbit. Cohorts already on the ground can still fight.
- **Arrival:** when your ships meet a fleet, the game shows both sides and the
  odds, from trial battles the AI fights in the background. Fight it yourself,
  autoresolve it, or keep your distance. "Fight for the orbit" on the world card
  asks again, once a month at most.
- **The battle** follows the rules of the fleet sandbox. To retreat, take a ship to
  the marked left edge and press **Leave the battle** before it fires. If the enemy
  still holds the orbit at the end, ships that got away fall back to the world they
  came from.
- **Boarders** are the squads of the cohorts aboard, with their planned makeup and
  weapons. Any of them can be picked, but no more at a time than the ship has boats
  or pods for. A ship with nobody aboard can't board, and is easier to take.
  Captured ships go to the Navy after the battle, for a bounty in credits set by
  their size and by whose ships they are (`bounties` in `data/space.json`).
- **Losses:** when a ship is lost, about half the warriors aboard reach the world
  below. Squads holding a captured ship are safe on it.
- **The Levy's guns:** worlds of 800, 1500 and 2500 million people have one, two and
  three orbital guns. They fire at the end of each of your turns, and at the fleet
  every month. A siege wears the garrison down and silences them.
- **After it:** ships in a clear orbit, yours or the Navy's, keep raiders and Bloom
  from growing, but not the Vashari. With the orbit clear, a garrison at half strength or more beats back
  a threat under 25 on its own.
- **Tuning:** fleets (`threat_fleets`, `threat_levels`) and guns (`batteries`) are in
  `data/space.json`, the rest at the top of `scripts/core/game_state.gd`. Tests:
  `tests/run_tests.gd` and `tests/orbit_smoke.gd`.

### The Navy in the campaign

- **Squadrons:** three squadrons of a cruiser and two frigates are based at Halveth,
  Brasshollow and Dunmarrow, and a battleship group at Sorrowgate only leaves for
  threats of 70 or more. The map shows where each is going and when it
  arrives. The Fleet page lists them under Concord Navy.
- **What they do:** they travel to threatened worlds, clear the orbit and hold it,
  but can't land. Populous worlds on the gates come first. A squadron attacks the
  month after it arrives, and only a fleet it can beat; against bigger ones, two go
  together. Damaged ones go home for repairs, and lost ships take months to replace.
- **Side by side:** if you meet at a world, the Navy fights beside you, and you
  command its ships too. They carry no boarders. Under 40 opinion it won't.
- **Calling:** at 50 opinion or more, "Call the Navy" on a world's card brings the
  nearest free squadron, and a second if one isn't enough, for 4 opinion.
- **New threats** appear about every seven months in a Troubled Reach.
- **Tuning:** squadrons are in `data/navy.json`, their behaviour at the top of
  `scripts/core/navy.gd`.

### Sieges in the campaign

- **Arrival:** any world with an active threat is under siege. When a cohort
  arrives over one with a clear orbit, the game asks whether to deploy, autoresolve
  or wait, and shows the odds and which other ships are on their way there. "Fight
  the siege" on the world card asks again at any time.
- **Autoresolve** sends every squad in, with the AI on both sides.
- **Deployment:** every fit warrior of the cohorts there (in orbit or on the
  ground) musters into squads by its cohort's makeup. Left-click a squad, then
  right-click a blue cell in the landing zone; right-clicking a squad holds it in reserve, out of
  danger. Squads aboard a ship with drop pods can also land on any amber cell.
  The Levy garrison deploys on its own. Bigger
  worlds have a bigger garrison; tiny or disloyal ones have none.
- **Battle:** same rules as the sandbox. You command the Levy too once the
  battle starts. The size of the threat sets the size of the enemy force.
- **Outcome:** missing figures become named dead and wounded, and kills are
  credited. Victory lifts the siege. If you lose or withdraw, the threat shrinks
  by the share of the enemy you destroyed; those who fled count as alive. Levy losses last until the world has
  been at peace for a while. One battle per world per month.
- Cohorts left on the ground at a threatened world still push the threat back
  every month and sometimes take losses, without a battle.
- **Tuning:** enemy forces and the battlefield are in
  `scripts/combat/battle_presets.gd`, casualty rules at the top of
  `scripts/core/game_state.gd`, garrisons in `scripts/core/world.gd`.

## Project layout

| Path | What it holds |
| --- | --- |
| `data/sector.json` | Worlds, lanes and starting threats. Edit this to change the map. |
| `scripts/core/` | Game rules with no UI: `game_state.gd` runs the monthly turn and holds the balance numbers at the top; `save_system.gd` handles save files. |
| `scripts/ui/` | Setup screen, game screen (banner, pages, world card), Escape menu and the sector map drawing. |
| `data/combat.json` | Unit types, terrain types and hit-chance rules for battles. |
| `scripts/combat/` | Battle rules with no UI: grid, units, attacks, turns (`battle.gd`), the AI and sandbox scenarios. |
| `assets/` | SVG drawings of units and terrain. Keep their `.import` files on "keep": `scripts/ui/sprites.gd` reads them as text to recolour them. |
| `tests/` | Headless tests. |

## Tests

```sh
godot --headless --path . --import            # first time only, registers classes
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/ui_smoke.gd
godot --headless --path . -s tests/hq_tests.gd
godot --headless --path . -s tests/combat_tests.gd
godot --headless --path . -s tests/sandbox_smoke.gd
godot --headless --path . -s tests/siege_smoke.gd
godot --headless --path . -s tests/orbit_smoke.gd
godot --headless --path . -s tests/army_smoke.gd
```
