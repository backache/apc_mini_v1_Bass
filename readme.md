# APC Mini V1 Bass Keyboard

A MIDI-OX 7.5 Lua configuration that turns the Akai APC Mini V1 into a four-octave bass performance controller.

Features include:

- Four octaves across the 8×8 pad grid
- Green natural notes and red accidentals
- Eight selectable bass sounds
- Octave switching
- Sustain, glide, muted and accent modes
- Nine assignable performance faders
- LED feedback
- Note On and Note Off remapping
- Duplicate-note tracking to prevent stuck notes
- Automatic panic and cleanup functions

## Requirements

- Akai APC Mini V1
- MIDI-OX 7.5 with the built-in Lua engine
- Windows
- Microsoft GS Wavetable Synth, or another General MIDI-compatible output

This script uses the native MIDI-OX callback:

```lua
onMidi(inPort, status, data1, data2)
```

It is not a legacy MIDI-OX `.oxm` data map.

## Files

- `apc_mini_v1_keyboard.lua` — MIDI-OX Lua performance script
- `apc_mini_v1_64_pad_map.csv` — complete 64-pad keyboard mapping
- `README.md` — setup and control documentation

## MIDI-OX setup

Connect the APC Mini before starting MIDI-OX.

Open **Options → MIDI Devices** and select:

### MIDI Inputs

- `APC MINI`

### MIDI Outputs

Select both outputs using **Ctrl+click**:

- `APC MINI`
- `Microsoft GS Wavetable Synth`

The APC Mini must be selected as an output because its pad and button LEDs are controlled by MIDI messages sent back to the device.

After clicking **OK**, the MIDI-OX status bar should report:

```text
2 Output Devices
1 Input Device
```

## Loading the script

1. Open **View → Lua Script**.
2. Choose **Script → Load Script**.
3. Select `apc_mini_v1_keyboard.lua`.
4. To reload after editing, press **Ctrl+R**.

A successful startup should produce log messages similar to:

```text
Open MIDI inputs:
  1: APC MINI

Open MIDI outputs:
  1: APC MINI
  2: Microsoft GS Wavetable Synth

APC input: 1 - APC MINI
APC LED output: 1 - APC MINI
Bass synth output: 2 - Microsoft GS Wavetable Synth
Ready: Electric Bass (finger)
```

The order of the two output ports may differ.

## Pad keyboard

Input pad notes run from 0 at the bottom-left to 63 at the top-right.

```text
Input     56 57 58 59 60 61 62 63    C#4 D#4 E4  F#4 G#4 A#4 B4  C#5
          48 49 50 51 52 53 54 55    C4  D4  E4  F4  G4  A4  B4  C5
          40 41 42 43 44 45 46 47    C#3 D#3 E3  F#3 G#3 A#3 B3  C#4
          32 33 34 35 36 37 38 39    C3  D3  E3  F3  G3  A3  B3  C4
          24 25 26 27 28 29 30 31    C#2 D#2 E2  F#2 G#2 A#2 B2  C#3
          16 17 18 19 20 21 22 23    C2  D2  E2  F2  G2  A2  B2  C3
           8  9 10 11 12 13 14 15    C#1 D#1 E1  F#1 G#1 A#1 B1  C#2
Bottom     0  1  2  3  4  5  6  7    C1  D1  E1  F1  G1  A1  B1  C2
```

The black-key rows repeat E and B where a piano keyboard has no black key. This ensures that every pad produces a note.

Repeated E, B and octave-boundary notes are tracked so that releasing one duplicate pad does not stop another pad that is still holding the same note.

### Pad LEDs

- Green: natural note
- Red: sharp/black-key note
- Repeated E and B pads: green

The layout uses scientific pitch notation:

```text
MIDI note 24 = C1
MIDI note 60 = C4
```

## Bass sound buttons

The eight buttons below the grid select General MIDI bass programs.

| Button | MIDI note | Sound | Program value |
|---:|---:|---|---:|
| 1 | 64 | Acoustic Bass | 32 |
| 2 | 65 | Electric Bass — finger | 33 |
| 3 | 66 | Electric Bass — pick | 34 |
| 4 | 67 | Fretless Bass | 35 |
| 5 | 68 | Slap Bass 1 | 36 |
| 6 | 69 | Slap Bass 2 | 37 |
| 7 | 70 | Synth Bass 1 | 38 |
| 8 | 71 | Synth Bass 2 | 39 |

The selected sound button is illuminated red.

Changing sounds performs an All Notes Off operation before sending the new Program Change, preventing notes from becoming stuck across patches.

The default sound is:

```text
Electric Bass — finger
```

## Performance buttons

The eight buttons down the right side control performance modes.

| Button | MIDI note | Function |
|---:|---:|---|
| 1 | 82 | Octave down |
| 2 | 83 | Normal octave |
| 3 | 84 | Octave up |
| 4 | 85 | Sustain toggle |
| 5 | 86 | Portamento/glide toggle |
| 6 | 87 | Muted/staccato mode |
| 7 | 88 | Accent mode |
| 8 | 89 | Panic — all notes off |

