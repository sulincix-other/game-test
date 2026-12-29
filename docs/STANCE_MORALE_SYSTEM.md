# Wars of Zurna — Stance & Morale System Documentation

## Overview

The stance and morale system provides deep unit behavior control and tactical feedback without compromising server authority.

- **Stances** (AGGRESSIVE, DEFEND, PATROL, HOLD) control how units acquire targets and move
- **Morale** (0–100 scale) affects unit performance via speed/damage penalties and state transitions
- **Formation bonuses** improve grouped unit effectiveness
- **Tactical modifiers** layer morale, formation, and stance into coherent unit behavior

## Stance System

### Four Core Stances

| Stance | Behavior | Acquisition Radius | Leash Radius | Use Case |
|--------|----------|-------------------|--------------|----------|
| **AGGRESSIVE** | Pursue targets aggressively; no movement limit | 8.0 m (default) | 0 m (unlimited) | Offensive pushes, raid parties |
| **DEFEND** | Protect an anchor point; return if separated | 8.0 m (default) | 6.0 m (default) | Garrison, hold objectives, guard buildings |
| **PATROL** | Walk patrol route when idle; auto-engage targets | 8.0 m (default) | 10.0 m (default) | Map control, sentry duty |
| **HOLD** | Stay in place; retaliate only if attacked | 0 m (no auto-acquire) | 0 m (no chase) | Static defense, prevent aggression |

### Decision Modes

The `StanceController.decide()` method returns one of:
- **RETALIATE** – Engaging a unit that just attacked this unit
- **ENGAGE** – Acquired a new target within range
- **PATROL** – Moving to next waypoint (PATROL stance only)
- **RETURN** – Walking back to anchor (DEFEND stance when separated)
- **HOLD** – No target; idle
- **IDLE** – Invalid or unregistered unit

### Auto-Attack Eligibility

Only AGGRESSIVE, DEFEND, and PATROL stances allow auto-attack acquisition:
```gdscript
if CombatStance.allows_auto_attack(unit.stance):
    # Can acquire targets automatically
```

HOLD stance never auto-attacks; must receive explicit attack orders.

## Morale System

### State Machine

```
                    >=50
                (RECOVERY_THRESHOLD)
                     │
     STEADY ─────────┼─────────> ROUTED
      (45–100)       │          (0–20 until recovery)
        │            │            ├─ 80% move speed
        │            │            ├─ 50% damage
        ├─ 100% move │            └─ Cannot act
        ├─ 100% dmg  │
        └─ Can act   │            SHAKEN
                     │            (20–45)
                     └──────────── ├─ 95% move speed
                                   ├─ 90% damage
                                   └─ Can act
```

**Key thresholds:**
- `ROUT_THRESHOLD = 20.0` – Below this → routed
- `SHAKEN_THRESHOLD = 45.0` – Below this → shaken
- `RECOVERY_THRESHOLD = 50.0` – Routed units stay routed until they exceed this

**Hysteresis:** Once routed, a unit cannot recover to SHAKEN or STEADY until morale climbs to 50.0. This prevents rapid state flipping.

### Morale Recovery

**Out of combat** (no hostile units within detection range):
- Steady/Shaken: +2.0 morale per second
- Routed: +3.0 morale per second (faster recovery)
- Maximum: `DEFAULT_MORALE = 70.0`

**In combat** (any hostile unit engaged or nearby):
- No passive recovery
- Only event-based deltas apply

### Event Deltas (Default Table)

| Event | Delta |
|-------|-------|
| ally_died | -10 |
| leader_died | -20 |
| heavy_casualties | -12 |
| outnumbered | -8 |
| flanked | -8 |
| routed_ally | -5 |
| enemy_died | +6 |
| objective_captured | +10 |
| victory | +15 |

Custom amounts override defaults:
```gdscript
MoraleRules.apply_delta(current_morale, state, -25.0)  # Custom -25 delta
```

## Formation & Tactical Modifiers

### Formation Eligibility

A unit is "in formation" when it has 3+ nearby allies (default: within 8.0 m radius).

```gdscript
var is_grouped: bool = UnitStanceModifiers.is_in_formation(unit_id, ally_ids)
```

