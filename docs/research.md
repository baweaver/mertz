# Research

The rules in Mertz come from three places: what players told us, what studies found, and what we measured ourselves. A rule from a study only goes in if it also works on our own music. This page has the studies, what each one gave us, and what we tried and left out.

The measurements are in [`corpus/observations`](../corpus/observations), and `bundle exec rake observe` works out the numbers in the code from them again.

## In use

| Rule | Source | What we measured |
| --- | --- | --- |
| Lively or calm, light or dark | [Eerola, Friberg and Bresin 2013](https://doi.org/10.3389/fpsyg.2013.00487) | In 325 pieces, it tells lively from calm 84 times in 100, and light from dark 82 times |
| A phrase starts after a gap, has about eight notes, and starts in the same place of its measure | Temperley's Grouper, as given by [Pearce, Müllensiefen and Wiggins 2008](https://zenodo.org/records/1417115) | In 73 songs that it wasn't fitted to, it finds the commas and full stops of the words with an F1 of 0.61. The rule before it had 0.40 |
| Any rest starts a phrase, almost always | The [2018 comparison](https://zenodo.org/records/1422505) of such rules on 6,236 folk songs | In our songs a rest is worth more than anything else |
| The tune is high and long, has room around it, and moves like one voice | The six questions that told the most in 909 pop songs, in [a study of 2022](https://archives.ismir.net/ismir2022/paper/000091.pdf), and the rules of voices in [Huron 2001](https://doi.org/10.1525/mp.2001.19.1.1). A [structured perceptron](https://aclanthology.org/W02-1001/) weighs them | In 74 songs that it wasn't fitted to, it finds what is sung among the notes of the piano with an F1 of 0.76, and the highest notes get 0.64. With a tenth of the notes gone and a tenth made up, as in a recording, it gets 0.62 and they get 0.44 |
| Voices are followed one after another: the tune, the bass, and then what leads the rest | The rules of voices in [Huron 2001](https://doi.org/10.1525/mp.2001.19.1.1), as in the voice separation of McLeod and Steedman | In the string parts of Grieg's *Holberg Suite*, 86 in 100 steps of the lines it finds stay with one instrument. By height it is 73 |
| A hard piece has more voices, as lines and not as thicker chords | From Grade 4 on, graded guitar pieces don't get any fuller: about 2.3 notes sound at once, and one moment in ten strikes three or more | Three movements of the *Holberg Suite* keep between 80 and 100% of the notes of every string part. The third part of the gavotte had 59% |
| The tune changes octave where a phrase starts | Whole phrases move in Tárrega's and Yates' versions of *Granada*, in [Röntsch 2011](https://open.uct.ac.za/handle/11427/11015) | Written arrangements have a larger share of their wide leaps there than tabs of recordings do, 66 times in 100 |
| A tune turns back after a leap | Pitch reversal, in [Schellenberg and others 2002](https://doi.org/10.1037/0096-3445.131.4.511) | The way we count it tells written music from heard music 70 times in 100, and from damaged music 76 times |
| Voices move little, keep apart and don't run in fifths or octaves | [Huron 2001](https://doi.org/10.1525/mp.2001.19.1.1) | Not measured by itself |
| A demanding piece stays demanding, and an easy one easy | [Nakamura and Yoshii 2018](https://arxiv.org/abs/1808.05006), who hold the difficulty of a piano reduction where the player wants it | Against the Royal Conservatory's syllabus of 2022, 35 of 40 piano pieces come within a level. The ceiling for a guitar is what three in four of 299 graded guitar pieces stay under, and nine in ten where there are more voices to keep |
| Chords become two or three notes, and doubled octaves one line | Barrueco's versions of Albéniz, in [Chien 2016](https://scholarsbank.uoregon.edu/server/api/core/bitstreams/101e2f73-c7f3-4342-a057-3ca2aa9584b2/content) | Not measured by itself |
| Moving the hand and holding down more strings are hard | [Song2Guitar](https://archives.ismir.net/ismir2017/paper/000041.pdf): in 50 ratings of ClassTab tabs, they go along with difficulty at 0.55 and 0.51 | Both were in Mertz before |

The data of each tab says where its phrases start and what its character is, so that a program can play it with the [KTH rules](https://doi.org/10.2478/v10053-008-0052-x): phrases that arch, short notes that are shorter, a breath between phrases, and an ending that slows down like a runner. The study only says small, medium or large, so any amounts are a matter of taste.

For recordings, how loud a note is counts too. There it isn't known what the tune is, but two recordings of one song should have the same. Where both have a tune, its notes have the same name 35 times in 100, and 30 with the rule before it, where 13 is luck. Half as many of its steps are wide leaps.

## Tried and left out

- **Tension of the harmony**, by the three measurements of Herremans and Chew with the weights in [Navarro-Cáceres and others 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7712964). It was meant to help find the climax. But composers' loud measures were more tense than their soft ones only 52 times in 100, where 50 is luck. How high and how full a measure is did better, with 59 and 58, and Mertz goes by those and by how loud it is.
- **Pitch reversal exactly as Schellenberg counts it**, as a question of Musicality. It told written music from heard music 48 times in 100.
- **Whether the notes on the beat belong to the chord**, one of the signs of an important note in the [Generative Theory of Tonal Music](https://en.wikipedia.org/wiki/Generative_theory_of_tonal_music), as another question. It got 49.
- **Voice separation as McLeod and Steedman do it**, with the [settings of their program](https://github.com/apmcleod/voice-splitting) as far as we could read them. In the *Holberg Suite* 84 in 100 steps stayed with one instrument, but it only found 37 in 100 of those there are, and following one voice after another finds 65. Asking whether a note's voice is high or slow hardly helps to find the tune: 0.766 where it was 0.761.
- **Which instrument plays each note**, by the [small model of Li and Zhu](https://doi.org/10.5334/tismir.300), which gives every note the color of its sound. It does tell instruments apart: two notes of one made-up instrument were alike at 0.60, and of two at 0.29. But notes that are close in pitch look alike too, whoever plays them. Two recordings of a song didn't agree on more of the tune with it, at any weight, in 13 pairs.
- **Whether the tune is played early.** Pianists strike it a little before the rest, but [listeners go by how loud it is](https://ofai.at/papers/oefai-tr-2003-11.pdf), and hardly by that.
- **An easier middle of the neck.** Six professionals [found hand positions there the easiest](https://doi.org/10.1080/00222890209601952). We could only read the summary, which has no numbers to go by, so Mertz still prefers low frets.
