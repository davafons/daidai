# Verifying the rules

Daidai is only as good as its tables and rules. A change to either, or to the
code that applies them, is checked against the sources below before it ships.
Reasoning about Japanese is not enough on its own: each check here compares
daidai with something it does not control.

The checks that run offline live in `test/references_test.rb`, over the words
and outside cases under `test/references/`. Each holds daidai to a ledger in
`test/references/ledgers/`, the disagreements it has today, so a new
disagreement fails the suite and so does one a fix removed. After a change that
should move them, run `UPDATE_REFERENCES=1 rake test` and review the ledger
diff: it is the change's effect on every reference at once.

A ledger records disagreements; it does not say who is right. A line becomes a
finding only once it carries a verdict (`# verdict: ...` after the line, kept
across updates) naming the wrong side and the source that says so, and
"disputed" when the sources disagree. Agreement proves only as much as the
reference is independent: the round trip and `conjugations.txt` compare daidai
with itself, so they catch a change, not an error, and the snapshot against
another checkout proves only that nothing changed.

## The checks

| Check | What it catches | Status |
|---|---|---|
| Round trip: conjugate every form of 1,915 JMdict words across every class (`words.tsv`), then deinflect each back | a form daidai generates but cannot read back; a wrong `matches_pos?` | Ledger `round_trip.txt`, counted per class and form |
| Snapshot: every deinflection and conjugation of the words and cases, against another checkout | any output a refactor changes by accident | `rake snapshot BASE=../daidai`; `conjugations.txt` holds every form of one word per class |
| JMdictDB drift: `rake daidai:check_resources` | upstream fixes to the conjugation tables | Automated |
| Yomitan drift: compare the rules with a pinned upstream commit | upstream rule fixes and additions daidai lacks | Not possible yet: daidai's own rules are edited into the vendored JSON and the upstream commit is not recorded. Split them first (see below) |
| Peer test suites: Yomitan's and 10ten's deinflection cases (`yomitan.tsv`, `tenten.tsv`) | cases other deinflectors already know to get right | Ledgers `yomitan.txt`, `tenten.txt`; `rake references:refresh` fetches the pinned commits |
| Oracle agreement: deinflect J-UniMorph's forms (`junimorph.tsv`) and compare lemma and features | wrong lemma or wrong label on forms written by someone else | Ledger `junimorph.txt`, per feature bundle |
| Conjugator against J-UniMorph: its forms of 107 regular verbs must be in daidai's paradigm, in the cell their features name | a wrong conjugated form, for the classes J-UniMorph covers | Ledger `junimorph_conjugations.txt`; Wiktionary tables, for the irregular classes, still to build |
| Analyzer agreement: compare with Sudachi's and UniDic's lemma and 活用形 for the same surface | disagreements worth a look; neither analyzer is ground truth | To build |
| Labels against grammar references | an English label that misnames the grammar | By hand, per release |
| Corpus recall: real sentences whose inflected words daidai cannot reach | gaps that matter in real text | In Shirabe (`tokenizer_eval:deinflection`, Tatoeba corpus) |

### Splitting upstream from daidai's own rules

The conjugation tables already work this way: `resources/*.csv` stay
byte-identical to JMdictDB, and `Tables::CONJO_ERRATA` and `CONJO_REMOVED` hold
daidai's corrections on top. The deinflection rules should match. Keep
`japanese-transforms.json` as generated from a recorded Yomitan commit, put
daidai's additions and withdrawals in a separate overlay, and add a drift check
like `check_resources`. Shirabe's Reader receives the merged rules, so daidai
would publish the merged set as one file.

## Rule sources and peer implementations

