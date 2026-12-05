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
| Snapshot: every conjugation of the words, and every deinflection of their forms and the cases with the classes each candidate matches, against another checkout | any output a refactor changes by accident, including a `matches_pos?` change the ledgers do not reach | `rake snapshot BASE=../daidai`, compared by word and surface; `conjugations.txt` holds every form of one word per class |
| JMdictDB drift: `rake daidai:check_resources` | upstream fixes to the conjugation tables | Automated |
| Yomitan drift: `rake daidai:check_transforms` | upstream rule fixes and additions daidai lacks | Automated |
| Peer test suites: Yomitan's and 10ten's deinflection cases (`yomitan.tsv`, `tenten.tsv`) | cases other deinflectors already know to get right | Ledgers `yomitan.txt`, `tenten.txt`; `rake references:refresh` fetches the pinned commits |
| Oracle agreement: deinflect J-UniMorph's forms (`junimorph.tsv`) and compare lemma and features | wrong lemma or wrong label on forms written by someone else | Ledger `junimorph.txt`, per feature bundle |
| Conjugator against J-UniMorph: its forms of 107 regular verbs must be in daidai's paradigm, in the cell their features name | a wrong conjugated form, for the classes J-UniMorph covers | Ledger `junimorph_conjugations.txt` |
| Conjugator against Wiktionary: the modern conjugation tables of 132 words of the irregular classes J-UniMorph leaves out (vs, vs-s, vs-i, vk, v5k-s, v5aru, v5r-i, v5u-s, adj-ix, cop), from kaikki.org (`wiktionary.tsv`) | a wrong or missing form in an irregular class | Ledger `wiktionary_conjugations.txt`; `rake references:wiktionary` re-reads the tables |
| Peer comparison: the same surfaces through daidai, Yomitan's LanguageTransformer and 10ten's `deinflect` at their pinned commits | whether daidai reads more or less than its peers, and what it reads that no peer does | By hand: `rake references:compare` (needs bun and the network), see below |
| Analyzer agreement: compare with Sudachi's and UniDic's lemma and 活用形 for the same surface | disagreements worth a look; neither analyzer is ground truth | Sudachi's lemma for J-UniMorph's forms: by hand, `rake references:sudachi` (needs kabosu and a dictionary), see below; UniDic to build |
| Labels against grammar references | an English label that misnames the grammar | By hand, per release |
| Corpus recall: real sentences whose inflected words daidai cannot reach | gaps that matter in real text | In Shirabe (`tokenizer_eval:deinflection`, Tatoeba corpus) |

### Peer comparison

`rake references:compare` fetches Yomitan's `language-transformer.js` and
Japanese transforms at `YOMITAN_COMMIT`, and 10ten's `deinflect.ts` at
`TENTEN_COMMIT`, into `tmp/peers/`, runs them with bun through
`script/peers.mjs`, and asks each engine the same question of each surface:
does it reach the expected word in the expected class? The engines name their
inflections and word types differently, so only the lemma and a coarse class
(v1, v5, vk, vs, vz, adj-i) are compared, a noun that takes する counts as
reached through either itself or its する verb, and each engine's own
reasons are ignored. Neither peer runs its text preprocessors here (10ten's
own katakana folding inside `deinflect` aside). The full lists, including
every surface exactly one engine gets right or wrong, go to
`tmp/peers/compare/`.

Only J-UniMorph is independent of all three engines. `words.tsv` asks whether
a peer reads the forms daidai's conjugator writes, and each test suite was
written for its own engine, so read those rows as a measure of overlap. The
results on 2026-12-05:

| Reference | Cases | daidai | Yomitan | 10ten |
|---|---:|---:|---:|---:|
| J-UniMorph, forms that start with the lemma's stem | 9,363 | 9,328 | 7,018 | 6,129 |
| J-UniMorph, お〜になる, お〜する, お〜ください | 1,035 | 0 | 0 | 0 |
| `words.tsv`, every form daidai writes (adj-na and cop left out) | 94,978 | 93,235 | 73,690 | 71,725 |
| Yomitan's cases | 1,429 | 1,417 | 1,425 | 671 |
| 10ten's cases | 234 | 196 | 155 | 234 |
| JMdict common headwords (38,420) read as another of them, fewer is better | | 2,136 | 2,065 | 1,850 |

