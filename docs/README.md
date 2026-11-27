# GLUA-SFZ documentation

This folder contains the project documentation as ordinary Markdown files. You can read it directly on GitHub; no documentation generator or build step is required.

## Start here

1. [Project overview](CODEBASE.md) — how the addon is arranged and what runs on the client or server.
2. [Create an instrument](CREATE_INSTRUMENT.md) — prepare an SFZ definition and samples, load them, and play notes.
3. [Import and play MIDI files](IMPORT_MIDI.md) — use personal arrangements or configure a server playlist.
4. [Instrument API](API_REFERENCE.md) — public loader functions, methods, and options.
5. [Compatibility](SFZ_COMPATIBILITY.md) and [MIDI compatibility](MIDI_COMPATIBILITY.md) — supported subsets and known limitations.
6. [Networking](networking.md) — how instruments share performances with other players.
7. [Troubleshooting](troubleshooting.md) — common setup and playback problems.

The examples in these pages describe version **0.8.5**. Paths and behavior are based on the source in this archive. The included piano is a reference implementation; its model, bench, 88-key layout, and visuals are not requirements for custom instruments.