- **Yomitan**, the source of daidai's rules.
  Rules: [`ext/js/language/ja/japanese-transforms.js`](https://github.com/yomidevs/yomitan/blob/master/ext/js/language/ja/japanese-transforms.js).
  Tests: [`test/language/japanese-transforms.test.js`](https://github.com/yomidevs/yomitan/blob/master/test/language/japanese-transforms.test.js).
  How its tests are written, including cases that must *not* deinflect:
  [`docs/development/language-features.md`](https://github.com/yomidevs/yomitan/blob/master/docs/development/language-features.md).
  Recent upstream changes daidai has not taken: -やしない and -やしません
  ([#2500](https://github.com/yomidevs/yomitan/pull/2500)), historical kana
  spellings ([#2474](https://github.com/yomidevs/yomitan/pull/2474),
  [#2501](https://github.com/yomidevs/yomitan/pull/2501)).
- **10ten Japanese Reader**, an independent deinflector from the Rikaichan
  line, with its own rule set and tests:
  [`src/background/deinflect.ts`](https://github.com/birchill/10ten-ja-reader/blob/main/src/background/deinflect.ts),
  [`src/background/deinflect.test.ts`](https://github.com/birchill/10ten-ja-reader/blob/main/src/background/deinflect.test.ts).
  [Tentoku](https://github.com/eridgd/tentoku) is a Python port with its own
  test module.
- **JMdictDB and jconj**, the source of daidai's conjugation tables, with
  conjugation notes vendored as `resources/conotes.csv`:
  [JMdictDB](https://gitlab.com/yamagoya/jmdictdb), [jconj](https://gitlab.com/yamagoya/jconj).
- **JMdict part-of-speech codes**, what `v5k-s`, `v5aru`, `v5r-i` and `vs-s`
  mean: [EDRDG Dictionary Codes](https://www.edrdg.org/wiki/index.php/Dictionary_Codes),
  the [JMdict DTD](https://www.edrdg.org/jmdict/jmdict_dtd_h.html), and the
  [editorial policy](https://www.edrdg.org/wiki/Editorial_policy.html) on when
  a verb is `vs-s`.

## Data to test against

- **[J-UniMorph](https://github.com/cl-tohoku/J-UniMorph)** (CC BY 4.0):
  about 12,700 lemma, form and feature triples, about 118 forms a verb,
  covering honorifics, politeness, causative, passive, negation and aspect
  ([paper](https://aclanthology.org/2024.sigmorphon-1.2)). It leaves out
  noun + する verbs and keeps only 来る and する as irregular, so it does not
  cover `vs`, `vs-s`, `v5k-s` or `v5aru`.
- **Wiktionary conjugation tables**, extracted as JSON Lines by
  [wiktextract](https://github.com/tatuylonen/wiktextract) and published at
  [kaikki.org](https://kaikki.org/dictionary/Japanese/).
- **Sudachi** through [kabosu](https://github.com/davafons/kabosu), and
  **UniDic** through MeCab ([UniDic](https://clrd.ninjal.ac.jp/unidic/)): two
  analyzers that name a surface's lemma, 活用型 and 活用形.
- **BCCWJ**, the balanced corpus of written Japanese, searchable through
  [NINJAL-LWP for BCCWJ](https://nlb.ninjal.ac.jp/) and
  [中納言](https://chunagon.ninjal.ac.jp/): whether a form is attested, and how
  often.

## Grammar references

For the English labels, the irregular classes and contested forms.

- Seiichi Makino and Michio Tsutsui, *A Dictionary of Basic Japanese Grammar*,
  *Intermediate* and *Advanced* (The Japan Times): the standard reference for
  what each auxiliary and ending means.
- 日本語記述文法研究会『現代日本語文法』(くろしお出版): the descriptive
  grammar for 活用 and the auxiliaries.
- [Imabi](https://imabi.org/) and [Tae Kim's Guide](https://guidetojapanese.org/learn/grammar):
  learner-facing explanations, useful for checking a label reads the way a
  learner meets the grammar.
- 文化審議会『[敬語の指針](https://www.bunka.go.jp/seisaku/bunkashingikai/kokugo/hokoku/pdf/keigo_tosin.pdf)』(2007):
  the five-way classification of honorific language, for the v5aru verbs and
  humble forms.
- 文化庁「国語に関する世論調査」: ら抜き言葉 such as 見れる and 来れる were
  surveyed in the [2020 survey](https://www.bunka.go.jp/koho_hodo_oshirase/hodohappyo/93398901.html),
  for how accepted a form is.
- 田野村忠温 on the negative of single-kanji する verbs (国立国語研究所論集,
  2001 and 2009): the source of the vs-s rule in `Conjugator::SAHEN_STEM`.
- [Japanese conjugation](https://en.wikipedia.org/wiki/Japanese_conjugation)
  on Wikipedia, for an overview of the classes and forms.
