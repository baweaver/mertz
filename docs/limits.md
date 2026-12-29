# Limits

## Recordings

Measured on 17 recordings that `rake corpus:export` synthesizes. Expect less from a microphone in a room.

- **Rhythm:** 46% of the notes land on the right beat when Mertz guesses the tempo, and 94% with `--bpm`. Free playing confuses it most.
- **Barlines:** without `--sections`, everything is in 4/4 from the first beat unless `--meter` and `--pickup` say otherwise. In MIDI files too, about two in three pickups that a file doesn't mention [go unnoticed](reference.md#what-it-finds-by-itself).
- **The meter:** Mertz could guess it, but of 35 recordings that it took for 3/4 only 21 were. Triplets fooled it most, and we'd rather have one mistake that you know about.
- **Guitars and the model for pianos:** it hears synthesized guitars better than the usual model does. We had no recording of a real one to try, so if a tab sounds wrong, compare it with `--no-piano`.
- **Changes of speed:** in 28 recordings of two pieces in a row, Mertz noticed the change in 14, and in 115 others it only spoke up for two, which do change. If it misses one, `--sections` may still find it.
- **Ringing:** 31% of the notes last more than half as long again as they should. Letting them ring until they fade may do more harm than good: on synthesized recordings their ends were closer before that step, and only real ones can settle it. After a minute and a half it also looks for the fading up to a second early.
- **Expression:** slides, bends, harmonics and dynamics are lost.
- **The numbers above are from an even touch.** Those recordings were made before Mertz [played the tune louder](reference.md#how-it-sounds) than the rest.
- **Other instruments:** singers and bands are out of reach. Without the model for pianos, a piano's lowest octave usually goes missing.

## Arrangements

- **The tune is on top unless you say otherwise.** Without `--tune`, Mertz checks its work against the top line, so a tune in the left hand gets lost. `--tune found` looks for one there or in an inner voice, and is sometimes wrong. In songs with piano, a third of the notes that it takes while somebody sings are the piano's, often where that plays above the singer. Where a file says who sings, Mertz [goes by that](reference.md#a-singer-or-a-soloist). Where it doesn't, `--tune voice` takes the first part.
- **A soloist has the tune all the time.** In a sonata for violin and piano the two take turns, and Mertz keeps to the violin wherever that plays. `--tune top` or `--tune found` may do better there.
- **Some piano pieces take longer and get no plan.** Where a plan would lose the tune, Mertz looks for the tune instead. That happens to about a third of them, takes about ten seconds more, and leaves nothing to edit but the options.
- **Each hand needs its own track.** Piano music on a single track is played as written, with whatever fits, in the octave or key where most of it does.
- **Repeats are written out.** The tab has no repeat signs, so a song with five verses is five times as long. `--measures` with all of its measures [plays each once](reference.md#repeats). A repeat sign in the middle of a measure, a repeat inside another one, and more than one jump such as D.C. are not followed, and Mertz says so.
- **Hard pieces take a while.** Mertz tries many versions to find out what hands can play. Grieg's *Arietta* is easy enough as it is and takes 3 seconds, and most hard pieces take 5 to 30. Rachmaninoff's Prelude in G minor takes about 40 seconds.
- **A long hard piece stays hard.** Its tune alone can be too much to learn for Grade 7. Rachmaninoff's Preludes in G minor and E flat minor and the Prelude to *Lohengrin* stay between Grade 7.8 and 9, because less would cost them their tune.
- **Less is left of some pieces than their rhythm needs.** Of a running accompaniment in triplets or sixteenths, a version below Grade 7 may have only the eighth notes or the beats, as in Fauré's *Mandoline*. `--difficulty full` has all of it.
- **Drafted plans are plain.** Dynamics and hairpins come from the score. Without any in it, everything is quiet and low.

## Frets and fingers

- **Low positions:** on 35 tabs of Mertz's music, which its prices were learned from, Mertz picks the same string as the person 85% of the time. Always taking the lowest fret scores 96%. Up the neck, where that rule is always wrong, Mertz is right 57% of the time.
- **Held notes:** in music that is played as written, a note may ring longer than its finger can stay. That is so at 457 of 2963 moments of such music in the corpus. Let go of the old note there. Arranged music ends it for you.
- **Slurs:** only where a quick tune needs them or the score has them. Two voices are never slurred over each other, and a chromatic run may get one into the beat, where a pluck would sound better.
- **Barres:** it doesn't know a barre above the lowest fret, such as `x35555`.

## Musicality

- **It finds what is flat or wrong, and not what is beautiful.** The [score](reference.md#musicality) was set by what one listener said about versions of 13 songs. It agreed with 9 of those, and with 5 when the same songs were arranged again. It can also like a misheard copy better than the original: one of Grieg's *In the Hall of the Mountain King* got 69, and the music as he wrote it 64. To choose between two good arrangements, listen to them.