No case has daidai as the only engine that answers wrong. The 8 cases only
Yomitan gets are the historical godan volitionals daidai withdraws (行かう).
Of the 491 only 10ten gets, 428 are forms daidai's own conjugator writes and
the round-trip ledger already lists: the vs-s potential in しえる, which the
rules leave out on purpose (see the 10ten ledger), the v5aru くださいなさい and
the bare ichidan stem 見. The rest are 10ten's own cases
(katakana endings such as 走りマス, no repeated reason in a chain, 致す and
ござる as auxiliaries, ざるを得ない) and J-UniMorph's 25 short
causative-passives of す verbs, 押さされる for 押す, which Yomitan's cases
list as a chain that must not deinflect.

Daidai's extra reach costs readings: it reads more common headwords as
another than either peer does. The 135 readings no peer makes come from its
own rules, some lexicalized and harmless (付いてくる as 付く, 読みにくい as 読む),
others collisions in kana: the -な imperative (みな as みる, おかしな as おかす),
the continuative of -てくる (こうてき as こう), and ない as the negative of ある,
which carries every adjective derivation of ない to ある (なき, なげ, へん). A
change to the rules should not move these numbers by accident: run the task
before and after it.

The last row needs a list of words; without `COMMON`, the task uses
`words.tsv`. The 38,420 headwords were JMdict's common writings with their
codes (`COMMON=path.tsv`, one writing and comma-separated codes a line),
which are not committed.

### Analyzer agreement

`rake references:sudachi` resolves each J-UniMorph form with Sudachi (mode C,
through kabosu and `Daidai::Sudachi#resolve`) and asks whether Sudachi's lemma
is J-UniMorph's, and whether daidai's deinflection reaches it. On 2026-12-05,
of 10,398 forms both reach 7,717. Only Sudachi reaches 725, 709 of them
お〜する, お〜になる and お〜ください, which no rule of daidai's covers; the rest
are J-UniMorph's 消さされる and 有らない, which `junimorph.txt` already
carries with verdicts, and two honorifics of おく. Only daidai
reaches 1,588, mostly where Sudachi files a potential (会える) or a short
causative (会わす) as a word of its own, or splits the -な imperative (開きな)
as the copula. Neither reaches 368 お〜になる forms, which Sudachi reads as
なる.

### Upstream and daidai's own rules

The conjugation tables and the deinflection rules both keep upstream's data
unedited and put daidai's changes on top. `resources/*.csv` stay
byte-identical to JMdictDB, and `Tables::CONJO_ERRATA` and `CONJO_REMOVED` hold
daidai's corrections. `resources/japanese-transforms.json` is generated from
the Yomitan commit `YOMITAN_COMMIT` pins in the Rakefile, and
`Daidai::Transforms` holds daidai's additions and the upstream rules it
withdraws, each with where it goes and why. The same commit pins the cases in
`yomitan.tsv`, so the Yomitan ledger measures rules and cases from one commit.
A consumer that runs the rules elsewhere exports the merged set with
`Daidai::Deinflector.rules`.

## Rule sources and peer implementations

