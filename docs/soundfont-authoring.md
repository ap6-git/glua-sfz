# Soundfont layout and authoring

GLUA-SFZ loads an SFZ-style text definition and resolves each region's `sample` path to a mounted sound file. The parser accepts a practical subset of SFZ; it is not a complete SFZ 2.x implementation.

## Choose a packaging layout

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

Load with `SFZ.LoadSoundfont("my_instrument", "instrument.sfz", options)`. The default sample root is the soundfont folder. The loader uses the `GAME` search path unless `pathID` is overridden.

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

Load with `SFZ.LoadWorkshopSoundfont("MyInstrument.txt", "my_instrument", options)`. The definition must be a `.txt` file directly inside `data_static/`. By default, sample files resolve beneath `sound/soundfonts/my_instrument/`, and the loader replaces the sample extension with `.mp3` unless configured otherwise.

## A minimal SFZ map

```sfz
<global> amp_veltrack=100 ampeg_attack=0.005 ampeg_release=0.25

<region> sample=Samples/C4.mp3 key=60 pitch_keycenter=60
<region> sample=Samples/Cs4.mp3 key=61 pitch_keycenter=61
<region> sample=Samples/D4.mp3 key=62 pitch_keycenter=62
```

Each `<region>` needs a valid `sample` assignment to become a playable region. You can narrow a region with `lokey`/`hikey` or `key`, `lovel`/`hivel`, and `lochan`/`hichan`. SFZ MIDI channel numbers are one-based (1–16); the GLUA-SFZ instrument API uses zero-based channels (0–15).

## Authoring recommendations

- Start with one sample per note so the key mapping is easy to verify.
- Add velocity layers with explicit `lovel` and `hivel` ranges.
- Use `pitch_keycenter` when a sample should be transposed to neighboring notes.
- Test attack, note-off, sustain, release triggers, and retrigger behavior with the actual sample bank.
- Check every opcode used by the bank against [SFZ compatibility](SFZ_COMPATIBILITY.md).
- Keep samples in mounted game content. The engine uses Garry's Mod's `sound.PlayFile` backend and commonly uses MP3 files.

A successful parse only means the text was read and regions were formed. It does not mean every opcode has playback behavior or every sample path exists.
