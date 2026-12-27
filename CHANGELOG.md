# Changelog

## Unreleased

- A song that was read with `--sections` or `--piano` keeps its tempo to the end. The last measure used to be played faster, sometimes four times as fast.
- `--sections` hears the notes that a recording starts with, and reads one that is cut off in the middle.
- `--sections` and `--piano` refuse `--bpm` and `--meter`, and `--piano` refuses `--beside`. They used to ignore them.
- `--piano` writes how loud the recording is as dynamics, as `--sections` does, and no longer needs the model for other recordings.
- `--bpm` goes from 10 to 600.
- A recording can have a colon in its name. One whose two channels cancel each other out is heard, and one with nothing but silence or faint noise is refused.
- A model that was only half downloaded is downloaded again, and trouble with the network is explained.
- The first recording installs its gem for the Ruby that runs Mertz, and not for whichever comes first on the `PATH`.
- A download from the web works whatever your settings for yt-dlp write beside it. The address of a MIDI file or a score is refused with a reason.
- Damaged MIDI files and scores are explained. Some used to end in a stack trace, and a meter without beats never ended. A tempo of 0 in a file is ignored.
- Errors are printed even with `RUBYOPT=-W0`.
- The sound of a string has more of its own note than of any overtone. In 17 of 44 notes it had less, and some of those sounded an octave too high in MP3 and WAV files.
- A tune in tremolo rings on through the strokes of the thumb.
- Notes that the hand of a broken chord holds on its way belong to it, and no longer interrupt the tune under it.
- A slow tune that leaps back and forth keeps its low notes.
- A broken chord over a slower tune is recognized for as long as it runs on, so the music no longer lurches where it used to turn from accompaniment into tune and back. It is played over the tune, lightly.
- The left hand has time for every move. How long people get for one comes from 299 graded guitar pieces, by how far it goes and with how many fingers. Mertz looks for a fingering that keeps to it, and the versions of `--levels` leave out what no fingering has time for. In Chopin's "Wrong Note" étude that was 53 places.
- An accompaniment that would have holes in it plays on the beats instead, in the versions of `--levels`.
- A measure that hardly moves keeps its bass, though the measures around it are too hard. It used to be thinned out with them.
- The grade in a JSON file has two decimals. A tab just within Grade 8 used to be rounded past it.
- A rolled chord is put together also when a trill runs up to it.
- A voice that nobody plays is no longer counted as holding a note of the bass, in the score for how voices sing on.
- `--piano` keeps a note that is struck again while it still sounds. In 10 pieces, 91 of 100 notes that were played are in the song, where it was 82.
- `--sections` leaves a verse that comes back in another key in its own key.
- A long trill goes on at a pace that a guitar can play. It used to be three notes and then silence.
- Chords that a file writes out as two halves are one chord again, and ring for as long as nothing else comes.
- A note that rings for long costs more to leave out, and a bass stays where nothing else sounds.
- A tune changes octave where the texture changes or after a long wait, and not in the middle of a run.
- Notes that belong together stay in one octave. Each accompanying note asks those around it where they are, and goes there or not at all. In Chopin's "Wrong Note" étude one repeated note in ten used to come back in another octave, and now it is one in 25.
- `--tune found` finds the tune of a figure that goes between two strands, and a tune that sings under a broken chord.
- No main version of `--levels` is harder than ABRSM's Grade 8, unless it would lose its tune or its bass.
- The score for musicality hears whether music is alive. It asks how phrases differ and how much harmony and variety there is, and no longer likes music best that is smooth and always the same.
- `--odd` says how many notes are in the octave of those around them.
- `--levels` takes about a quarter of the time on a study that took 35 seconds. Mertz remembers how to play what is left of a tab and how hard it is, and doesn't work it out again.
- The `mertz` command takes a third to two thirds less time. It doesn't check types while it runs, and the searches for fingerings only build what they keep.
- The `mertz` command turns on [YJIT](https://docs.ruby-lang.org/en/master/jit/yjit_md.html), which makes it about half again as fast.
- The arranger that only took songs in 4/4 with three tracks is gone. No command used it, and `--tune voice` makes easier tabs of any song.
- The classes are in namespaces that say what they are for: `Theory`, `Scores`, `Songs`, `Voices`, `Guitar`, `Tabs`, `Harmonizing`, `Listening`, `Arranging`, `Grading`, `Judging` and `Teaching`. Ruby code that names them has to change: `Mertz::Chord` is `Mertz::Theory::Chord`, `Mertz::Arranging::Midi` is `Mertz::Songs::Midi`, and `Mertz::Arranging::Export` is `Mertz::Tabs::Export`. [The reference](docs/reference.md#classes) lists them. `Mertz.tab` and the `mertz` command work as before.
- `--sections` hears recordings with many instruments or several speeds: each section at its own pulse and in its own meter, with quiet notes, flourishes, dynamics, and the tune in a line of its own.
- An arrangement keeps to its original: notes may go or change octave, and none are made up.
- `--piano` hears a recording of a piano with a model of its own, Transkun. In 10 pieces 92 of 100 notes that it writes down are right, where `--sections` alone gets 60.
- `--sections` also finds the beats and barlines of a MIDI file that somebody played in at a keyboard.
- A note that comes between all the others, such as the open B string in *Asturias*, stays where it was written, with the tune under it. The fingers repeat it and the thumb has the tune.
- `--tune found` leaves music alone that nearly fits a guitar as it is, such as *Asturias*, with all of its notes in their octaves.
- A tune goes down to where the hand is at ease if its accompaniment can go with it. It used to stay past the seventh fret.
- All the times that a measure was heard are put together, and every one of them gets the same notes.
- A bass goes up an octave where no hand can reach it under the tune. It used to be left out.
- An adaptation is as full as the music is demanding. A third of its notes used to be left out though the hands had room for them.
- Voices sing on. Mertz follows the bass and the inner voices of a song, keeps each together, and makes a voice pay for falling silent or coming back.
- A chord that is struck again as it was rings on instead, and only its bass repeats.
- A tune that nobody sings stays in one octave for longer.
- `--odd` says how much a tab sounds like music that somebody wrote, with a score for each of 35 questions, what it is called and whose it is. Among them are the auto-similarity of Shibata, Nakamura and Yoshii, the structureness of Wu and Yang, melodic expectation after Pearce, and compression after Louboutin and Meredith.
- The main version of `--levels` is as hard for a guitarist as the music is for the player it was written for, up to 5.8. The ceiling comes from 299 guitar pieces that examination boards have graded, and used to be 4.5 for everything.
- The harder the original, the more voices a tab keeps. From about Grade 6 it has one line between the tune and the bass, and from about Grade 8 two, such as the second violin and the viola of an orchestra.
- Without `--transpose`, a tune goes to the key that people would choose more often: one with many open strings and an open bass string for its home note, or the one it is in.
- `--tune found` finds the tune of a piano score by how it moves, and keeps it in the frets that suit the piece. A tune no longer goes to an octave where its accompaniment would lie above it.
- The tune that Mertz finds is the same on Linux as on macOS.
- Trills that a file writes out become one turn and a long note, and a passage in octaves is as low as the guitar goes.
- What comes back in a recording comes out the same. Measures that are alike, in any key, vouch for each other's notes, and every measure is put in one of the few rhythms that the piece is made of.
- The meter of a recording is right in 75 written pieces of 100, where it was 61. Long notes count for it now, and so does how much the music comes back after whole measures, and a piece may change from 3/4 to 4/4.
- A note that an accompaniment strikes over and over is quieter, and the first to go from a crowded passage.
- Gaps in a recording are no longer filled with the loudest sound in them, which struck notes again that were still ringing.
- Barlines are followed through a recording. A player who lingers used to put everything after it a sixteenth note off the beat.
- A long recording stays in time. After a minute everything used to be a third of a second late, and so were its dynamics.
- Beats are counted from the barline, and are dotted in 6/8. That goes for the accompaniment of an adaptation, for what is left out of an easier version, and for the score of its rhythm.
- Mertz tells the tune of a recording from what accompanies it by how it moves, how long and loud its notes are, and how much room they have. In songs that it wasn't fitted to, it finds more of the tune than the highest notes do, and makes up less.
- An adaptation leans into the character of the piece: bright, mellow, somber or stormy. Its tune only goes up the neck for the climax.
- `mertz compare a.json b.json -o both.svg` shows tabs of the same music next to each other.
- Mertz finds phrases in the rhythm of a tune, and only changes octave between them where it can. The data of a tab has its phrases and its character.
- `docs/research.md` has the studies behind the rules, and what was tried and left out.
- `rake observe` works out every weight again from `corpus/observations`, and `rake hooks` checks commits and pushes.
- `--beside other.mp3` confirms flourishes with a second recording of the song. Without one, only those that come back are believed.
- `--odd` lists places in a tab that sound like mistakes, such as stutters, dead space, off notes and jagged passages. With `--sections` it also says how much of the recording the tab carries, and its signal-to-noise ratio.
- A tune that is wider than a voice changes octave where it breathes. Its few highest notes used to pull all of it down.
- A score with thousands of accents, such as a concerto with its orchestra, no longer stops with a stack error.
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
