# Changelog

## 0.5.4 (2027-01-01)

**Fixed**

- A tune in chords that begins while a low note still rings is whole. Where its last chord came just before that note ended, the chords before it were left out as an accompaniment, and the tune came in late. In Rachmaninoff's Prelude op. 3 no. 2 the answer to the third bell began with its third chord.
- The answer to a low bell stays in one octave from its first note on. The tune could change octave in the middle of it, though not where it leaps up from the bell, so that first chord was at the eleventh and fourteenth frets and the next note a ledge below it.
- The tune no longer changes octave between two notes a step apart when there is only a short rest between them, as in the loud return of the same prelude. That happened in 341 places of 129 pieces, and does in 80 now.

## 0.5.3 (2027-01-01)

**Fixed**

- A tune in the pianist's left hand is the tune again without `--tune found`, as in the middle of Chopin's "Wrong Note" étude and of Rachmaninoff's *Élégie*, Op. 3 No. 1. Since 0.5.0 such places went to what the right hand plays above it.
- An open string that still sounds ends where the first finger comes down across it. It was written to ring on, which no string does under a barre, as in Grieg's *Arietta*, Op. 12 No. 1.
- A plan that Mertz 0.4 drafted, and nobody edited, is no longer followed where Mertz has found a pickup in the MIDI file since, as in Rachmaninoff's Prelude op. 3 no. 2.
- `mertz keys`, `chords` and the other commands for scores say so when they get a MIDI file, and what to do about it. They showed an error about byte sequences.

## 0.5.2 (2026-12-31)

**Fixed**

- Under a broken chord the hand stays in place and each finger takes the note that it lies over. The first finger ran from fret 1 to fret 4 and on to fret 3 in Grieg's *Arietta*, Op. 12 No. 1, and other fingers were taken from notes that they still held.
- Music that stays as it was written, such as a study by Sor, gets fingers for the whole piece too. They were chosen for each chord by itself, so most single notes had the first finger. No note, string or length changes.
- The little finger no longer crosses behind the ring finger where another choice is as near, and is used less where another finger does as well.
- A tab that goes past fret 19 no longer stops with an error when it is written as a PDF.

**Enhancements**

- Mertz makes a tab about 1.8 times as fast, and every tab stays the same. Its types are checked with Sorbet before a release and no longer while it runs. A program that passes something of the wrong type to one of its classes may get another error than Sorbet's `TypeError`.

## 0.5.1 (2026-12-30)

**Fixed**

- A full version no longer stops with `key not found` where a note of the tune doesn't fit on the strings and the hand has to jump next to it, as in Brahms's Intermezzo, Op. 118 No. 6.

## 0.5.0 (2026-12-29)

**Fixed**