### Formation Bonuses

**Damage:** +8% per unit in formation
```gdscript
# Standalone: 1.0x
# In formation: 1.08x
```

**Defense (damage reduction):** +12% per unit in formation
```gdscript
# Standalone: 1.0x (100% damage taken)
# In formation: 1 / 1.12 ≈ 0.893x (89.3% damage taken)
```

**Morale:** +5 per nearby ally in formation (capped at +20)
```gdscript
# 1 ally: +5 morale
# 2 allies: +10 morale
# 3+ allies: +20 morale (capped)
```

### Stance Damage Modifiers

| Stance | Modifier | Reason |
|--------|----------|--------|
| AGGRESSIVE | +5% | Coordinated offensive push |
| DEFEND | 1.0x | Tactical focus on positioning |
| PATROL | -10% | Encounter penalty; not committed |
| HOLD | 1.0x | Static defense |

### Defend Position Bonus

Units in DEFEND stance protecting an owned building gain:
- **Defense:** +5% additional damage reduction
- **Morale:** +8 morale when at anchor

```gdscript
var defending_home: float = UnitStanceModifiers.get_tactical_morale_bonus(
    CombatStance.DEFEND,
    false,  # in_formation
    0,      # nearby_ally_count
    true    # defending_own_building
)
# Result: +8 morale
```

## Composite Modifiers

The `UnitStanceModifiers.get_full_modifiers()` function returns a comprehensive breakdown:

```gdscript
var mods: Dictionary = UnitStanceModifiers.get_full_modifiers(
    unit_id=1,
    stance=CombatStance.DEFEND,
    morale_value=65.0,
    morale_state=MoraleRules.STATE_STEADY,
    in_formation=true,
    nearby_ally_count=2,
    defending_own_building=true
)

# Results:
# - damage_multiplier: 1.0 × 1.08 (formation) × 1.0 (morale) = 1.08x
# - damage_taken_multiplier: (1/1.15) × (1/1.12) × 0.95 ≈ 0.74x (26% reduction)
# - movement_speed_multiplier: 1.0 (morale steady) × 1.0 (stance defend) = 1.0x
# - tactical_morale_bonus: +8 (defending building) + 10 (2 allies) = +18
# - can_act: true (steady morale)
```

## Readability & HUD Display

### StanceMoraleIndicators Helper

The `StanceMoraleIndicators` class provides readable UI labels without scene dependencies:

```gdscript
# Icons (emoji + symbol)
var stance_icon: String = StanceMoraleIndicators.get_stance_icon(unit.stance)  # "🗡️"
var morale_icon: String = StanceMoraleIndicators.get_morale_icon(morale_state)  # "✓"

# Labels
var stance_label: String = StanceMoraleIndicators.get_stance_label(unit.stance)  # "Aggressive"
var morale_label: String = StanceMoraleIndicators.get_morale_label(morale_state)  # "Steady"

# Status strings
var short_status: String = StanceMoraleIndicators.get_status_string(stance, morale_state)
# → "Defend/Steady"

var verbose: String = StanceMoraleIndicators.get_status_string_verbose(stance, morale_value, morale_state)
# → "Defend/Steady (75)"

# Tooltip with detailed breakdown
var tooltip: String = StanceMoraleIndicators.get_tooltip_text(
    "Militia #3",
    unit.stance,
    unit.morale_value,
    unit.morale_state,
    in_formation,
    nearby_allies
)

# Morale bar color (green → yellow → red)
var bar_color: Color = StanceMoraleIndicators.get_morale_bar_color(unit.morale_value)

# Penalty indicators
var penalties: String = StanceMoraleIndicators.get_penalty_indicators(morale_state)
# → "Cannot Act, -20% Speed, -50% Damage" (if routed)
```

### Color Scheme

| State | Color |
|-------|-------|
| Aggressive stance | Red |
| Defend stance | Blue |
| Patrol stance | Yellow |
| Hold stance | Gray |
| Steady morale | Green |
| Shaken morale | Yellow |
| Routed morale | Red |

## Authority & Networking

### Server Authority

