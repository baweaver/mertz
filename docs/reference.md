# Reference

`mertz help` shows what most people need. `mertz help options` has everything else for a tab, and `mertz help tools` the commands for chords, keys and checks.

## How it decides

1. It reads the song. A MusicXML score also gives the pickup, the meter and the staves, and its [repeats](#repeats) are written out. Many MIDI files begin with a [pickup](https://en.wikipedia.org/wiki/Anacrusis) and don't say so, and then every barline is in the wrong place. If the basses, the long notes, the changes of harmony and the full chords all come elsewhere, Mertz moves the barlines there and says so. A recording gives only pitches and times, so the beat is a guess.
2. It fingers the music as written, trying the usual tunings. Guitar music that is stored at its written pitch, [an octave above where it sounds](https://en.wikipedia.org/wiki/Transposing_instrument#Transposition_at_the_octave), comes down an octave, and Mertz says so. `--transpose 0` leaves it where it is.
3. If more than 1% of the notes don't fit, or more than 3% of the music lies above the twelfth fret, it arranges the music. It does the same if more than 5% had to change octave and that tore the tune apart. Music on a single track stays as it is, because its hands can't be told apart. If more than a tenth of its notes don't fit there, as in a part for a cello, all of it goes to the octave or the key that suits it, if that is much better. `--transpose 0` leaves it. What stays as it is keeps its octaves, and the hand moves for them. A note only goes to another octave where the hand has no time to get to it, and hardly ever out of the middle of a run.
4. If somebody [sings, or plays over a piano](#a-singer-or-a-soloist), it arranges the music around that part, as with `--tune voice`, and says so.
5. It arranges by a [plan](#plans) first. A plan is easy to play and to change, but it has one octave for each section and takes the top note on the beat for the tune. Unless the plan is nearly whole, Mertz also looks for the tune and puts it [over a bass](#a-tune-over-a-bass), as with `--tune found`, and takes the better of the two, as each would be written with its notes thinned for the hands. What counts is how much of the top line is there and stays in its octave. A note that is missing or starts in another octave than the one before it costs as much as a moment above the twelfth fret or one that the left hand gets to too late, past the 3% and 5% that are usual. Each octave that the tune lies lower than it was written costs as much as a fifth of its notes, so a bright tune only comes down if the other is badly torn. If even the better of the two has less than 85% of the line, Mertz tries `--tune top` as well, and takes that if it is worth more. It never chooses `--tune slow`: nothing in the notes tells reliably where that is right.
6. Arranged music rings, as under the [pedal](https://en.wikipedia.org/wiki/Sustain_pedal) of a piano. An accompanying note sounds until its string, its finger or the hand is needed elsewhere, a note one or two half steps away is struck, or the measure ends. Only broken chords and measures on one harmony do that. Short notes and walking basses stay dry.
7. It leaves out of an arrangement what hands can't play in time, or what would make it [harder than it may be](#how-hard-it-may-be), and says how many notes that took. An arrangement that is easy enough stays whole. So does music that is played as written, however hard it is, because most of that was written for guitar. `--difficulty full` keeps everything that fits on the strings.

### What it finds by itself

Mertz says each of these in a line, with the option that overrules it. Where it isn't sure, it says nothing and goes by the file.

| What | How it tells | How often that is right | Overrule it |
| --- | --- | --- | --- |
| A [pickup](https://en.wikipedia.org/wiki/Anacrusis) that a MIDI file doesn't mention | Basses, long notes, changes of harmony and full chords come in another place of the measure than its barline, at least three of the four most of all there | With the pickup of 117 scores hidden, it found 38 and was never wrong. In 244 scores without one it found none | `--pickup 0`, or another length |
| Who [sings, or plays over a piano](#a-singer-or-a-soloist) | The name or the sound of the part, or the words under it | Only where the file says so | `--tune top` or `--tune found` |
| Guitar notation on a plain treble clef, which sounds an octave lower | The name or the sound of the part. Without either, notes more than an octave apart keep sounding together on one staff, down to the open strings | 61 of 61 guitar pieces with a name and 49 of 61 without, and none of 298 other scores | `--transpose 0`, or `--no-guitar` for the tools |
| Music on one track that doesn't fit where it is written | More than a tenth of its notes are off the strings, and another octave or key at least halves that | It moved 15 of 20 staves for a low or wide part, and none of 122 guitar pieces | `--transpose 0` |
| Which model hears a [recording](#recordings) better | One hears a few seconds first, and has to find what the other is sure of | Of 52 synthesized recordings that went to the model for pianos, 48 came out as well as with the other one or better | `--no-piano` |
| A [recording](#recordings) that goes on at another speed | Its steps keep another length for eight seconds or more | It noticed 14 of 28, and of 115 others it spoke up for two, which do change | `--bpm` |

Places that [sound like mistakes](#odd-places) are only listed with `--odd`, because none of them is certain.

Give `--tuning`, `--transpose`, `--pickup`, `--key` or `--bpm` to overrule it, also where a [plan](#plans) says something else. `--bpm` is one tempo for the whole piece. `--capo` is only for music that is played as written.

## Files

`-o` takes a file name, and the extension decides what you get. Repeat it for more than one.

| Extension | What you get |
| --- | --- |
| `.pdf` | [Tab with measures](#on-the-page), and stems that show the rhythm |
| `.txt` | Text tab, one column for each note or chord |
| `.musicxml` | Notation and tab for a notation program |
| `.json` | A web page or another program that draws or plays it, with every number behind the difficulty |
| `.mid` | The notes as the tab plays them, [each as loud as a player would](#how-it-sounds), in strict time. What the tab says over them is there as markers |
| `.wav`, `.mp3` | The tab played on a [synthesized string](https://en.wikipedia.org/wiki/Karplus%E2%80%93Strong_string_synthesis), [as a guitarist would play it](#how-it-sounds). MP3 needs [LAME](https://lame.sourceforge.io) or [FFmpeg](https://ffmpeg.org) |

For arranged music, the text tab says how much of the original it has, such as "Kept from the original: 222 of 282 notes, 162 of them in another octave". A tune that moves down as a whole counts as moved too.

Each `.json`, `.musicxml` and `.pdf` file says which version of Mertz made it: `mertz` in the first, `software` in the second, and the creator in the properties of the third.

### On the page

- **At the top:** the title and the composer, if the score names them. Otherwise the title is the name of the file. The fonts that every PDF reader has are for western Europe, so Cyrillic is spelled in Latin letters, and other scripts are left out.
- **Meter and tempo:** at the start, and where they change. A file that gives no tempo is played at 120, and the page says so.
- **V:** the left hand moves to [fifth position](https://en.wikipedia.org/wiki/Position_(string_instruments)), with the first finger at fret 5. The small numbers before the frets are the fingers of the first chord there. First position isn't marked at the start.
- **C V and ½C V:** a [barre](https://en.wikipedia.org/wiki/Barre_chord) at fret 5, over five or six strings or over fewer.
- **A line after a note:** hold it. Only notes of the tune have one, and what rings into a measure where nothing is plucked at first.
- **An arc over two frets, with h or p on it:** a [slur](#slurs), as a hammer-on or a pull-off. Only the first note is plucked.
- **p, i, m and a:** thumb, index, middle and ring finger of the plucking hand. A measure that is plucked like the one before has no letters.

`-o -` prints the text tab instead, and `mertz -` reads a song from standard input.

## Repeats

A MusicXML score may have [repeat signs](https://en.wikipedia.org/wiki/Repeat_sign), [first and second endings](https://en.wikipedia.org/wiki/Repeat_sign#Usage), and jumps such as [D.C. al Fine](https://en.wikipedia.org/wiki/Da_capo) or [D.S. al Coda](https://en.wikipedia.org/wiki/Dal_segno). Mertz writes the music out in the order that it is played, and says so in one line:

```
Wrote out the repeats: measures 0-13, 1-13, 1-12, 14-61 of the score, counted here as 0-86. To play what comes again only once, add --measures 0-61.
```

The hand has to get from the end of a repeat back to its start, and from there into another ending, so Mertz fingers those moves like all others, and a recording has all of the music in it. The tab is longer for that. It is usually the same when it comes again.

- **`--measures`** takes the numbers on the page of the score. It plays what comes again once, and goes back only for a second ending. A measure that is split at a repeat sign counts as one. Two endings without the music before them never follow each other, so of those it plays only the longer one, or the first.
- **Everything else** takes the numbers of the tab, which count on through the repeats: `--highlight`, plans, and what Mertz says about a measure.

After a jump, repeats aren't played again and the last ending is the one that counts. Where the signs don't fit together, such as an ending without a repeat sign or a jump to a sign that isn't there, Mertz says in which measure. Then it plays each measure once, and of several endings only the last.

A MIDI file has no repeat signs, and its measures are counted from the start. `chords`, `keys`, `fill` and `bass` read a score as it is printed.

## Plans

When Mertz arranges a song by a plan, it writes `SONG-plan.yml` with the choices that no rule makes well. Edit it and run the same command again, and Mertz follows it. A plan that nobody changed doesn't bind it: a newer version may arrange the song in a better way, and says so if it does. It knows its own plans by a [checksum](https://en.wikipedia.org/wiki/Checksum) in the last line, or, from Mertz 0.4, by drafting the same plan again. Delete an edited one to start over. It is [YAML](https://yaml.org), and the top of the file explains each setting. This one is for a piano piece with four tracks, and yours has other numbers:

```yaml
tuning: drop-d
transpose: 1
difficulty: playable
right: [1, 2]
left: [3, 4]
sections:
  - {from: 0.1, texture: chords, octave: -1, notes: 3, bpm: 44}
  - {from: 13.1, texture: chords, octave: 0, notes: 3, bpm: 44, bpm_at_end: 34}
  - {from: 14.1, texture: arpeggio, octave: 0, notes: 4, bpm: 138}
```

The first run writes the options that you gave it into the plan, such as `--difficulty 4`, and later runs keep to them, whether you edit the plan or not. An option that you give later goes before the plan and doesn't change it. An edited plan without a `difficulty` has no limit and makes the full version, as those from Mertz 0.4 and earlier do. Add `difficulty: playable` to it for what hands can play. `--transpose auto` leaves the key to the plan. `--tune` and `--duet` arrange without one, and so does Mertz where a plan would lose the tune. It says so then. With `--measures 9-24` the tab is called `SONG-measures-9-24-guitar.pdf` and the plan `SONG-measures-9-24-plan.yml`, so that neither takes the place of the one for the whole song. `--plan FILE` takes another.

It keeps the whole tune, lets low bells ring on open strings while the hand moves, and thins the chords to what lies near the hand. It takes the top note for the tune, so a tune in the left hand gets lost. Dynamics come from the score: loud passages get full chords, with the bells struck in octaves, and quiet ones stay thin. Tempos come from the score too. Add `bpm_at_end` to a section that speeds up or slows down. The tune keeps its octave through a change of tempo or loudness, and only changes it for a longer passage, first of all where it breathes, or where the texture changes. It goes two octaves down only where more than a tenth of a passage would still lie past the fourteenth fret after one, or a note past the last fret. Better octaves are up to you.

## Fingers

Under the strings are the letters of the [plucking hand](https://en.wikipedia.org/wiki/Classical_guitar_technique#Fingering_notation): p for the thumb, i for the index, m for the middle and a for the ring finger, from the lowest string up. A measure that goes on with the pattern of the one before it has none. The `.musicxml` file has them on every note, and the fingers of the fretting hand as well.

The plucking thumb takes the basses, higher strings go to fingers further from it, and fingers take turns. Compared with 1,921 notes that people wrote fingers for in 38 scores, Mertz agrees about thumb or finger for 90% of them, and about the exact finger for 61%. One finger for each string would get 87% and 55%. The price of the ring finger was picked on these same scores. Where it differs, there is often more than one good answer.

The fingers of the fretting hand in arranged music are chosen with the whole piece in mind. A finger that holds a note stays on it while others play what comes, the hand moves as little as it can, and a place that comes again gets the same finger. A note ends early only where no hand could hold it, and the tune last of all.

## Slurs

In a slur the left hand sounds a note by itself. For a [hammer-on](https://en.wikipedia.org/wiki/Hammer-on) a finger comes down on a string that still sounds. For a [pull-off](https://en.wikipedia.org/wiki/Pull-off) it leaves the string to a lower finger that is there already, or to the open string. A plucked note needs both hands at the same moment, and for a quick step up on one string there is no time for that. A hammer-on sounds when its finger lands.

Mertz slurs where notes come between 0.08 and 0.15 seconds apart, on one string and at most three frets from each other, with nothing else struck at the second one. One hand has to reach both along with everything that it holds. There are at most three notes to a pluck, and the pluck goes on the beat or the half of it if there is time. The left hand is as quick as it was, so a shift needs all of its time and speed counts the same. Only the plucking gets easier in the [difficulty](#difficulty).

In a PDF and in a notation program a slur is an arc. In text it is `3h5` or `5p3`, and the `p` below the strings still means the position. In MIDI and sound a slurred note is a little softer.

Music without a tune that Mertz knows, such as a guitar piece that is played as it is written, only has the slurs that it came with. Those are read from a MusicXML score that calls them hammer-ons and pull-offs. An arc alone may also be a phrase, so it doesn't count. The ones that end up on two strings are left out.

## Insights

`--insights` tells you how to approach a piece:

- **Techniques:** up to six that at least a twentieth of the measures need, such as [barres](https://en.wikipedia.org/wiki/Barre_chord), shifts, [arpeggios](https://en.wikipedia.org/wiki/Arpeggio#Guitar), [tremolo](https://en.wikipedia.org/wiki/Tremolo), a walking bass or a tune over an accompaniment. Each says in which measures it is and how to practice it, and an arpeggio also which fingers pluck it.
- **The music:** which part comes back, where the high point is, the tuning, and where the tempo changes.
- **What to do first:** the plucking, the hardest measures, and then the whole piece.

Mertz reads all of this from the tab, so it can't tell you about tone, phrasing or posture. A teacher can.

## Practice

`--practice` writes a second file next to the tab, such as `song-guitar-practice.pdf`. It takes the three hardest measures, the easiest of them first, and gives each up to three exercises: the plucking alone on open strings, twice; the change of chord that needs the most fingers to jump, back and forth; and the whole measure twice, at 60% of the tempo. With `-o song.mp3` you can play along.

## Tremolo and harmonics

`--tremolo` keeps a long tune sounding by plucking it over and over, as in [Recuerdos de la Alhambra](https://en.wikipedia.org/wiki/Recuerdos_de_la_Alhambra). The thumb starts each group of four with the bass and then walks through the chord, and the ring, middle and index fingers repeat the tune. Notes that are too short stay as they are, and so does the easy version of `--levels`. Strokes are thirty-second or sixteenth notes, from 6 to 14 a second. The patterns are `pami`, the usual one, `pimi` and `pmim`, which spare the ring finger, and `pima`:

```bash
mertz song.mid --tremolo pimi
```

Without `--tune`, the tune is the part of a [soloist](#a-singer-or-a-soloist), or else the highest line.

`--harmonics` turns notes from the eighth fret up that last half a second or more into [harmonics](https://en.wikipedia.org/wiki/Guitar_harmonics), where the hand can reach them. On the page `<12>` means to touch the open string at the twelfth fret, and frets 5 and 7 work too. `3<15>` is an artificial harmonic: hold the third fret, touch the string at the fifteenth with the index finger of the plucking hand, and pluck with another finger. Those take a second or more. A tab with a capo has none.

## A tune over a bass

`--tune` arranges in another way, for songs and for piano pieces with a clear tune. It keeps every note of the tune that hands have time for, and with `--difficulty full` every single one. It lets each bass note ring until the next one, and fits in as much between them as the hand has room for.

| `--tune` | Where it finds the tune |
| --- | --- |
| `voice` | The first part, and the top of the piano where the voice rests |
| `top` | The highest note at each moment |
| `found` | The line that moves like a voice, wherever it is. It stays in the frets that suit the piece, and climbs for the high point |
| `slow` | The highest of the longer notes, over triplets or other quick figures |

### A singer or a soloist

Without `--tune`, a song is arranged as with `--tune voice` if the file says that one part has the tune and the others accompany it:

- One part is a singer's. It is called Voice, Singstimme, Chant, Soprano or the like, has the sound of a [choir or a voice](https://en.wikipedia.org/wiki/General_MIDI#Ensemble), or has the words in a score. A piano or a guitar plays too.
- Or one part is an instrument with a line of its own, such as a violin or a flute, and only a piano, an organ or a harp plays with it.

It doesn't matter which track that is. Where the soloist rests, the piano has the tune, also where that is in the left hand under chords that repeat, as in Schubert's [*Erlkönig*](https://en.wikipedia.org/wiki/Erlk%C3%B6nig_(Schubert)). `--duet` and `--tremolo` take the same tune. Mertz names the part that it chose. For the tune in every part add `--tune found`, or `--tune top` for the highest notes. A [plan](#plans) from an earlier run is only followed if you edited it.

How a part looks doesn't count, since a guitar piece with a track for each voice looks the same. Two singers, a choir, a string quartet and a piano for four hands have no soloist, and neither has a file that doesn't say who plays.

With `found`, chords that are struck while a note of the tune is held stay out of it, and one hand can sing while the other rocks between two chords. Music that nearly fits a guitar as it is, such as [*Asturias*](https://en.wikipedia.org/wiki/Asturias_(Leyenda)), stays as it is written.

A tune changes octave only where it has to, and where it rests if possible. The bass keeps its shape in the same way. A figure in the accompaniment stays in one octave, the one it was written in if it can, and a note with no room there is left out. What is written high above a tune, such as bells, stays above it.

Unless you give `--transpose` and `--tuning`, Mertz tries the key of the piece and A, C, D, E and G, in standard and drop D tuning. With `voice` it makes a second one where another key may be easier. It takes that if it is, but a tune only sinks far for it if the first is harder than Grade 7. It goes by how many notes stay, how easy they are, how high the tune lies, and how many basses are open strings or too low for the guitar. A home note on an open bass string helps, and so does staying in the key. Open strings help up to a quarter of the notes. Of 37 piano pieces that people arranged for guitar, their key is [among its first three](research.md#in-use) for 29.

`--duet` shares the same notes between two guitars: the tune with a note under it on the beat, and the bass with the rest of the chords. You get a tab for each, such as `song-guitar-1.pdf` and `song-guitar-2.pdf`, and one recording of both if you ask for `.mp3` or `.wav`.

## Difficulty

Every tab gets a grade from 1 to 10. Each measure is graded by itself, by grips, chord changes, shifts, speed, how far up the neck the hand is and how hard it is to pluck, and the tab gets the average. In an arpeggio or a straight scale, speed counts for half. Jumping to a whole chord counts most, and grows with the square of the speed. Past 4 a measure counts for less and less, so one awful measure can't decide what a whole piece gets.

`--difficulty 4` sets a ceiling for the whole piece. No three measures in a row may be more than two and a half times as hard, and no single one more than five times. Where they are, Mertz sheds a little more each time:

1. Phrases of the tune that go past the fifteenth fret, or have more than a quarter of their notes past the twelfth, come down an octave, each as a whole. With a ceiling of 1 or 2 the limit is fret 3 or 5
2. Notes that double another one
3. All but one note between the tune and the bass, keeping the third or the seventh
4. What is left between them, first off the beat and then on it, but for the third where a chord is new
5. The bass off the beat, then on weak beats, then everywhere but the first beat
6. The quickest notes of the tune

Measures that are easy enough stay as they are. Passages that end up easier than they have to be get notes back. If the notes alone don't get there, Mertz says at what tempo it would be easy enough. It also says where a tab suddenly gets harder, and whether it goes past the twelfth fret.

Without a number, an arrangement is as hard as [the music may be](#how-hard-it-may-be). That is `--difficulty playable`, which you only need where a plan says something else. `--difficulty full` sets no limit and leaves nothing out, so the left hand may not get everywhere in time. 10 isn't the same: it still takes out what there is no time for.

`--levels` writes up to three versions: the main one, which is what you get without options, an easy one at about 2, and a full one. A version that would be much like another is left out. Of music that is played as written, the main version may have less than the plain tab, which has every note.

Next to the difficulty comes an estimate of the [ABRSM](https://www.abrsm.org) grade of the whole piece. The two can be far apart: a long, easy song is a lot to learn. The estimate is fitted to 299 pieces for guitar, 49 of them by Bach, that ABRSM, [Trinity](https://www.trinitycollege.com/qualifications/music/grade-exams/classical-guitar), the [Royal Conservatory of Music](https://www.rcmusic.com), the [New Zealand Music Examinations Board](https://nzmeb.org) and [This Is Classical Guitar](https://www.thisisclassicalguitar.com/graded-classical-guitar-sheet-music-and-lessons/) have graded. What counts most is how much your hands have to learn. An arpeggio over a held chord counts as one grip, and a straight scale for less than half of its notes. A measure that is nearly like an earlier one, or has the same shapes at another fret or on other strings, only counts for what is different and a little more. Accidentals, sharps and flats in the key, and difficulty add to that. ABRSM's diplomas count as Grades 9 and 10. It misses by 0.7 grades on average, half a grade for Bach, and by two or more for one piece in twenty. For the easiest pieces it tends to say a grade too much.

`--segments` writes up to three parts of a piece that are below Grade 6, the longest first. Each has eight measures or more and starts and ends where the tune breathes.

Chords get lighter too:

| Ceiling | Notes in a chord | Fingers that land after a quick jump |
| --- | --- | --- |
| 1 to 2 | 3 | 1 |
| 3 to 4 | 4 | 2 |
| 5 | 4 | 3 |
| 6 to 7 | 5 | 3 |
| 8 to 10 | 5 | 4 |

Inner notes stay at least a minor third from their neighbors, and a fourth low down. Open strings don't count as fingers.

The high point of a piece may be up to three levels harder than the ceiling. Mertz looks for where it is loudest, the tune is highest and the chords are fullest, and says which measures it chose. `--highlight 45-52` picks others, more than once if you like, and `--highlight none` holds the whole piece to the ceiling. In a plan it is a list:

```yaml
difficulty: 4
highlights:
- 45-52
```

It also says how hard the music is as written, with every note the composer put down. Rachmaninoff's Prelude in C sharp minor is an 8 with 17% of its notes out of reach.

`mertz audit tab.musicxml` lists the measures that are hard or impossible to play, and the beats that the left hand has no time to get to. How long people take for a move comes from the 299 graded pieces, by how far the hand goes and with how many fingers. `mertz check song.mid` points out notes in a MIDI file that are likely to be wrong. With `--against tab.txt` it also compares them with someone else's text tab.

## Printed music

Give Mertz a PDF or a picture (.png, .jpg, .tif, .webp) of printed music and it reads the notes from it. `--pages 3-5` takes only those pages of a PDF.

```bash
mertz book.pdf --pages 3-5
```

A computer makes mistakes here, so check the tab against the page. We tried it on 22 guitar scores whose notes we knew:

| What was read | Notes it found |
| --- | --- |
| 10 clean pages from [Mutopia](https://www.mutopiaproject.org) | 93 to 100 in 100 |
| 12 pieces from a book of the 1840s, scanned | 82 to 96 in 100, and 67 in one of them |

Three pages with known notes are read again for [every change to Mertz](https://github.com/baweaver/mertz/blob/main/spec/printed_music_spec.rb), so that it doesn't get worse. Most of what goes wrong is the rhythm. Old prints mark only the first triplets, and leave out the 3 after that. To correct what it read, keep the score, change it in a notation program, and make the tab from that:

```bash
mertz page.pdf --score read.musicxml
mertz read.musicxml
```

A scan at 300 dots an inch is enough. Handwriting, tablature and the numbers for fingers aren't read.

`mertz setup` gets what it needs: FFmpeg, `pdftoppm` from [Poppler](https://poppler.freedesktop.org) for PDFs, the gem [onnxruntime](https://github.com/ankane/onnxruntime-ruby), and copista, which is two models (123 MB). Two neural networks find the signs and say what each means between the others. Rules then decide where the bars are, and which rhythm adds up in each.

## Recordings

`mertz setup` gets everything that recordings, [printed music](#printed-music) and MP3 files need: [FFmpeg](https://ffmpeg.org), [yt-dlp](https://github.com/yt-dlp/yt-dlp) for web addresses, the gem [onnxruntime](https://github.com/ankane/onnxruntime-ruby), and the models [basic-pitch](https://github.com/spotify/basic-pitch) and [Transkun](https://huggingface.co/TuesdayCrowd/transkun-onnx). It downloads up to 200 MB, and shows the commands for the two programs before it runs them. With `--yes` it runs them without asking, also with `sudo`. With `--check` it only looks, and its exit status is 1 if something is missing.

Without it, the first recording takes longer, because the `mertz` command gets the gem and the model then. Only use recordings you're allowed to copy. From Ruby, Mertz gets the model and never installs the gem. Add `gem "onnxruntime"` to your Gemfile.

It does best on one clean guitar or piano. Mertz finds out three things by itself, and says so in a line each:

- **Which model hears it better.** Basic-pitch hears any instrument, and is seldom wrong about what it is sure of. Transkun knows only pianos, and misses less. If `mertz setup` has brought both, Transkun hears the 16 busiest seconds first. If it finds 85 in 100 of the notes that basic-pitch is sure of, it hears the rest, and if that holds for all of it the notes are from Transkun. That works for guitars too. `--no-piano` leaves it out, and is much faster, since Transkun takes about as long as the music. Without Transkun, Mertz goes on with what is there and downloads nothing.
- **Whether the speed changes.** If the music goes on at another one for eight seconds or more, each part gets a tempo and a meter of its own, as with `--sections`. With `--bpm` or `--meter` it is all one part.
- **Whether a guitar can play it as it was heard.** If hands can't reach that, it is arranged around the tune that Mertz finds, and otherwise it stays as it is. `--tune` says where the tune is.

We tried this on 91 half minutes of pianos, guitars, songs and orchestras. Of 37 synthesized ones that we kept aside, Mertz finds 86 in 100 notes, and 87 in 100 that it writes down are right. With basic-pitch alone it was 82 and 88. Played as they were heard, 24 of the 91 had measures that no hand can play, and now none has. Expect less from a microphone in a room. On eight recordings of a real piano, Kimiko Ishizaka's [Goldberg Variations](https://archive.org/details/OpenGoldbergVariations), Transkun scores [0.97](https://en.wikipedia.org/wiki/F-score) for finding the right notes at the right time, and basic-pitch 0.92, where 1.0 is perfect.

Rhythm is weaker: 46% of the notes land on the right beat when Mertz guesses the tempo, and 94% with `--bpm`. It doesn't guess the meter, [since that was wrong too often](limits.md#recordings): `--meter 3/4` and `--pickup 1` move the barlines.

## Recordings with many instruments

`--sections` listens for quiet notes too, and looks for the tune, the loudness and the flourishes. Try it on an orchestra or a band:

```bash
mertz recording.mp3 --sections --odd
```

Mertz keeps to what was played. It leaves out what no hand could hold, and moves notes by octaves, as [Hori, Kameoka and Sagayama](https://doi.org/10.2197/ipsjjip.21.264) do. The tune comes first and then the bass.

`--piano` does the same with the notes of Transkun, for a piano and nothing else. In 10 pieces that we played on a computer's piano, 92 of 100 notes that it wrote down were right, where `--sections` got 60, and it wrote down 91 of 100 that were played. Without an option Mertz uses the same model, and keeps the beat better where there is one. The first time, `--piano` gets [Transkun](https://huggingface.co/TuesdayCrowd/transkun-onnx) (59 MB). The idea is by [Yan, Cwitkowitz and Duan](https://proceedings.neurips.cc/paper/2021/hash/ac53fab47b547a0d47b77e424cf119ba-Abstract.html), and this version by [Yan and Duan](https://arxiv.org/abs/2404.09466). It takes about as long as the recording.

```sh
mertz recording.mp3 --piano --odd
```

With `--beside other.mp3`, another arrangement of the song says which notes are the tune: a piano lets every note fade, but strings and winds hold theirs. It can be in another key and at another speed. It also confirms the few notes that the piano model missed.

```sh
mertz piano.mp3 --piano --beside original.mp3
```

A MIDI file that somebody played in at a keyboard has no beats either, though it has every note. `mertz played.mid --sections` finds its beats, its barlines and its tune the same way.

Since each section gets a tempo and a meter of its own, neither option can be combined with `--bpm` or `--meter`.

Before that, Mertz listens by these rules:

- **Each section has its own pulse.** Mertz looks for the shortest steady step, where it changes, and how many steps make a measure. It changes seldom, because two recordings of a song agree on far fewer sections than one of them seems to have.
- **A quiet note counts if it starts on the pulse and the sound grows there.** In thirteen songs that were each heard in two recordings, quiet notes were in both nearly as often as loud ones.
- **A faint note a semitone from a louder one is its shadow** and is left out.
- **A flourish has to come back.** Two of three quick runs in those recordings weren't in the other one, and neither loudness nor evenness told which. Those that were played three times or more were as real as any note. A second recording of the song can confirm the others: `--beside other.mp3`. Flourishes keep every note, evenly spaced and landing on a step.
- **A soft note whose name isn't heard anywhere near it is a stray** and is left out. Only one in five of those was in the other recording.
- **What comes back comes out the same.** Measures that are alike, in any key, vouch for each other's notes. Then each is put in one of the few rhythms that the piece is made of. A difference stays if it was heard clearly. In written music [one measure in six](research.md) has a rhythm that no other has, and in what is heard three in four.
- **The tune is a line of its own.** Mertz asks of each note how high, long and loud it is, how much room it has above and below, and whether it belongs to a chord or a figure that comes back. The line that moves most like a voice wins, and it rests where the tune does. The [weights](research.md) come from songs with piano, where it is known what is sung.
- **A tune that is wider than a voice changes octave where it breathes,** so its few highest notes don't pull all of it down.
- **A note that is struck again while it still sounds, within 0.4 seconds, is held.** One that another note has stopped is played again, and with `--piano` or a MIDI file every one is.
- **Notes are evened out.** They end on a sixteenth, and a note of the tune that nearly reaches the next one is joined to it.
- **The loudness of the recording becomes dynamics,** with what is usual in it as *mf*.
- **What sounds wrong is mended,** by taking notes away or moving them.

## How it sounds

A recording or a MIDI file of a tab is played by these rules. They change neither a note nor the page.

- **The tune is loudest,** at 100%, then the bass at 67%, and the notes between them are softest at 45%. A note that the accompaniment strikes over and over is softer still. Where nobody knows the tune, and before a singer comes in, the highest note takes its place. The second guitar of a duet has no tune.
- **Hairpins and words such as *cresc.* and *dim.* are followed step by step** to the next dynamic. If they lead to none, it gets one step louder or softer, as from *p* to *mp*. A word goes on for four measures at the most.
- **The first beat of a measure is a little louder** than the other beats, by 0.6 decibels, and than what is between them, by 1.2.
- **A thumb that plays several strings brushes over them,** 12 thousandths of a second for each, and arrives on the beat.
- **The last measure slows down** to three quarters of the tempo, unless the piece changes its tempo near the end by itself.

The last two are only in `.wav` and `.mp3`. A `.mid` keeps strict time, because notation programs make a page out of it, and a late note would be printed as one. Read by Mertz again, it has the dynamics that were printed, and not the difference between the tune and the rest.

A PDF draws the hairpins over the strings if there is room between the words, and a `.musicxml` has all of them. A guitar has one loudness at a time, so where two staves of a score each have a hairpin, the one that starts first counts. [Where the numbers come from](research.md#how-a-tab-is-played) is a mixture of studies and taste.

## Character

An arrangement leans into the character of the piece. Mertz hears two things that [listeners keep apart](https://doi.org/10.3389/fpsyg.2013.00487): how lively music is, by its notes a second, and how light or dark, by its major or minor thirds and its low notes.

| Character | Where the tune lies |
| --- | --- |
| Bright: lively and light | High |
| Mellow: calm and light | In the middle |
| Stormy: lively and dark | In the middle |
| Somber: calm and dark | Low, over its bass |

The [labels](research.md) are what composers wrote over 325 pieces, such as *agitato* or *tranquillo*. Shown a lively piece and a calm one, Mertz picks the lively one 77 times in 100, and out of a light and a dark one that it wasn't fitted to, the light one 80 times. Some of the words, such as *allegro*, are about tempo more than about character. Without those, 77 becomes 65.

The tune changes octave [where a phrase starts](research.md), and only goes past the seventh fret for the climax: the four measures that are loudest, highest and fullest together. A demanding piece gets a second voice in the middle, so that it isn't easier than it deserves.

## Musicality

Where Mertz arranged the music, `--odd` also says how much a tab sounds like music that somebody wrote, from 0 to 100. It asks 35 questions, and lists what each gave, what it is called and [whose it is](research.md#how-music-is-told-from-noise). Half of the written arrangements get everything for each of them.

Two things make the score, and neither makes up for the other:

- **What is right:** the form, the tune, the rhythm and the sound. The questions that count most ask whether a listener could know what comes next, and whether anything comes back.
- **What is alive:** how much phrases differ from each other, how many different notes a beat has, and how seldom a measure only repeats the rhythm of the last. This counts for two thirds.

The middle of written arrangements is 82, of the same music with mistakes in it 58, and with one figure under all of it 36. It is there to find mistakes, and [can be wrong about which version is better](limits.md#musicality).

A tab by itself can't show that a note left the octave it belongs in. So `--odd` also holds the tab against its original, and says how many notes moved the way those around them did. Guitar pieces, once Mertz has fitted them to the strings, get 99 of 100.

## How hard it may be

A playable version aims below ABRSM's Grade 7, if the piece can bear it. One that is there already stays as it is. For the others Mertz has several ways, and takes the first that is easy enough:

1. All chords lose what they have twice, then all but one inner note, the third or the seventh first, and in the end what lies between the tune and the bass. A chord keeps its third where it is new.
2. The tune and its accompaniment take turns. They are struck together on the strong beats, and between those only one of them is. No moment goes, so a running figure still runs. This one may be up to half a grade harder than the rest, because a figure is known by its rhythm.
3. The accompaniment only plays on the eighth notes, and then on the beats, with whole chords or in turns.
4. The hardest measures lose more, though not from the tune.

At least nine in ten notes of the tune stay, and eight in ten basses on strong beats. Where all of that isn't enough, as in Rachmaninoff's Prelude in G minor, the tab stays harder. From Ruby, `Maker.new(source, hardest: 8.5)` asks for Grade 8, and `hardest: 6.0` for less than Grade 6.

A part that you ask for with `--measures` may be as hard as it is in the whole piece. The parts of a `--duet` leave out what one hand can't do as well, and `--difficulty full` keeps it. So does the tab of a recording, with `--piano` or without, if it had to be arranged.

Now and then no choice of frets helps: the tune is at fret 14, and the next bass is at fret 3 a sixteenth later. Then the bass goes to another octave, near the hand or on an open string, in every version. If the jump is the tune's own, because a pianist ended a phrase and struck the next note two octaves higher, the note that ends it goes to the octave of its neighbors. Music that is played as written keeps its notes and gets other strings.

The left hand of an arrangement gets a rest, except with `--difficulty full`. Where it needs more than 4 new grips in 4 seconds, 6 in 8 or 8 in 16, Mertz looks for a way to play it that stays, and then takes notes from the chords. The tune, the bass at the start of a measure and the rhythm stay. Of the graded pieces from Grade 6 to 8, 95 in 100 have no more than that. It [slurs](#slurs) what is too quick to pluck, and leaves out what there is still no time for: all through the piece if more than one move in 20 comes too soon, and otherwise only where it happens. The tune stays there even if it comes too soon. Where a tab still asks for too much, Mertz says in which measures, and the `.json` file has the numbers.

The faster the music goes, the fewer chords it gets. A hand has time for about 0.9 new grips a second, whether that is every second stroke or every fifth, and for less past 4.5 strokes a second. That is what guitar pieces of Grade 5 to 8 ask for. Mertz counts for each phrase at the tempo of the file, which stays as it is. The grips go to the first beats, then to the other strong beats, then to the rest. A chord that gets none is implied: by the tune, the bass at the start of a measure and open strings, or by one note where the tune is silent, its third or seventh if it is off the beat. A slow phrase of the same piece keeps its chords.

Up to there, an arrangement is about as hard for a guitarist as the music is for the player it was written for. Mertz counts what there is to learn: new notes in full, a figure that comes back in other chords for less, and the same notes again for hardly anything. In 40 piano pieces that the [Royal Conservatory](https://www.rcmusic.com)'s syllabus has a level for, that is right to one level in 35. Speed, stretches and the key told less.

A piece of Level 5 may then ask up to about 3.8 of 10 of the hands, one of Level 8 up to 5.1, and none more than 5.8. Those are what most guitar pieces of [the same grade](research.md) ask.

The harder the music, the more voices stay. From about Grade 6 a tab keeps one line between the tune and the bass, and from about Grade 8 two. They take turns with the tune more than they thicken its chords, and they go last when a tab has to get easier.

## Comparing

`mertz compare a.json b.json -o both.svg` shows tabs of the same music next to each other: how hard and how musical each is, and a picture of its tune over the accompaniment. Write the tabs with `-o a.json`. `--measures 5-16` draws only those.

## Odd places

`--odd` lists what sounds like a mistake in any tab, with its measure: stutters, hiccups, sudden bursts of quick notes, dead space, off notes, muddy low chords, hops in the tune, a tune that disappears, and jagged passages. What a piece does all the time is taken for its style.

Music comes back, often in another octave or a fifth away. Where one measure differs from at least three others like it in one place, and at least three of those agree, `--odd` says that a note is missing, extra, changed or shifted. A composer's own variation looks the same if it changes a single note, so about 5 in 1000 measures of music as it was written are listed too. In 160 pieces, it found 6 of 10 planted mistakes where at least three other measures were alike, and nothing elsewhere. Even where eight or more measures agree, 5 of 752 pieces as they were written had such a place, and only 1 in 100 planted mistakes had so many measures to give it away. What comes back in the same way is never called an off note.

With `--sections`, the recording is asked too, and there are three more answers:

- **Likeness,** from 0 to 100, is how much of the recording the tab carries: its rhythm, its moments, its harmony and its flow. Luck counts for nothing, because each is compared with the wrong place in the same recording. Most tabs of a piano score 70 to 85, and of an orchestra 50 to 70, since a guitar can't play everything in either. It says how much was carried over from what Mertz heard, and not whether Mertz heard it right.
- **Signal to noise,** in [decibels](https://en.wikipedia.org/wiki/Decibel), compares the notes that the recording has with those that it doesn't. At 10 dB there are ten good notes for each doubtful one.
- **What is different all through,** such as a tune that lies far below the recording.

`rake oddities` plants mistakes in the corpus and counts how many are found. Stutters and dead space nearly always are. Off notes are found in about one of five and hops in about three of ten, because a tab alone rarely shows them. A tune's missing notes are only found in measures that come back, and few in this corpus do.

## Theory

Notes keep their [spelling](https://en.wikipedia.org/wiki/Enharmonic_equivalence), so flat keys come out in flats and an augmented fourth is not a diminished fifth.

```ruby
require "mertz"
include Mertz
include Mertz::Theory

Scale["Ab"].notes.join(" ")                                 # => "Ab Bb C Db Eb F G"
Scale["C"].mode(:dorian).to_s                               # => "D dorian"
Scale["A", :harmonic_minor].chords.join(" ")                # => "Am Bdim Caug Dm E F G#dim"
(PitchClass["C"] + :minor_third).to_s                       # => "Eb"
Chord["C", :min7].to_s                                      # => "Cm7"
Chord.parse("D7/F#").tones.map { |t| Fifths.spell(t.fifths) } # => ["D", "F#", "A", "C"]
```

## Harmony

```ruby
top = Pitch.parse("E4")
Guitar::Fretboard.new.voicings(Chord.parse("Am"), melody: top).first.to_s # => "Am x02x10"
```

From the command line, most of these work on [MusicXML](https://www.musicxml.com) scores (`.musicxml`, `.xml` or `.mxl`). `mertz help tools` lists them all:

```bash
mertz chords score.musicxml
mertz voicings D7/F# --limit 3
mertz blend C Dm --style baroque
mertz fill skeleton.musicxml -o filled.musicxml
```

They take these options:

| Option | For | What it does |
| --- | --- | --- |
| `--key C` | `blend`, `harmonize` | The key that the chords are in |
| `--melody C5`, `--bass C3` | `voicings` | The highest and the lowest note |
| `--voices 4` | `voicings`, `blend`, `thin`, `fill` | How many notes a chord has, or how many inner notes to add |
| `--strategy suspension` | `blend` | Only this way to connect the chords, or several with commas between them |
| `--style jazz` | `blend` | Only ways of one style |
| `--chords "G \| C D7 \| G"` | `fill` | The chords to use, instead of those it finds |
| `--rhythm offbeats` | `fill` | When the inner notes sound: `block`, `beats`, `offbeats` or `broken` |
| `--limit 3` | `voicings`, `blend`, `keys` | How many results to show |
| `--guitar`, `--no-guitar` | Scores | Whether the score is guitar music on a plain treble clef, which sounds an octave lower. Mertz tells by the name of the part, or by its thumb: notes more than an octave apart that keep sounding together on one staff. It says so where it takes a score for one |
| `--stretch 1.1` | Shapes | The size of the hand |
| `--tuning drop-d` | Shapes | The tuning |

`fill` and `bass` write MusicXML. Shapes read from the sixth string to the first, so `x02x10` is an A minor with the third string left out. Add `--json` for output another program can read.

`mertz chords` labels each answer `clear`, `likely` or `unsure`. On 100 movements [kept out of the fitting](https://en.wikipedia.org/wiki/Training,_validation,_and_test_data_sets), those labels agreed with a human analyst 94.5%, 78.1% and 48.4% of the time. `mertz bass` is the weakest tool: 25% of its notes were the composer's own, so use it for ideas.

## Overruling one measure

This plays measure 2 in first position and corrects a wrong note in measure 22:

```ruby
tab = Arranging::Converter.call(
  File.binread("piece.mid"),
  title: "Piece",
  pins: {2 => 1},
  fixes: [Arranging::Fix.new(measure: 22, from: "D3", to: "D#3")]
)
Tabs::Export.write(tab, path: "piece.pdf")
```

## Classes

[`Source`](../lib/mertz/source.rb) opens a file, a recording or a web address, and [`Maker`](../lib/mertz/maker.rb) makes a tab from it. `Mertz.tab` does both in one line. Those three, `Tabs::Tab`, `Tabs::Export` and `Theory` are meant to stay as they are, and the rest may change between versions. Everything they use is in a namespace, and the file of each lists its classes:

| Namespace | What is in it |
| --- | --- |
| [`Theory`](../lib/mertz/theory.rb) | Notes, scales, chords and keys |
| [`Scores`](../lib/mertz/scores.rb) | Scores in MusicXML |
| [`Songs`](../lib/mertz/songs.rb) | Music as notes in time, and MIDI |
| [`Voices`](../lib/mertz/voices.rb) | Which notes of a song belong together: the tune, inner voices, phrases |
| [`Guitar`](../lib/mertz/guitar.rb) | The fretboard, the hands, and which finger goes where |
| [`Tabs`](../lib/mertz/tabs.rb) | A finished tab as text, PDF, MusicXML, JSON and sound |
| [`Harmonizing`](../lib/mertz/harmonizing.rb) | Finds the chords of a score, and adds a bass or inner notes |
| [`Listening`](../lib/mertz/listening.rb) | Turns a recording into a song |
| [`Arranging`](../lib/mertz/arranging.rb) | Turns a song into a tab |
| [`Grading`](../lib/mertz/grading.rb) | How hard music is |
| [`Judging`](../lib/mertz/judging.rb) | What is wrong with a tab or a song, and how musical it is |
| [`Teaching`](../lib/mertz/teaching.rb) | Techniques, exercises and parts to start with |
| [`Common`](../lib/mertz/common.rb) | What all of these share |

There are two models of the hand. [`Guitar::Fretboard`](../lib/mertz/guitar/fretboard.rb) measures stretches in millimeters and judges one chord at a time. [`Guitar::Hand`](../lib/mertz/guitar/hand.rb) also prices the movement between chords. They can disagree about a hard grip. Neither knows a [barre](https://en.wikipedia.org/wiki/Barre_chord) that starts above the lowest fret, so both turn down `x35555`, which guitarists play with the ring finger flat. [`data/instrument.json`](../data/instrument.json) holds the limits of the first and [`data/weights.json`](../data/weights.json) the prices of the second.

## Credits

| What | Whose |
| --- | --- |
| Finding chords | Pardo and Birmingham, [Algorithms for Chordal Analysis](https://doi.org/10.1162/014892602760137167), 2002. The weights were fitted to analyses in the [When in Rome](https://github.com/MarkGotham/When-in-Rome) corpus, which is not included here. |
| Finding the key | Krumhansl and Kessler's [key profiles](https://doi.org/10.1037/0033-295X.89.4.334), 1982 |
| [Voice leading](https://en.wikipedia.org/wiki/Voice_leading) | Tymoczko, [The Geometry of Musical Chords](https://doi.org/10.1126/science.1126287), 2006 |
| Harmonizing a bass line | The eighteenth-century [rule of the octave](https://en.wikipedia.org/wiki/Rule_of_the_octave) |
| Finding the beat | Ellis, [Beat Tracking by Dynamic Programming](https://doi.org/10.1080/09298210701653344), 2007 |
| The sound of a string | Karplus and Strong, [Digital Synthesis of Plucked-String and Drum Timbres](https://doi.org/10.2307/3680062), 1983 |
| Reading printed music | [copisteria](https://github.com/kobimusic/copisteria) and its models copista-28m, by KobiMusic, under the [Apache License 2.0](https://github.com/baweaver/mertz/blob/main/licenses/copisteria.txt). Mertz has it rewritten in Ruby, with rules of its own for bars, systems and triplets |
| Hearing notes | Spotify's [basic-pitch](https://github.com/spotify/basic-pitch), and for pianos [Transkun](https://github.com/Yujia-Yan/Transkun) |

Mertz depends on [midilib](https://github.com/jimm/midilib), [Prawn](https://prawnpdf.org), [REXML](https://github.com/ruby/rexml), [rubyzip](https://github.com/rubyzip/rubyzip), [WaveFile](https://wavefilegem.com) and [sorbet-runtime](https://sorbet.org/docs/runtime), and on [onnxruntime](https://github.com/ankane/onnxruntime-ruby) for recordings. Each keeps its own license, and none of them is bundled here.
