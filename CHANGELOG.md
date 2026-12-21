# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project aims to
follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.5.2] - 2026-12-21

### Fixed

- A する noun with no known reading now leaves the reading empty for every
  form. The reading of 勉強した is no longer just した.
- Kana spellings survive a separate phonetic reading. Sudachi now conjugates
  コピー and サボる as コピーした and サボった. Kana-only する nouns keep their
  forms in `reading` with `kanji` empty, like other kana words. For `vs-s`
  verbs, ン counts like ん when ordering forms, so ダンしない comes first.
- Sudachi recognizes the irregular endings in いった, 立ち行った, 乞うた,
  請うた and 恋うた. When it resolves 信じた to 信ずる, the class is `vz` and
  conjugation returns `nil` instead of inventing 信した.
- Conjugation and deinflection now read kana with a separate combining
  dakuten or handakuten, including decomposed forms of 泳ぐ and 泳いだ.

## [0.5.1] - 2026-12-06

### Added

- `-たって`, labelled `concessive (-tatte)`: the past plus って (行ったって,
  読んだって, 来たって) and an i-adjective's く plus たって (高くたって,
  行かなくたって) read as "even if". A noun's だって (子供だって) is left to the
  particle.
- てく and でく, the spoken ていく: 持ってく and 持ってかない read as
  `-ていく`, and their pasts, te-forms and other forms on 行く's っ (持ってった,
  飛んでって, 持ってっちゃう) reach the verb, and JMdict's てく itself. Never on
  the stems き and い, which are てくる's and ている's (行ってきます, 食べていた).
  An overlay transform can now carry a `name:` other than its id.
- `conjugate("や", "cop")`: Kansai's copula conjugates on だ's rows with や for
  だ and for the じゃ of じゃない (やった, やろう, やったら, やない, やなくて), and
  without the では and でない forms, as Wiktionary's や gives it.

### Fixed

- The kana たまう keeps its う in the past like 給う (あたえたまうた,
  たまうて), as 9 たまうた in Aozora Bunko have it.
- A vs-s verb's passive and potential also come as しられる (察しられる,
  愛しられない), and its causative also as せさせる (察せさせる), as
  Wikipedia's Japanese conjugation gives them; its causatives list せさせる
  before しさせる, in that table's order, so 察する's first causative is now
  察せさせる.

## [0.5.0] - 2026-12-06

### Added

- `-である`, the formal copula, labelled `formal copula (-dearu)`: である,
  学生であった and 静かであれば read as the copula instead of as the resultant
  state (-tearu) of its て-form.
- `-てほしい`, labelled `wanting someone to (-tehoshii)`: 読んでほしい and
  行かないでほしい deinflect.
- `-ていらっしゃる` (待っていらっしゃる, 待ってらっしゃる), labelled `ongoing or
  resulting state, honorific (-teirassharu)`, and `-なさる` after a verb or a suru noun (帰りなさる,
  仕事なさる), labelled `honorific (-nasaru)`.
- A `presumptive (-darou)` transform: だろう and でしょう deinflect after a
  verb, an i-adjective, a past form, a noun or a na-adjective (会うだろう,
  高いでしょう, 会っただろう, 学生でしょう), with でしょう read as the polite
  だろう. An adjective's かろう (高かろう) moves here from `volitional`: it
  guesses, and an adjective has no will.
- `-得る`, labelled `can (-uru)`: 起こりうる, 考え得る, 為し得る and
  考え得なかった deinflect. The kana える (考ええる) does not: after a stem it
  read 見える as 見る and 教える as 押す.
- A `vs-s variant` transform, labelled `suru verb variant`: a single-kanji
  する verb's godan and ichidan forms (愛せば, 愛せ, 発そう, 発しられる,
  発しさせる) and its godan dictionary form (愛す) reach the する verb.
- `-ざるを得ない`, labelled `cannot help but (-zaru o enai)`: 行かざるを得ない
  and its spellings (をえない, 得ない, えない, and 得ぬ for ない) reach the verb
  in one step, as do their past and polite forms (闘わざるを得なかった,
  行かざるを得ません).
- `-いたす`, labelled `humble (-itasu)`: いたす (致す), humble する, after a
  verb's continuative or a suru noun, so 待ちいたします, 食べ致します and
  お願いいたします deinflect.
- 〜かねない, labelled `might well (-kanenai)`: 起こりかねない and
  なりかねません read as their own suffix instead of the negative of 〜かねる
  ("cannot"), which said the opposite of what they mean.
