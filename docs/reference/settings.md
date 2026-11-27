# Settings reference

The reference piano keeps player-facing visual options and server playlist options in separate Utilities menus. Client settings affect only the player who changes them; the playlist settings are stored on the server and are intended for administrators.

## Client ConVars

Find the visual controls under **Utilities → User → Piano Visualizer**.

| ConVar | Default | Description |
|---|---:|---|
| `glua_sfz_gradient_mode` | `0` | `0` horizontal, `1` vertical, `2` velocity. |
| `glua_sfz_velocity_glow` | `0` | Scale performer bloom intensity by note velocity. |
| `glua_sfz_dynamic_lighting` | `0` | Enable clientside dynamic lighting around active keys. |
| `glua_sfz_contact_effects` | `1` | Enable key contact ripples and sparks. |
| `glua_sfz_waterfall_particles` | `0` | Enable waterfall particles. |
| `glua_sfz_performance_visuals` | `1` | Enable waterfall notes and illuminated key overlays. |
| `glua_sfz_bloom_enabled` | `1` | Enable selective piano glow. |
| `glua_sfz_enable_drum_channel` | `0` | Include channel 10 when uploading a personal MIDI arrangement. |
| `glua_sfz_gradient_color1_r/g/b/a` | `80/190/255/255` | First gradient color. |
| `glua_sfz_gradient_color2_r/g/b/a` | `255/110/190/255` | Second gradient color. |

`glua_sfz_performance_visuals` is the main switch for the local waterfall and illuminated note overlays. Set it to `0` to hide those elements without muting the instrument or changing network playback.

## Server ConVars

Administrators can find these controls under **Utilities → Server → GLUA / SFZ Piano**.

| ConVar | Default | Description |
|---|---:|---|
| `glua_sfz_autoplay_on_spawn` | `0` | Automatically enable server playlists on pianos. |
| `glua_sfz_auto_disable_drum_channel` | `1` | Filter channel 10 from server playlist arrangements. |

Both ConVars are created with `FCVAR_ARCHIVE`. The Utilities panel is the intended way to change them; the server stores their values across restarts.