- A piano piece whose tune comes back an octave higher, such as *Homesickness*, no longer starts an octave too low because of it. Mertz tries the tune in one octave for each part and in one for each phrase, and keeps what carries it better.
- A grip that you choose may use the little finger where the ring finger can't reach. Mertz said that nobody can hold `x24x2`.
- A first ending no longer runs straight into the second. MusicXML scores with repeats, endings, D.C., D.S., Coda or Fine were read as if those weren't there.
- A PDF shows the meter and the tempo. It had no meter at all, and most had no tempo.
- A tempo that hasn't changed isn't printed again, and letters that the PDF's fonts lack no longer turn into question marks.
- A tab of a score is titled with the name of the piece and its composer. It had the name of the file.
- Where no choice of frets reaches the next bass in time, the bass goes to another octave. *Heidenröslein* asked for a jump from fret 14 to fret 3 in a sixteenth, three times.
- A ritardando or a change of loudness no longer throws the tune of a piano piece up or down an octave and back, as it did in *Träumerei*.
- A few high notes no longer put a whole piece two octaves down among its own basses, as in Chopin's Waltz in A minor, if Mertz finds a tune that it can play higher.
- A well kept tune is no longer turned down for a torn one because a few of its notes lie past the twelfth fret, as in Rachmaninoff's Prelude op. 23 no. 6.
- A score with a measure that is a hair too long, such as Rachmaninoff's Étude op. 39 no. 1, keeps its barlines on the beat. Every barline after such a measure came ahead of its beat, and so did all that Mertz counts from there.
- A song with piano no longer loses notes of its tune to the piano, or jumps between octaves in it. In 45 songs 601 of 8,466 notes were missing, and now 3 are.
- Between verses, a tune in the pianist's left hand is played as the tune, and not the chord that repeats above it, as in *Erlkönig*. That goes for `--tune voice` too.
- `--duet` and `--tremolo` follow the singer of a song, and not the highest notes.
- A MIDI file that begins with an upbeat and doesn't say so had every barline in the wrong place. Mertz finds many of these pickups now, as in Rachmaninoff's Prelude op. 3 no. 2.
- `--pickup` together with `--measures` cut the music at the wrong barlines.
- Guitar scores on a plain treble clef that go down to a low D were played an octave too high.
- A part for a cello, or one hand of a pianist, had up to 43 of 100 notes thrown up an octave one by one. All of it moves to where it fits now.
- Jumps that no hand makes are gone where the tune itself leaps, as in *Salut d'amour*, and in music played as written, as in Gounod's *Ave Maria*, which had 27.
- Up to 1 move in 20 could come too soon for the left hand. Now the notes at those moments go, and the tune stays.
- A thinned chord could lose its third between a bass and a tune with the same name.
- A tab says where the tempo starts to change: accel., rit., a tempo, Tempo I, più mosso or meno mosso, and the number that a gradual change ends at. A gradual change had no mark at all. Where a score has words of its own, those are enough.
- MIDI, MP3 and WAV files no longer strike every note equally hard. The tune is the loudest, the bass comes next, and the inner notes are the softest.
- Crescendos and diminuendos in MusicXML scores were dropped. They are played step by step now, drawn in the PDF and written to MusicXML.
- A dynamic or a word after the last note of a measure was missing in MusicXML files.
- Where no tune is known, a top note that repeats is no longer as quiet as a drone.
- A tune that is torn between octaves no longer wins over one that is whole, as in Chopin's Nocturne in E flat and *Träumerei*.
- One high note no longer sends a whole passage down among its basses, as in the Agitato of Rachmaninoff's Prelude in C sharp minor.
- A tune is no longer turned down for being too fast when the version that hands can play has time for it, as in Grieg's *She Dances*.
- Where a singer has two notes to choose from, Mertz plays the higher one. The climax of *Ich grolle nicht* came out as the lower line.
- A plan that Mertz had drafted by itself, and nobody had edited, kept a song in its old arrangement for good. Now only an edited plan is followed.
- A recording of a piano could come out with measures that no hand can play. It is arranged around its tune now.
- A recording that changes speed got one tempo for all of it.
- Quick tunes lost many of their notes in the playable version, because every note had to be plucked. Grieg's *Butterfly* had 258 of 346 and has 330 now.
- Some pieces lost a large part of their notes because the next easier version was far thinner. There are steps in between now.
- Hammer-ons and pull-offs in a MusicXML score for guitar were ignored. They are kept where both notes fit on one string.
- A word or a tempo that a MIDI file has after its last measure no longer stops Mertz with an error.
- Music that is played as written keeps its octaves. Notes, often the top of a run, went to another octave to save the hand a move.

**Enhancements**

