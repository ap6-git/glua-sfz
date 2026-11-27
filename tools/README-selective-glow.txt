glua-sfz selective glow, performer velocity response, and waterfall refinements
=============================================================================

What's included
---------------
- Selective bloom is generated from the piano's waterfall ribbons and key overlays only.
- The glow mask is temporarily drawn on the live scene framebuffer, then the original
  scene color is restored before post-processing. This lets the mask use the real scene
  depth buffer instead of an isolated render-target depth buffer.
- World geometry and opaque props/items in front of the piano should occlude the glow.
  The waterfall's existing special handling behind the piano itself is preserved.
- Each client can disable bloom independently in Spawnmenu > Utilities > User > Piano
  Visualizer. The toggle is local and is never sent to the server.
- Performer gradient colors retain independent alpha controls.
- A performer-owned toggle can scale bloom intensity by MIDI note velocity. The scale
  is linear (velocity / 127), affects bloom only, and does not dim the visible ribbons
  or key overlays.
- The waterfall has a configurable maximum height of 512 Source units, even when its
  world trace finds more open space above the piano.
- Black-key waterfalls use the raised black-key surface offset as a visibility threshold.
  Their timestamps and movement speed are unchanged; the lower portion is simply clipped
  until the ribbon reaches that height.

Settings page
-------------
Spawnmenu > Utilities > User > Piano Visualizer

PERFORMER SETTINGS
- Gradient color 1 and Gradient color 2: RGBA controls shared with listeners.
- Gradient mode: Horizontal, Vertical, or Velocity.
- Scale glow intensity by note velocity: harder notes glow more strongly for everyone.

CLIENT SETTINGS
- Enable selective piano glow: enables/disables bloom only on the local client.
- Enable dynamic piano lighting: creates two pooled Source dynamic lights per piano,
  one following the most recently struck held note below C4 (MIDI 60), and one following
  the most recently struck held note at or above C4. The lights are disabled by default
  because real world/model dynamic lighting can have a massive performance cost. They
  have a 128-unit radius, use smooth position/color transitions, and fade out quickly
  after their respective registers have no held notes.
- Enable piano contact ripples and sparks: draws a short-lived expanding ripple and five
  small motes at the center of the struck keytop. This is client-only, defaults to on,
  and is capped at 16 simultaneous bursts per piano.

Both new effects are client-side preferences and are never sent to the server. The
performer's velocity-glow setting can also scale the dynamic light brightness when enabled.

Waterfall height
----------------
The default cap is `self.Waterfall.MaxHeight = 512` in
`lua/entities/sent_glua_sfz_piano/cl_init.lua`. Change it there if the map or room
needs taller or shorter waterfalls. `TraceDistance` remains the maximum world trace
range; `MaxHeight` is the final visual cap.

Black-key start offset
----------------------
The visibility threshold is calculated from
`KeyOverlay.BlackSurfaceOffset - KeyOverlay.SurfaceOffset`, so it follows the existing
key-overlay tuning automatically. The ribbon's clock still starts at its original MIDI
NoteOn and NoteOff timestamps; no note timing is delayed.

Install
-------
Merge the included `lua/` directory into the addon, replacing the matching files.
The changed files are:
- lua/entities/sent_glua_sfz_piano/cl_init.lua
- lua/glua_sfz/cl_settings.lua
- lua/glua_sfz/sv_network.lua
- lua/glua_sfz/cl_bloom.lua

Testing note
------------
The Lua source was reviewed, but this environment cannot launch Garry's Mod or verify
rendering in-game. The bloom capture now uses the live scene depth buffer by design,
but the final result should still be checked in-game with world walls and props between
the camera and piano, as well as with the anti-aliasing settings normally used.


OPTIONAL WATERFALL PARTICLES
----------------------------
A client-only waterfall particle effect is available in Spawnmenu > Utilities > User > Piano Visualizer > Client Settings. It is disabled by default. Enable "Enable smaller, gently wandering waterfall particles" to show small gradient-colored motes drifting along active waterfall ribbons. The effect uses lightweight clientside sprites rather than a separate ParticleEmitter for every note, and it is capped at 40 live particles per piano. Disabling the option immediately clears the local particles.
