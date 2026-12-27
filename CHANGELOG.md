# Changelog

What's new. The first part of each section is for everyone; "Technical notes" is for developers.

## Unreleased

- BallHammer works with Darktide 1.14.3 again. Automatic companion orders no longer break aiming, and grenade warnings show up in multiplayer.
- Automatic companion orders now go only to enemies near your crosshair, or within 3 metres. Darktide 1.14 ignores orders for anything else.
- Aim no longer targets things that aren't enemies, such as fly swarms, sand vortexes and the friendly Valkyrie. It also follows an enemy's visible body, so it shouldn't pull toward a spot where an enemy used to be.
- Aim skips enemies behind cover that the game's own aim assist can't see through, and enemies beyond your weapon's range.
- Added a **Sister Novitiate** options section with two settings, both off by default. **Whip Auto-Aim** turns to an enemy while you raise the whip. **Auto-Mark Specials** uses Faith to mark specials near your crosshair, and **Faith to Keep** sets how much it leaves you.
- Aim and automatic fire no longer interfere with the Novitiate's healing syringe. Triggerbot and rage no longer throw grenades or place abilities.
- Armor-aware aim understands blessed crossbow bolts and the melta.
- Rapid Fire leaves flame and melta weapons alone, because it only wasted ammo or cut the beam short.
- Auto Fire works with toggled aim down sights, and melee aim uses the weapon's full reach while you wind up.
- The squad list shows the new Sister Novitiate class as "Novitiate".
- Drawing is much cheaper, which should help fps in big hordes. Boxes still follow enemies every frame, and their shape now updates 8 to 30 times a second depending on distance. Pickups far outside your pickup distance no longer get a marker.
- Aim holds steady on an enemy's body when the head is just outside the aim circle, instead of letting go and grabbing it again.
- Text shadows on enemy and pickup names are slightly lighter, because each name is now drawn once instead of twice.
- Includes the July and August work that never reached `main`: the startup crash fix, steadier target locking, HUD animation with a setting to turn it off, and companion orders being off by default.
- The style named after Perkaholic now uses its new name, Black Balls 3.

### Technical notes
- Checked every hook, required module and called method against the 1.14.3 script mirror (`185d23f0`), compared with 1.11.7 (`47379fd`).
- `CompanionSpawnerExtension.companion_can_tag_order` is gone. The mod uses `has_any_spawned_companions` and the target's double-tag template.
- `FxSystem.rpc_start_template_effect` gained `effect_template_handler_lookup_id` before `buffer_index`.
- Units can hold several smart tags. The mod replaces the player's own threat tag and never repeats an active order, because repeating it cancels it.
- Armor Director positions come from skeleton nodes (`hit_zone_actors` and `Actor.node`) instead of `HitZone.hit_zone_center_of_mass`. Minion hitboxes are only active near a player, so a distant one can report an old position. This cause is inferred from the game scripts and not yet confirmed in play.
- The director skips the `afro` near-miss volume and the Beast of Nurgle `tongue`. Breeds with `is_untargetable` or faction `imperium` are never tracked.
- Line of sight first casts a statics ray with `filter_ray_aim_assist_line_of_sight`.
- Range caps come from the hit-scan, beam or shotshell template, or the live flame template. Projectile weapons keep the configured distance.
- Auto-Mark follows the game's double-tag flow and `dauntless_double_tag_settings`, and never replaces a live mark.
- Diagnostic logging now records each new aim lock with its breed, distance, position and the gap between hitbox and skeleton.
- Each ESP marker draws through one `logic` pass (`BallHammerDraw.collapse`) on fixed layers instead of one widget pass per line and text. The aim circle is one triangle pass with pre-blended colours.
- `Bounds.track` caches bone extents relative to the marker's own projected anchor and scales them by distance and FOV. Horde groups are rebuilt every 0.1 s.
- The tactical HUD uses retained drawing. Every visible change must go through `set_content` or `set_color`, which mark the widget dirty.
- Marker templates take their `max_distance` from the settings. Pickup markers are removed 25 m past the pickup distance and return within 15 m of it.
- Target scans sort enemies by their best possible score and stop once none can win. Fully hidden enemies are skipped for 0.1 s.
- In a simulated scene (90 horde enemies, 10 specials, 120 pickups) run on the game's own UI scripts with stubbed engine calls, engine calls fell from 5,777 to 1,969 per frame. This is not an in-game fps measurement.
- Merged `dev`, including the deferred `hook_require` hooks for `action_handler` and `action_shoot`.
- `hook_require` callbacks hook each file table once. DMF repeats the callback on every later `require`, which filled the chat with "Attempting to rehook active hook" warnings.
- Removing a horde or pickup marker now also releases its animation state.
- The smoke test workflow from `dev` now also runs for `main`.
- Synced the shared workflow files from luinbytes/workflow.
- Removed dead code, a finished compass research note and repeated test setup. The mod behaves the same.