- Mertz reads printed music: `mertz book.pdf --pages 3-5`, or a picture. On clean pages it finds 93 to 100 of 100 notes, and in a book from the 1840s mostly 82 to 96. `--score` keeps the score it read, so that you can correct it. `mertz setup` gets the models.
- A tab says which version of Mertz made it, in its `.json`, `.musicxml` and `.pdf` files.
- A chord that lost its third gets it back where a string is free and the hand is there already. The third tells major from minor. In eight pieces 301 beats lack theirs now, and 386 did before.
- `mertz song.mid` writes what hands can play, and says how many notes it left out for that. `--difficulty full` writes everything that fits on the strings, as before. Music that is played as written stays whole. A plan from an earlier version that sets no difficulty stays full too.
- A song with one singer, or one instrument over a piano, is arranged around that part by itself. Mertz goes by the names, sounds and words in the file, and says which part it took. `--tune found` looks for the tune in every part instead. A plan that you have edited still goes first.
- Mertz tries the highest notes as the tune where nothing else carries enough of it.
- `mertz chords`, `keys`, `fill`, `bass` and `parallels` recognize guitar notation by themselves. `--no-guitar` overrules that.
- Whatever Mertz finds that a file doesn't say, it says in one line, with the option that overrules it.
- `mertz --help` is short. The rest is under `mertz help options` and `mertz help tools`.
- `mertz song.mid` aims below ABRSM Grade 7, where it used to go up to Grade 8. The tune and its accompaniment take turns before a running figure is given up. In 48 pieces 5 are still above Grade 7.5, where it was 24.
- The first beat of a measure is slightly louder. In MP3 and WAV files a thumb on several strings brushes over them, and the last measure slows down a little unless the tempo changes there already.
- Mertz compares its ways of arranging a piano piece as they would be written: how much of the tune is there and in its octave, how high the hand goes, how fast, and how bright the tune stays.
- Repeats are written out in the order that they are played, and Mertz says how. `--measures` takes the numbers on the page of the score and plays what comes again once. Plans that an earlier version made for such scores count other measures, so delete them.
- The tune of an arrangement keeps one octave for longer. It changes for a long passage, sooner where the tune breathes, or where the texture changes.
- A PDF says where the left hand goes: a Roman numeral where it moves, C for a barre, and the fingers of the first chord there. A line shows how long a note of the tune is held, and silence has rests.
- Most tabs take 20 to 45% less time, and are the same note for note. A hard piece takes longer than before, up to a minute or so, because Mertz looks for the version that hands can play.
- Quick notes on one string are hammer-ons and pull-offs: an arc with h or p in the PDF, `1h3` and `3p1` in text, and in MusicXML and JSON. They sound softer than plucked notes. `mertz audit` knows them, and doesn't call one late.
- Songs with a soloist take about half as long, and come out in an easier key where there is one about as good.
- Mertz says when it arranges a song anew although an old draft lies next to it.
- Mertz finds out which model hears a recording better, also with `--bpm`. `--no-piano` turns that off.
- `--piano` is about twice as fast.
- The faster a passage goes, the fewer chords an arrangement has. The bass, open strings and single notes imply the rest. Slow passages keep their chords, and the tempo stays.

## 0.4.0 (2026-12-28)

**Arrangements**

- `mertz song.mid` keeps the tune of piano music whole more often. Where a plan would lose notes of it, tear it between octaves or find no way to play it, Mertz looks for the tune and puts it over a bass, and says so. It did so for 25 of 80 pieces. They take about ten seconds longer, and have no plan to edit.
- An arrangement keeps to its original: notes may go or change octave, and none are made up.
- The tune stays in its octave for longer. It changes between phrases, where the texture changes or after a long wait, and not in the middle of a run. It goes up again after a high passage that brought it down. It no longer goes down to suit the basses of a key, or to an octave where its accompaniment would lie above it. It goes down to where the hand is at ease if its accompaniment can go with it, where it used to stay past the seventh fret.
- A tune that is wider than a voice changes octave where it breathes. Its few highest notes used to pull all of it down. A slow tune that leaps back and forth keeps its low notes, and no note of a tune goes because a hand can't reach it together with two others.
- What belongs together stays in one octave. An accompaniment keeps its order from low to high, stays where it was written if it can, and never lies under its bass. Each note asks those around it where they are, and goes there or not at all. In Chopin's "Wrong Note" étude one repeated note in ten used to come back in another octave, and now it is one in 25.
- What is written high above a tune, such as bells or a broken chord, stays above it. It keeps one octave for as long as it has room there, with both notes of a pair, and goes no higher than the fifteenth fret. It only goes when the accompaniment can't do more than play on the beats.
- Accompaniments walk evenly. A chord thins out to one note before its moment goes. Where a figure can't be whole, it gives up the same places in the beat for a few measures at a time, and in the versions of `--levels` one that would have holes in it plays on the beats instead.
- Arranged music rings, as under the pedal of a piano. An accompanying note sounds until its string, its finger or the hand is needed elsewhere, a note one or two half steps away is struck, or the measure ends. It gets no harder to play. Only broken chords and measures on one harmony do that, and short notes and walking basses stay dry.
- Voices sing on. Mertz follows the bass and the inner voices of a song, keeps each together, and makes a voice pay for falling silent or coming back. The harder the original, the more of them a tab keeps: from about Grade 6 one line between the tune and the bass, and from about Grade 8 two, such as the second violin and the viola of an orchestra. A third of the notes used to be left out though the hands had room for them.
- More basses are there where a measure begins, as low as they were written if a hand gets to them. A bass that no hand can reach under the tune goes up an octave, where it used to be left out. No note of the accompaniment goes under it and turns the chord over. A bass stays where nothing else sounds, and in a measure that hardly moves, though the measures around it are too hard.
- A chord that is struck again as it was rings on instead, and only its bass repeats. Chords that a file writes out as two halves, or rolled, are one chord, also when a trill runs up to it, and ring for as long as nothing else comes. A note that rings for long costs more to leave out. When a bass is also in the chord above it, the tab has it once, where it used to be on two strings or missing.
- Trills that a file writes out become one turn and a long note. A long trill goes on at a pace that a guitar can play. A passage in octaves is as low as the guitar goes.
- A broken chord over a slower tune is recognized for as long as it runs on, with the notes that its hand holds on the way, and is played over the tune, lightly. The music used to lurch where it turned from accompaniment into tune and back.
- A note that comes between all the others, such as the open B string in *Asturias*, stays where it was written, with the tune under it. The fingers repeat it and the thumb has the tune.
- Without `--transpose`, `--tune` and `--duet` pick the key that people would choose more often. How high the tune lies counts, so a bright tune stays bright, and so do the basses, open strings up to a quarter of the notes, and an open bass string for the home note. The key that a piece was written in is tried as well. The keys that people chose for 37 piano pieces are among the first three for 29 of them. A song in D gets the sixth string in D when that brings back its low notes.
- An arrangement leans into the character of the piece: bright, mellow, somber or stormy. Its tune only goes up the neck for the climax.

