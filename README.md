# Mertz

Guitar tab from any music.

```bash
mertz song.mid
```

That writes `song-guitar.pdf`. The song can be a [MIDI](https://en.wikipedia.org/wiki/MIDI) file, a [MusicXML](https://www.musicxml.com) score, a PDF or a picture of [printed music](docs/reference.md#printed-music), a recording, a video, or the web address of one of the last two:

```bash
mertz "https://www.youtube.com/watch?v=VIDEO_ID"
```

Mertz picks the key, the tuning, and which finger goes on which fret. It finds the tune, a pickup that a MIDI file doesn't mention, and guitar notation that sounds an octave lower than it looks. What isn't in the file it says in a line, with the option that overrules it.

If a guitar can't play the music as written, as with most piano music, it arranges it: notes may go or move by octaves, and none are added. What hands can't play in time is left out, and Mertz says so.

## Install

You need [Ruby](https://www.ruby-lang.org/en/documentation/installation/) 4.0 or later.

```bash
gem install mertz
mertz setup          # only for recordings, printed music and MP3 files
```

## Change the result

| To get | Do this |
| --- | --- |
| Something you can hear | `mertz song.mid -o song.mp3` |
| A file for [MuseScore](https://musescore.org) or [Guitar Pro](https://en.wikipedia.org/wiki/Guitar_Pro) | `mertz song.mid -o song.musicxml` |
| Something easier | `mertz song.mid --difficulty 4`, from 1 to 10 |
| Everything that fits on the strings, however hard | `mertz song.mid --difficulty full` |
| A version for each level | `mertz song.mid --levels` |
| Only a part of it | `mertz song.mid --measures 9-24`, by the numbers on the page if it is a [score with repeats](docs/reference.md#repeats) |
| Some pages of a book | `mertz book.pdf --pages 3-5` |
| The score that was read from a page, to correct it | `mertz page.pdf --score read.musicxml` |
| Another tempo, or a better rhythm from a recording | Count the beats and add `--bpm 72` |
| Parts for two guitars | `mertz song.mid --duet` |
| Exercises for the hardest measures | `mertz song.mid --practice` |

`mertz help` shows these too. The page of the tab says which fingers to use: p, i, m and a pluck, and V or C V says where the left hand goes.

### Overrule what Mertz finds

| If this is wrong | Do this |
| --- | --- |
| The tune | `mertz song.mid --tune top`, `--tune found`, or `--tune voice` for the first part. A song with a [singer or a soloist](docs/reference.md#a-singer-or-a-soloist) is arranged around that part anyway |
| Where the first measure begins | `mertz song.mid --pickup 1`, in quarter notes, or 0 for no pickup |
| The octave, the key or the tuning | `mertz song.mid --transpose 0` to leave it where it is written, or `--transpose 2 --tuning drop-d` |
| The arrangement | Edit the [`song-plan.yml`](docs/reference.md#plans) it wrote, and run the same command again |
| What is in a recording, if it is an [orchestra](docs/reference.md#recordings-with-many-instruments) | `mertz recording.mp3 --sections` |
| What is in a recording, if it is a [piano](docs/reference.md#recordings-with-many-instruments) that is never in time | `mertz recording.mp3 --piano` |

### More

| To get | Do this |
| --- | --- |
| What you need to know to play it well | `mertz song.mid --insights` |
| [Tremolo](docs/reference.md#tremolo-and-harmonics) on the long notes | `mertz song.mid --tremolo` |
| [Harmonics](docs/reference.md#tremolo-and-harmonics) for slow, high notes | `mertz song.mid --harmonics` |
| The parts you can play now | `mertz song.mid --segments` |
| Places that sound like mistakes | `mertz song.mid --odd` |

`mertz help options` lists the rest.

The same input always gives the same tab. If two of these don't go together, Mertz says so before it starts.

## From Ruby

```ruby
require "mertz"

tab = Mertz.tab("song.mid", difficulty: 4)
puts tab.text
Mertz::Tabs::Export.write(tab, path: "song.pdf")
```

It takes the options of [`Maker`](docs/reference.md#classes), such as `tuning: "drop-d"` and `bpm: 72.0`. To read recordings, add `gem "onnxruntime"` to your Gemfile.

## More

- [Reference](docs/reference.md): plans, chords, keys and voicings
- [Limits](docs/limits.md)
- [Research](docs/research.md)
- [Contributing](docs/contributing.md)
- [Credits](docs/reference.md#credits)

It is named after [Johann Kaspar Mertz](https://en.wikipedia.org/wiki/Johann_Kaspar_Mertz), whose guitar pieces taught it where a hand goes. [MIT license](LICENSE.txt).
