# Reference piano

The included `sent_glua_sfz_piano` entity is a working example of the sampler integrated with a custom model. It is not the generic instrument template: it assumes a particular piano model, a bench, 88 key bones, and a piano-specific visual layout.

## Using the piano

Press **E** while looking at the piano to open its interaction menu. The available choices depend on whether a performer or server playlist is already active and on the player's permissions.

The reference piano supports:

- **Computer Keyboard** performance using the on-screen key legends. Shift selects the alternate note where the mapping provides one. TAB opens the performance menu while playing an arrangement or keyboard mode.
- **MIDI Controller** performance using an available local RtMidi input port. This requires the optional `gmcl_rtmidi` module.
- **Personal MIDI arrangements** selected from the client library at `garrysmod/data/glua_sfz/midi/`. Files are uploaded to the server for validation and scheduling. The upload limit is 1 MiB; accepted extensions are `.mid`, `.midi`, and `.dat`.
- **Server playlist** playback from `data_static/glua_sfz/midi/`, controlled by administrators.

The player is expected to remain seated while performing. Leaving the bench ends the performance and sends a MIDI reset to listeners.

## Server MIDI playlist

Place playlist files in:

```text
data_static/
└── glua_sfz/
    └── midi/
        ├── 01-example.dat
        └── 02-example.dat
```

The loader scans that directory for `.dat`, `.mid`, and `.midi` files and sorts the names. Files must be valid Standard MIDI Files supported by the server parser. Playlist file limits are 32 MiB, 50,000 events, and 30 minutes per arrangement.

## Personal MIDI library

Players add files to:

```text
garrysmod/data/glua_sfz/midi/
```

The client menu lists local `.mid`, `.midi`, and `.dat` files. Each file must be at most 1 MiB and must parse as a supported Standard MIDI File. It is uploaded in chunks to the server, which validates and schedules it; the personal upload is not saved into the server playlist directory.

The **Enable drum channel** option is stored clientside and defaults off. When enabled, channel 10 is included in that personal arrangement. This preference is separate from the server playlist drum filter.

## Server Utilities

Open **Utilities → Server → GLUA / SFZ Piano** as an administrator.

| Setting | Default | Effect |
|---|---|---|
| Automatically start server playlists on all pianos | Off | Newly spawned pianos start their playlist automatically. Existing pianos are updated when the setting changes. |
| Automatically disable MIDI channel 10 (drums) in server playlists | On | Filters channel 10 from server-managed playlist tracks. A change applies to the next track. |

Both settings are stored server-side using archived ConVars.

## Client visual settings

Open **Utilities → User → Piano Visualizer**. These options affect the local client unless noted otherwise.

| Setting | Default | Effect |
|---|---|---|
| Gradient mode | Horizontal | Selects horizontal, vertical, or velocity-based performer colors. |
| Gradient colors 1 and 2 | Blue and pink | Define the endpoints of the performer color gradient. |
| Scale glow intensity by note velocity | Off | Changes bloom intensity based on velocity, not the base note-overlay brightness. |
| Enable piano waterfall and note overlays | On | Shows moving waterfall notes and illuminated key-note overlays on this client. |
| Enable selective piano glow | On | Enables the selective bloom capture/composite pass. |
| Enable dynamic piano lighting | Off | Creates clientside dynamic lights around active keys. The UI warns that this is expensive. |
| Enable piano contact ripples and sparks | On | Draws brief effects when keys are struck. |
| Enable waterfall particles | Off | Adds small particles along visible waterfall notes. |

Disabling waterfall and note overlays affects only the local client's rendering. It does not stop MIDI playback or hide the visuals from other players.

## Performer-only audio and labels

The local performer receives a centered stereo mix. Other players retain world-relative spatial panning. Computer-keyboard legends are drawn only when the local player is the confirmed performer and the piano is in computer-keyboard mode.
