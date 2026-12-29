# Corpus

Seventeen MIDI files for testing Mertz on whole pieces. All come from the [Mutopia Project](https://www.mutopiaproject.org), where each one is marked [Public Domain](https://creativecommons.org/publicdomain/mark/1.0/). [`sources.json`](sources.json) records the page, address, license and checksum of every file as of December 2026. The files are unchanged.

| Kind | Pieces |
| --- | --- |
| Guitar | Bach [BWV 999](https://en.wikipedia.org/wiki/Prelude_in_C_minor,_BWV_999), Carcassi Op. 60 Nos. 3 and 7, Greensleaves, Horetzky's The Last Rose of Summer, a Mertz etude, Milan's Pavan 2, a Sanz prelude, Sor Op. 35 No. 14, Tarrega's Claro de Luna |
| Voice and piano | Schumann's Ich grolle nicht, Schubert's Heidenröslein |
| Piano | Chopin's Prelude Op. 28 No. 4, Satie's Gymnopédie No. 1, Schumann's Of Foreign Lands and Peoples, Tchaikovsky's Old French Song, Scriabin's Etude Op. 2 No. 1 |

Greensleaves, the Horetzky and the Sanz are stored an octave above where a guitar sounds, so `sources.json` transposes them down 12 semitones. The piano pieces are moved to keys that suit the guitar. Five pieces open with a [pickup](https://en.wikipedia.org/wiki/Anacrusis), which `sources.json` records because MIDI doesn't.

[`scores/`](scores) has the engraved piano scores, from the same Mutopia pages and also marked Public Domain. Their measure counts and barlines are checked against the tabs by a test. Each score was typeset from the same source as its MIDI file, so it can't prove the MIDI right. The Satie and the Schumann play straight through, without the printed repeats, and the Satie therefore goes from its first ending into its second.

`rake corpus:export` writes a text tab, a PDF and an MP3 of every piece to `tmp/exports`. *Ich grolle nicht* is exported as a solo that keeps the tune, as `--tune voice` makes it. The others are the plain reduction. `rake corpus` also measures Scriabin's étude as a solo, as `--tune found` makes it, because its left hand is always on the move.

## Graded pieces

[`graded/`](graded) has eight guitar pieces from [ABRSM's syllabus](https://www.abrsm.org/sites/default/files/2023-09/complete_guitar_syllabus.pdf), to test the estimate of a grade. They come from [PDMX](https://zenodo.org/records/15571083), where each is marked [CC0](https://creativecommons.org/publicdomain/zero/1.0/). [`pieces.yml`](graded/pieces.yml) has the grade, path and checksum of each. The estimate is fitted to 299 pieces. The others aren't here, because their files aren't public domain. Some of them have their grades from other boards. ABRSM's editions may differ from these files.

## Measuring

```bash
bundle exec rake corpus          # compare with the baseline
bundle exec rake corpus:accept   # save the current result as the baseline
bundle exec rake corpus:export   # write the exports
```

| Column | Meaning |
| --- | --- |
| `difficulty` | The tab writer's own estimate, 1 to 10 |
| `top_kept` | Percent of moments where the highest note is there at its own pitch |
| `bass_kept` | Percent of moments where the lowest note is there, in any octave |
| `notes_kept` | Percent of all notes that are there, in any octave |
| `left_out` | Notes no hand could reach |
| `octaved` | Notes moved an octave to avoid a jump |
| `impossible` | Measures with something a hand can't do |
| `hard` | Hard grips |
| `flagged` | Measures with a lot of movement |
| `key_found` | Whether the key found from the notes fits the file's key signature |
| `end_kept` | Whether something is struck where the music strikes for the last time, or where its last chord begins if that is rolled |

Rows such as `(plain)`, `(main)`, `(easy)` and `(full)` measure what `mertz song.mid` and `mertz song.mid --levels` write. A level that is the same tab as another has no row. In these rows the highest note counts in any octave, because an arrangement may move the tune down as a whole. In a song `top_kept` is about the singer instead: the percent of what is sung that is there, in the octave of the note before it. The highest note of a song is often the piano's. `impossible` has to be 0 and `end_kept` true in all of them, whatever the baseline says.

A guitarist wrote each guitar piece to be played, so `left_out` and `impossible` have to stay at 0 there. The other numbers may only improve. They come from Mertz's own model of the hand, so they show whether a change made things better or worse by that model. They don't replace playing the result.

The songs and the piano pieces are there as hard cases. The rows without a name in brackets are for playing them as written. `mertz` arranges them instead, and a test checks that the five piano pieces come out at 4 out of 10 or easier. The key finder is wrong on three pieces, the Bach, the Mertz and the Scriabin. That is recorded in the baseline as it stands.

## Adding a piece

Only public domain files go in here, so nothing limits the MIT license on the code. A test enforces it. An old composition isn't enough, because the MIDI file can have an owner too. Creative Commons files that ask for credit or for the same license are left out. Add its entry to `sources.json`, then run `bundle exec rake corpus:accept`.
