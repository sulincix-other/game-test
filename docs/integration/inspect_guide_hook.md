# InspectCompanion Hook — Applied

`InspectCharacterGuide` is now wired into `InspectContentBuilder`. Applied after
HERO-RPG committed `01f3f34`; `InspectHeroRpgPages` progression/relic sections
remain intact ahead of the guide sections.

## Applied changes (`scripts/presentation/ui/inspect_content_builder.gd`)

1. End of `_unit_extra_sections(definition, target)`, before `return sections`:

```gdscript
	sections.append_array(InspectCharacterGuide.build_unit_guide_sections(definition.unit_id, definition, target))
```

2. In `_build_hero(hero_id, target)`, immediately after the `recall` section is
   appended and before `var display_name`:

```gdscript
	sections.append_array(InspectCharacterGuide.build_hero_guide_sections(hero.hero_id, hero, target))
```

Builder line count after the hook: 986 (budget 1000).

## Resulting section order

- Unit page: selection (optional), training, combat, bonuses/naval bonus/
  abilities/worker_stats/drill (as applicable), `guide_actions`,
  `guide_training`, `guide_counters`, `guide_counter_tips`, `guide_upgrades`.
- Hero page: selection (optional), identity, progression (HERO-RPG), relics
  (HERO-RPG), combat, abilities, recall, `guide_actions`, `guide_counters`,
  `guide_counter_tips`, `guide_upgrades` (merged: level/XP table and owned-relic
  state stay in HERO sections; guide upgrades cover relic effect choices, aura
  synergy, army technologies and recall).

No changes were made to `inspect_hero_rpg_pages.gd`. No duplicate section ids
and no duplicate "HOW TO UPGRADE & IMPROVE" heading on hero pages.