- A deinflection rule can require a kanji stem: with `"stem": "kanji"` in
  `Daidai::Deinflector.rules`, it applies only where what it leaves has a
  kanji and at least two characters. A Yomitan-style transformer handed the
  rules must honour it. A na-adjective's そう uses it: 元気そう, 静かそう and
  便利そう deinflect, while かんそう does not read as かん plus そう.
- A deinflection rule can refuse to follow a transform: with `"notAfter"` in
  `Daidai::Deinflector.rules`, it never applies right after a rule of the
  transforms it lists. A Yomitan-style transformer handed the rules must
  honour it. 〜てくる uses it to never follow a bare continuative, which read
  こうてき as こう and かいてき as かく.
- お〜になる, お〜する (and いたす) and お〜ください, labelled `honorific
  (o-...-ni naru)`, `humble (o-...-suru)` and `honorific request
  (o-...-kudasai)`, with お, 御 or ご: お読みになる, お待ちいたしました,
  お待ちください, ご説明になります, ご説明します and ご確認ください reach the
  verb or suru noun. They take a new rule type, `"type": "prefix"`: the suffix
  leaves a stem awaiting its prefix (conditions `o-v1`, `o-v5`, `o-vs`), and a
  prefix rule fires only on that condition, never on the surface, and adds no
  name to the chain. So neither half reads alone: 頼りになる is not 頼る, and
  お茶 is not 茶. Nor do the circumfix suffixes follow a bare continuative,
  -ん or -そう (`"notAfter"`), which read おかえし as かえる. A Yomitan-style
  transformer handed the rules must honour the prefix type.
- `Daidai::Deinflector.rules`: the merged deinflection rules as a frozen Hash
  in the shape of Yomitan's `japanese-transforms`, to hand to a Yomitan-style
  transformer elsewhere.
- Yomitan's rules up to its commit e7334a96 (2026-10-09). 食べやしない and
  買いやしません deinflect, labelled `emphatic negative`, and so do historical
  kana spellings such as 思はない, 思ひます, 思ふ, 食べてゐる and 食べやう.
  The historical godan volitionals (書かう for 書こう) are left out: their
  ending is the dictionary form of every godan-u verb whose stem ends in that
  kana, so もらう read as the volitional of 盛る and 向かう of 向く.

### Changed

- `Deinflector::IRREGULAR_POS` is a Hash from each irregular class to its
  regular class (`"v5k-s" => "v5k"`), not an Array of the irregular classes.
  `GENERATED_RULES` gains `-ないで` and `potential or passive`.
- A copula word conjugates on its own head: ようだ gives ようだった, ようで and
  ようなら, where it gave だ's bare forms; である conjugates as ある (であった,
  でない, であります); じゃ conjugates as だ does, with じゃ (じゃった,
  じゃろう). Any other copula (也, なり, や, でござる, っす) now returns `nil`,
  while `conjugatable?("cop")` stays true.
- A vs-s verb's paradigm adds its godan forms (愛せる, 愛そう, 愛せば, 愛せ),
  せられる as potential and passive (察せられる) and しさせる as causative. The
  reading that already put a vs-s verb's godan or サ変 negative first now
  orders every cell, so some forms' `onum` changes: 愛する leads with 愛せる.
- Two `Daidai::FORMS` display labels follow the deinflection labels:
  `:provisional` is labelled Conditional (~eba) instead of Provisional
  (~eba), and `:alternative` Listing (~tari) instead of Alternative (~tari).
  The form names stay.
- 〜ないで reaches the verb in one step: 食べないで deinflects as
  `[-ないで]`, labelled `negative te-form (-naide)`, instead of
  `[-ないで, negative]`, which read as a second negative.
- Nine inflection labels name the grammar as the grammar references do:
  `-いる` progressive → ongoing or resulting state (-teiru), since
  死んでいる and 結婚している are states; `-ば` provisional (-ba) →
  conditional (-ba), as ば, たら and なら are all conditionals; `-ないで`
  negative (-naide) → negative te-form (-naide); `-べき` obligation (-beki) →
  should (-beki), since べき advises; `-たり` representative (-tari) →
  listing (-tari), a non-exhaustive list; `-ちゃ` contracted (-cha) → -te wa
  contraction (-cha); `-かねる` cannot (-kaneru) → unable to (-kaneru);
  `imperative negative slang` imperative negative (slang) → negative
  imperative (slang); and `n-slang`, labelled by its id, → contracted (-n). A
  consumer that keys translations on the label text needs the new keys.
