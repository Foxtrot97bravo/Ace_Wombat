# Ace Wombat — Special Weapons

**Status:** Pair 1 locked, Gorgon proposed  
**Naming:** AIM-style designation + mythical name. High numbers imply other designs exist.

## AIM-47 Hydra
High-agility, close-in heat missile.

| | |
|---|---|
| Per slot | 2 |
| Seeker | Heat, 60° cone |
| Motor | 1.5 s |
| Turn | 1.6× base missile |
| Range | 1.5–3 km |
| Blast | 60% of base |
| Lock loss | Leaves cone → lost for good |

**Use:** Win the merge. Bad at range.  
**Spoken:** “Aim-forty-seven Hydra”.

## AIM-112 Leviathan
Long-range radar missile.

| | |
|---|---|
| Per slot | 1 |
| Seeker | Radar, 25° cone |
| Motor | 6 s |
| Turn | 0.6× base missile |
| Range | 8–14 km |
| Blast | 140% of base |
| Lock loss | Notch, hard turn, or chaff |

**Use:** First shot at range. Useless inside 4 km.  
**Spoken:** “Aim-one-twelve Leviathan”.

## AIM-54 Gorgon
High-speed, mid-range radar missile.

| | |
|---|---|
| Per slot | 1 |
| Seeker | Radar, 35° cone |
| Motor | 4 s |
| Turn | 1.0× base missile |
| Range | 4–8 km |
| Blast | 110% of base |
| Lock loss | Notch, hard turn, or chaff |

**Use:** Reliable shot after the merge starts but before knife-fight range. Beats a turning Hydra on speed and a slow Leviathan on turn.  
**Spoken:** “Aim-fifty-four Gorgon”.

## Build order

- [ ] Add `aim47_hydra` and `aim112_leviathan` to `data/missiles/missiles.json` with the numbers above.
- [ ] Confirm both use the existing missile body (no new flight code).
- [ ] Add special-slot loader: chassis lists 1–2 special types; world spawns them on reserved rails.
- [ ] Wire special fire to a separate button that does not consume the base magazine.
- [ ] Empty special slot starts its own reload (base reload × 1.5 until chassis times are set).
- [ ] Test: Hydra turns harder and dies sooner than base; Leviathan reaches farther and turns less.
- [ ] Test: Hydra loses lock outside 60°; Leviathan loses lock on notch / chaff / hard turn.
- [ ] Test: special fire does not touch base magazine count.
- [ ] Update True Star “Meaningful missiles” row with AIM-47 Hydra (2) and AIM-112 Leviathan (1).
- [ ] HANDOFF: Pair 1 locked. Next pair when ready.

## Open

- [ ] Exact special reload time per chassis.
- [ ] Leviathan: lock-on after launch, or lock required before fire.
- [ ] Rail positions for specials on each airframe.
