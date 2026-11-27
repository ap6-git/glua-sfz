# Contributing

GLUA-SFZ has two fairly separate parts: the reusable sampler and the reference piano built on top of it. Keeping that boundary clear makes it easier to add other instruments without carrying over assumptions about the piano model.

## Before sending a change

- If you're changing the sampler, keep piano-specific code out of `lua/glua_sfz/`.
- Keep model bones, seats, key animation, and instrument-specific visuals in the entity or integration that owns them.
- Check the relevant MIDI or SFZ compatibility page before changing parser or playback behavior.
- Don't add third-party samples, soundfonts, models, or sounds until their source and redistribution rights are known. Update `ASSET-LICENSES.md` and include any required attribution.
- Include a short description of the change and steps someone else can use to test it. Mention known limitations rather than leaving reviewers to discover them.

## Running the checks

From the project root:

```sh
python3 developer/scripts/check_release.py
```

These checks cover the standalone parsers, sampler module loading, source syntax, and release layout. They don't run inside Garry's Mod, so changes involving audio, networking, entities, VGUI, or rendering still need an in-game test.

For MIDI or audio changes, note the device or MIDI file, soundfont, client/server setup, and whether you tested with one client or several. For performance work, include the hardware, frame rate, audio buffer, test duration, voice count, and how you measured it.

## Compatibility and scope

Update `docs/DEVELOPING_INSTRUMENTS.md` when the public API changes. Update the MIDI or SFZ compatibility page when supported behavior changes. Avoid describing the project as fully MIDI- or SFZ-compatible; the implementation intentionally covers a subset of each format.

Prefer a focused fix over an unrelated cleanup. It makes regressions easier to track down and the review easier to follow.
