# Importing and playing MIDI files

GLUA-SFZ can play MIDI files in two ways. A player can choose a file from their own Garry's Mod data folder, or an administrator can maintain a playlist on the server. Both workflows are handled by the server's Standard MIDI File parser; neither needs the optional `gmcl_rtmidi` module.

## Personal arrangements

A personal arrangement starts from a MIDI file on the player's machine. The client uploads it to the server for validation and scheduling, and the file is discarded after playback rather than added to the server playlist.

### 1. Add the file to your data folder

Put `.mid`, `.midi`, or `.dat` files in:

```text
garrysmod/
└── data/
    └── glua_sfz/
        └── midi/
            ├── arrangement.mid
            └── another-song.midi
```

The `glua_sfz/midi` directory is created the first time you open the piano's MIDI library. You can also create it yourself.

### 2. Choose the arrangement in-game

1. Walk up to a GLUA-SFZ piano and press **E**.
2. Choose a performance option that opens your personal MIDI library.
3. Select a file under **YOUR MIDI LIBRARY**.
4. Decide whether **ENABLE DRUM CHANNEL** should be on for this arrangement. It is off by default.
5. The piano seats you and uploads the file in chunks.
6. The server parses and schedules the arrangement. Other clients play it through their locally mounted soundfont.

When the arrangement ends, you stay seated and the piano shows the next-action menu. Press **TAB** during a personal arrangement to open that menu and choose another file or get up.

### 3. File format and upload limits

| Property | Requirement |
|---|---|
| Extension | `.mid`, `.midi`, or `.dat` |
| Format | Standard MIDI File format 0 or 1 |
| Timing | PPQN (ticks per quarter note); SMPTE timing is not supported |
| Size | 1 MiB maximum for personal uploads |
| Events | 50,000 maximum |
| Duration | 30 minutes maximum |
| Upload chunks | 48 KiB per chunk |

The extension doesn't determine the contents. A file named `song.dat` still needs to be a valid Standard MIDI File with an `MThd` header. Format 2 and SMPTE-timed files are rejected. SysEx payloads are skipped; only supported channel messages are scheduled. The [MIDI support page](MIDI_COMPATIBILITY.md) lists those messages.

Personal uploads are held in memory while the server parses and plays them. They are not written into `data_static/glua_sfz/midi/` and won't appear in the server playlist.

## Server playlists

A server playlist is useful when the same set of arrangements should be available to everyone. The server reads its files from the mounted `data_static/` directory.

### 1. Put MIDI files on the server

```text
data_static/
└── glua_sfz/
    └── midi/
        ├── 01-opening.mid
        ├── 02-interlude.mid
        └── 03-finale.mid
```

The loader uses the `GAME` search path, accepts `.mid`, `.midi`, and `.dat`, and sorts filenames alphabetically. Files are parsed the first time a playlist is loaded for a piano. A file the parser can't read is skipped and reported in the server console.

Server playlist limits are 32 MiB per file, 50,000 events, and 30 minutes per arrangement.

### 2. Start and stop playback

Use the piano's **E** menu. Administrators can start or stop the server playlist through the admin-only actions. A server-wide setting controls whether eligible pianos start their playlists automatically. Turning that setting off does not remove the manual start option.

There is a second server setting for channel 10. It is enabled by default, which means channel 10 is filtered from server playlist tracks. A change to this setting takes effect on the next track; it does not alter a track already playing.

## What happens to MIDI channel 10?

MIDI documentation numbers channels from 1 to 16, while the status byte stores the channel as a zero-based nibble. In that byte, MIDI channel 10 is channel value `9`.

- Personal arrangements have an **ENABLE DRUM CHANNEL** option. It is off by default, so channel-10 events are removed before scheduling unless the player enables it.
- Server playlists use a separate admin setting to filter channel 10. That setting is on by default.
- The personal and server settings are independent. Changing one does not change the other.

A file containing only channel-10 events will have no playable note or controller events left when the drum channel is filtered.

## MIDI files are not MIDI controllers

These are separate features:

| Workflow | Needs `gmcl_rtmidi`? | Source |
|---|---|---|
| Personal MIDI arrangement | No | Client `data/glua_sfz/midi/` |
| Server playlist | No | Server `data_static/glua_sfz/midi/` |
| Live hardware controller | Yes | MIDI device connected to the client |

The native module is used only for live input from a physical MIDI device. It is not part of MIDI-file import or playback.

## If something goes wrong

- **The library is empty:** check `garrysmod/data/glua_sfz/midi/` and make sure the file uses `.mid`, `.midi`, or `.dat`.
- **The server rejects the file:** confirm it's a Standard MIDI File, not an audio file renamed with a MIDI extension.
- **The upload is too large:** personal uploads are limited to 1 MiB. Use a smaller arrangement, or put the file in the server playlist if that suits your setup.
- **The arrangement plays silently:** every listener needs the same compatible SFZ definition and samples mounted. A MIDI file contains events, not instrument audio.
- **The drums are missing:** enable the personal drum option, or ask an administrator to check the server playlist filter.
- **Standing up cancels the upload:** personal uploads belong to the current performer. Leaving the bench cancels that performance.
