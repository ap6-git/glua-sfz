GLUA-SFZ - WORKSHOP PACKAGING NOTES
==================================

WORKSHOP FILE RULES
-------------------
The Workshop whitelist does not allow .sfz files, and .txt files are not
allowed in sound/. It does explicitly allow data_static/*.txt and sound/*.mp3.
The SFZ definition therefore belongs directly in data_static/ as a .txt file.
The MP3 samples belong in sound/soundfonts/moonlight/.

EXPECTED FINAL CONTENT PATHS
----------------------------
data_static/Moonlight-SalamanderGrandPiano.txt
sound/soundfonts/moonlight/<sample folders and files>.mp3

Do not place the definition in a subfolder under data_static: the current gmad
whitelist entry is data_static/*.txt, which is intended for files directly in
that directory.

MOVING THE SFZ DEFINITION
------------------------
1. Take Moonlight-SalamanderGrandPiano.sfz.
2. Copy it to data_static/Moonlight-SalamanderGrandPiano.txt.
3. This is only a rename. Do not change its SFZ contents.
4. Keep the relative sample names inside the SFZ as they are. The runtime
   sampleExtension option swaps each referenced extension to .mp3, and the
   sampleRoot points at sound/soundfonts/moonlight/.

CONVERTING THE AUDIO
--------------------
Both converters require FFmpeg installed and available as `ffmpeg` on PATH.
They recursively preserve each source file's relative subfolder and base name,
changing only the extension to .mp3. Existing MP3 files are skipped unless
--overwrite is supplied. The default output is a sibling folder named
<source-folder>_mp3, so the originals are never replaced.

FLAC -> MP3:
  python3 tools/flac_to_mp3.py /path/to/source/samples /path/to/output/samples

WAV -> MP3:
  python3 tools/wav_to_mp3.py /path/to/source/samples /path/to/output/samples

Both scripts default to 192 kbps CBR MP3 at 44.1 kHz. For example:
  python3 tools/flac_to_mp3.py /path/to/flac --bitrate 192k
  python3 tools/wav_to_mp3.py /path/to/wav --bitrate 192k

After conversion, copy the output tree into:
  sound/soundfonts/moonlight/

The sampler uses .mp3 for all sample and pedal-noise paths. The SFZ source
sample rate remains 48000 in the Lua options because SFZ offset/end values are
expressed in source-sample units; the converter resamples the actual audio to
44.1 kHz, but those SFZ offsets still refer to the original 48 kHz source.

BEFORE CREATING THE WORKSHOP GMA
--------------------------------
Remove the entire tools/ directory. It contains Python scripts and documentation
that are for local preparation only and are not part of the Workshop addon.
The Lua runtime, data_static text definition, and sound MP3 assets are the
Workshop payload.

IMPORTANT SOURCE-ASSET NOTE
---------------------------
The source ZIP used for this update did not contain the Moonlight SFZ definition,
its FLAC/WAV sample bank, or model assets. This package updates the runtime and
provides conversion tools, but those original assets still need to be placed in
the expected paths before it can play or be published as a complete piano addon.
