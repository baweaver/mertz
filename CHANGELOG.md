# Changelog

## Unreleased

- `--sections` hears recordings with many instruments or several speeds: each section at its own pulse and in its own meter, with quiet notes, flourishes, dynamics, and the tune in a line of its own.
- `--freedom N` says how freely a recording is adapted, from 0, true to the recording, to 10, true to the guitar. At 8, the default, Mertz solves for a smoother tune, phrases that come back alike, and an accompaniment that keeps to a figure.
- `--odd` says how much a tab sounds like music that somebody wrote. Among eighteen questions, it asks whether each measure's rhythm comes again and whether notes stutter.
- The main version of `--levels` is as hard for a guitarist as the music is for the player it was written for, up to 5.8. The ceiling comes from 299 guitar pieces that examination boards have graded, and used to be 4.5 for everything.
- The harder the original, the more voices a tab keeps. From about Grade 6 it has one line between the tune and the bass, and from about Grade 8 two, such as the second violin and the viola of an orchestra.
- Without `--transpose`, a tune goes to the key that people would choose more often: one with many open strings and an open bass string for its home note, or the one it is in.
- `--tune found` finds the tune of a piano score by how it moves, and keeps it in the frets that suit the piece. A tune no longer goes to an octave where its accompaniment would lie above it.
- The tune that Mertz finds is the same on Linux as on macOS.
- Trills that a file writes out become one turn and a long note, and a passage in octaves is as low as the guitar goes.
- What comes back in a recording comes out the same. Measures that are alike, in any key, vouch for each other's notes, and every measure is put in one of the few rhythms that the piece is made of.
- The meter of a recording is right in 71 written pieces of 100, where it was 61. Long notes count for it now, and a piece may change from 3/4 to 4/4.
- A note that an accompaniment strikes over and over is quieter, and the first to go from a crowded passage.
- Gaps in a recording are no longer filled with the loudest sound in them, which struck notes again that were still ringing.
- Barlines are followed through a recording. A player who lingers used to put everything after it a sixteenth note off the beat.
- Beats are counted from the barline, and are dotted in 6/8. That goes for the accompaniment of an adaptation, for what is left out of an easier version, and for the score of its rhythm.
- Mertz tells the tune of a recording from what accompanies it by how it moves, how long and loud its notes are, and how much room they have. In songs that it wasn't fitted to, it finds more of the tune than the highest notes do, and makes up less.
- An adaptation leans into the character of the piece: bright, mellow, somber or stormy. Its tune only goes up the neck for the climax, and its inner voices follow the rules of voice leading.
- `mertz compare a.json b.json -o both.svg` shows tabs of the same music next to each other.
- Mertz finds phrases in the rhythm of a tune, and only changes octave between them where it can. The data of a tab has its phrases and its character.
- `docs/research.md` has the studies behind the rules, and what was tried and left out.
- `rake observe` works out every weight again from `corpus/observations`, and `rake hooks` checks commits and pushes.
- `--beside other.mp3` confirms flourishes with a second recording of the song. Without one, only those that come back are believed.
- `--odd` lists places in a tab that sound like mistakes, such as stutters, dead space, off notes and jagged passages. With `--sections` it also says how much of the recording the tab carries, and its signal-to-noise ratio.
- A tune that is wider than a voice changes octave where it breathes. Its few highest notes used to pull all of it down.
- `rake oddities` plants mistakes in the corpus and counts those that are found.

## 0.3.0 (2026-12-25)

- `--levels` writes an easy version, a main one of moderate difficulty and a full one, with an estimate of the ABRSM grade.
- `--tune voice`, `top` or `slow` keeps the whole tune over a ringing bass, in a key that suits the guitar.
- `--duet` shares the music between two guitars, and `--segments` writes the longest parts that are below Grade 6.
- Difficulty is the average of the measures, and one that is extremely hard counts for less. A single awful measure used to be able to take an easy piece past 10.
- The page shows which finger plucks each string, as p, i, m and a. MusicXML files have the fingers of both hands.
- `--insights` says what a piece takes to play well: the techniques, in which measures and how to practice them, what to know about the music, and what to learn first.
- `--practice` adds a sheet of exercises for the three hardest measures: the plucking on open strings, the worst change of chord, and the measure itself at 60% of the tempo.
- `-o song.json` has every number behind the difficulty, and how hard each measure is.
- `-o song.json` writes a tab as data, for a web page to draw and play.
- `--tune` no longer doubles a tune that is by itself, and keeps dissonances where they were written, as people do in 37 arrangements it was compared with.
- `--tremolo` plucks long notes of the tune over and over, p-a-m-i, while the thumb walks through the chord. `--tremolo pimi`, `pmim` and `pima` use other fingers.
- A heading with letters the PDF font lacks no longer stops the page when a tempo follows it.
- `--harmonics` plays slow, high notes as natural or artificial harmonics.
- Mertz recognizes tremolo in guitar music, fingers it p-a-m-i, and counts it as quick work.
- Plucking and changes of chord count toward the difficulty. Plucking the same chord again is easy.
- Arpeggios and straight scales count for less, and the estimate of a grade knows shapes that come back at another fret or on other strings.
- Difficulty counts how far up the neck the hand stays instead of how high single notes are. Its weights are tuned to 162 pieces that five exam boards and teachers have graded.
- The estimate of a grade is fitted to 299 pieces, up to ABRSM's diplomas, and no longer runs away for long concert pieces.
- `--measures 9-24` arranges only those measures.
- `--key` and `--bpm` also overrule what a MIDI file or a score says.
- Words over the music in a score, such as dolce, are printed over the tab.
- Under a ceiling, a high phrase comes down as a whole, and only if it goes past the fifteenth fret or stays past the twelfth. Passages with room to spare get notes back.
- A figure that comes back is fingered the same way each time, if that costs little.
- The left hand of a piano piece jumps between octaves less.
- Mertz says where a tab suddenly gets harder, and whether it goes past the twelfth fret.

## 0.2.0 (2026-12-25)

- `--difficulty N` sets a ceiling. Mertz leaves notes out to get under it, the least missed first and only in the measures that are too hard. `difficulty` in a plan does the same.
- The high point of a piece may be up to three levels harder than the ceiling. Mertz finds it from the dynamics, the height of the tune and how full the chords are. `--highlight 45-52`, or `highlights` in a plan, names other measures.
- Under a ceiling, chords have fewer notes with more room between them, and fewer fingers land together after a jump.
- Mertz says how hard music is as it was written, beside how hard the tab is.
- A short burst of jumps counts for less than jumps that go on for several seconds, so some tabs get a lower grade than in 0.1.0.
- Barlines stay in place after a measure that is split in two at a repeat, in MusicXML scores.
- A tempo change after the last note no longer stops the text tab from being written.
- Tempo markers are only printed for speeds that last a measure, so a recorded performance no longer fills the page with them.

## 0.1.0 (2026-12-25)

- `mertz SONG` makes guitar tab from a MIDI file, a [MusicXML](https://www.musicxml.com) score, a recording, a video or a web address.
- `SONG-plan.yml` holds the choices behind an arrangement, to edit.
- Dynamics in a MIDI file or a score are printed, played, and used in arranging.
- Tempo changes are printed as markers and kept in every format. A section of a plan can speed up or slow down.
- `mertz check` finds notes that are likely to be wrong, and `mertz audit` finds measures that are hard to play.
- Chords, keys, voicings, chord connections, inner voices and bass lines for MusicXML scores.
- Scales, modes, intervals, note names and chords that keep their spelling.
- Tab as text, PDF, MusicXML, MIDI, WAV or MP3.