**The left hand and difficulty**

- The fingers of the left hand in arranged music are chosen with the whole piece in mind. A finger that holds a note stays on it while others play what comes, where it used to be asked to do both. The hand moves as little as it can, fingers do not hop to another string when a free one is near, and a place that comes again gets the same finger. A note ends early only when no hand could hold it, and the tune last of all.
- The left hand has time for its moves. How long people get for one comes from 299 graded guitar pieces, by how far it goes and with how many fingers. Mertz looks for a way to play it that keeps to it, and `--levels` leaves out what no way of playing has time for: always in the lighter versions, and in the main one if more than 1 move in 20 comes too soon. In Chopin's "Wrong Note" étude that was 53 places.
- The left hand is given no jump that nobody makes in the time, such as from fret 1 to fret 8 in a sixteenth, where other strings have the same notes nearer. In 63 songs, 8 measures have one, where it was 24.
- With `--levels` and `--difficulty`, an arrangement gives the left hand a rest. Where more than 4 chords in 4 seconds, 6 in 8 or 8 in 16 make the hand let go or move in a hurry, Mertz looks for a way to play it that stays, and then takes notes from the chords. The tune, the bass at the start of a measure, half steps against them and the rhythm stay. That is what 95 in 100 graded pieces from Grade 6 to 8 have at most. `--levels` prefers a version that is within it, and a line says so when a tab still asks for too much. Music that is played as written is left alone.
- The main version of `--levels` is as hard for a guitarist as the music is for the player it was written for, up to 5.8 of 10. The ceiling comes from the same graded pieces, and used to be 4.5 for everything. No main version is harder than ABRSM's Grade 8, unless it would lose its tune or its bass.
- A piece that is past Grade 8 loses notes from its chords before the running notes between the beats. When a piece is made easier, a chord that lasts keeps its third longer, and the last chord keeps it for good, with its top and its bass, on the beat or off it. A note that an accompaniment strikes over and over is quieter, and the first to go.

**New commands and options**