- `Daidai.conjugate` always takes a part of speech. To conjugate a word
  without one, or an inflected word, build a `Daidai::Sudachi` around a
  Sudachi tokenizer you already have and call its `conjugate` or `resolve`.
  It replaces `Daidai::Kabosu`, which loaded kabosu itself and kept one
  tokenizer for the whole process, built from whichever dictionary edition
  was newest. `Daidai::Kabosu.jmdict_pos` is now `Daidai::Sudachi.jmdict_pos`,
  and `resolve` returns a `Daidai::Sudachi::Resolution` instead of a Hash.
  `Daidai::Kabosu::MissingDependency`, `available?` and `reset!` are gone.
- A resolved word's reading is its dictionary form's own reading, also for
  inflected input: 来た resolves to 来る read くる. It used to have no reading
  unless the input was already the dictionary form.
- `Daidai::Deinflection`, `Daidai::Form` and `Daidai::Tables::Okurigana` are
  frozen `Data` values, and every String in them is frozen. A Deinflection no
  longer shares a String with the input or with the rule data.
- The tables and rules load once when daidai is required, instead of on first
  use, so daidai is safe to share across threads from the start.
  `Daidai::Tables.reload!`, `Daidai::Deinflector.reload!`,
  `Daidai::Deinflector.transform` and the Deinflector's `Rule`, `Transform`
  and `TransformedText` types are gone.
- Requires Ruby 3.2 or later.
- `resources/japanese-transforms.json` is Yomitan's rules exactly as
  generated from the commit the Rakefile pins, and daidai's own rules are in
  `Daidai::Transforms`, merged in at load. `rake daidai:sync_transforms`
  regenerates the file and `rake daidai:check_transforms` reports upstream
  changes, as `daidai:sync` and `daidai:check_resources` do for the
  conjugation tables.

### Removed

- `Daidai::Deinflector::DATA_FILE`: the JSON file under `resources/` is
  now Yomitan's rules alone, and daidai's own are merged onto
  them when daidai is required. To export the rules daidai applies, use
  `JSON.generate(Daidai::Deinflector.rules)`.
- The `csv` dependency: the vendored tables are read without it. Daidai has
  no dependencies, and requiring it is about 40 ms faster.

### Performance

- `Daidai.deinflect` is about 9 times faster: 50 µs a call on average
  instead of 438 µs, over the 12,122 surfaces of the Yomitan, 10ten and
  J-UniMorph cases, while returning a third more candidates than before the
  new rules. Rules are looked up by the suffix of the text instead of
  matching every rule's pattern, only at suffix lengths some rule ending in
  that character has, and candidates come back in Yomitan's order.
- `Daidai.conjugate` is about twice as fast (116 µs instead of 247 µs for
  書く): each part of speech's paradigm rows are laid out once at load.

### Fixed

- いいでしょう, いいだろう and 方がいいでしょう reach いい: the irregular-form
  check took the い of the regular いかった for a stem only the regular class
  writes, though the base starts with the whole word.
- An irregular word's form must start with a stem its own class writes:
  いく, いさ and いそう no longer read as いい, nor 行いちゃった as 行く.
- 良くありません and 良くありませんでした are forms of adj-ix 良い, so they
  deinflect to it.
- vs-c verbs (屈す) match their godan forms: 屈さない, 屈した and 屈せば
  reach 屈す.
- A katakana adjective conjugates on its own spelling: スゴイ's non-past is
  スゴイ, not スゴい, and カッコイイ's past is カッコよかった, not
  カッコイかった.
- The -aru honorifics' continuative has り beside い, so なさりながら and
  おっしゃりたい are forms of theirs; their polite imperative is
  くださいませ and なさいませ, not くださいなさい, and the polite negative
  imperative, which no source attests, is gone.
- 行く read ゆく no longer conjugates to ゆった, ゆって, ゆったら or
  ゆったり: デジタル大辞泉 says ゆく takes no 促音便. ゆいちゃう and
  ゆっちゃう no longer deinflect to ゆく either.
- する's second polite provisional is ますならば, as in every other class,
  not the archaic ますなれば.
- The copula's negatives take じゃ beside では (静かじゃない,
  学生じゃなかった), and its plain negative also has でない.
- 21 cells JMdictDB's tables get wrong are corrected: v5t's polite
  conditional is 待ちましたら, not 待ちまったら; every godan class's polite
  negative volitional is 書きますまい, not the double negative 書きませんまい;
  and 来る takes the right stem kana in seven cells (こなければ, きなさい,
  きますなら).