- **Yomitan**, the source of daidai's rules.
  Rules: [`ext/js/language/ja/japanese-transforms.js`](https://github.com/yomidevs/yomitan/blob/master/ext/js/language/ja/japanese-transforms.js).
  Tests: [`test/language/japanese-transforms.test.js`](https://github.com/yomidevs/yomitan/blob/master/test/language/japanese-transforms.test.js).
  How its tests are written, including cases that must *not* deinflect:
  [`docs/development/language-features.md`](https://github.com/yomidevs/yomitan/blob/master/docs/development/language-features.md).
- **10ten Japanese Reader**, an independent deinflector from the Rikaichan
  line, with its own rule set and tests:
  [`src/background/deinflect.ts`](https://github.com/birchill/10ten-ja-reader/blob/main/src/background/deinflect.ts),
  [`src/background/deinflect.test.ts`](https://github.com/birchill/10ten-ja-reader/blob/main/src/background/deinflect.test.ts).
  [Tentoku](https://github.com/eridgd/tentoku) is a Python port with its own
  test module.
- **JMdictDB and jconj**, the source of daidai's conjugation tables, with
  conjugation notes vendored, unread, as `resources/conotes.csv`:
  [JMdictDB](https://gitlab.com/yamagoya/jmdictdb), [jconj](https://gitlab.com/yamagoya/jconj).
  The [history of `conjo.csv`](https://gitlab.com/yamagoya/jmdictdb/-/commits/master/jmdictdb/data/conjo.csv)
  shows when upstream last fixed a cell, and so whether an erratum is still needed.
- **JMdict part-of-speech codes**, what `v5k-s`, `v5aru`, `v5r-i` and `vs-s`
  mean: [EDRDG Dictionary Codes](https://www.edrdg.org/wiki/index.php/Dictionary_Codes),
  the [JMdict DTD](https://www.edrdg.org/jmdict/jmdict_dtd_h.html), and the
  [editorial policy](https://www.edrdg.org/wiki/Editorial_policy.html) on when
  a verb is `vs-s`.
- **JMdict entries themselves**, for every class an entry gives and which
  writings share it: the [jmdict-simplified](https://github.com/scriptin/jmdict-simplified)
  JSON release keeps entry ids, cross-references and sense notes. A verdict
  cites the id (である, 1008340, is both `cop` and `v5r-i`; いい, 2820690,
  points to 良い, 1605820, sense by sense), and `words.tsv` keeps one class a
  row, so a form that passes under one of a word's classes can miss under another.

## Data to test against

- **[J-UniMorph](https://github.com/cl-tohoku/J-UniMorph)** (CC BY 4.0):
  about 12,700 lemma, form and feature triples, about 118 forms a verb,
  covering honorifics, politeness, causative, passive, negation and aspect
  ([paper](https://aclanthology.org/2024.sigmorphon-1.2)). It leaves out
  noun + する verbs and keeps only 来る and する as irregular, so it does not
  cover `vs`, `vs-s`, `v5k-s` or `v5aru`. It keeps a generated form when an
  exact-match web search finds it, and
  [`jpn_with_hits.txt`](https://github.com/cl-tohoku/J-UniMorph/blob/master/jpn_with_hits.txt)
  holds the forms before that filter with their hit counts: 有れる has 49,600,
  mostly 荒れる, so a listed form is not proof it is used. The pinned commits of
  J-UniMorph, Yomitan and 10ten are in `tasks/references.rake`.
- **Wiktionary conjugation tables** (CC BY-SA 4.0), extracted as JSON Lines by
  [wiktextract](https://github.com/tatuylonen/wiktextract) and published at
  [kaikki.org](https://kaikki.org/dictionary/Japanese/). kaikki.org's pages are
  not dated, so `wiktionary.tsv` records the day it read them and each file's
  sha256. The words are those of `words.tsv` in each irregular class that have
  a table, then JMdict's other words of the class, up to 40 a class; the
  irregular classes are small on Wiktionary too (one v5r-i word, ある, and two
  adj-ix). Wiktionary gives some words JMdict files as vs-i the godan forms
  of a single-kanji verb (恋さない, しようとさない), and a word it conjugates as
  regular godan (厭った) disagrees with JMdict's class rather than with daidai.
  The tables are generated from the class, so they list forms nobody uses
  (あらす for ある).
- **Wiktionary entries for the endings themselves** (な, ず, そう, べき, まい,
  ます, である), at `https://en.wiktionary.org/wiki/<word>`: their usage notes
  settle labels, and `?action=raw` returns the wikitext to quote exactly
  ([な](https://en.wiktionary.org/wiki/%E3%81%AA?action=raw) gives the
  prohibitive).
- **Sudachi** through [kabosu](https://github.com/davafons/kabosu), and
  **UniDic** through MeCab ([UniDic](https://clrd.ninjal.ac.jp/unidic/)): two
  analyzers that name a surface's lemma, 活用型 and 活用形.
- **BCCWJ**, the balanced corpus of written Japanese, searchable through
  [NINJAL-LWP for BCCWJ](https://nlb.ninjal.ac.jp/) and
  [中納言](https://chunagon.ninjal.ac.jp/): whether a form is attested, and how
  often. 中納言 needs a login; [少納言](https://shonagon.ninjal.ac.jp/) is
  the free string search, after accepting its terms of use.
- **Aozora Bunko** as one file,
  [globis-university/aozorabunko-clean](https://huggingface.co/datasets/globis-university/aozorabunko-clean)
  (16,951 works, 240 MB gzipped JSON Lines): a string search over it settles
  whether a rare form is written at all (45 ませんでしたら, 203 ますなら). Its
  works are out of copyright, so an absence there says less about Japanese today.
- **Japanese Wikipedia's search**: a quoted phrase in
  [the search API](https://ja.wikipedia.org/w/api.php?action=query&list=search&srsearch=%22%E3%81%A7%E3%81%82%E3%82%8C%E3%82%8B%22)
  finds modern written uses, such as 〜であれる in a 2025 newspaper headline.
  It rate-limits bursts of queries.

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
- Wikipedia, [Honorific speech in Japanese](https://en.wikipedia.org/wiki/Honorific_speech_in_Japanese),
  for お〜になる and the other prefixed honorific forms.
- 文化審議会『[敬語の指針](https://www.bunka.go.jp/seisaku/bunkashingikai/kokugo/hokoku/pdf/keigo_tosin.pdf)』(2007):
  the five-way classification of honorific language, for the v5aru verbs and
  humble forms.
- 文化庁「国語に関する世論調査」: ら抜き言葉 such as 見れる and 来れる were
  surveyed in the [2020 survey](https://www.bunka.go.jp/koho_hodo_oshirase/hodohappyo/93398901.html),
  for how accepted a form is.
- 田野村忠温 on the negative of single-kanji する verbs (国立国語研究所論集,
  2001 and 2009): the source of the vs-s rule in `Conjugator::SAHEN_STEM`.
- [Japanese conjugation](https://en.wikipedia.org/wiki/Japanese_conjugation)
  on Wikipedia, for an overview of the classes and forms, and
  [Japanese irregular verbs](https://en.wikipedia.org/wiki/Japanese_irregular_verbs)
  for the irregular classes: the copula's polite negatives, the v5aru polite
  forms, 問うて and 請うて, the single-kanji する verbs and 〜得る. The
  [sci.lang.japan FAQ on suru verbs](https://www.sljfaq.org/afaq/suru-verbs.html)
  is its source for 愛せる.
- デジタル大辞泉 and 精選版 日本国語大辞典 through [Kotobank](https://kotobank.jp/):
  the dictionary entries of the auxiliaries, with usage notes that settle rare
  forms. 「[ます](https://kotobank.jp/word/%E3%81%BE%E3%81%99-635604)」 says
  ますなら replaces the unused ますれ and limits the imperative ませ to four
  honorific verbs; 「[ません](https://kotobank.jp/word/%E3%81%BE%E3%81%9B%E3%82%93-634402)」
  names ませんでした its past; 「[行く](https://kotobank.jp/word/%E8%A1%8C%E3%81%8F-431393)」
  says ゆく takes no 促音便 (いった, never ゆった) and that its イ音便 ゆいて is no
  longer in general use; 「[させる](https://kotobank.jp/word/%E3%81%95%E3%81%9B%E3%82%8B-510767)」
  attaches only to verbs. Their class labels are coarse: both label 愛する
  サ変, though its godan 愛さない is common, so a godan form of a サ変 verb is
  settled by attestation, not by the label.
- 国際交流基金 みんなの教材サイト「[可能形](https://www.kyozai.jpf.go.jp/kyozai/material/BTS00063/ja/render.do)」
  (BTS00063, 「教科書を作ろう」文法解説): the verbs with no potential, ある
  among them. This is the source `Tables::CONJO_REMOVED` cites.
- 国語審議会『[これからの敬語](https://www.bunka.go.jp/kokugo_nihongo/sisaku/joho/joho/kakuki/01/tosin06/04.html)』(1952),
  section 7: 大きいです and 小さいです accepted as plain polite forms.
- The short causative-passive, which J-UniMorph gives for す-verbs (話さされる):
  Tae Kim's [causative-passive page](http://guidetojapanese.org/learn/grammar/causepass)
  and [Imabi](https://imabi.org/causative-passive/) both rule it out;
  the [sci.lang.japan FAQ](https://www.sljfaq.org/afaq/causative-passive.html)
  explains the godan -sareru forms.
