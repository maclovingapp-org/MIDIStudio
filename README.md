<p align="center">
  <a href="https://macloving.app/apps/midistudio"><img src="docs/icon.png" width="128" height="128" alt="MIDI Studio app icon"></a>
</p>

<h1 align="center">MIDI Studio for Mac</h1>

<p align="center"><strong>Write, edit and export MIDI songs.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/midistudio"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/midistudio">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

A simple, dark MIDI editor for the Mac. Edit notes on a piano roll, record from your Mac keyboard, leave comments, and go back to earlier versions.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

Drop a MIDI file on the window or start an empty song. Every track shows on a piano roll, where you can add, move, stretch and delete notes, change how hard each one is played, and fix timing with quantize. Draw notes or whole chords with the Pen, and make a phrase slower or faster without its notes overlapping. During playback, the keys beside the piano roll light up with the notes you hear.

Open as many songs as you like, each in its own window. Drop another MIDI file on an open song and MIDI Studio asks what to do: add its parts as new tracks that follow the song's tempo, or open it as a new project. You can copy notes from one window to another. When you quit, the songs you had open come back next time.

The window is dark and flat, so your notes and tracks stand out. One slim bar at the top has the song's name, the playback buttons and a display with the bar, beat, time, tempo and key. Buttons light up when something is on: green while playing, red while recording, yellow for solo. An on-screen piano runs along the bottom, and its keys light up as you play.

Need more room? Add 60, 120, 300 or any number of seconds before a track or after the song. To take time out, drag over the bar numbers and delete it: the rest of the track moves up to close the gap.

Give each track one of five built-in sounds: Grand Piano, Electric Piano, Strings, Acoustic Guitar or Synth Lead. They come with macOS, so there's nothing to download. Name each track and pick one of ten colors, so you can tell the parts apart.

Mark the places you want to come back to. Color single notes, or drag over the bar numbers to color a stretch of time. Leave comments on notes, an area, a track or the whole song, then find them all in the Comments tab. Colors and comments never change how the song sounds.

You don't need a MIDI keyboard. In Keyboard mode the letter keys play notes, like a small piano, and the number keys 1 to 7 play the chords of your song's key. Press R to record, hear one bar of count-in, and play over the metronome. If you do have a USB or Bluetooth MIDI keyboard, it works in Regular mode.

Songs save by themselves a couple of seconds after each change. A new song stays in MIDI Studio until you save it to a folder. Each song also keeps its version history inside the file. Go back to a whole version, or bring back only some tracks, a range of bars, or the tempo and key.

When you're done, export a standard MIDI file for Logic Pro, GarageBand or any other app, or make a WAV, AIFF, FLAC, M4A or MP3 file. You can also export each track as its own audio file.

Use it to:

- Clean up a MIDI file before you use it in a project
- Put parts from several MIDI files into one song
- Sketch a melody and chords with only a laptop
- Turn a MIDI file into audio you can share

## Features

- **Piano roll with a pen:** Add, move, stretch and delete notes with the mouse. The Pen draws notes, and chords in the song's key.
- **Mac or MIDI keyboard:** Letter keys play notes. Z and X change the octave, C and V the velocity. USB and Bluetooth MIDI keyboards work too, with no setup.
- **Chords on number keys:** Keys 1 to 7 play the seven chords of the song's key. Hold Shift for seventh chords.
- **Record with a metronome:** Press R to start and stop. One bar of count-in, then play. Quantize as you record, or fix timing afterwards.
- **Five built-in sounds:** Grand Piano, Electric Piano, Strings, Acoustic Guitar and Synth Lead, from the sounds built into macOS.
- **Several tracks:** Each track is a solid block in one of ten colors, with its own sound, volume, mute and solo. Double-click a name to rename it.
- **Several songs at once:** Each song has its own window. Copy notes between them. Playing one stops the other.
- **Combine MIDI files:** Drop MIDI files on an open song to add their parts as new tracks, starting at bar 1.
- **Colors and comments:** Color notes or a stretch of time, and pin comments to notes, an area, a track or the whole song.
- **Change speed, add or cut time:** Make notes 10%, 25%, 50% or any amount slower or faster. Add seconds before or after, or cut bars out of a track.
- **Export MIDI or audio:** MIDI, WAV, AIFF, FLAC, M4A and MP3, or a separate audio file for each track.
- **Saves by itself, keeps versions:** Changes are saved a couple of seconds after you make them, and when you close the song or quit. A version is kept each time you press ⌘S and every five minutes of work. Restore all of it or just a part.

## Install

1. [Download MIDI Studio](https://macloving.app/download/midistudio) from macloving.app.
2. Open the disk image and drag MIDI Studio to Applications.
3. Open it. MIDI Studio checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon
- A MIDI keyboard is optional.

## Privacy

- **Network:** Checks macloving.app for updates. Nothing else goes online.
- **Your data:** Your songs stay on your Mac. New songs are kept in MIDI Studio's own folder until you save them somewhere else. Otherwise it only opens and saves the files you choose.
- **AI:** MIDI Studio uses no AI.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Do I need a MIDI keyboard?

No. Keyboard mode turns your Mac's keyboard into a small piano with chord keys. A MIDI keyboard works too if you have one.

### Which files can it open?

MIDI Studio songs (.midistudio) and standard MIDI files (.mid, .midi, .smf, .kar), format 0 or 1. A MIDI file opens as a new song, so the original is never changed.

### Can I combine several MIDI files?

Yes. Open one, then drop the others on its window and choose Add to This Project. Each part becomes a new track at your song's tempo, and one Undo takes them all out again.

### Do I have to save my songs?

No. MIDI Studio saves every change by itself. A new song is listed under Recent Songs until you choose File › Save… to put it in a folder of your own.

### Can I use the result in GarageBand or Logic Pro?

Yes. Export a MIDI file and drag it into your project, or export audio.

### What happens to drum parts?

Drum tracks in a file you open keep a drum kit sound, so they still play correctly.

### Is this the same app as MIDI Edit?

MIDI Studio replaces MIDI Edit but installs as a separate app. MIDI Edit doesn't update to it, so download MIDI Studio once. Your MIDI files open in both.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/MIDIStudio.git
cd MIDIStudio
open MIDIStudio.xcodeproj
```

Pick the **MIDIStudio** scheme, choose your own team under Signing & Capabilities, and press Run.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/MIDIStudio/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [Keyclack](https://github.com/maclovingapp-org/Keyclack): Hear the sound of a mechanical keyboard as you type, on the keyboard you already have.
- [Melo](https://github.com/maclovingapp-org/Melo): A fast, compact native macOS music player that plays virtually every audio format out of the box.
- [MIDI Maker AI](https://macloving.app/apps/midimaker): Turn a recording into MIDI you can edit.
- [Murmura](https://github.com/maclovingapp-org/Murmura): Mix rain, wind, a café, a fire, waves and coloured noise into the room you work best in.

See [all apps](https://macloving.app/apps).

## License

MIDI Studio is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and MIDI Studio names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