- 厭うた, 給うて, 賜うたり and たもうたら deinflect, as 問うた already did:
  their past keeps the う.
- An adjective's く before する deinflects, and so does its causative:
  高くする, 早くしろ, 高くさせる and 良くさせた reach 高い, 早い and 良い.
- ない, なかった, なくて, なく, なければ, なかったら, なかったり and ないです
  reach ある as its negative, and ことがない reaches ことがある. The
  conjugator writes ある's negative as ない, and nothing read it back. ない's
  other adjective forms (なき, なげ, なさそう, kansai へん and のう) stop at
  ない.
- The polite forms daidai conjugates read back: 行きますなら, 行きませんなら
  and their ならば, 行きませんで, 行きませんでしたら and 行きませんでしたり
  reach 行く.
- くれ and 〜てくれ (読んでくれ) read as the imperative of くれる. They read
  as its continuative.
- でない, でなければ and でなくて read as the copula's negative. They read as
  the negative of the progressive, through でる for でいる.
- The polite past of obligation and prohibition deinflects
  (行かなければなりませんでした, 食べてはいけませんでした), and so do
  permission and exemption without も (行っていい, 行かなくていい).
- 読んどる, 読んどった and 泳いどる deinflect, as 行っとる already did.
- A na-adjective's すぎる deinflects: 静かすぎる reaches 静か.
- 〜そう, 〜べき, 〜がち and 〜っぱなし deinflect before the copula:
  おいしそうです, 降りそうだった, 読むべきではない, 忘れがちだ and
  開けっぱなしだった reach their words, and so does おいしそうに.
- ご座います, ご座いません and ご座いませんでした reach ご座る, as the
  other spellings of ござる already did.
- The honorific verbs' ます forms deinflect after another word:
  読んでくださいます, でございます, and 御座います, 為さいます and
  らっしゃいます, which had no ます rule at all. Their ませ imperative
  (いらっしゃいませ, くださいませ) deinflects, and so do いらして and いらした,
  labelled `contracted (irassharu)`.
- 〜ずに deinflects: 食べずに, 行かずに, せずに and 来ずに reach their verbs.
- The copula's だったり and ならば deinflect (静かだったり, 学生ならば), and
  so does だった before だろう (静かだっただろう).
- です after an i-adjective deinflects: 高いです, 高かったです and
  高くないです reach 高い, and 食べないです and 食べたいです reach 食べる.
- 分かりかねます, 分かりかねた and the other inflected forms of 〜かねる
  deinflect. Its rules took no inflection after them, so only the bare
  分かりかねる resolved.
- The negative imperative 行くな deinflects, labelled `negative imperative
  (-na)`, and so does the casual imperative 食べな, labelled `soft
  imperative (-na)`. On an ichidan or godan verb the casual imperative needs
  a kanji stem (見な, 行きな): on kana it read みな as みる, おかしな as おかす
  and いな as いる, so a kana verb's (やりな) does not deinflect. しな and きな
  still reach する and くる.
- なさそう, よさそう and なさすぎる deinflect to ない and よい, and so do
  知らなさそう and 食べなさすぎる to their verbs. ない and よい keep a さ
  before そう and すぎる, which Yomitan's rules miss, so なさそう read as なさい
  and offered なす.

## [0.4.1] - 2026-11-18

### Fixed

- ある no longer has a potential. The JMdictDB table gave it あれる, which is
  荒れる, so あれている could deinflect to ある. Its short causative あらす and
  あらされる go too: they are 荒らす and 荒らされる. Short causatives are now
  checked against the conjugation table like every other generated form.
- The negatives of 愛する and the other vs-s verbs deinflect to their verb.
  The table gave only 愛さない, which no rule reached, and the rules reached
  only 愛しない, which the table did not list, so every negative of the class
  failed, 察しない and 達しない included. Both shapes are now accepted. The
  godan one is read only after the kanji, because in kana ださない is 出す and
  かさない is 貸す.
- Conjugating a vs-s verb lists both negatives. Given a reading whose stem has
  a 促音, 撥音 or long vowel, the サ変 negative comes first (察しない, 反しない,
  有しない), as 田野村忠温's corpus counts show. Otherwise the godan one does
  (愛さない, 略さない).

## [0.4.0] - 2026-09-09

### Added

- Na-adjective adverbial forms, including 静かに, with an `adverbial` conjugation and deinflection label.

### Fixed