All stance and morale state is owned by the server:
1. Client sends a stance change request (e.g., "cycle stance")
2. Server validates the request
3. Server updates the authoritative unit state
4. Server replicates the new stance/morale to all clients

**Example RPC contract:**
```gdscript
# Client → Server
func request_cycle_unit_stance(unit_id: int) -> void:
    # Server validates ownership and unit existence

# Server → Clients (after validation)
func replicate_unit_stance(unit_id: int, stance: StringName) -> void:
    # Clients update their local representation
```

### Replication Payload

Minimal delta:
```gdscript
{
    "unit_id": 1,
    "stance": &"defend",
    "morale_value": 65.0,
    "morale_state": &"steady",
}
```

Extended (for HUD display):
```gdscript
{
    "unit_id": 1,
    "stance": &"defend",
    "morale_value": 65.0,
    "morale_state": &"steady",
    "in_formation": true,
    "nearby_allies": 2,
    "defending_own_building": true,
    "damage_multiplier": 1.08,
    "damage_taken_multiplier": 0.74,
    "can_act": true,
}
```

## Testing

### Unit Test Coverage (24 tests)

- **Morale state transitions** (steady → shaken → routed, with hysteresis)
- **Morale recovery** (passive out-of-combat, in-combat stalls, routed is faster)
- **Morale event deltas** (ally_died, leader_died, victory, etc.)
- **Stance cycling** (AGGRESSIVE → DEFEND → PATROL → HOLD → AGGRESSIVE)
- **Stance controller** (register, set stance, cycle, decide mode)
- **Formation detection** (3+ unit threshold)
- **Stance damage modifiers** (AGGRESSIVE +5%, PATROL -10%, formation +8%)
- **Defense modifiers** (DEFEND stance, formation, structure defense)
- **Tactical morale bonuses** (grouped, defending own building)
- **Full modifier breakdown** (comprehensive morale state penalties)

Run:
```bash
SUITES="res://tests/unit/test_stance_morale_audit.gd" timeout 240 /path/to/godot --headless --path . --script res://tests/run_suites.gd
```

**Result:** 24/24 PASS

## AI Integration

### Decision Layer

The AI uses `StanceController.decide()` to generate unit behaviors based on stance:

```gdscript
var controller := StanceController.new()
controller.register_unit(enemy_unit_id, CombatStance.DEFEND, spawn_anchor)
var decision: Dictionary = controller.decide(
    enemy_unit_id,
    enemy_pos,
    hostile_candidates,
    aggro_radius,
    leash_radius
)
# → {"mode": MODE_ENGAGE, "target_id": 5, "move_destination": Vector3(...)}
```

### Morale-Aware AI

Future AI enhancements can check morale to:
- Retreat routed units to safety
- Reinforce shaken units with reserves
- Pursue separated/low-morale enemies
- Rally allies around high-morale heroes

## Performance Notes

- **Stance decisions:** O(n) where n = number of hostile candidates (typically 10–50)
- **Morale ticks:** O(1) per unit
- **Formation checks:** O(n*m) where n = unit count, m = nearby units (typically 3–10)
- **Modifier calculations:** O(1) per unit

Recommendation: Cache formation membership for 0.1–0.2 seconds to reduce redundant checks.

## Known Limitations

1. **Formation radius:** Currently fixed at 8.0 m; could be tuned per unit type
2. **Morale events:** Only tested with default deltas; custom events need manual verification
3. **AI awareness:** Current AI does not adjust strategy based on morale state
4. **Multi-relic:** Network ownership not yet modeled
5. **Wall/tower upgrade:** AI does not plan tower-upgrade sequences

## Future Work

- [ ] Morale buffs from relics and heroic presence
- [ ] Weather/event modifiers (rain -5%, moon +3% night damage, etc.)
- [ ] Mounted hero +25% incoming damage modifier (implemented data-only)
- [ ] Ranged hero +30% outgoing damage (implemented, needs AI awareness)
- [ ] Formation-based captain/leader unit that grants aura bonuses
- [ ] Retreat/regroup orders with morale-based compliance
- [ ] Network prediction/interpolation for smooth morale bar animation
- [ ] Advanced tactical AI aware of formation bonuses and morale state
