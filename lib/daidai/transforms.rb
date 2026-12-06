# frozen_string_literal: true

require "json"

module Daidai
  # The deinflection rules: Yomitan's Japanese transforms with daidai's own
  # merged in when daidai is required.
  #
  # resources/japanese-transforms.json is Yomitan's
  # ext/js/language/ja/japanese-transforms.js as `rake daidai:sync_transforms`
  # generates it from the commit the Rakefile pins. It is never edited by hand,
  # so an upstream fix arrives by moving the pin. What daidai adds lives here,
  # and each entry says where it goes: `at: :start` or `at: :end` of upstream's
  # list, or `after:` a named upstream entry. Order is behaviour: the
  # deinflector tries transforms, and the rules inside each, in this order.
  # An anchor that a new upstream commit no longer has fails at load.
  #
  # A rule is [inflected, deinflected, conditions in, conditions out], a suffix
  # rule as Yomitan's suffixInflection takes it, or a whole word with
  # "wholeWord" after them.
  module Transforms
    FILE = File.expand_path("resources/japanese-transforms.json", __dir__)

    # The continuative (連用形) of every verb class followed by `suffix`, as
    # Yomitan writes the rules for its own 連用形 suffixes.
    def self.continuative(suffix, conditions_in = [])
      [ [ "", "る", "v1" ], [ "い", "う", "v5" ], [ "き", "く", "v5" ], [ "ぎ", "ぐ", "v5" ], [ "し", "す", "v5" ],
        [ "ち", "つ", "v5" ], [ "に", "ぬ", "v5" ], [ "び", "ぶ", "v5" ], [ "み", "む", "v5" ], [ "り", "る", "v5" ],
        [ "じ", "ずる", "vz" ], [ "し", "する", "vs" ], [ "為", "為る", "vs" ], [ "き", "くる", "vk" ],
        [ "来", "来る", "vk" ], [ "來", "來る", "vk" ] ].map do |stem, ending, condition|
        [ "#{stem}#{suffix}", ending, conditions_in, [ condition ] ]
      end
    end

    # The stem each verb class puts before ない, with its dictionary ending and
    # class, as upstream's negative rules have them.
    NAI_STEMS = [ [ "", "る", "v1" ], [ "か", "く", "v5" ], [ "が", "ぐ", "v5" ], [ "さ", "す", "v5" ],
                  [ "さ", "する", "vs-s" ], [ "た", "つ", "v5" ], [ "な", "ぬ", "v5" ], [ "ば", "ぶ", "v5" ],
                  [ "ま", "む", "v5" ], [ "ら", "る", "v5" ], [ "わ", "う", "v5" ], [ "は", "う", "v5" ],
                  [ "じ", "ずる", "vz" ], [ "し", "する", "vs" ], [ "為", "為る", "vs" ], [ "こ", "くる", "vk" ],
                  [ "来", "来る", "vk" ], [ "來", "來る", "vk" ] ].freeze

    # The stem each verb class puts before ざる (classical ず's attributive),
    # with its dictionary ending and class.
    ZARU_STEMS = [ [ "", "る", "v1" ], [ "か", "く", "v5" ], [ "が", "ぐ", "v5" ], [ "さ", "す", "v5" ],
                   [ "さ", "する", "vs-s" ], [ "た", "つ", "v5" ], [ "な", "ぬ", "v5" ], [ "ば", "ぶ", "v5" ],
                   [ "ま", "む", "v5" ], [ "ら", "る", "v5" ], [ "わ", "う", "v5" ], [ "は", "う", "v5" ],
                   [ "ぜ", "ずる", "vz" ], [ "せ", "する", "vs" ], [ "為", "為る", "vs" ], [ "こ", "くる", "vk" ],
                   [ "来", "来る", "vk" ], [ "來", "來る", "vk" ] ].freeze

    # `suffix` after an ichidan or godan continuative or a suru noun, leaving
    # the stem with the condition its お or ご prefix waits for: お待ち +
    # suffix leaves お待つ (o-v5), ご説明 + suffix leaves ご説明 (o-vs).
    # None follows a bare continuative, -ん or -そう: お〜し, お〜せん and
    # お〜しそう are not looked up alone, and through them any word ending
    # in し read as a humble form (おかえし as かえる).
    def self.awaiting_prefix(suffix, conditions_in)
      verbs = continuative(suffix, conditions_in).filter_map do |inflected, ending, ins, (condition)|
        [ inflected, ending, ins, [ "o-#{condition}" ] ] if %w[v1 v5].include?(condition)
      end
      (verbs + [ [ suffix, "", conditions_in, %w[o-vs] ] ]).map { [ *_1, { not_after: %w[continuative -ん -そう] } ] }
    end

    # `auxiliary` after the て-form, in both its て and で shapes (読んでみる).
    def self.te(auxiliary, conditions_in)
      [ [ "て#{auxiliary}", "て", conditions_in, %w[-て] ], [ "で#{auxiliary}", "で", conditions_in, %w[-て] ] ]
    end

    # The honorific verbs, whose continuative is the irregular 〜い (ください,
    # not くださり), keyed by that stem.
    HONORIFIC_STEMS = {
      "ください" => "くださる", "下さい" => "下さる", "なさい" => "なさる", "為さい" => "為さる",
      "いらっしゃい" => "いらっしゃる", "らっしゃい" => "らっしゃる", "おっしゃい" => "おっしゃる", "仰い" => "仰る",
      "仰有い" => "仰有る", "ござい" => "ござる", "御座い" => "御座る", "ご座い" => "ご座る"
    }.freeze

    # v5u-s verbs upstream's past rows leave out: their past keeps the う
    # (厭うた, 給うて, the kana たまうた), as 問うた does.
    UTA_VERBS = %w[厭う 給う 賜う たもう たまう].freeze

    # The transforms that read a godan verb's stem in き back to く (書きたい,
    # 書きながら, 書きます), where てく would collide
    # with てくる. A test recomputes it from the merged rules.
    KI_STEM = %w[continuative -ます -たい -そう -すぎる -過ぎる -なさい -なさる -な -ながら -つつ -やすい -にくい -がち
                 -っぱなし -得る -かねる -かねない -いたす -やがる -やしない -やしません -はじめる -始める -つづける
                 -続ける -おわる -終わる].freeze

    def self.uta(ending, conditions_in, after)
      { after: after, rules: UTA_VERBS.map { [ "#{_1}#{ending}", _1, conditions_in, %w[v5] ] } }
    end

    # てく and でく, the spoken ていく (持ってく; JMdict's てく, v5k-s), take
    # 行く's っ where a godan く takes い (持ってった, 飛んでって, 持ってっちゃう),
    # each read back to てく or でく by a transform of its own that keeps the
    # name of the one it twins, so the chain still reads -た or -ちゃう.
    TEKU = { "-た" => %w[-た], "-て" => %w[-て], "-たら" => [], "-たり" => [], "-たって" => [], "-ちゃう" => %w[v5],
             "-ちまう" => %w[v5], "-ちゃ" => %w[v5] }.freeze

    # The transforms that read a godan stem in い back to く (書いた, 書いちゃう):
    # ていた and ていちゃう are ている's, never てく's. A test recomputes it.
    I_STEM = TEKU.keys.freeze

    CONDITIONS = {
      # Nominal predicates (0.3.0). Yomitan leaves nouns to its dictionary;
      # daidai names the class so 勉強しました reaches 勉強 and 静かだった 静か.
      "vs-noun" => { name: "Suru verbal noun", at: :start },
      "adj-na" => { name: "Na adjective", at: :start },
      "n" => { name: "Noun", at: :start },
      "copula" => { name: "Copula attached to a nominal predicate", at: :start },
      # 愛する and the other vs-s verbs also take the godan negative (0.4.1).
      # A kind of `v`, so every rule that takes a verb takes it too.
      "vs-s" => { name: "Suru verb, special class, by its godan negative (愛さない)", after: "vs", sub_condition_of: "v" },
      # What でしょう leaves for the presumptive rules: だろう, its plain form.
      "-だろう" => { name: "Presumptive だろう", at: :end, dictionary_form: false },
      # ない as ある's negative, left by the forms of it that are ある's
      # (なかった, なくて, なければ), so ない reaches ある only from them: an
      # adjective's なき, なげ or なさ, or kansai へん, stops at ない.
      "-ない" => { name: "Negative ない of ある", at: :end, dictionary_form: false },
      # What お〜になる, お〜する and お〜ください leave before their prefix
      # goes: a stem that is a verb or a suru noun only once お or ご is gone,
      # so a bare stem (頼りになる) never reads as one.
      "o-v1" => { name: "Ichidan stem awaiting its お", at: :end, dictionary_form: false },
      "o-v5" => { name: "Godan stem awaiting its お", at: :end, dictionary_form: false },
      "o-vs" => { name: "Suru noun awaiting its お or ご", at: :end, dictionary_form: false }
    }.freeze

    TRANSFORMS = {
      # 静かに (0.4.0).
      "adverbial" => { at: :start, rules: [ [ "に", "", [], %w[adj-na] ] ] },
      # 静かなら: the copula's conditional. After ます and ません it stands in
      # for their rare ば forms (行きますなら for 行きますれば).
      "-なら" => { at: :start, rules: [
        [ "なら", "だ", [], %w[copula] ], [ "ならば", "だ", [], %w[copula] ],
        [ "ますなら", "ます", [], %w[-ます] ], [ "ますならば", "ます", [], %w[-ます] ],
        [ "ませんなら", "ません", [], %w[-ません] ], [ "ませんならば", "ません", [], %w[-ません] ]
      ] },
      # 勉強する reaches its noun 勉強 (0.3.0).
      # An adjective's く before する (高くする, 高くさせる) reaches the adjective
      # through -く.
      "suru" => { at: :start, rules: [ [ "する", "", %w[vs], %w[vs-noun] ], [ "くする", "く", %w[vs], %w[-く] ] ] },
      # である, the formal copula, conjugating as ある does (であった, であれば).
      # Without it である read as the resultant state of the copula's で.
      "-である" => { at: :start, rules: [ [ "である", "だ", %w[v5], %w[copula] ] ] },
      # 静かだ reaches 静か (0.3.0).
      "copula" => { at: :start, rules: [ [ "だ", "", %w[copula], %w[adj-na n] ] ] },
      # The casual imperative, -なさい with なさい cut to な (食べな). Yomitan has
      # no rule for it. An ichidan or godan verb needs a kanji stem: on kana
      # the rule read みな as みる, おかしな as おかす and いな as いる. する and
      # くる keep their kana (しな, きな).
      "-な" => {
        after: "-なさい",
        description: "Casual imperative.\nUsage: attach な to the continuative form (連用形) of verbs.",
        rules: continuative("な").map { |row| %w[v1 v5].include?(row[3].first) ? [ *row, { stem: "kanji" } ] : row }
      },
      # The blunt negative imperative (行くな). Yomitan has only the slang んな.
      # Each rule needs the kana a dictionary form ends in, so the attributive な
      # of きれいな is not read as one.
      "imperative negative" => {
        after: "imperative",
        description: "Negative imperative: do not.\nUsage: attach な to the dictionary form (終止形) of verbs.",
        rules: [ [ "るな", "る", [], %w[v] ] ] + %w[う く ぐ す つ ぬ ぶ む].map { [ "#{_1}な", _1, [], %w[v5] ] }
      },
      # だろう after a predicate or a nominal, and でしょう through it. They
      # guess rather than will, so an adjective's かろう moves here from
      # Yomitan's volitional (see WITHDRAWN).
      "presumptive" => {
        after: "volitional",
        description:
          "Presumptive: probably, I suppose.\n" \
          "Usage: attach だろう, or its polite でしょう, to the plain form of a verb or an i-adjective, " \
          "to a noun or a na-adjective, or to a past form. An i-adjective also takes かろう.",
        rules: [
          [ "だろう", "だ", %w[-だろう], %w[copula] ],
          [ "るだろう", "る", %w[-だろう], %w[v] ],
          *%w[う く ぐ す つ ぬ ぶ む].map { [ "#{_1}だろう", _1, %w[-だろう], %w[v5] ] },
          [ "いだろう", "い", %w[-だろう], %w[adj-i] ],
          [ "ただろう", "た", %w[-だろう], %w[-た] ],
          [ "だだろう", "だ", %w[-だろう], %w[-た] ],
          [ "かろう", "い", [], %w[adj-i] ],
          [ "からう", "い", [], %w[adj-i] ]
        ]
      },
      # 愛せば, 発そう, 発しられる: a single-kanji する verb (vs-s) also
      # conjugates as the godan 愛す and the ichidan 愛しる, and those forms
      # reach the する verb through this rewrite. The godan side takes v5s, a
      # bit every godan rule sets but the potential's v5d, so 着せる (its own
      # verb) does not read as the potential of 着する.
      "vs-s variant" => {
        at: :start,
        description: "A vs-s verb conjugated as godan (愛せば, 愛そう) or as ichidan (発しられる).",
        rules: [ [ "す", "する", %w[v5s], %w[vs-s] ], [ "しる", "する", %w[v1], %w[vs-s] ] ]
      },
      # 食べないで (0.2.2): Yomitan has no negative te-form in で. Each verb
      # class's row reaches the verb in one step, as -ず does, so the chain
      # does not also say negative.
      "-ないで" => {
        after: "negative",
        description:
          "Negative te-form: で attached to the plain negative (〜ない) of a verb, for a " \
          "negative request or manner (食べないで, 行かないで). Yomitan has no rule for this; " \
          "daidai adds it.",
        rules: NAI_STEMS.map { |stem, ending, condition| [ "#{stem}ないで", ending, %w[-て], [ condition ] ] } +
               [ [ "ないで", "ある", %w[-て], %w[v5] ] ]
      },
      # Concessive, "even if": the past's た or だ plus って (行ったって,
      # 読んだって), or an i-adjective's く plus たって (高くたって, 行かなくたって).
      # Yomitan has none. A noun's だって is the particle (子供だって), and
      # 高かったって is the past quoted, so neither is read here.
      "-たって" => {
        after: "-たら",
        description:
          "Concessive: even if.\n" \
          "Usage: attach って to the plain past of a verb (行ったって, 読んだって), or たって to " \
          "the く of an i-adjective (高くたって, 行かなくたって).",
        rules: [
          [ "たって", "る", [], %w[v1] ],
          *{ "いた" => %w[く], "いだ" => %w[ぐ], "した" => %w[す], "った" => %w[う つ る], "んだ" => %w[ぬ ぶ む] }
            .flat_map { |past, endings| endings.map { [ "#{past}って", _1, [], %w[v5] ] } },
          [ "じたって", "ずる", [], %w[vz] ], [ "したって", "する", [], %w[vs] ], [ "為たって", "為る", [], %w[vs] ],
          [ "きたって", "くる", [], %w[vk] ], [ "来たって", "来る", [], %w[vk] ], [ "來たって", "來る", [], %w[vk] ],
          *%w[い 行 逝 往].map { [ "#{_1}ったって", "#{_1}く", [], %w[v5] ] },
          *(%w[こう とう 請う 乞う 恋う 問う 訪う 宣う 曰う 揺蕩う] + UTA_VERBS).map { [ "#{_1}たって", _1, [], %w[v5] ] },
          [ "のたもうたって", "のたまう", [], %w[v5] ], [ "たもうたって", "たまう", [], %w[v5] ],
          [ "たゆとうたって", "たゆたう", [], %w[v5] ],
          [ "くたって", "い", [], %w[adj-i] ], [ "なくたって", "ない", [], %w[adj-i -ない] ]
        ]
      },
      # Must, must not, may, need not (0.2.3, 0.2.4). Yomitan reads them as
      # grammar, not inflection. Each strips only its helper and hands the rest
      # to a rule that already exists, so the chain shows the derivation. The
      # helper is gated on adj-i so it may inflect first (ならなかった), and the
      # negated forms land on ない so 〜てはいけない inside 〜なくてはいけない
      # cannot win as prohibition. A helper in ません takes -ません instead, so
      # でした may follow it (なりませんでした).
      "obligation" => {
        at: :end,
        description:
          "Expresses that something must be done.\n" \
          "Usage: a negated verb closed by a negated ならない/いけない/だめ. The double negative " \
          "is the obligation: 行かなければならない = there is no not-going.",
        rules: [
          [ "なければならない", "なければ", %w[adj-i], %w[-ば] ],
          [ "なければなりません", "なければ", %w[-ません], %w[-ば] ],
          [ "なければいけない", "なければ", %w[adj-i], %w[-ば] ],
          [ "なければいけません", "なければ", %w[-ません], %w[-ば] ],
          [ "ねばならない", "ねば", %w[adj-i], %w[-ば] ],
          [ "ねばなりません", "ねば", %w[-ません], %w[-ば] ],
          [ "なくてはならない", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "なくてはいけない", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "なくてはなりません", "ない", %w[-ません], %w[adj-i -ない] ],
          [ "なくてはいけません", "ない", %w[-ません], %w[adj-i -ない] ],
          [ "なくちゃならない", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "なくちゃいけない", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "なくちゃだめ", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "なくちゃ", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "なきゃならない", "なきゃ", %w[adj-i], %w[-ゃ] ],
          [ "なきゃいけない", "なきゃ", %w[adj-i], %w[-ゃ] ],
          [ "なきゃだめ", "なきゃ", %w[adj-i], %w[-ゃ] ],
          [ "ないといけない", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "ないとならない", "ない", %w[adj-i], %w[adj-i -ない] ],
          [ "ないとだめ", "ない", %w[adj-i], %w[adj-i -ない] ]
        ]
      },
      "prohibition" => {
        at: :end,
        description:
          "Expresses that something must not be done.\n" \
          "Usage: the て-form of a verb closed by a negated いけない/ならない/だめ. Unlike " \
          "obligation the verb itself is not negated, which is what makes it the " \
          "opposite.",
        rules: [
          [ "てはいけない", "て", %w[adj-i], %w[-て] ],
          [ "てはならない", "て", %w[adj-i], %w[-て] ],
          [ "てはいけません", "て", %w[-ません], %w[-て] ],
          [ "てはなりません", "て", %w[-ません], %w[-て] ],
          [ "てはだめ", "て", %w[adj-i], %w[-て] ],
          [ "ちゃいけない", "て", %w[adj-i], %w[-て] ],
          [ "ちゃならない", "て", %w[adj-i], %w[-て] ],
          [ "ちゃだめ", "て", %w[adj-i], %w[-て] ],
          [ "ではいけない", "で", %w[adj-i], %w[-て] ],
          [ "ではならない", "で", %w[adj-i], %w[-て] ],
          [ "ではいけません", "で", %w[-ません], %w[-て] ],
          [ "ではなりません", "で", %w[-ません], %w[-て] ],
          [ "ではだめ", "で", %w[adj-i], %w[-て] ],
          [ "じゃいけない", "で", %w[adj-i], %w[-て] ],
          [ "じゃならない", "で", %w[adj-i], %w[-て] ],
          [ "じゃだめ", "で", %w[adj-i], %w[-て] ]
        ]
      },
      "permission" => {
        at: :end,
        description:
          "Expresses that something is allowed.\n" \
          "Usage: the て-form of a verb closed by いい/よい/かまわない. The counterpart of " \
          "prohibition, which closes the same て-form with a negated helper instead.",
        rules: [
          [ "てもいい", "て", %w[adj-i], %w[-て] ],
          [ "でもいい", "で", %w[adj-i], %w[-て] ],
          [ "てもよい", "て", %w[adj-i], %w[-て] ],
          [ "でもよい", "で", %w[adj-i], %w[-て] ],
          [ "てもかまわない", "て", %w[adj-i], %w[-て] ],
          [ "でもかまわない", "で", %w[adj-i], %w[-て] ],
          [ "てもかまいません", "て", %w[-ません], %w[-て] ],
          [ "でもかまいません", "で", %w[-ません], %w[-て] ],
          [ "てもだいじょうぶ", "て", %w[adj-i], %w[-て] ],
          [ "ていい", "て", %w[adj-i], %w[-て] ],
          [ "でいい", "で", %w[adj-i], %w[-て] ],
          [ "てよい", "て", %w[adj-i], %w[-て] ],
          [ "でよい", "で", %w[adj-i], %w[-て] ],
          [ "でもだいじょうぶ", "で", %w[adj-i], %w[-て] ]
        ]
      },
      "exemption" => {
        at: :end,
        description:
          "Expresses that something need not be done.\n" \
          "Usage: a negated verb closed by いい/よい/かまわない. The counterpart of obligation: " \
          "行かなくてもいい = not going is also fine.",
        rules: [
          [ "なくてもいい", "ない", %w[adj-i], %w[adj-i] ],
          [ "なくてもよい", "ない", %w[adj-i], %w[adj-i] ],
          [ "なくてもかまわない", "ない", %w[adj-i], %w[adj-i] ],
          [ "なくてもかまいません", "ない", %w[-ません], %w[adj-i] ],
          [ "なくていい", "ない", %w[adj-i], %w[adj-i] ],
          [ "なくてよい", "ない", %w[adj-i], %w[adj-i] ]
        ]
      },
      # The て-auxiliaries beside Yomitan's -おく and -しまう (0.2.4). The
      # conditions in are the auxiliary's own class, so it may conjugate and the
      # verb is still reached (読んでみた).
      "-てみる" => {
        at: :end,
        description: "Attempt.\nUsage: attach みる to the て-form of a verb.",
        rules: te("みる", %w[v1])
      },
      "-てある" => {
        at: :end,
        description: "Resultant state.\nUsage: attach ある to the て-form of a verb.",
        rules: te("ある", %w[v5])
      },
      # Its spoken く (持ってく, 持ってかない) is never read on the stem き:
      # 行ってきます and 持ってきたい are てくる's.
      "-ていく" => {
        at: :end,
        description: "Progression away.\nUsage: attach いく to the て-form of a verb, or its spoken く (持ってく).",
        rules: te("いく", %w[v5]) + te("く", %w[v5]).map { [ *_1, { not_after: KI_STEM + I_STEM } ] }
      },
      **TEKU.to_h do |id, conditions_in|
        ending = id.delete_prefix("-").sub(/\A[たちて]/) { "っ#{_1}" }
        # An anchor names an upstream transform; -たって is daidai's, after -たら.
        rules = %w[て で].map { [ "#{_1}#{ending}", "#{_1}く", conditions_in, %w[v5] ] }
        [ "#{id} (てく)", { after: id == "-たって" ? "-たら" : id, name: id, rules: rules } ]
      end,
      # Never after a bare continuative: through くる's き it read every kana
      # word in てき as a verb's て-form (こうてき as こう, かいてき as かく),
      # and 〜てき is not looked up alone.
      "-てくる" => {
        at: :end,
        description: "Progression toward.\nUsage: attach くる to the て-form of a verb.",
        rules: te("くる", %w[vk]).map { [ *_1, { not_after: %w[continuative] } ] }
      },
      # べき, がち and っぱなし make a nominal, so each takes the copula (読むべきだ,
      # 忘れがちだ), and がち, a na-adjective, takes に too.
      "-べき" => {
        at: :end,
        description:
          "Expresses that something should be done.\n" \
          "Usage: attach べき to the dictionary form (終止形) of verbs. する takes すべき.",
        rules: [ [ "べき", "", %w[n], %w[v1 v5 vk vs vz] ], [ "すべき", "する", %w[n], %w[vs] ] ]
      },
      # 連用形 suffixes and aspectual compounds (0.2.4). -やすい and -にくい are
      # i-adjectives, so 読みやすかった resolves too. 〜だす, 〜なおす, 〜きる
      # and 〜かける are left out: they lexicalise, or strip to a real word
      # (気にかける to 煮る).
      "-ながら" => {
        at: :end,
        description: "Simultaneous action.\nUsage: attach ながら to the continuative form (連用形).",
        rules: continuative("ながら")
      },
      "-つつ" => {
        at: :end,
        description: "Simultaneous action (literary).\nUsage: attach つつ to the continuative form (連用形).",
        rules: continuative("つつ")
      },
      "-やすい" => {
        at: :end,
        description: "Easy to do.\nUsage: attach やすい to the continuative form (連用形). It conjugates as an i-adjective.",
        rules: continuative("やすい", %w[adj-i])
      },
      "-にくい" => {
        at: :end,
        description: "Hard to do.\nUsage: attach にくい to the continuative form (連用形). It conjugates as an i-adjective.",
        rules: continuative("にくい", %w[adj-i])
      },
      "-はじめる" => {
        at: :end,
        description: "Begin doing.\nUsage: attach はじめる to the continuative form (連用形).",
        rules: continuative("はじめる", %w[v1])
      },
      "-始める" => {
        at: :end,
        description: "Begin doing.\nUsage: attach 始める to the continuative form (連用形).",
        rules: continuative("始める", %w[v1])
      },
      "-つづける" => {
        at: :end,
        description: "Continue doing.\nUsage: attach つづける to the continuative form (連用形).",
        rules: continuative("つづける", %w[v1])
      },
      "-続ける" => {
        at: :end,
        description: "Continue doing.\nUsage: attach 続ける to the continuative form (連用形).",
        rules: continuative("続ける", %w[v1])
      },
      "-おわる" => {
        at: :end,
        description: "Finish doing.\nUsage: attach おわる to the continuative form (連用形).",
        rules: continuative("おわる", %w[v5])
      },
      "-終わる" => {
        at: :end,
        description: "Finish doing.\nUsage: attach 終わる to the continuative form (連用形).",
        rules: continuative("終わる", %w[v5])
      },
      # The benefactives (0.2.4), and ください, くださる's imperative, which does
      # not conjugate further, so -てくださる never reached a polite request.
      "-てあげる" => {
        at: :end,
        description: "Doing for someone.\nUsage: attach あげる to the て-form of a verb.",
        rules: te("あげる", %w[v1])
      },
      "-てやる" => {
        at: :end,
        description: "Doing for someone, plain.\nUsage: attach やる to the て-form of a verb.",
        rules: te("やる", %w[v5])
      },
      "-てさしあげる" => {
        at: :end,
        description: "Doing for someone, humble.\nUsage: attach さしあげる to the て-form of a verb.",
        rules: te("さしあげる", %w[v1]) + te("差し上げる", %w[v1])
      },
      "-てくれる" => {
        at: :end,
        description: "Done for me.\nUsage: attach くれる to the て-form of a verb.",
        rules: te("くれる", %w[v1])
      },
      "-てくださる" => {
        at: :end,
        description: "Done for me, honorific.\nUsage: attach くださる to the て-form of a verb.",
        rules: te("くださる", %w[v5])
      },
      # The honorific ている, also of ていく and てくる (待っていらっしゃる),
      # and its spoken てらっしゃる.
      "-ていらっしゃる" => {
        at: :end,
        description: "Honorific state or motion.\nUsage: attach いらっしゃる to the て-form of a verb.",
        rules: te("いらっしゃる", %w[v5]) + te("らっしゃる", %w[v5])
      },
      # いらっしゃって and いらっしゃった shorten to いらして and いらした
      # (Wikipedia, Japanese irregular verbs). The rule restores the long form,
      # which the conjugation table has, so -て and -た check it as usual.
      "contracted いらっしゃる" => {
        at: :end,
        description: "Spoken contraction of いらっしゃって and いらっしゃった to いらして and いらした.",
        rules: [ [ "いらして", "いらっしゃって", %w[-て], %w[-て] ], [ "いらした", "いらっしゃった", %w[-た], %w[-た] ] ]
      },
      # なさる after a verb's continuative or a suru noun, the honorific of
      # する (帰りなさる, 仕事なさる). -なさい is its imperative alone.
      "-なさる" => {
        at: :end,
        description:
          "Honorific.\nUsage: attach なさる to the continuative form (連用形) of a verb, or to a noun that takes する.",
        rules: continuative("なさる", %w[v5]) + [ [ "なさる", "", %w[v5], %w[vs-noun] ] ]
      },
      "-てもらう" => {
        at: :end,
        description: "Having someone do.\nUsage: attach もらう to the て-form of a verb.",
        rules: te("もらう", %w[v5])
      },
      "-ていただく" => {
        at: :end,
        description: "Having someone do, humble.\nUsage: attach いただく to the て-form of a verb.",
        rules: te("いただく", %w[v5])
      },
      "-てほしい" => {
        at: :end,
        description: "Wanting someone else to do something.\nUsage: attach ほしい to the て-form of a verb.",
        rules: te("ほしい", %w[adj-i]) + te("欲しい", %w[adj-i])
      },
      "-てください" => {
        at: :end,
        description: "Polite request.\nUsage: attach ください (the irregular imperative of くださる) to the て-form.",
        rules: te("ください", []) + te("ちょうだい", [])
      },
      "-がち" => {
        at: :end,
        description: "Tends to.\nUsage: attach がち to the continuative form (連用形).",
        rules: continuative("がち", %w[adj-na])
      },
      "-っぱなし" => {
        at: :end,
        description: "Left as it is.\nUsage: attach っぱなし to the continuative form (連用形).",
        rules: continuative("っぱなし", %w[n])
      },
      # 起こりうる, 考え得る. The kana える is left out: after the continuative
      # it read 見える as 見る, 教える as 押す and 消える as 来る.
      "-得る" => {
        at: :end,
        description: "Can, be possible to.\nUsage: attach うる or える (得る) to the continuative form (連用形).",
        rules: continuative("うる") + continuative("得る", %w[v1])
      },
      "-かねる" => {
        at: :end,
        description: "Cannot bring oneself to.\nUsage: attach かねる to the continuative form (連用形).",
        rules: continuative("かねる", %w[v1])
      },
      # お読みになる, お待ちする, お待ちください and their ご forms (ご説明に
      # なる). Each suffix leaves a stem awaiting its prefix, and the prefix
      # transform below takes the お or ご off; neither half reads alone.
      "お〜になる" => {
        at: :end,
        description: "Honorific: お (or ご before a suru noun) and the continuative (連用形) with になる.",
        rules: awaiting_prefix("になる", %w[v5])
      },
      "お〜する" => {
        at: :end,
        description: "Humble: お (or ご before a suru noun) and the continuative (連用形) with する or いたす.",
        rules: awaiting_prefix("する", %w[vs]) + awaiting_prefix("いたす", %w[v5]) + awaiting_prefix("致す", %w[v5])
      },
      "お〜ください" => {
        at: :end,
        description: "Honorific request: お (or ご before a suru noun) and the continuative (連用形) with ください.",
        rules: awaiting_prefix("ください", []) + awaiting_prefix("下さい", [])
      },
      # The prefix of the three above. A prefix rule fires only on the
      # condition its suffix left, never on the surface, and its step adds no
      # name to the chain: お読みになる reads as [お〜になる].
      "お〜" => {
        at: :end,
        description: "The お or ご of an honorific or humble form, taken off once its suffix has gone.",
        rules: [ [ "お", "", %w[o-v1], %w[v1], "prefix" ], [ "お", "", %w[o-v5], %w[v5], "prefix" ],
                 [ "お", "", %w[o-vs], %w[vs-noun], "prefix" ], [ "御", "", %w[o-v1], %w[v1], "prefix" ],
                 [ "御", "", %w[o-v5], %w[v5], "prefix" ], [ "御", "", %w[o-vs], %w[vs-noun], "prefix" ],
                 [ "ご", "", %w[o-vs], %w[vs-noun], "prefix" ] ]
      },
      # 行かざるを得ない and its spellings, with or without を, in ない or ぬ,
      # reach the verb in one step, so the chain does not read as two
      # negatives.
      "-ざるを得ない" => {
        at: :end,
        description: "Cannot help but: ざる, the classical negative, with を得ない (得ぬ), \"cannot get\".",
        rules: ZARU_STEMS.product(%w[を得 をえ 得 え]).flat_map do |(stem, ending, condition), get|
          [ [ "#{stem}ざる#{get}ない", ending, %w[adj-i], [ condition ] ],
            [ "#{stem}ざる#{get}ぬ", ending, [], [ condition ] ] ]
        end
      },
      # 待ちいたします, お願いいたします. A bare stem before になる is left out:
      # over JMdict's writings it read 頼りになる as 頼る and 代わりになる as
      # 代わる, 78 such readings, nearly all wrong, so になる takes its stem
      # only with the お or ご in front (お〜になる).
      "-いたす" => {
        at: :end,
        description: "Humble: the continuative (連用形) or a suru noun with いたす (致す) for する.",
        rules: continuative("いたす", %w[v5]) + continuative("致す", %w[v5]) +
               [ [ "いたす", "", %w[v5], %w[vs-noun] ], [ "致す", "", %w[v5], %w[vs-noun] ] ]
      },
      # Not the negative of -かねる, which would read "cannot not". Its own
      # rule is one step, so it outranks [negative, -かねる] on chain length.
      "-かねない" => {
        at: :end,
        description:
          "Might well: something unwelcome could happen.\n" \
          "Usage: attach かねない to the continuative form (連用形). It conjugates as an i-adjective; " \
          "its polite form is かねません.",
        rules: continuative("かねない", %w[adj-i]) + continuative("かねません", %w[-ません])
      }
    }.freeze

    # Rules added inside upstream transforms, keyed by the transform. An
    # `after:` anchor is an upstream rule's [inflected, deinflected].
    RULES = {
      # The copula's past, conditional, te-form and negatives (0.3.0, 0.4.0).
      # ません takes the copula's endings too (行きませんでしたら).
      "-たら" => [ { at: :start, rules: [ [ "だったら", "だ", [], %w[copula] ], [ "でしたら", "です", [], %w[copula] ],
                                          [ "ませんでしたら", "ません", [], %w[-ません] ],
                                          [ "なかったら", "ない", [], %w[adj-i -ない] ] ] },
                   uta("たら", [], %w[訪うたら 訪う]) ],
      "-た" => [ { at: :start, rules: [ [ "だった", "だ", %w[-た], %w[copula] ], [ "でした", "です", %w[-た], %w[copula] ],
                                        [ "なかった", "ない", %w[-た], %w[adj-i -ない] ] ] },
                 uta("た", %w[-た], %w[訪うた 訪う]) ],
      # です after an i-adjective (高いです), so also after ない and たい, and
      # after its past (高かったです). Yomitan's です is the copula's alone.
      "-ます" => [
        { at: :start, rules: [
          [ "です", "だ", %w[copula], %w[copula] ],
          [ "いです", "い", [], %w[adj-i] ],
          [ "ないです", "ない", [], %w[adj-i -ない] ],
          [ "かったです", "かった", [], %w[-た] ],
          # でしょう is だろう made polite.
          [ "でしょう", "だろう", [], %w[-だろう] ],
          # 行かざるを得ません: ざるを得ない made polite.
          *%w[を得 をえ 得 え].map { [ "ざる#{_1}ません", "ざる#{_1}ない", %w[-ません], %w[adj-i] ] }
        ] },
        # The honorific verbs' ます forms as suffixes, so they also follow a
        # word (読んでくださいます, でございます). Upstream's match the bare verb
        # only (WITHDRAWN).
        { after: %w[ます る], rules: HONORIFIC_STEMS.map { |stem, verb| [ "#{stem}ます", verb, %w[-ます], %w[v5d] ] } }
      ],
      "-て" => [ { at: :start, rules: [ [ "で", "だ", %w[-て], %w[copula] ], [ "ませんで", "ません", [], %w[-ません] ],
                                        [ "なくて", "ない", %w[-て], %w[adj-i -ない] ] ] },
                 uta("て", %w[-て], %w[訪うて 訪う]) ],
      "-ば" => [ { at: :start, rules: [ [ "なければ", "ない", %w[-ば], %w[adj-i -ない] ] ] } ],
      # なく, ない's continuative, is ある's too (金がなく, 学生でなく), but not
      # as kansai のう.
      "-く" => [ { at: :start, rules: [ [ "なく", "ない", %w[-く], %w[adj-i -ない], { not_after: [ "kansai-ben -く" ] } ] ] } ],
      # しましたり (0.3.0).
      "-たり" => [ { at: :start, rules: [ [ "ましたり", "ます", [], %w[-ます] ], [ "だったり", "だ", [], %w[copula] ],
                                          [ "ませんでしたり", "ません", [], %w[-ません] ],
                                          [ "なかったり", "ない", [], %w[adj-i -ない] ] ] },
                   uta("たり", [], %w[訪うたり 訪う]) ],
      # どる for でいる (読んどる), the voiced twin of upstream's とる, as -おく
      # has どく beside とく. Only after the ん and い of a voiced て-form: a
      # bare どる → で fed the copula's で, so もどる read as も.
      "-いる" => [ { after: %w[とる て], rules: [ [ "んどる", "んで", %w[v5], %w[-て] ], [ "いどる", "いで", %w[v5], %w[-て] ] ] } ],
      # The godan negatives of the vs-s verbs (0.4.1), beside the godan さ row.
      "-ず" => [
        { after: %w[さず す], rules: [ [ "さず", "する", [], %w[vs-s] ] ] },
        # 食べずに, "without eating": upstream's ず ends the word.
        { at: :end, rules: [
          [ "ずに", "る", [], %w[v1] ],
          *{ "か" => "く", "が" => "ぐ", "さ" => "す", "た" => "つ", "な" => "ぬ", "ば" => "ぶ", "ま" => "む",
             "ら" => "る", "わ" => "う" }.map { |stem, ending| [ "#{stem}ずに", ending, [], %w[v5] ] },
          [ "さずに", "する", [], %w[vs-s] ], [ "ぜずに", "ずる", [], %w[vz] ], [ "せずに", "する", [], %w[vs] ],
          [ "為ずに", "為る", [], %w[vs] ], [ "こずに", "くる", [], %w[vk] ], [ "来ずに", "来る", [], %w[vk] ],
          [ "來ずに", "來る", [], %w[vk] ]
        ] }
      ],
      "-ぬ" => [ { after: %w[さぬ す], rules: [ [ "さぬ", "する", [], %w[vs-s] ] ] } ],
      "negative" => [
        { at: :start, rules: [
          [ "ではない", "だ", %w[adj-i copula], %w[copula] ],
          [ "じゃない", "だ", %w[adj-i copula], %w[copula] ],
          # Without it でない read as the negative of でる, the spoken でいる.
          [ "でない", "だ", %w[adj-i copula], %w[copula] ],
          [ "ではありません", "です", %w[copula -ません], %w[copula] ],
          [ "じゃありません", "です", %w[copula -ません], %w[copula] ],
          # 死になさるな (0.3.0).
          [ "なさるな", "なさい", [], %w[-なさい] ],
          # ある's negative is ない, which is also an adjective, so ことがない
          # reaches ことがある. Only ない itself and the forms that leave -ない
          # reach ある; the rest of ない's adjective forms stop at ない.
          [ "ない", "ある", %w[-ない], %w[v5] ]
        ] },
        { after: %w[さない す], rules: [ [ "さない", "する", %w[adj-i], %w[vs-s] ] ] }
      ],
      # ない and よい keep a さ before そう and すぎる (なさそう, よさすぎる), so
      # upstream's そう → い read なさそう as なさい and offered なす. A
      # na-adjective takes すぎる and そう on its bare stem (静かすぎる, 元気そう);
      # upstream's rules take i-adjectives and verbs only. Its そう needs a
      # stem of two characters or more with a kanji: on a bare kana stem every
      # common word ending in そう read as one (かんそう as かん). Its さ is left
      # out for the same reason (けさ as け); a prefix match reaches 便利.
      "-そう" => [ { at: :start, rules: %w[な 無 よ 良].map { [ "#{_1}さそう", "#{_1}い", [], %w[adj-i] ] } },
                   { at: :end, rules: [ [ "そう", "", [], %w[adj-na], { stem: "kanji" } ] ] } ],
      "-すぎる" => [ { at: :start, rules: %w[な 無 よ 良].map { [ "#{_1}さすぎる", "#{_1}い", %w[v1], %w[adj-i] ] } },
                     { at: :end, rules: [ [ "すぎる", "", %w[v1], %w[adj-na] ] ] } ],
      "-過ぎる" => [ { at: :start, rules: %w[な 無 よ 良].map { [ "#{_1}さ過ぎる", "#{_1}い", %w[v1], %w[adj-i] ] } },
                     { at: :end, rules: [ [ "過ぎる", "", %w[v1], %w[adj-na] ] ] } ],
      # The honorific verbs' irregular imperatives (0.4.0): ください, not くだされ.
      # The ませ imperative of their ます forms (いらっしゃいませ), which only
      # the honorific verbs take, so it needs their い stem.
      "imperative" => [ { at: :start, rules: [
        *HONORIFIC_STEMS.map { |stem, verb| [ stem, verb, [], %w[v5] ] },
        [ "いませ", "います", [], %w[-ます] ],
        # くれ, not くれろ: the bare verb and the auxiliary only, as a suffix
        # くれ would make an imperative of かくれ and おくれ too.
        [ "くれ", "くれる", [], %w[v1], "wholeWord" ], [ "呉れ", "呉れる", [], %w[v1], "wholeWord" ],
        [ "てくれ", "てくれる", [], %w[v1] ], [ "でくれ", "でくれる", [], %w[v1] ]
      ] } ]
    }.freeze

    # Upstream rules daidai does not apply, keyed by the transform, each an
    # upstream rule's [inflected, deinflected].
    WITHDRAWN = {
      # Historical kana volitionals (Yomitan #2474), 書かう for 書こう. Their
      # surface is the modern dictionary form of every godan-u verb whose stem
      # ends in that kana, so もらう read as the volitional of 盛る, しまう of
      # しむ, つかう of 突く and 向かう of 向く: 19 of JMdict's 20,000 commonest
      # words gained a wrong reading their own classes accept. Modern text
      # never spells the volitional so.
      "volitional" => [ %w[かう く], %w[がう ぐ], %w[さう す], %w[たう つ], %w[なう ぬ], %w[ばう ぶ], %w[まう む], %w[らう る],
                        # 高かろう guesses; an adjective has no will. They move to
                        # daidai's presumptive.
                        %w[かろう い], %w[からう い] ],
      # Replaced by suffix rules in RULES, so the honorific verbs' ます forms
      # also follow a word.
      "-ます" => HONORIFIC_STEMS.except("らっしゃい", "為さい", "御座い", "ご座い").map { |stem, verb| [ "#{stem}ます", verb ] }
    }.freeze

    # Conditions daidai lets feed every rule of an upstream transform, keyed by
    # the transform, added to each rule's conditions in.
    CONDITIONS_IN = {
      # A そう form is a na-adjective (おいしそうな), so it also takes the
      # copula and に (おいしそうです, おいしそうに). Upstream's rules end the word.
      "-そう" => %w[adj-na]
    }.freeze

    class << self
      # Yomitan's conditions and transforms with daidai's merged in, in
      # Yomitan's JSON shape: { "conditions" => …, "transforms" => … }.
      def merge(upstream)
        { "conditions" => merge_conditions(upstream.fetch("conditions")),
          "transforms" => merge_transforms(upstream.fetch("transforms")) }
      end

      private

      def merge_conditions(upstream)
        conditions = upstream.map do |id, condition|
          children = CONDITIONS.select { |_, added| added[:sub_condition_of] == id }
          next [ id, condition ] if children.empty?

          [ id, condition.merge("subConditions" => place(condition.fetch("subConditions"), children.to_a) { _1 }) ]
        end
        added = CONDITIONS.map do |id, condition|
          [ [ id, { "name" => condition[:name], "isDictionaryForm" => condition.fetch(:dictionary_form, true),
                    "subConditions" => nil } ], condition ]
        end
        place(conditions, added, &:first).to_h
      end

      def merge_transforms(upstream)
        transforms = upstream.map do |id, transform|
          added = RULES.fetch(id, []).flat_map { |insertion| rule_hashes(insertion[:rules]).map { [ _1, insertion ] } }
          rules = withdraw(transform.fetch("rules"), WITHDRAWN.fetch(id, []))
          rules = place(rules, added) { _1.values_at("inflected", "deinflected") }
          [ id, transform.merge("rules" => feed(rules, CONDITIONS_IN.fetch(id, []))) ]
        end
        added = TRANSFORMS.map do |id, transform|
          rules = rule_hashes(transform[:rules])
          hash = { "name" => transform.fetch(:name, id), "description" => transform[:description], "rules" => rules }
          [ [ id, hash.compact ], transform ]
        end
        place(transforms, added, &:first).to_h
      end

      def feed(rules, conditions)
        rules.map { _1.merge("conditionsIn" => _1["conditionsIn"] | conditions) }
      end

      def withdraw(rules, withdrawn)
        withdrawn.each do |anchor|
          count = rules.count { _1.values_at("inflected", "deinflected") == anchor }
          raise Error, "Deinflection overlay withdraws #{anchor.inspect}, found #{count} times upstream" if count != 1
        end
        rules.reject { withdrawn.include?(_1.values_at("inflected", "deinflected")) }
      end

      # A row is [inflected, deinflected, conditions in, conditions out], then
      # optionally a type ("wholeWord") and options ({ stem: "kanji" }).
      def rule_hashes(rows)
        rows.map do |inflected, deinflected, conditions_in, conditions_out, *rest|
          options = rest.last.is_a?(Hash) ? rest.pop : {}
          { "type" => rest.first || "suffix", "conditionsIn" => conditions_in, "conditionsOut" => conditions_out,
            "inflected" => inflected, "deinflected" => deinflected, "stem" => options[:stem],
            "notAfter" => options[:not_after] }.compact
        end
      end

      # `list` with each addition ([entry, where]) put where it says: at the
      # start or end, or after the one entry whose anchor (the block's answer
      # for it) is `where[:after]`. Additions to one place keep their order.
      def place(list, additions)
        start, finish = %i[start end].map { |at| additions.filter_map { |entry, where| entry if where[:at] == at } }
        after = additions.select { |_, where| where[:after] }.group_by { |_, where| where[:after] }
        after.each_key do |anchor|
          count = list.count { yield(_1) == anchor }
          raise Error, "Deinflection overlay anchor #{anchor.inspect} matches #{count} upstream entries" if count != 1
        end
        start + list.flat_map { |entry| [ entry, *after.fetch(yield(entry), []).map(&:first) ] } + finish
      end
    end

    RULE_SET = Ractor.make_shareable(merge(JSON.parse(File.read(FILE))))
  end
end
