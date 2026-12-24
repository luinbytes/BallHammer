# Changelog

What's new. The first part of each section is for everyone; "Technical notes" is for developers.

## Unreleased

- BallHammer works with Darktide 1.14.3 again. Automatic companion orders no longer break aiming, and grenade warnings show up in multiplayer.
- Automatic companion orders now go only to enemies near your crosshair, or within 3 metres. Darktide 1.14 ignores orders for anything else.
- The squad list shows the new Sister Novitiate class as "Novitiate".
- Includes the July and August work that never reached `main`: the startup crash fix, steadier target locking, HUD animation with a setting to turn it off, and companion orders being off by default.
- The style named after Perkaholic now uses its new name, Black Balls 3.

### Technical notes
- Checked every hook, required module and called method against the 1.14.3 script mirror (`185d23f0`), compared with 1.11.7 (`47379fd`).
- `CompanionSpawnerExtension.companion_can_tag_order` is gone. The mod uses `has_any_spawned_companions` and the target's double-tag template.
- `FxSystem.rpc_start_template_effect` gained `effect_template_handler_lookup_id` before `buffer_index`.
- Units can hold several smart tags. The mod replaces the player's own threat tag and never repeats an active order, because repeating it cancels it.
- Merged `dev`, including the deferred `hook_require` hooks for `action_handler` and `action_shoot`.
- `hook_require` callbacks hook each file table once. DMF repeats the callback on every later `require`, which filled the chat with "Attempting to rehook active hook" warnings.
- Removing a horde or pickup marker now also releases its animation state.
- The smoke test workflow from `dev` now also runs for `main`.
- Synced the shared workflow files from luinbytes/workflow.