- `mertz setup` gets everything that recordings and MP3 files need, and `mertz setup --check` says what is missing. It shows the commands for other programs before it runs them. `bin/setup` runs it too, and `bin/setup --dev` gets what a contributor needs.
- `--sections` hears recordings with many instruments or several speeds: each section at its own pulse and in its own meter, which may change from 3/4 to 4/4, with quiet notes, flourishes, dynamics, and the tune in a line of its own. What comes back comes out the same, a verse in another key stays in it, and a player who lingers doesn't put the rest off the beat. In written pieces the meter was right in 75 of 100. It also finds the beats and barlines of a MIDI file that somebody played in at a keyboard.
- `--piano` hears a recording of a piano with a model of its own, Transkun. In 10 pieces 92 of 100 notes that it writes down are right, where `--sections` alone gets 60, and it has 91 of 100 that were played. It keeps a note that is struck again while it still sounds, and writes how loud the recording is as dynamics.
- `--beside other.mp3` compares with a second recording of the song. It confirms flourishes, which otherwise are only believed if they come back, and with `--piano` it helps to find the tune.
- `--tune found` finds the tune of a piano score by how it moves, how long its notes are and how much room they have, and keeps it in the frets that suit the piece. It finds a tune that sings under a broken chord, goes between two strands, or lies in one hand while the other rocks between two chords, as in Rachmaninoff's Élégie, Op. 3 No. 1. It leaves out chords that are struck while a note of the tune is held, as in Chopin's Prelude in E minor or Grieg's "Solveig's Song". In 148 songs, 64 in 100 notes that it takes while somebody sings are sung, and it misses 17 in 100 that are. Music that nearly fits a guitar as it is, such as *Asturias*, is left alone, with all of its notes in their octaves.
- `--odd` lists places in a tab that sound like mistakes, such as stutters, dead space, off notes and jagged passages. Where a measure comes back, also in another octave or a fifth away, it finds a note that is missing, late, wrong or too many. With `--sections` it also says how much of the recording the tab carries, and its signal-to-noise ratio.
- `--odd` says how much a tab sounds like music that somebody wrote, with a score for each of 35 questions, what it is called and whose it is. Among them are the auto-similarity of Shibata, Nakamura and Yoshii, the structureness of Wu and Yang, melodic expectation after Pearce, and compression after Louboutin and Meredith. What counts most is whether the music is alive: how phrases differ, and how much harmony and variety there is. It also says how many notes are in the octave of those around them, and that it can't judge music without a tune.
- `mertz compare a.json b.json -o both.svg` shows tabs of the same music next to each other.
- `mertz -` reads a song from standard input, and `-o -` prints the text tab.
- `-h` and `-v` work, short for `--help` and `--version`.
- [`docs/research.md`](docs/research.md) has the studies behind the rules, and what was tried and left out.

**What Mertz says and writes**

- A text tab of arranged music says how many notes of the original it keeps, and how many are in another octave. It said that none were left out. The PDF counts those that were left out in the same way. The header says how far the music is transposed, where it said +0.
- `mertz audit` lists the moves that there is no time for, and counts as many as the tab's own `-o song.json`. It goes by how long a note is held, and not by how long it is written in its chord. A tempo that changes inside a measure counts from there, and no longer from the end of the measure.
- `--json` and the data of a tab have the busiest passage for the left hand, with its measures, the new grips and changes of position a second and whether that is too much, and how many moves come too soon. `--json` has what `--odd` and `--insights` found, and `-o song.json` has the phrases and the character of the tab.
- The grade in a JSON file has two decimals. A tab just within Grade 8 used to be rounded past it.
- MIDI files have the pickup, the key and the dynamics of the tab, and say over the notes what the tab says, such as where a section starts, as markers. A program that reads one, Mertz included, counts the pickup as measure 1.
- MusicXML files say how much longer a note rings than it is written, in the `release` of the note, and give tempos to two decimals. After a pickup, triplets are written without ties. A dynamic is no longer lost in the lower voices when the next measure is shorter.
- The sound of a string has more of its own note than of any overtone. In 17 of 44 notes it had less, and some of those sounded an octave too high in MP3 and WAV files.
- When a plan asks for a difficulty, Mertz says so, and the top of a plan explains its tuning, key, pickup and tracks too. In a terminal, a line says that the work has started.

**Faster**

- The `mertz` command takes a third to two thirds less time. It doesn't check types while it runs, and the searches for frets and fingers only build what they keep. It also turns on [YJIT](https://docs.ruby-lang.org/en/master/jit/yjit_md.html), which makes it about half again as fast.
- A long, busy piece is arranged at least twice as fast. `--levels` takes about a quarter of the time on a study that took 35 seconds, because Mertz remembers how to play what is left of a tab and how hard it is.

**Options that did nothing**

- `--tuning`, `--transpose`, `--bpm` and `--pickup` also work for music that is arranged, and go before what a plan says. `--tune` arranges without the plan. They used to do nothing once there was one.
- `--capo` is turned down for music that has to be arranged. It used to be ignored.
- Options that don't go together, such as `--levels` and `--duet` or `--sections` and `--bpm`, and options that a command has no use for are errors, before any work. They used to be dropped without a word.
- `--measures 9-24` writes `song-measures-9-24-guitar.pdf`, and keeps a plan of its own, `song-measures-9-24-plan.yml`. It used to write over the tab and the plan of the whole song.
- `--bpm` goes from 10 to 600, and a capo or a pickup that can't be is refused with a sentence.