Active modes and the selected octave are illuminated green.

### Octave selection

The first three buttons select:

- One octave down
- Original pitch
- One octave up

Changing octaves stops currently sounding notes before applying the new offset.

### Sustain

Sustain sends MIDI CC 64.

Sustain and muted mode are mutually exclusive. Enabling sustain disables muted mode, and enabling muted mode disables sustain.

### Glide

Glide sends MIDI CC 65.

Fader 7 controls the associated portamento time using CC 5.

The quality and availability of glide depend on the destination synthesizer.

### Muted mode

Muted mode automatically releases each note after approximately 190 milliseconds, approximating a short palm-muted or staccato bass sound.

The duration can be changed near the top of the Lua file:

```lua
local MUTED_LENGTH_MS = 190
```

### Accent mode

Accent mode adds 25 to the calculated output velocity, up to the MIDI maximum of 127.

It is useful for more aggressive fingerstyle, picked or slap passages.

### Panic

Panic immediately sends:

- Sustain Off
- All Notes Off
- All Sound Off

It also clears the script’s internal held-note state.

Use Panic if a sound continues after its pad has been released.

## Faders

The eight channel faders send CC 48–55. The master fader sends CC 56.

The script translates them as follows:

| Fader | Input CC | Function | Output CC |
|---:|---:|---|---:|
| 1 | 48 | Expression | 11 |
| 2 | 49 | Tone/brightness | 74 |
| 3 | 50 | Attack | 73 |
| 4 | 51 | Release | 72 |
| 5 | 52 | Reverb | 91 |
| 6 | 53 | Chorus | 93 |
| 7 | 54 | Portamento/glide time | 5 |
| 8 | 55 | Playing strength | Internal velocity scaling |
| Master | 56 | Overall volume | 7 |

### Playing-strength fader

The APC Mini V1 pads are not velocity-sensitive. Fader 8 therefore acts as a performance-strength control.

Incoming pad velocity is multiplied by the fader value. Accent mode is applied afterward.

This permits softer or harder playing without changing patches.

## MIDI behavior

- All generated notes use MIDI channel 1.
- Pad Note On and Note Off messages are remapped.
- Velocity-zero Note On messages are treated as Note Off.
- Physical Note Off velocity is preserved.
- Notes generated by the script are sent directly to the selected synthesizer output.
- LED commands are sent directly to the APC Mini output.
- APC controls handled by the script are swallowed to prevent duplicate routing and stray notes.

A separate MIDI-OX port route is not required for the script’s generated notes.

## Changing output devices

Port names are configured near the top of the Lua file:

```lua
local APC_PORT_MATCH = "APC MINI"
local SYNTH_PORT_MATCH = "Microsoft GS Wavetable Synth"
```

The matching is case-insensitive and accepts a partial port name.

To use another synthesizer, replace `SYNTH_PORT_MATCH` with a distinctive part of its MIDI output name.

## Microsoft GS Wavetable limitations

Microsoft GS Wavetable Synth provides convenient General MIDI sounds but has limited realism and controller support.

The following should work reliably:

- Program changes
- Notes and velocity
- Volume
- Expression
- Reverb
- Chorus

These may respond subtly or may not be supported consistently:

- Brightness
- Attack
- Release
- Portamento

For more realistic slides, muted notes, harmonics, hammer-ons and other articulations, route the script to a dedicated bass instrument or sampler instead.

## Troubleshooting

### Sound works but LEDs do not

Check the Script Log.

If it contains:

```text
ERROR: APC Mini output was not found
```

open **Options → MIDI Devices** and select `APC MINI` under MIDI Outputs.

The APC must be selected as both an input and an output.

### LEDs work but there is no sound

Check for:

```text
ERROR: Microsoft GS Wavetable Synth was not found
```

Select the synth under **Options → MIDI Devices → MIDI Outputs**, then reload the script.

### Selecting one output deselects the other

Hold **Ctrl** while clicking the second MIDI output.

Both output names must remain highlighted before clicking **OK**.

### Incorrect sound or lights after editing

Save the Lua file, then press:

```text
Ctrl+R
```

The script’s `onStop()` handler clears the old state before the revised script starts.

### Stuck notes

Press the eighth right-side button to invoke Panic.

Reloading or stopping the script also sends All Notes Off and clears the LEDs.

### Port names differ

Enter this in the Lua command bar:

```lua
=midiox.getInPorts()
```

and:

```lua
=midiox.getOutPorts()
```

Use the returned names to update `APC_PORT_MATCH` or `SYNTH_PORT_MATCH`.

## References

- [MIDI-OX 7.5 beta and Lua engine](https://www.midiox.com/moxbeta75.htm)
- [Akai APC Mini V1 user guide](https://cdn.inmusicbrands.com/akai/apc-mini/APC%20mini%20-%20User%20Guide%20-%20v1.0.pdf_079659375431bb679d17071da25ad6af.pdf)
- [General MIDI instrument map](https://www.cs.cmu.edu/~music/cmp/archives/cmsip/readings/GMSpecs_Patches.htm)