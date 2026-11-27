# GLUA-SFZ

GLUA-SFZ is an SFZ-based sample instrument engine for Garry's Mod. It plays samples on each client and uses the server to coordinate MIDI performances. The piano included with the addon is an example of how to build an instrument on top of the sampler; it is not the only way to use it.

These pages describe version **0.8.5**.

## Start using it

- [Installation](getting-started.md) — install the addon, gather the reference piano assets, and run the MkDocs site.
- [Your first instrument](quickstart.md) — load the supplied example definition and test notes from the client console.
- [Soundfont layout and authoring](soundfont-authoring.md) — organize samples and write a region map.
- [Creating an instrument](CREATE_INSTRUMENT.md) — build a custom clientside instrument from scratch.

## Learn how it works

- [Codebase overview](CODEBASE.md) — find the client, server, and entity code.
- [Runtime architecture](ARCHITECTURE.md) — follow a note from the MIDI event to the sample channel.
- [Networking](networking.md) — connect a local instrument to a networked entity.
- [Importing MIDI](IMPORT_MIDI.md) — use personal arrangements and server playlists.

## Technical reference

- [Instrument API](API_REFERENCE.md) and [detailed instrument API](reference/instrument-api.md).
- [SFZ support](SFZ_COMPATIBILITY.md) and [MIDI support](MIDI_COMPATIBILITY.md).
- [Reference piano](piano.md) and [client/server settings](reference/settings.md).
- [Troubleshooting](troubleshooting.md).

## Working on the project

- [Developing instruments](DEVELOPING_INSTRUMENTS.md)
- [Testing](TESTING.md)
- [Development tools](development.md) and [helper commands](developer-tools.md)
- [Contributing](contributing.md)
- [Asset licensing](asset-licensing.md) and [software license status](license-status.md)
- [Changelog](changelog.md)
