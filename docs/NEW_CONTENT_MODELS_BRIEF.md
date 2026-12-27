# New Content Model Brief — 32 New Detailed Models (total 72 keys)

For the models agent follow-up after the current beauty pass + after roster/naval/resource contracts define final IDs. All rules as before: primitive-only Node3D/MeshInstance3D, PlaceholderPalette cached materials (add new cached colors/materials as needed), team accents MUST use team-blue palette materials (`team_blue`, `team_blue_dark`, `team_blue_light`) so `TeamColorApplier` recolors them, base on y≈0, front +Z, deterministic, no scripts/physics/external assets, keep each model ~30–100 parts, detailed and readable at RTS zoom + gallery close-up.

## 20 new character/unit models (keys = ids)

Feudal:
- `unit.rogue` (unit, h≈1.9): lean hooded duelist, dark leather hood/cloak, face scarf, twin curved daggers, belt pouches, soft boots, blue sash accent; narrow agile silhouette.
- `unit.mercenary` (unit, h≈1.95): battered kettle helm, patched gambeson, round buckler with boss, falchion/arming sword, bedroll pack, blue armband/pennant.
- `unit.slinger` (unit, h≈1.85): light tunic, headband, swinging sling (cord + leather pouch + stone), bandolier of stones, small buckler; rangy pose.
- `unit.horse_archer` (unit, h≈3.0): light steppe horse (between scout and cavalry size), fur-trimmed cap, recurve bow + quiver, blue horse blanket, saddle bags.
- `unit.pikeman` (unit, h≈3.2 incl. pike): very long pike with leaf blade & pennant, kettle helm, padded jack, shoulder plates, blue tabard; orderly reach silhouette.

Castle:
- `unit.marksman` (unit, h≈2.05): elite longbowman, tall yew longbow nearly body height, hooded cloak with brass pauldron, quiver with fletched arrows, bracer, blue cloak clasp.
- `unit.knight` (unit, h≈3.35): armored warhorse with blue caparison & gold trim, full-plate rider with plumed great helm, lance or longsword + heater shield with emblem, saddle blanket.
- `unit.royal_guard` (unit, h≈2.35, broad): tower shield with blue/gold emblem, crested close helm, heavy half-plate + blue cape, war sword/mace, armored skirt.
- `unit.battle_mage` (unit, h≈2.3 incl. hat/staff): robed caster, pointed hood, tall staff with glowing blue crystal (emissive), rune-trimmed robes, scroll/book belt, shoulder mantle.
- `unit.alchemist` (unit, h≈1.95): leather apron, round goggles, backpack rack with glowing green/orange flasks & tubes, bandolier vials, satchel, short staff/ladle.
- `unit.trebuchet` (siege, h≈3.3, long): big timber A-frame, throwing arm with counterweight box, sling pouch with stone, winch drum, spoked wheels, iron braces, blue pennant; unmistakable giant arm silhouette.
- `unit.battering_ram` (siege, h≈2.6, long): wheeled timber frame, sloped plank roof covered with hides/shields, suspended ram log with iron ram-head, chains/ropes, blue banner.
- `unit.fire_thrower` (siege, h≈2.05): brass pump apparatus, twin oil tanks/cauldron backpack, nozzle pipe with pilot flame bucket (warm emissive), leather heat apron, big mitts, blue armband.

Imperial:
- `unit.paladin` (unit, h≈3.55): ornate barded warhorse (blue caparison, gold trim), winged/crested great helm, glowing gold/blue blessed blade or warhammer (emissive accents), long cape, halo-like gold detail; premium hero-tier silhouette.
- `unit.champion` (unit, h≈2.55, broad): towering armored duelist, horned/winged helm, massive greatsword/greataxe, layered pauldrons, lion/blue cape, gold filigree, trophy chains.

Ships (naval; base y≈0 at waterline; hull length along +Z; keep within ~0.9–1.5 m beam, 2.4–4.6 m length):
- `unit.fishing_boat` (h≈1.8): small clinker wooden boat, single mast with patched cream sail, nets, creels/crates, oars, blue pennant.
- `unit.war_galley` (h≈2.9, len≈4.0): longship, row of round shields along rail (blue/steel), beast-head prow, square blue-striped sail, oar banks, raised archer platform.
- `unit.ram_ship` (h≈2.4, len≈3.5): reinforced iron-banded hull, heavy iron ram head at prow, stout mast/short sail, boarding hooks & ropes, blue shields.
- `unit.fire_ship` (h≈2.2, len≈3.0): low sleek hull, bow braziers/pitch pots with orange emissive flames, small lateen sail, oil casks, blue trim.
- `unit.flagship` (h≈4.0, len≈4.6): large ornate longship, tall mast with big blue sail + gold emblem, stern castle, flag poles, shield row, carved figurehead, braziers.

## 7 new building models (structures; visual XZ must fit footprint*0.5+0.25; height 2.8–7.6)

