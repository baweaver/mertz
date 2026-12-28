# Limits

## Recordings

Measured on 17 recordings that `rake corpus:export` synthesizes. Expect less from a microphone in a room.

- **Rhythm:** 48% of the notes land on the right beat when Mertz guesses the tempo, and 90% with `--bpm`. Free playing confuses it most.
- **Barlines:** without `--sections`, everything is in 4/4 from the first beat unless `--meter` and `--pickup` say otherwise.
- **One tempo:** a piece with a slow part and a fast part gets a single tempo for both.
- **Ringing:** 36% of the notes last more than half as long again as they should. Letting them ring until they fade may do more harm than good: on synthesized recordings their ends were closer before that step, and only real ones can settle it. After a minute and a half it also looks for the fading up to a second early.
- **Expression:** slides, bends, harmonics and dynamics are lost.
- **Other instruments:** singers and bands are out of reach. A piano's lowest octave usually goes missing.

## Arrangements

- **The tune is on top unless you say otherwise.** Without `--tune`, Mertz checks its work against the top line, so a tune in the left hand gets lost. `--tune found` looks for one there or in an inner voice, and is sometimes wrong. In songs with piano, a third of the notes that it takes while somebody sings are the piano's, often where that plays above the singer. For those, `--tune voice` knows better.
- **Each hand needs its own track.** Piano music on a single track is played as written, with whatever fits.
- **Drafted plans are plain.** Dynamics come from the score. Without any in it, everything is quiet and low.

## Fingering

- **Low positions:** on 35 tabs of Mertz's music, which its prices were learned from, Mertz picks the same string as the person 92.9% of the time. Always taking the lowest fret scores 95.6%. Up the neck, where that rule is always wrong, Mertz is right 54% of the time.
- **Held notes:** a note may ring longer than its finger can stay. At 577 of 4254 moments in the corpus, a finger is needed on another string while the tab still has it holding a note. Let go of the old note there.
- **Barres:** it doesn't know a barre above the lowest fret, such as `x35555`.

## Musicality

- **It finds what is flat or wrong, and not what is beautiful.** The [score](reference.md#musicality) was set by what one listener said about versions of 13 songs. It agreed with 9 of those, and with 5 when the same songs were arranged again. To choose between two good arrangements, listen to them.
