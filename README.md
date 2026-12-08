# Petbook

A hunter pet spellbook and planner for WoW Forever (`## Interface: 16001`). Petbook lists every pet ability and rank, shows which ones your pets know, and points to the creatures that teach the rest. It also shows the active pet's stat sheet, the pet families with their skins and 3D models, and a visual Build Planner. No libraries.

## Install

1. Quit the game.
2. Copy the `Petbook` folder to `World of Warcraft\_forever_\Interface\AddOns\` so that `AddOns\Petbook\Petbook.toc` exists.
3. Start the client and enable Petbook in the AddOns list.

Petbook is for hunters. A release zip contains only the `Petbook` folder.

## Opening the book

- The minimap button (drag it around the minimap edge), or the AddOns compartment entry.
- `/petbook` opens or closes the window.
- Escape closes it.

Other commands: `/petbook missing` prints how many ability and passive ranks you know, `/petbook clearpin` removes the map pin, `/petbook reset` resets the window position, `/petbook minimap` shows or hides the minimap button.

## The book

**Left page**

- Active pet: name, level, 3D model with a happiness icon, Experience, Loyalty and Training Point bars, and the stat sheet (General, Combat, Resistances). Resistance rows have the same tooltips as the Blizzard pet panel.
- Trained: the abilities and passives the pet has, highest rank first.
- Build Planner block with an **Open Planner** button, and a **Beast Training** button that opens the Beast Training window and closes it again when it is open. The button is hidden in combat.
- **Pet Families** button and the stable slots. Clicking a stable slot shows that pet's last recorded stat sheet.

**Right page**

- Tabs: All, Abilities, Passives and Family-Specific. **Every rank** lists each rank separately, and **Show unlearned** adds the ranks you do not know yet.
- Selecting an ability shows its rank, Training Point cost, minimum pet level and status, plus a Sources table: creature, family, level, zone and coordinates. Dungeon and battleground sources are labelled instead of given coordinates.
- Left-click an entry for its details, right-click to mark a rank known or unknown by hand.
- Clicking a creature opens its skin page.

**Pet families**

- The families list shows each family's role, diet, special ability and stat modifiers. It can be sorted by role.
- A family page shows its skins as a grid of 3D models, with an abilities box that reads "(X/Y Ranks Known)" for each ability the family learns. Drag a model to rotate it; the mouse wheel changes pages.
- A skin page shows the model, the zone map, the creatures that use the skin with their levels and coordinates, and the **Set Map Pin** button, which places a map waypoint.

**Build Planner**

A planning aid. It never trains anything. Choose abilities and ranks, see the Training Point cost against the pet's total, and save named builds to load or delete from the dropdown. It is not available in combat.

## How Petbook knows what you have

A rank counts as known when one of your pets has it in its spellbook, when the chat says you learned it, or when you mark it by hand. Marking a rank unknown overrides a pet sighting.

## Data

Abilities, ranks, Training Point costs, creatures, levels, zones and pins come from Petopia Forever, Bind on Forever and Wowhead Forever. Display IDs for the models come from the Forever client cache and foreverbeasts.com. Raid creatures are not included; dungeon creatures are.

`Data.lua` and `Families.lua` are generated files. The generators and test harness are not part of the addon.

Saved variables: `PetbookDB` (options, window position, minimap button) and `PetbookCharDB` (known ranks, pet snapshots, plans, saved builds).

## Footprint

No repeating timers. The 3D model frames are created once and reused; every model is cleared when its frame hides. The Build Planner and the zone map tiles are built on first use. Per-frame scripts run only while the family or skin page is showing (the slow model rotation), or while a model, scroll thumb or the minimap button is being dragged.

## Development

From the repository root: `luacheck Petbook` and `lua5.1 test/petbook_smoke.lua`. The smoke test runs the addon against a stubbed WoW API, so it checks logic and frame lifecycles, not rendering.

## Licence

MIT. See `LICENSE`.
