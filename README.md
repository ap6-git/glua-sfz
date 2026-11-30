# Moonlight Piano
Moonlight Piano is a modern piano for Garry's Mod!
Developer documentation can be found at https://ap6.dev/glua-sfz/.

## Native MIDI Support
Built from the ground up for MIDI, it has native support for MIDI Controllers (through the RTMIDI binary, [see attached guide](https://ap6.dev/glua-sfz/CONNECTING_CONTROLLER/)) as well as native support for importing your own MIDI files directly into the game [(see attached guide)](https://ap6.dev/glua-sfz/IMPORT_MIDI/)

## Extensible
Moonlight Piano uses GLua-SFZ, a custom soundfont library written from the ground up for this purpose, GLua-SFZ is extensible and open-source for you to use in your own instruments!

## High-quality Sounds
Moonlight Piano uses the MoonlightSalamander soundfont, famous for it's high quality amongst peer soundfonts.

## Performance-minded
Serverside, the piano has little overhead aside from broadcasting network messages with MIDI information.
Clientside, there are many toggles under Utilities>Piano Visualizer to let clients decide how performance intensive they would like the rendering of the piano to be.

## Expressive
Being that it's built on a whole soundfont library, it supports velocity, sustain, and pitch bending*.
It also has an ultra-low latency, around 0.07ms from keypress to sound register. (Keep in mind this will fluctuate depending on client hardware and server performance)

## Quick developer note:
Moonlight Piano is still being actively developed, if you find any bugs, please report them on the issues page.

Thank you for playing. ♡
