# Changelog

## Unreleased

- `--piano` takes `--beside other.mp3`, another arrangement of the song. What strings or winds hold there is the tune, and a note that the piano model missed is found if the sound and the other recording have it. In 24 songs with piano that a computer played twice, the F1 of the tune went from 0.68 to 0.75.
- Mertz finds the same place in two recordings by the notes that start, not by the harmony that sounds. In those songs 99 of 100 notes are found within 0.3 seconds, where it was 37. It leaves out a second recording of other music.
- `--piano`, and `--sections` for a MIDI file, keep every note that was played: between two steps, in a chord of more than five notes, and above and below what a guitar has. A rolled chord is one chord, and a turn is a triplet.