**Fixed**

- Everything in Mertz knows the pickup. After a pickup of an eighth, `--tune slow` looks for the tune on the beats and no longer between them.
- In 6/8, `--duet`, `--tune slow` and plans count two beats in a measure, not three. Beats are counted from the barline, and are dotted in 6/8, also for what is left out of an easier version.
- Two hands that play different rhythms at once share one grid, so no note is written at a time that is in neither of them.
- An excerpt in a meter such as 5/8 keeps every note where it is.
- A note ends when its string is struck again, also by the thumb in `--tremolo`, and where the choice of frets moved the next note there. A tune in tremolo rings on through the strokes of the thumb.
- A dynamic after the last note of a score no longer ends in an error, and a score with thousands of accents, such as a concerto with its orchestra, no longer in a stack error.
- `--duet` says so if there is only a tune and nothing for a second guitar. It used to crash.
- `mertz fill --chords` writes three chords in a measure of 4/4 as triplets. They used to come early and short. It refuses a number of chords that it can't write, such as five.
- `-o` no longer writes over the song that a tab is made from. `fill` and `bass` only write MusicXML, where they wrote that into files of any name.
- When two ways to pluck cost the same, Mertz always takes the first, so a tab has the same letters on every computer.
- Mistakes such as a missing folder, a damaged MIDI file or score, `--capo 30` or `bpm: 0` in a plan get one line instead of a backtrace, and Ctrl-C gets none. A meter without beats used to never end, and a tempo of 0 in a file is ignored. Errors are printed even with `RUBYOPT=-W0`.
- Mertz knows a MIDI file with another extension, says which files it reads when it gets a PDF or a text file, whatever that is called, and suggests a command when one is misspelled. It used to get ready to listen to a text file.

**Fixed in recordings**

- A long recording stays in time. After a minute everything used to be a third of a second late, and so were its dynamics.
- A recording is read from its first note, also one that is cut off in the middle, and a song keeps its tempo to the end.
- Gaps in a recording are no longer filled with the loudest sound in them, which struck notes again that were still ringing.
- A recording can have a colon in its name. One whose two channels cancel each other out is heard, and one with nothing but silence or faint noise is refused.
- The first recording installs its gem for the Ruby that runs Mertz, and not for whichever comes first on the `PATH`.
- A model that was only half downloaded is downloaded again, and trouble with the network is explained.
- A download from the web works whatever your settings for yt-dlp write beside it. The address of a MIDI file or a score is refused with a reason.

**For Ruby code**

- The classes are in namespaces that say what they are for: `Theory`, `Scores`, `Songs`, `Voices`, `Guitar`, `Tabs`, `Harmonizing`, `Listening`, `Arranging`, `Grading`, `Judging` and `Teaching`. Code that names them has to change: `Mertz::Chord` is `Mertz::Theory::Chord`, `Mertz::Arranging::Midi` is `Mertz::Songs::Midi`, and `Mertz::Arranging::Export` is `Mertz::Tabs::Export`. [The reference](docs/reference.md#classes) lists them. `Mertz.tab` and the `mertz` command work as before.
- `Mertz.tab` takes the options of `Maker` and a `Pathname`. `Maker` takes a `bpm`, and remembers its tab. `Maker.new(source, hardest: 7.5)` keeps the main version of the levels below another grade than 8.5, if the piece can bear it.
- Mertz no longer runs `gem install` when it reads a recording. It says what to add to a Gemfile. The command still installs it.
- The song has the pickup, with `Song#with_pickup`. `Arranging::Converter` and `Source.new` no longer take it.
- The arranger that only took songs in 4/4 with three tracks is gone. No command used it, and `--tune voice` makes easier tabs of any song.
- The gem has every page of the documentation that its README links to.
- To work on Mertz, `rake observe` works out every weight again from `corpus/observations`, `rake oddities` plants mistakes in the corpus and counts those that are found, and `rake hooks` checks commits and pushes.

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
- A figure that comes back gets the same frets and fingers each time, if that costs little.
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
