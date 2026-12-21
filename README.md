<h1 align="center">Daidai</h1>

<p align="center">
  <a href="https://rubygems.org/gems/daidai"><img src="https://img.shields.io/gem/v/daidai" alt="Gem Version"></a>
  <a href="https://github.com/basecamp/gh-signoff"><img src="https://img.shields.io/badge/CI-signoff-blue" alt="Signoff"></a>
  <a href="https://github.com/davafons/daidai/blob/main/LICENSE"><img src="https://img.shields.io/github/license/davafons/daidai" alt="License"></a>
  <a href="https://rubygems.org/gems/daidai"><img src="https://img.shields.io/gem/dt/daidai" alt="Downloads"></a>
</p>

Pure-Ruby Japanese verb and adjective conjugation. Daidai (橙) is table-driven: all the grammar lives in the conjugation tables from [JMdictDB](https://gitlab.com/yamagoya/jmdictdb) (Jim Breen's [EDRDG](https://www.edrdg.org/)), the same tables that power EDRDG's live conjugator, applied by a faithful Ruby port of [jconj](https://gitlab.com/yamagoya/jconj)'s algorithm. No native extension, no runtime services, just the tables and a small, app-friendly API.

```ruby
verb = Daidai.conjugate("書く", "v5k")    # a word + its JMdict part of speech

verb.past                        # => 書いた
verb.past(polite: true)          # => 書きました
verb.te                          # => 書いて
verb.non_past(negative: true)    # => 書かない
verb.polite.negative.past        # => 書きませんでした   (fluent, and chainable)

# Don't know the part of speech? Resolve it with a Sudachi tokenizer, even
# from an already-inflected word:
Daidai::Sudachi.new(tokenizer).conjugate("食べている").word   # => "食べる"
```

## Installation

- Ruby >= 3.2
- No dependencies

Add to your Gemfile:

```ruby
gem "daidai"
```

Then install:

```sh
bundle install
```

The conjugation tables ship vendored inside the gem, so there is nothing to download; conjugation works offline out of the box.

## Usage

Pass a dictionary-form word and its [JMdict part-of-speech code](https://www.edrdg.org/jmdictdb/cgi-bin/edhelpq.py?svc=jmdict&sid=#kw_pos). `Daidai.conjugate` returns a `Daidai::Word`, or `nil` when nothing is conjugatable.

```ruby
require "daidai"

verb = Daidai.conjugate("書く", "v5k")   # word + JMdict POS code

verb.past          # => #<Daidai::Form past: 書いた>
verb.past.to_s     # => "書いた"   (Form#to_s, works directly in "#{...}")
verb.te            # => 書いて
verb.potential     # => 書ける
verb.volitional    # => 書こう
```

The `reading` is **optional**: conjugation only ever rewrites the okurigana, which is already in the surface form, so the kanji forms need no reading. Pass one when you also want each form's kana, and for a vs-s verb, whose reading decides whether its サ変 or its godan forms come first (察する read さっする gives 察しない and 察せられる, without a reading 察さない and 察せる):

```ruby
verb = Daidai.conjugate("書く", "v5k", reading: "かく")
verb.past.kanji    # => "書いた"
verb.past.reading  # => "かいた"

# A kana-only word is its own reading:
Daidai.conjugate("する", "vs-i").past.to_s   # => "した"
Daidai.conjugate("コピー", "vs", reading: "こぴー").past.to_s  # => "コピーした"
Daidai.conjugate("勉強", "vs").past.reading                   # => nil
```

### Negative & polite

Polarity and formality are named. Use keyword modifiers (canonical) or chainable fluent views (sugar):

```ruby
verb = Daidai.conjugate("書く", "v5k")

# keyword modifiers
verb.non_past(negative: true)            # => 書かない
verb.past(polite: true)                  # => 書きました
verb.past(negative: true, polite: true)  # => 書きませんでした

# fluent views, read like grammar, and chain
verb.polite.past                # => 書きました
verb.negative.non_past          # => 書かない
verb.polite.negative.non_past   # => 書きません
```

### The forms

A `Daidai::Word` is `Enumerable` and exposes every form **by name**, with no integer ids:

```ruby
Daidai::FORMS.keys
# => [:non_past, :past, :te, :provisional, :potential, :passive, :causative,
#     :causative_passive, :volitional, :imperative, :conditional, :alternative, :stem]

verb.conjugations                    # => the form names present for this word
verb.forms                           # => every Daidai::Form
verb.each { |form| ... }             # Enumerable
verb[:past, polite: true]            # dynamic access (== verb.past(polite: true))
verb.variants(:te, negative: true)   # every accepted variant: 書かなくて, 書かないで
```

A `Daidai::Form`:

```ruby
form = verb.past(polite: true)
form.to_s       # => "書きました"   - the kanji form, or the kana if there is no kanji
form.kanji      # => "書きました"
form.reading    # => nil unless a reading was supplied
form.name       # => :past
form.label      # => "Past"
form.negative?  # => false
form.polite?    # => true
```

### Word classes

```ruby
Daidai.conjugate("食べる", "v1").kind     # => :ichidan
Daidai.conjugate("来る", "vk").kind        # => :kuru          (来る / くる both handled)
Daidai.conjugate("高い", "adj-i").kind     # => :i_adjective
Daidai.conjugate("静か", "adj-na").kind    # => :na_adjective  (conjugated via the copula だ)
Daidai.conjugate("ようだ", "cop").past     # => ようだった
```

A copula (`cop`) conjugates when it ends in だ or です, keeping what comes before it, or is である, which conjugates as ある (であった, でない). じゃ conjugates as だ with じゃ where だ heads a form (じゃった, じゃろう), and や the same way, also for the じゃ of じゃない and without the では forms (やった, やない). The others, such as 也, return `nil`.

### Checking conjugatability

`Daidai.conjugatable?` takes a single JMdict code or an array, and is true when at least one is conjugatable. Handy for deciding whether to show a conjugation table for a dictionary entry:

```ruby
Daidai.conjugatable?("v5k")            # => true
Daidai.conjugatable?("n")              # => false
Daidai.conjugatable?(["n", "v1"])      # => true
```

When `pos` is an array, `Daidai.conjugate` conjugates by its first conjugatable code.

## Conjugate by word alone, with Sudachi

Don't have the part of speech? `Daidai::Sudachi` resolves the dictionary form, POS and reading of any input, **including inflected ones**, with a [Sudachi](https://github.com/WorksApplications/sudachi.rs) tokenizer you hand it, such as one from the [`kabosu`](https://github.com/davafons/kabosu) gem:

```ruby
tokenizer = Kabosu::Dictionary.new(system_dict: Kabosu::Dictionary.path).tokenizer(mode: :c)
sudachi = Daidai::Sudachi.new(tokenizer)

sudachi.conjugate("食べている").word   # => "食べる"   (progressive → its dictionary verb)
sudachi.conjugate("行った").word       # => "行く"     (irregular v5k-s, correctly identified)
sudachi.conjugate("高くない").word     # => "高い"     (negative adjective → adj-i)
sudachi.conjugate("勉強した").word     # => "勉強"     (noun + する → vs)
sudachi.conjugate("サボった").past.text  # => "サボった"
sudachi.resolve("サボった").reading      # => "さぼる"
sudachi.conjugate("猫")               # => nil        (not conjugatable)

sudachi.resolve("来た")   # => #<data Daidai::Sudachi::Resolution word="来る", pos="vk", reading="くる">
```

The reading is the dictionary form's own, so 来た resolves to くる, not the き it is read with. `Daidai::Sudachi.jmdict_pos(part_of_speech, dictionary_form)` is the mapping on its own, for an app that already tokenizes.

When Sudachi gives 信ずる for 信じた, `resolve` returns the class `vz`.
Daidai can deinflect these verbs but has no conjugation table for them, so
`conjugate` returns `nil`.

Daidai does not depend on kabosu or load it. The tokenizer is anything whose `tokenize` returns morphemes answering `surface`, `part_of_speech`, `dictionary_form` and `dictionary_form_morpheme`, as kabosu 0.7's do. A `Daidai::Sudachi` holds nothing but the tokenizer, so build it once beside the tokenizer and share both across threads.

This resolves the word so you can conjugate it (forward inflection from a dictionary entry). To go the other way and *name* the inflection ("…is the progressive of…"), see [Deinflection](#deinflection-inflected-form-to-dictionary-form) below.

## Deinflection (inflected form to dictionary form)

`Daidai.deinflect` is the inverse of `conjugate`: give it an inflected surface
form and it returns the dictionary form(s) it could come from, **naming each
inflection** along the way. It is pure Ruby and offline, with no Sudachi
needed, and it covers colloquial contractions (てる, ちゃう, とく, …):

```ruby
Daidai.deinflect("食べてる")
# includes #<Daidai::Deinflection 食べる [-いる, -て]>   (the progressive of 食べる)

Daidai.deinflect("読まなかった")
# includes #<Daidai::Deinflection 読む [-た, negative]>   (negative past of 読む)
```

Each result is a `Daidai::Deinflection`:

```ruby
d = Daidai.deinflect("食べてる").find { |x| x.term == "食べる" }
d.term              # => "食べる"             (the candidate dictionary form)
d.inflections       # => ["-いる", "-て"]      (rule names, surface to dictionary)
d.labels            # => ["ongoing or resulting state (-teiru)", "te-form"]   (friendly English names)
d.dictionary_form?  # => true                (chain reaches a dictionary-form class)
d.word_classes      # => ["v1"]
d.matches_pos?(["v1", "vt"])  # => true
d.base_surface      # => "食べて"           (surface before the final rule)
d.to_s              # => "食べる [-いる, -て]"
```

`inflections` are the stable rule ids (Yomitan's and daidai's own, terse by
design); `labels` names the grammar for display. `Daidai::Deinflector.label("-いる")`
does the single lookup, and falls back to the id for a name it does not know.
Localise the labels downstream if your app is multilingual. A label's text can
change between minor versions when it misnamed the grammar; the CHANGELOG lists
each rename.

Deinflection is rule-based and **dictionary-free**, so it returns *every* base
form the rules can reach, many of which are not real words (食べてる also yields
食べつ as a hypothetical potential). It is meant to feed a dictionary lookup: keep
the candidates whose `term` is a real entry and whose `matches_pos?` accepts that
entry's JMdict part-of-speech codes. `dictionary_form?` checks the grammatical
shape, not whether the word exists. For example, かかなかった produces かかる as
an ichidan candidate; it must not match a godan かかる entry.

A katakana adjective conjugates with hiragana endings, as it is usually
written (スゴイ: スゴかった, カッコイイ: カッコよかった), so its forms deinflect
to a mixed spelling: スゴかった reaches スゴい. Fold katakana to hiragana on both
sides of the dictionary lookup to find スゴイ. Daidai composes combining
dakuten and handakuten in kana. For input such as ﾀﾍﾞﾏｼﾀ, apply
`text.unicode_normalize(:nfkc).tr("ァ-ヶ", "ぁ-ゖ")` to the lookup key before
deinflecting. Keep the original text for display and character offsets.

Suru nouns and nominal predicates are dictionary candidates too: 勉強しました
can reach 勉強 with class `vs-noun`, and 静かだった can reach 静か with classes
`adj-na` and `n`. `matches_pos?` maps these to JMdict tags. An irregular
class (行く, 問う, ある, くださる, くれる, いい, 愛する) is also held to its
conjugation: the form the innermost rule started from (`base_surface`) must be
in the word's paradigm, and an ending the paradigm does not generate must not
sit on a stem only the regular class writes. 行った and 行っちゃう match 行く
(v5k-s); 行いた and 行いちゃう do not.

The rules also take apart words that are entries in their own right: からだ
(体) deinflects to から with the copula. When the surface itself is an entry,
prefer it over a candidate the rules reached.

This pairs naturally with a dictionary like JMdict: deinflect the query, look up
each candidate `term`, validate its part of speech, and you have the lemma and the named
inflection, without a morphological analyzer. (For a single authoritative lemma
+ reading from arbitrary text, including full sentences, the Sudachi path above
is still the tool; the two are complementary.)

The rule set is [Yomitan](https://github.com/yomidevs/yomitan)'s Japanese
language transforms, with daidai's own rules merged in. Both Yomitan and Daidai
are GPL-3.0; see `NOTICE`.

To run the same rules somewhere else, such as a browser extension with a
Yomitan-style transformer, export them as JSON. `Daidai::Deinflector.rules` is
the merged rule set as a frozen Hash in the shape of Yomitan's
`japanese-transforms`:

```ruby
File.write("japanese-transforms.json", JSON.pretty_generate(Daidai::Deinflector.rules))
```

## Data & tables

The *conjugation* knowledge lives in tab-separated tables vendored under `lib/daidai/resources/`, taken from **JMdictDB** (the maintained home of these tables; jconj is the standalone reference implementation Daidai ports). (The deinflection rules live beside them as `japanese-transforms.json`; see [Deinflection](#deinflection-inflected-form-to-dictionary-form).)

| File | Contents |
|------|----------|
| `conj.csv` | conjugation ids and their names |
| `conjo.csv` | okurigana rules (one per pos / conjugation / negative / polite / variant) |
| `conotes.csv` | usage notes attached to conjugations, vendored for the drift check; daidai does not read them |
| `kwpos.csv` | JMdict part-of-speech keywords and their numeric ids |

The conjugator just applies these rules: it drops the citation-form okurigana, applies any euphonic change, and appends the conjugated ending. Nothing is hard-coded per verb. What daidai changes in the tables lives in code beside them, so the files stay byte-identical to upstream: `Daidai::Tables::CONJO_ERRATA` corrects or adds rows, `CONJO_REMOVED` drops rows that are no form of their class, and `Daidai::Conjugator::SAHEN_STEM` orders a vs-s verb's サ変 and godan forms by its reading. (Japanese conjugation grammar is stable, so these tables change rarely.)

Refresh the vendored tables from upstream with:

```sh
rake daidai:sync
```

This downloads the latest `conj.csv`, `conjo.csv`, `conotes.csv`, and `kwpos.csv` from the [JMdictDB repository](https://gitlab.com/yamagoya/jmdictdb) and writes them into `lib/daidai/resources/`. Review the diff before committing. `rake daidai:check_resources` fails if the bundled tables have drifted from upstream.

The deinflection rules work the same way. `japanese-transforms.json` is Yomitan's [`japanese-transforms.js`](https://github.com/yomidevs/yomitan/blob/master/ext/js/language/ja/japanese-transforms.js) at the commit `YOMITAN_COMMIT` pins in the `Rakefile`, converted to JSON and never edited by hand. Daidai's own conditions, transforms and rules live in `lib/daidai/transforms.rb`, each placed by name in upstream's order, with the upstream rules daidai withdraws, and are merged in when daidai is required. To take upstream's changes, move the pin and regenerate (this needs Node):

```sh
rake daidai:sync_transforms
```

`rake daidai:check_transforms` fails if the vendored file is not the pinned commit's, or if Yomitan's master has changed the rules since.

## Data & attribution

The conjugation and deinflection logic are not original to Daidai. They come from:

- **JMdictDB** (<https://gitlab.com/yamagoya/jmdictdb>), by Stuart McGraw: the actively-maintained home of the conjugation tables and part-of-speech taxonomy, under Jim Breen's **Electronic Dictionary Research and Development Group (EDRDG)**, <https://www.edrdg.org/>.
- **jconj** (<https://gitlab.com/yamagoya/jconj>): the standalone, table-based conjugator whose algorithm Daidai ports to Ruby.
- **Yomitan** (<https://github.com/yomidevs/yomitan>), by the Yomitan Authors: the source of the deinflection rule set and transformer that `Daidai.deinflect` ports to Ruby.

Because the upstream work is GPL-licensed, Daidai inherits that lineage and is distributed under the **GPL-3.0** license. The JMdict/JMdictDB data is used under the EDRDG licence; please retain the attribution above and the `NOTICE` file in any redistribution.

## Development

```sh
bundle install

bundle exec rake test    # Run the test suite
bundle exec rake lint    # RuboCop
bundle exec rake         # lint + test (default)
```

A change to the tables, the rules or the code that applies them is checked against the sources in [docs/verifying-rules.md](docs/verifying-rules.md). `rake test` holds daidai to its ledgers of known disagreements with them; `UPDATE_REFERENCES=1 rake test` records a change's effect, and `rake snapshot BASE=../daidai` compares every output with another checkout's, word by word and surface by surface.

### Signing off

This project uses [gh-signoff](https://github.com/basecamp/gh-signoff) instead of cloud CI: you run the checks locally and sign off on the commit, which sets a `signoff` status check that branch protection requires.

```sh
gh extension install basecamp/gh-signoff   # one-time
bundle exec rake signoff                   # runs lint + test, signs off ONLY if they pass
```

`rake signoff` makes `lint` and `test` prerequisites, so it won't sign off a red commit. (Running `gh signoff create -f` by hand skips that gate; gh-signoff is trust-based.) The `-f` flag is needed because jj leaves git's HEAD detached.

`gh signoff install` configures `main` to require the signoff status. To refresh the vendored conjugation tables from upstream, see `rake daidai:sync` above.

## License

Daidai is released under the [GPL-3.0](LICENSE) license, in keeping with its JMdictDB / jconj lineage. See `LICENSE` and `NOTICE` for the full terms and upstream attribution.