- Copula past and polite forms report their grammatical chains instead of the suru-verb label. The te-form で resolves to the copula だ without conjugating the past auxiliary.

- Written humble forms such as 言って差し上げた and 読んで差し上げた deinflect to their main verb, just like their kana spellings.

- Honorific imperatives such as ください and 下さい deinflect to their irregular verb bases, including the kana and kanji spellings of the honorific family.

- Na-adjective conjugation includes the adverbial form, such as 静かに, with its reading.

- Copula で deinflects to だ as a te-form without treating the past auxiliary as a copula.
- Copula deinflection chains label past and politeness correctly instead of
  calling だった and でした suru verbs.

- Automatic honorific resolution preserves kana and kanji spellings, including
  下さる and おっしゃる, and recovers inflected spellings such as 仰有います
  before accepting a tokenizer split.

## [0.3.0] - 2026-09-07

### Added

- Deinflection candidates expose `word_classes` and `matches_pos?` for JMdict
  part-of-speech validation. An ichidan candidate such as かかる from かかなかった
  can now be rejected when the dictionary entry is godan.
- Suru-noun bases such as 勉強 from 勉強しました, nominal predicates such as
  静か from 静かだった, and standalone copula forms.
- Forward conjugation of だ with the JMdict `cop` tag.
- Automatic copula resolution for だ, です, だった, and でした.

### Fixed

- Automatic POS resolution preserves the irregular classes of 問う, いい,
  くださる, なさる, and いらっしゃる. Automatic past forms now include 問うた
  and よかった rather than 問った and いかった.
- Polite representative forms such as しましたり now deinflect to する.
- Negative polite imperatives such as 死になさるな now deinflect to their base.
- Irregular subclasses validate their final transformation against the forward
  paradigm, so 行いた cannot match 行く tagged `v5k-s`.

## [0.2.5] - 2026-08-03

### Removed

- `-気味`, added in 0.2.4. It reached 疲れ気味 → 疲れる by deriving from `-たい`, but
  気味 is not that kind of suffix: after a noun (風邪気味, 疲れ気味, 遅れ気味, which is
  how Sudachi reads all three) both halves are already dictionary words and 風邪気味
  is an entry in its own right, so the rule only ever competed with a better
  answer. `-がち` stays: 忘れがち has no noun reading to compete with.

## [0.2.4] - 2026-08-03

### Added

- The rest of the must / must not / may / need not set: `permission` (〜てもいい,
  〜てもかまわない) and `exemption` (〜なくてもいい). Learners meet the four together,
  so they now deinflect alike.
- The remaining て-auxiliaries beside `-おく` and `-しまう`: `-てみる`, `-てある`,
  `-ていく`, `-てくる`. `conditionsIn` is the auxiliary's own verb class, so it may
  conjugate and the verb is still reached (読んでみた, 読んでみたい).
- `-べき`, and the 連用形 suffixes `-ながら`, `-つつ`, `-やすい`, `-にくい`. The last two
  are i-adjectives, so 読みやすかった resolves too.
- Aspectual compound verbs `-はじめる`/`-始める`, `-つづける`/`-続ける`,
  `-おわる`/`-終わる`, in both spellings.
- The benefactives, who the action is done for: `-てあげる`, `-てやる`,
  `-てさしあげる`, `-てくれる`, `-てくださる`, `-てもらう`, `-ていただく`.
- `-てください` (and 〜てちょうだい). ください is くださる's irregular imperative and does
  not conjugate further, so `-てくださる` never matched the commonest polite request
  in the language.
- Further 連用形 suffixes: `-がち`, `-っぱなし`, `-かねる`. (`-気味` was added here too
  and withdrawn in 0.2.5.)

  〜かける is excluded for the same reason as 〜だす: the substring にかける strips to
  にる (煮る), a real word, so it would mis-read 気にかける.

  〜だす, 〜なおす and 〜きる are deliberately absent: they lexicalise, and the
  dictionary already carries them. 見直す is "to review", not "to see again", and
  every 〜だす compound checked (泣き出す, 降り出す, 言い出す, 走り出す, 笑い出す,
  動き出す) is a JMdict entry already. A rule wins nothing there, while 出す as a
  main verb is everywhere: it read 外に出す as に出す ("煮出す") and 声に出して as にる.

### Fixed

