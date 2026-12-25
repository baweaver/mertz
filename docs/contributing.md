# Contributing

```bash
bundle install
bin/setup                   # installs the mertz command from this folder
bundle exec rake            # types, metrics and specs
bundle exec rake coverage   # specs, and how much of the code they run
bundle exec rake format     # the layout of the code
```

Specs run on [RSpec](https://rspec.info) and types on [Sorbet](https://sorbet.org), and every method has a signature. [rubyfmt](https://github.com/fables-tales/rubyfmt) does the layout and has to be installed on its own. [SimpleCov](https://github.com/simplecov-ruby/simplecov) counts what the specs run.

The metrics are [RuboCop's](https://docs.rubocop.org/rubocop/cops_metrics.html), with the limits in [`.rubocop.yml`](../.rubocop.yml). A method has at most 15 lines and [10 ways through it](https://en.wikipedia.org/wiki/Cyclomatic_complexity).

[`corpus/`](../corpus/README.md) holds seventeen public domain MIDI files that the tests run on: ten guitar pieces, five piano pieces and two songs. `bundle exec rake corpus` prints how playable each result is and how much of the original it keeps, and compares both with the saved baseline. The tests fail if any piece gets worse. See [corpus/README.md](../corpus/README.md) for the sources. The files are in the repository and not in the built gem.
