# Ammunition feedback sounds

Open `res://sounds/sfx.tscn`, select the root node, and expand **Combat Cues**.
Each cue has a stream, volume, pitch variance, and cooldown.

| Cue | Plays when |
|---|---|
| `guard` | A Guard round resolves. Uses `guard_shot.ogg` |
| `counter` | The hunter or an enemy retaliates with Counter |
| `heal` | A Recovery round resolves. Uses `heal_shot.ogg` |
| `focus` | A Focus round resolves or a round uses the fallback profile. Uses `focus_shot.ogg` |
| `poison_round`, `burn_round` | A Poison or Burn round fires |
| `poison_apply`, `burn_apply` | Poison or Burn is applied outside its own round, or an existing status ticks |
| `shield_impact` | Block absorbs damage |

Attack rounds use **Weapons → ShotSfx** in the same scene.
