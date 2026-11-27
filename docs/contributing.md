# Contributing

There are two parts to GLUA-SFZ: the reusable sampler and the reference piano that uses it. Please keep that boundary intact. It is what makes it possible for other addons to build instruments without inheriting the piano's model, seat, or visual setup.

## Before you send a change

- When changing the sampler, keep piano-specific behavior out of `lua/glua_sfz/`.
- Keep model bones, seats, key animation, and instrument-specific effects in the entity or integration that owns them.
- Check the SFZ or MIDI compatibility page before changing parser or playback behavior.
- Don't add third-party samples, soundfonts, models, or sounds until you have confirmed their source and redistribution rights. Update `ASSET-LICENSES.md` and include any required attribution.
- Describe what changed and how someone else can reproduce your test. Call out limitations that still exist.

## Run the checks

From the repository root:

```sh
python3 developer/scripts/check_release.py
```

The script checks the standalone parsers, sampler module loading, source syntax, and release layout. It does not run inside Garry's Mod. Anything involving audio, networking, entities, VGUI, or rendering still needs an in-game test.

For MIDI or audio changes, note the MIDI device or file, soundfont, client/server setup, and whether you tested with one client or several. For performance work, include the hardware, frame rate, audio buffer, test duration, voice count, and measurement method.

## Keep the references in sync

Update `docs/DEVELOPING_INSTRUMENTS.md` when the public API changes. Update the SFZ or MIDI compatibility page when supported behavior changes. Avoid describing the addon as fully SFZ- or MIDI-compatible; the implementation intentionally supports a subset of both formats.

Try to keep a change focused. Unrelated cleanup makes regressions harder to spot and gives reviewers more to untangle.
