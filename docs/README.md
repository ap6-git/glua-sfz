# GLUA-SFZ documentation

These pages document GLUA-SFZ **0.8.5**. The site is built with MkDocs Material, but the source is ordinary Markdown, so you can also read and edit the files directly in the repository.

## Where to begin

- [Codebase overview](CODEBASE.md) explains which parts run on the client and which run on the server.
- [Creating an instrument](CREATE_INSTRUMENT.md) takes you from an SFZ definition to a playable instrument.
- [Importing MIDI files](IMPORT_MIDI.md) covers personal arrangements and server playlists.
- [Instrument API](API_REFERENCE.md) lists the loaders, methods, and common options.
- [SFZ support](SFZ_COMPATIBILITY.md) and [MIDI support](MIDI_COMPATIBILITY.md) explain the formats and the parts this version handles.
- [Networking](networking.md) explains how a performance reaches other players.
- [Troubleshooting](troubleshooting.md) collects the common setup and playback issues.

The examples describe the version in this archive. The included piano is a working example of the sampler, not a required base class for custom instruments. You don't need its model, bench, 88-key layout, or visual effects to build something of your own.
