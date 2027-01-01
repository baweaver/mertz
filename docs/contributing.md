# Contributing

```bash
bin/setup --dev             # the mertz command from this folder, the gems, the hooks and rubyfmt
bundle exec rake            # types, metrics and specs
bundle exec rake coverage   # specs, and how much of the code they run
bundle exec rake format     # the layout of the code
```

Specs run on [RSpec](https://rspec.info) and types on [Sorbet](https://sorbet.org), and every method has a signature. [rubyfmt](https://forge.external.talenet.org/fable/rubyfmt) does the layout. `bin/setup --dev` gets it from [Homebrew](https://brew.sh), and without that you install it on your own. [SimpleCov](https://github.com/simplecov-ruby/simplecov) counts what the specs run.

Signatures are written with [`T::Sig::WithoutRuntime.sig`](https://sorbet.org/docs/runtime), which Sorbet checks like any other and which costs nothing when Mertz runs. Only an abstract method has a plain `sig`. In code that runs thousands of times for a piece, `fetch` is better than `T.must`, a local has no `T.let`, and a small class with readers takes the place of a `T::Struct`. An instance variable that needs a `T.let` there gets a type with a name from `T.type_alias`, and `checked: false`. [Vernier](https://github.com/jhawthorn/vernier) shows where the time goes.

A class goes in the [namespace](reference.md#classes) that says what it is for. Its spec has the same path under `spec` as the class has under `lib`.

The metrics are [RuboCop's](https://docs.rubocop.org/rubocop/cops_metrics.html), with the limits in [`.rubocop.yml`](https://github.com/baweaver/mertz/blob/main/.rubocop.yml). A method has at most 15 lines and [10 ways through it](https://en.wikipedia.org/wiki/Cyclomatic_complexity).

The [hooks](https://git-scm.com/docs/githooks) are in `.githooks`. A commit needs the layout, the types and the metrics to be right, and a spec for every new file in `lib`. A push needs all the specs. [CI](https://github.com/baweaver/mertz/tree/main/.github/workflows) runs the types, the metrics and the specs, and not the layout.

Few weights are a matter of taste, and those say so where they are. What Mertz observed about [difficulty, character and musicality](reference.md#musicality) is in [`corpus/observations`](https://github.com/baweaver/mertz/tree/main/corpus/observations), as numbers, with the notes of songs only where they are [CC0](https://creativecommons.org/publicdomain/zero/1.0/), and `bundle exec rake observe` works the weights out again. The specs fail if one in use is another. Arranging has no randomness in it, so the same music always gives the same tab.

[`corpus/`](https://github.com/baweaver/mertz/blob/main/corpus/README.md) holds seventeen public domain MIDI files that the tests run on: ten guitar pieces, five piano pieces and two songs. `bundle exec rake corpus` prints how playable each result is and how much of the original it keeps, and compares both with the saved baseline. The tests fail if any piece gets worse. See [corpus/README.md](https://github.com/baweaver/mertz/blob/main/corpus/README.md) for the sources. The files are in the repository and not in the built gem.
