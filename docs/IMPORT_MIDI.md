# Importing and playing MIDI files

GLUA-SFZ supports two MIDI-file workflows:

- **Personal arrangements:** a player chooses a file from their own Garry's Mod `data/` folder while seated at a piano. The client uploads it temporarily; the server validates and schedules it for everyone listening.
- **Server playlist:** an administrator installs MIDI files in the server's mounted `data_static/` folder and starts playlist playback from the piano menu or enables the global auto-start setting.

These workflows use the server's Standard MIDI File parser. They do not require the optional `gmcl_rtmidi` module.

## Personal MIDI: import a file on your client

### 1. Copy the MIDI file into the data folder

Place `.mid`, `.midi`, or `.dat` files here:

```text
garrysmod/
└── data/
    └── glua_sfz/
        └── midi/
            ├── arrangement.mid
            └── another-song.midi
```

The `glua_sfz/midi` directory is created automatically when the piano's MIDI library is opened for the first time. You can also create it yourself.

### 2. Select it in-game

1. Walk up to a GLUA-SFZ piano and press **E**.
2. Choose a performance mode that opens the personal MIDI library.
3. Select a file from **YOUR MIDI LIBRARY**.
4. Choose whether **ENABLE DRUM CHANNEL** should be on for this arrangement. It is off by default.
5. The piano seats you and uploads the file to the server in chunks.
6. The server parses and schedules the arrangement. Other clients render it using their locally mounted soundfont.

When the arrangement finishes, the performer remains seated and is offered the next-action menu. Pressing **TAB** during a personal arrangement opens the arrangement menu, where the performer can choose another MIDI file or get up.

### 3. File requirements and limits

| Property | Requirement |
|---|---|
| Extension | `.mid`, `.midi`, or `.dat` |
| Format | Standard MIDI File format 0 or 1 |
| Timing | PPQN (ticks per quarter note); SMPTE timing is not supported |
| Size | 1 MiB maximum for personal uploads |
| Events | 50,000 maximum |
| Duration | 30 minutes maximum |
| Upload chunks | 48 KiB per chunk |

The extension does not change the file contents. A `.dat` file must still contain a valid Standard MIDI File with an `MThd` header. Format 2 and SMPTE-timed files are rejected. SysEx payloads are skipped; only the supported channel messages are scheduled. See [MIDI compatibility](MIDI_COMPATIBILITY.md).

Personal uploads are not written into the server playlist directory. The server holds the upload in memory for parsing and playback, then discards it.

## Server MIDI playlist

### 1. Install files on the server

Place MIDI files in the server's mounted `data_static` directory:

```text
data_static/
└── glua_sfz/
    └── midi/
        ├── 01-opening.mid
        ├── 02-interlude.mid
        └── 03-finale.mid
```

The server playlist loader reads this directory using the `GAME` search path. It recognizes `.mid`, `.midi`, and `.dat` files and sorts the filenames alphabetically. Files are parsed when the playlist is first loaded for a piano. Invalid files are skipped with a server console warning.

Server playlist limits are 32 MiB per file, 50,000 events, and 30 minutes of arrangement duration.

### 2. Start or stop playback

Use the piano's E interaction menu. Administrators can start or stop server autoplay using the admin-only actions shown there. A server-wide admin setting controls whether eligible pianos automatically start their playlists. When that global setting is disabled, the playlist can still be started manually.

The server has a separate setting to automatically filter channel 10 from server playlist tracks. It is enabled by default. Changing it applies to the next track rather than interrupting the current one.

## Drum channel (MIDI channel 10)

MIDI channels are numbered 1–16 in user-facing MIDI terminology, but the status byte stores channel values 0–15. Therefore channel 10 corresponds to status-byte channel nibble `9`.

- Personal MIDI has an **ENABLE DRUM CHANNEL** toggle, off by default. When off, channel-10 events are removed before playback.
- Server playlists have an admin setting to automatically disable channel 10, enabled by default.
- These settings are independent. The personal arrangement option does not change the server playlist setting.

If a file consists entirely of channel-10 events and drum playback is disabled, it will have no playable note/controller events after filtering.

## MIDI files versus live MIDI controllers

Importing a MIDI file is not the same as connecting a hardware MIDI controller:

| Workflow | Needs `gmcl_rtmidi`? | Source |
|---|---|---|
| Personal MIDI arrangement | No | Client `data/glua_sfz/midi/` |
| Server playlist | No | Server `data_static/glua_sfz/midi/` |
| Live hardware controller | Yes | MIDI device connected to the client |

The optional native module is only needed for live MIDI input. It is not involved in reading or uploading MIDI files.

## Troubleshooting

- **No files listed:** check the exact client path `garrysmod/data/glua_sfz/midi/` and use one of the accepted extensions.
- **File rejected as invalid:** confirm it is a Standard MIDI File, not an audio file renamed to `.mid`.
- **File is too large:** personal uploads must be 1 MiB or smaller. Use a smaller arrangement or the server playlist route if appropriate.
- **No sound:** make sure the clients have the same compatible SFZ definition and samples mounted. The MIDI file contains performance events, not instrument audio.
- **Drums are missing:** enable the personal drum toggle, or ask an administrator to review the server playlist drum-channel setting.
- **Upload stops when standing up:** the upload is tied to the active performer; leaving the bench cancels it.