- A shorter construction no longer shadows a longer one. 〜てはいけない matches inside
  〜なくてはいけない and 〜てもいい inside 〜なくてもいい, so both readings were reachable
  and a consumer picking by chain length could get `prohibition` for an obligation.
  The negated forms now land straight on ない, which is both shorter and faithful
  (〜なくて is ない's te-form), so the right label wins deterministically.
- The obligation and prohibition constructions resolve when their helper is itself
  inflected (行かなければならなかった, 食べてはいけなかった). They were gated to the
  outermost layer; gating on `adj-i` instead lets ならない/いけない deinflect first.
  This removes the limitation recorded under 0.2.3.

## [0.2.3] - 2026-08-03

### Added

- Deinflection of the obligation and prohibition constructions, which no rule
  reached before: 行かなければならない, 行かなくてはいけない, 行かないといけない,
  行かねばならない, 行かなきゃならない, 行かなくちゃ (and the ～ません/～だめ variants)
  now resolve to 行く, and 食べてはいけない, 読んではいけない, 遊んじゃだめ to their
  base. Each rule strips only its helper and hands the rest back to a rule that
  already existed, so the chain shows the whole derivation
  (`["obligation", "-ば", "negative"]`) instead of one opaque step, and the
  irregulars come along for free.

  They are labelled as the opposites they are: `obligation (must)` negates the
  verb and then the helper (行かなければならない, "there is no not-going"), while
  `prohibition (must not)` leaves the verb plain (食べてはいけない, "eating won't
  do"). Yomitan's rule set has neither, treating both as multi-word grammar
  rather than inflection.

  The helper's own inflection is not covered yet: 行かなければならなかった (past) and
  行かなければならなくて still fall through, because the rules match the construction
  only as the outermost layer.

## [0.2.2] - 2026-07-25

### Added

- Deinflection of the negative te-form 〜ないで (食べないで, 行かないで, 読まないで →
  dictionary form). Yomitan's rule set has no entry for it; daidai adds one,
  resolving 〜ないで through the plain negative (〜ない) to the base across every
  verb class. (〜なくて already resolved via the -て + negative chain.) The
  prohibitive 〜な (食べるな) is deliberately left out — 〜な is too ambiguous
  (sentence particle, na-adjective) for a safe rule.

## [0.2.1] - 2026-07-25

### Fixed

- `Daidai.conjugate` now produces the correct godan-u negative conditional
  (買う → 買わなかったら). The upstream JMdictDB `conjo.csv` stores this one cell
  without the な (買わかったら); `Tables::CONJO_ERRATA` corrects it at load, so the
  vendored tables stay byte-identical to upstream while every godan-u verb's
  negative ~tara comes out right.

## [0.2.0] - 2026-06-27

### Added

- `Daidai::Deinflection#labels` and `Daidai::Deinflector.label(name)`: friendly
  English names for deinflection rules ("-いる" → "progressive", "-て" →
  "te-form"). daidai now owns the inflection-naming vocabulary so consumers
  localise it rather than each maintaining their own map.

## [0.1.1] - 2026-06-27

### Changed

- `Daidai::Deinflection` no longer exposes the internal `conditions` bitmask;
  use `#dictionary_form?` (the raw flags remain on `Daidai::Deinflector.transform`).
- README: corrected the "Data & tables" scope, added Yomitan attribution.

## [0.1.0] - 2026-06-27

### Added

- `Daidai.conjugate(word, pos)` — forward conjugation of Japanese verbs and
  adjectives, table-driven from the JMdictDB conjugation tables.
- `Daidai::Word` interface: forms by name (`#past`, `#te`, `#potential`, …) with
  `negative:`/`polite:` keyword modifiers and chainable fluent views
  (`word.polite.negative.past`); `#[]`, `#variants`, `#conjugations`, and
  `Enumerable`.
- Optional reading: pass `reading:` to get each form's kana; kanji-only forms
  need none.
- `Daidai.conjugatable?(pos)` for a code or array of codes.
- Optional `Daidai.conjugate(word)` (POS omitted): resolves the dictionary form,
  POS and reading via the optional `kabosu` gem (Sudachi), even from inflected
  input — see `Daidai::Kabosu`. Kept lazy and out of the default dependency set.
- `Daidai.deinflect(word)` — pure-Ruby, offline deinflection: turns an inflected
  surface form back into its dictionary form(s) and names each inflection (the
  inverse of `#conjugate`). Ported from Yomitan's Japanese language transforms;
  also covers colloquial contractions (てる, ちゃう, …). See `Daidai::Deinflector`.

[Unreleased]: https://github.com/davafons/daidai/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/davafons/daidai/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/davafons/daidai/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/davafons/daidai/releases/tag/v0.1.0
