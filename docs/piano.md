# The reference piano

The `sent_glua_sfz_piano` entity is a complete example of GLUA-SFZ integrated with a specific model. It expects that model's key bones, a bench, an 88-key layout, and a matching visual arrangement. Those assumptions belong to the piano entity, not to the sampler API.

## Play the piano

Look at the piano and press **E** to open its interaction menu. The choices shown depend on whether someone is already performing, whether a server playlist is active, and what permissions you have.

The piano offers four ways to perform:

- **Computer Keyboard** — play using the legends shown on the keys. Shift selects the alternate note where the mapping defines one. Press **TAB** to return to the menu while in keyboard mode or playing an arrangement.
- **MIDI Controller** — play from a local RtMidi input port. This mode requires the optional `gmcl_rtmidi` module.
- **Personal MIDI arrangement** — choose a file from `garrysmod/data/glua_sfz/midi/`. The client uploads it for server-side validation and scheduling. Files must use `.mid`, `.midi`, or `.dat`, and personal uploads are limited to 1 MiB.
- **Server playlist** — play files installed under `data_static/glua_sfz/midi/`. Playlist controls are managed by administrators.

Stay seated while performing. Leaving the bench ends the performance and sends a MIDI reset to listeners.

## Server playlist files

Put playlist files in this directory on the server:

```text
data_static/
└── glua_sfz/
    └── midi/
        ├── 01-example.dat
        └── 02-example.dat
```

The loader looks for `.dat`, `.mid`, and `.midi` files and sorts them by filename. Each file must be a Standard MIDI File format supported by the server parser. The limits are 32 MiB per file, 50,000 events, and 30 minutes per arrangement.

## Personal MIDI library

Players put their own files here:

```text
garrysmod/data/glua_sfz/midi/
```

The in-game library lists local `.mid`, `.midi`, and `.dat` files. Each file must be no larger than 1 MiB and must use a Standard MIDI File format the parser supports. The client uploads the selected file in chunks; the server validates and schedules it, but does not save it in the server playlist directory.

The **Enable drum channel** option is stored on the client and is off by default. Turn it on to include channel 10 in that personal arrangement. It has no effect on the server playlist's separate drum filter.

## Server controls

Administrators can find the piano's server settings under **Utilities → Server → GLUA / SFZ Piano**.

| Setting | Default | Effect |
|---|---|---|
| Automatically start server playlists on all pianos | Off | Newly spawned pianos start their playlist automatically. Existing pianos are updated when the setting changes. |
| Automatically disable MIDI channel 10 (drums) in server playlists | On | Filters channel 10 from server-managed playlist tracks. A change applies to the next track. |

Both settings are stored server-side using archived ConVars.

## Client visual settings

The local visual controls live under **Utilities → User → Piano Visualizer**. They affect the client where they're changed.

| Setting | Default | Effect |
|---|---|---|
| Gradient mode | Horizontal | Chooses horizontal, vertical, or velocity-based performer colors. |
| Gradient colors 1 and 2 | Blue and pink | Set the two ends of the performer color gradient. |
| Scale glow intensity by note velocity | Off | Changes bloom intensity with velocity, not the base note-overlay brightness. |
| Enable piano waterfall and note overlays | On | Shows moving waterfall notes and illuminated key overlays on this client. |
| Enable selective piano glow | On | Enables the selective bloom capture/composite pass. |
| Enable dynamic piano lighting | Off | Creates clientside dynamic lights around active keys. The menu warns that this is expensive. |
| Enable piano contact ripples and sparks | On | Draws short-lived effects when keys are struck. |
| Enable waterfall particles | Off | Adds small particles along visible waterfall notes. |

Turning off the waterfall and note overlays changes only the local rendering. It doesn't stop MIDI playback or hide the effects from other players.

## Performer audio and key labels

The performer hears a centered stereo mix. Other players hear the piano with world-relative spatial panning. Keyboard legends are drawn only for the confirmed local performer when the piano is in computer-keyboard mode.
