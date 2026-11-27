# Soundfont layout and authoring

A GLUA-SFZ soundfont has two parts: an SFZ text file that describes how notes map to regions, and the audio files those regions reference. The loader reads the definition and resolves each `sample` path against a mounted game path. The parser supports a practical subset of SFZ, not the complete SFZ 2.x specification.

## Choose where to put the files

### Mounted addon layout

```text
sound/
└── soundfonts/
    └── my_instrument/
        ├── instrument.sfz
        └── Samples/
            ├── C4.mp3
            ├── C5.mp3
            └── ...
```

Load this layout with `SFZ.LoadSoundfont("my_instrument", "instrument.sfz", options)`. By default, the sample root is the soundfont folder and the loader uses the `GAME` search path. You can override the path ID or sample root in the options table.

### Workshop-style layout

```text
data_static/
└── MyInstrument.txt

sound/
└── soundfonts/
    └── my_instrument/
        └── Samples/
            ├── C4.mp3
            ├── C5.mp3
            └── ...
```

Load this layout with `SFZ.LoadWorkshopSoundfont("MyInstrument.txt", "my_instrument", options)`. The definition must be a `.txt` file directly inside `data_static/`. Samples resolve beneath `sound/soundfonts/my_instrument/`; by default, the loader resolves their extension to `.mp3`.

## Start with a small region map

```sfz
<global> amp_veltrack=100 ampeg_attack=0.005 ampeg_release=0.25

<region> sample=Samples/C4.mp3 key=60 pitch_keycenter=60
<region> sample=Samples/Cs4.mp3 key=61 pitch_keycenter=61
<region> sample=Samples/D4.mp3 key=62 pitch_keycenter=62
```

Each playable `<region>` needs a valid `sample` assignment. Use `key` for a single note, or `lokey` and `hikey` when one sample should cover a range. Velocity and channel ranges can be narrowed with `lovel`/`hivel` and `lochan`/`hichan`.

Remember that SFZ channel numbers are one-based (`1`–`16`), while the GLUA-SFZ Lua API uses zero-based channel values (`0`–`15`).

## A few practical authoring tips

- Begin with one sample per note. That makes it much easier to check the key map before adding layers.
- Add velocity layers with explicit `lovel` and `hivel` ranges.
- Set `pitch_keycenter` when a sample should be transposed to neighboring notes.
- Test attacks, note-off, sustain, release triggers, and retrigger behavior with the actual audio files.
- Check each opcode against [SFZ support](SFZ_COMPATIBILITY.md) before building a bank around it.
- Keep the audio in mounted game content. Playback uses Garry's Mod's `sound.PlayFile` backend, and this project commonly uses MP3 files.

A successful parse only tells you that the text was read and regions were created. It doesn't guarantee that every opcode affects playback or that every referenced sample exists.
