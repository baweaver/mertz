# Limits

## Recordings

Measured on 17 recordings that `rake corpus:export` synthesizes. Expect less from a microphone in a room.

- **Rhythm:** 48% of the notes land on the right beat when Mertz guesses the tempo, and 90% with `--bpm`. Free playing confuses it most.
- **Barlines:** everything is in 4/4 from the first beat unless `--meter` and `--pickup` say otherwise.
- **One tempo:** a piece with a slow part and a fast part gets a single tempo for both.
- **Ringing:** 36% of the notes last more than half as long again as they should.
- **Expression:** slides, bends, harmonics and dynamics are lost.
- **Other instruments:** singers and bands are out of reach. A piano's lowest octave usually goes missing.

## Arrangements

- **The tune has to be on top.** A tune in the left hand or an inner voice gets lost.
- **Each hand needs its own track.** Piano music on a single track is played as written, with whatever fits.
- **Drafted plans are plain.** Dynamics come from the score. Without any in it, everything is quiet and low.

## Fingering

- **Low positions:** on 35 tabs of Mertz's music, Mertz picks the same string as the person 92.9% of the time. Always taking the lowest fret scores 95.6%. Up the neck, where that rule is always wrong, Mertz is right 54% of the time.
- **Barres:** it doesn't know a barre above the lowest fret, such as `x35555`.