- `building.market` (footprint 2.6): open timber stall pavilion, striped red/gold awning, produce baskets, crates/barrels, hanging scale, coin chest, blue pennant; h≈3.0.
- `building.tavern` (2.8): two-story timber-framed inn, warm emissive windows, hanging mug sign, stone chimney, barrels/benches outside, blue banner; h≈4.2.
- `building.siege_foundry` (3.2): open forge shed with heavy crane beam, timber stocks, iron piles, half-built siege wheel/frame, glowing furnace (emissive), anvil, tall chimney; h≈4.6.
- `building.command_post` (3.0): stone-and-timber war hall/keep, crossed swords emblem, blue war banners, notice board, braziers, armor rack, stairs; h≈5.2.
- `building.university` (3.0): stone hall with tall arched warm-glow windows, observatory tower/dome with astrolabe, pillars, books/scroll motifs, blue banners with gold star; h≈5.8.
- `building.grand_bastion` (2.4, upgrade-only): massive fortified tower taller than ballista tower (h≈6.8–7.3), thick stone base, double battlement/brass ballistas, gold/blue banners, braziers, iron-banded gate, corner turrets (≤0.3 overhang).
- `building.dock` (footprint 2.8×2.0): wooden pier extending forward (+Z, overhang ≤0.35 allowed) with plank deck & mooring posts, shore-side boathouse/crane, nets/floats/crates/barrels, rope coils, blue pennant; h≈3.2.

## 5 new resource models (structures; h 0.7–2.2, footprint ≤ ~1.6; existing wood/stone/gold keep keys)

- `resource.berry`: leafy bush cluster with red/purple berry dots, white blossoms, small basket; h≈1.2.
- `resource.sheep`: fluffy cloud-like wool sheep with dark face/legs & curled horns (maybe lamb beside), gentle pose; h≈1.0–1.2.
- `resource.deer`: slender antlered deer, spotted coat, alert raised head; h≈1.6–1.8.
- `resource.boar`: stocky dark bristled boar with tusks, snout, mane ridge; h≈1.0–1.2.
- `resource.fish`: cluster of leaping silver-blue fish over stylized ripple rings/splash (reads on water); h≈0.8.

## Tree chopping addendum (follow-up round; see `docs/TREE_CHOPPING_CONTRACT.md`)

> **UPDATED by `docs/FOREST_AND_SCALE_CONTRACT.md`** — 4 choppable tree species instead of one generic `resource.tree` (no generic key; empty variant falls back to pine):
- `resource.tree_pine` ("Pine Tree"): tall conifer 5.4–6.4 m, thick barked trunk with axe notch/cut wedge + blue ribbon marker at base, 4–5 layered bough tiers, dark blue-green; footprint ≤ 1.4.
- `resource.tree_oak` ("Oak Tree"): broad sturdy oak 4.8–5.6 m, massive gnarled trunk (axe notch + blue ribbon), wide rounded multi-lobe canopy (3–5 canopy chunks), warm rich green; crown footprint ≤ 1.9 (wider canopy allowed, trunk ~0.5).
- `resource.tree_birch` ("Birch Tree"): slender pale white-barked birch 4.6–5.4 m, dark bark flecks, airy light-green canopy clusters, axe notch + blue ribbon; footprint ≤ 1.2.
- `resource.tree_maple` ("Maple Tree"): autumn maple 4.9–5.7 m, warm orange/red/gold crown chunks, sturdy trunk with notch + ribbon; footprint ≤ 1.6.
  All 4: clearly read as choppable resources (base ribbon/axe mark) AND look like real forest trees at RTS zoom; distinct silhouettes from each other, from decorative pines and from the log-pile `resource.wood`; base y≈0, front +Z, ~35–90 parts.
- `resource.stump` (cosmetic felled stump, "Stump"): cut trunk stump ≈ 0.45–0.6 m high, pale rings on top, bark sides, a couple of wood chips; footprint ≤ 0.7.
- Keys: STRUCTURE_KEYS 29→34 (4 tree species + stump), total **77**; `content_gallery` adds them to the Resources section (re-space as needed, no overlaps); tests updated (key lists, heights policy resources 0.7–2.2 except trees 4.4–6.6, distinct signatures, gallery fit, footprint fit). `resource.wood` stays the small log-pile stack ("Wood Stack" display name handled by core).
- Also part of the follow-up: object scale pass per `docs/FOREST_AND_SCALE_CONTRACT.md` (screenshots + size corrections across all models).

## Gallery & tests

- `PlaceholderModelFactory`: CHARACTER_KEYS 23→43 (4 heroes + 34 units incl. 5 ships), STRUCTURE_KEYS 17→29 (21 buildings + 8 resources), total 72 keys; display names for all; `content_gallery.gd` sections: Heroes, Units, Ships, Buildings, Resources with clean labels (no overlaps at 1600×900), fit test; `test_content_models.gd` updated key lists/counts, dimension/silhouette constraints (units 1.8–3.6; ships may share character bounds policy — document; buildings 2.8–7.6; walls unchanged; resources 0.7–2.2), 72 distinct signatures, silhouette checks for new signature models (knight/paladin/champion/trebuchet/ram/flagship/dock/grand_bastion etc.), team accent recolor remains ≥1 mesh where palette accents exist.
- New content tests must stay green with roster/naval/resource data.
