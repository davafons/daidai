# frozen_string_literal: true

module Daidai
  # The JMdictDB conjugation tables vendored under `resources/`, loaded once
  # when daidai is required and frozen. The files are tab-separated and copied
  # verbatim from JMdictDB (Stuart McGraw / EDRDG); see NOTICE. Keep them in
  # sync with upstream via `rake daidai:sync`. conotes.csv comes with them for
  # the drift check, but nothing reads it.
  module Tables
    DIR = File.expand_path("resources", __dir__)

    # One okurigana rule: how to turn a dictionary form into one conjugation.
    Okurigana = Data.define(:stem, :okuri, :euphr, :euphk) do
      def initialize(stem:, okuri:, euphr: nil, euphk: nil) = super
    end

    # The i-row kana each godan class ends its continuative in (書き, 待ち).
    GODAN_I_ROW = { "v5aru" => "い", "v5b" => "び", "v5g" => "ぎ", "v5k" => "き", "v5k-s" => "き", "v5m" => "み",
                    "v5n" => "に", "v5r" => "り", "v5r-i" => "り", "v5s" => "し", "v5t" => "ち", "v5u" => "い",
                    "v5u-s" => "い" }.freeze

    # The じゃ variant of each of the copula's では rows, as [conj_id, polite?,
    # onum] => what follows じゃ.
    COPULA_JA = { [ 1, false, 2 ] => "ない", [ 1, true, 3 ] => "ありません", [ 1, true, 4 ] => "ないです",
                  [ 2, false, 2 ] => "なかった", [ 2, true, 2 ] => "ありませんでした", [ 3, false, 2 ] => "なくて",
                  [ 11, false, 2 ] => "なかったら", [ 11, true, 2 ] => "ありませんでしたら" }.freeze

    # A vs-s verb's forms upstream lacks, as [conj_id, negative?, polite?, onum]
    # => the stem kana and what follows it, built on the ichidan ending of each
    # quadrant: the godan potential, volitional, provisional and imperative
    # (愛せる, 愛そう, 愛せば, 愛せ), the サ変 potential and passive せられる
    # and しられる, and the causatives せさせる and しさせる, in Wikipedia's order.
    SAHEN_ROWS = begin
      rows = { [ false, false ] => "る", [ false, true ] => "ます", [ true, false ] => "ない", [ true, true ] => "ません" }
             .flat_map do |(neg, fml), ending|
               [ [ 5, neg, fml, 1, "せ", ending ], [ 5, neg, fml, 2, "せ", "られ#{ending}" ],
                 [ 5, neg, fml, 3, "しえ", ending ], [ 6, neg, fml, 2, "せ", "られ#{ending}" ],
                 [ 7, neg, fml, 3, "せ", "させ#{ending}" ], [ 7, neg, fml, 4, "し", "させ#{ending}" ],
                 [ 5, neg, fml, 5, "し", "られ#{ending}" ], [ 6, neg, fml, 3, "し", "られ#{ending}" ] ]
             end
      rows += [ [ 5, false, false, 4, "しう", "る" ], [ 9, false, false, 2, "そ", "う" ], [ 4, false, false, 2, "せ", "ば" ],
                [ 10, false, false, 3, "せ", "" ] ]
      rows.to_h do |conj, neg, fml, onum, kana, okuri|
        [ [ "vs-s", conj, neg, fml, onum ], { stem: 1, okuri:, euphr: kana } ]
      end
    end.freeze

    # Corrections for known errors in the upstream JMdictDB tables, applied at
    # load so the vendored CSVs stay byte-identical to upstream (keeping
    # `rake daidai:check_resources` green) while daidai still emits the right
    # form. Keyed by JMdict code + [conj_id, negative?, polite?, onum] so a
    # pos-id renumber upstream can't silently misapply the fix; each value is
    # the whole row as it should read, added when upstream has none, or nil to
    # drop the cell.
    #
    #   • v5u negative conditional (買う → 買わなかったら): upstream conjo.csv stores
    #     "わかったら", dropping the な. Every other class has this cell right
    #     (v5u-s even has わなかったら), so it is a typo. Without it every
    #     godan-u verb's negative ~tara comes out as 買わかったら / 使わかったら / ….
    #   • vs-s negatives: upstream gives only the godan negative (愛さない), which
    #     is wrong for 察する, 達する, 反する and 有する (察しない). The サ変 one
    #     is added beside it, and the te-form pairs なくて with ないで in each.
    #   • v5t polite conditional: "ちまったら" for 待ちましたら, alone among the
    #     godan classes.
    #   • Godan polite negative volitional: "ませんまい" for 書きますまい. まい
    #     comes after ます and is itself the negative, as the v1, vk and する
    #     rows of the same table have it.
    #   • 来る read with the wrong stem kana in seven cells: くなければ for
    #     こなければ, こなさい and こなさるな for きなさい and きなさるな, and
    #     くますなら(ば) and くませんなら(ば) for きますなら(ば), きませんなら(ば).
    #   • The -aru honorifics' continuative: upstream has only い, which they
    #     take before ます and as the imperative. Elsewhere it is the regular
    #     り (おっしゃりたい, なさりながら); Wiktionary lists both.
    #   • The -aru honorifics' polite imperative: upstream builds くださいなさい
    #     and くださいなさるな. 日本国語大辞典「ます」 gives these verbs the
    #     imperative ませ (くださいませ, なさいませ). No source gives a negative
    #     for that cell, so it goes.
    #   • する's second polite provisional: "ますなれば" in the vs-i and vs-s
    #     rows, where every other class has ますならば beside ますなら.
    #   • vs-s forms of the godan す verb: ja.wiktionary 愛する says it also
    #     conjugates as the godan 愛す, and Wikipedia (Japanese conjugation)
    #     gives 愛する aiseru, aiseba, aise. Its potential is せられる for every
    #     vs-s verb (Wikipedia: aise(ra)reru, sasse(ra)reru; ja.wiktionary
    #     察する: 察せられる, also its passive), where upstream has only the
    #     literary しえる and しうる. Wikipedia's table gives every vs-s verb
    #     the passive and potential しられる and the causatives せさせる and
    #     しさせる as well (aishirareru, sasshirareru, tasshirareru;
    #     aisesaseru before aishisaseru, sassesaseru before sasshisaseru). It also gives
    #     the provisional しれば, but only for the verbs that have an ichidan
    #     twin (察しる), which the class cannot tell apart. The サ変 volitional, provisional
    #     and imperative stay first: ja.wiktionary calls the godan conjugation
    #     an also, and Wikipedia lists aisureba before aiseba.
    #     Conjugator::SAHEN_STEM orders the other cells.
    #   • The copula's negatives: upstream has only では (ではない). Speech
    #     contracts it to じゃ (Tae Kim, "Attach じゃない to the noun or
    #     na-adjective"; Wiktionary's だ marks じゃない "colloquial contraction"),
    #     and writing drops the は (Wikipedia, Japanese grammar: 静かで(は)ない),
    #     so each では row gets its じゃ variant and the plain one its でない.
    CONJO_ERRATA = {
      [ "v5u", 11, true, false, 1 ] => { stem: 1, okuri: "わなかったら" },
      [ "vs-s", 1, true, false, 2 ] => { stem: 1, okuri: "ない", euphr: "し" },
      [ "vs-s", 2, true, false, 2 ] => { stem: 1, okuri: "なかった", euphr: "し" },
      [ "vs-s", 3, true, false, 2 ] => { stem: 1, okuri: "ないで", euphr: "さ" },
      [ "vs-s", 3, true, false, 3 ] => { stem: 1, okuri: "なくて", euphr: "し" },
      [ "vs-s", 3, true, false, 4 ] => { stem: 1, okuri: "ないで", euphr: "し" },
      [ "vs-s", 4, true, false, 2 ] => { stem: 1, okuri: "なければ", euphr: "し" },
      [ "vs-s", 11, true, false, 2 ] => { stem: 1, okuri: "なかったら", euphr: "し" },
      [ "vs-s", 12, true, false, 2 ] => { stem: 1, okuri: "なかったり", euphr: "し" },
      [ "v5t", 11, false, true, 1 ] => { stem: 1, okuri: "ちましたら" },
      [ "vk", 4, true, false, 1 ] => { stem: 1, okuri: "なければ", euphr: "こ" },
      [ "vk", 4, false, true, 1 ] => { stem: 1, okuri: "ますなら", euphr: "き" },
      [ "vk", 4, false, true, 2 ] => { stem: 1, okuri: "ますならば", euphr: "き" },
      [ "vk", 4, true, true, 1 ] => { stem: 1, okuri: "ませんなら", euphr: "き" },
      [ "vk", 4, true, true, 2 ] => { stem: 1, okuri: "ませんならば", euphr: "き" },
      [ "vk", 10, false, true, 1 ] => { stem: 1, okuri: "なさい", euphr: "き" },
      [ "vk", 10, true, true, 1 ] => { stem: 1, okuri: "なさるな", euphr: "き" },
      [ "v5aru", 13, false, false, 2 ] => { stem: 1, okuri: "り" },
      [ "v5aru", 10, false, true, 1 ] => { stem: 1, okuri: "いませ" },
      [ "v5aru", 10, true, true, 1 ] => nil,
      [ "vs-i", 4, false, true, 2 ] => { stem: 1, okuri: "ますならば", euphr: "し" },
      [ "vs-s", 4, false, true, 2 ] => { stem: 1, okuri: "ますならば", euphr: "し" },
      [ "cop", 1, true, false, 3 ] => { stem: 0, okuri: "でない" },
      **COPULA_JA.to_h { |(conj, fml, onum), ja| [ [ "cop", conj, true, fml, onum ], { stem: 0, okuri: "じゃ#{ja}" } ] },
      **SAHEN_ROWS,
      **GODAN_I_ROW.to_h { |code, kana| [ [ code, 9, true, true, 1 ], { stem: 1, okuri: "#{kana}ますまい" } ] }
    }.freeze

    # Upstream rows that are no form of the class, as JMdict code + [conj_id,
    # onum], removed in every polarity and formality.
    #
    #   • ある has no potential: 国際交流基金 みんなの教材サイト「可能形」
    #     (BTS00063) lists it among 可能形を持たない動詞, and あれる is 荒れる.
    #     J-UniMorph lists あれる and 有れる as its potential; it keeps a
    #     generated form by its web hits, which 荒れる supplies. Its short
    #     causative あらす is 荒らす, and あらされる is 荒らされる.
    CONJO_REMOVED = [
      [ "v5r-i", 5, 1 ], [ "v5r-i", 7, 2 ], [ "v5r-i", 8, 2 ]
    ].freeze

    class << self
      # conjugation id (Integer) => human name ("Past (~ta)", …)
      def conj = CONJ

      # [pos_id, conj_id, negative?, polite?, onum] => Okurigana
      def conjo = CONJO

      # JMdict POS keyword ("v5k", "adj-i", …) => conjo pos id (Integer)
      def pos_ids = POS_IDS

      private

      # The rows of a vendored table as Hashes keyed by its header. Only the
      # header row and empty cells written as "" use quotes in the files read
      # here, so a cell is the text between tabs and an empty one is nil.
      def read(file)
        header, *rows = File.readlines(File.join(DIR, file), chomp: true)
        keys = header.split("\t")
        rows.map do |line|
          keys.zip(line.split("\t", -1).map { |cell| cell.empty? || cell == '""' ? nil : cell }).to_h
        end
      end

      def load_conjo(pos_ids)
        table = read("conjo.csv").to_h do |r|
          okurigana = Okurigana.new(stem: r["stem"].to_i, okuri: -r["okuri"].to_s,
                                    euphr: r["euphr"]&.-@, euphk: r["euphk"]&.-@)
          [ [ r["pos"].to_i, r["conj"].to_i, r["neg"] == "t", r["fml"] == "t", r["onum"].to_i ].freeze, okurigana ]
        end
        CONJO_ERRATA.each do |(code, conj, neg, fml, onum), row|
          pos_id = pos_ids[code] or next
          key = [ pos_id, conj, neg, fml, onum ].freeze
          row ? table[key] = Okurigana.new(**row) : table.delete(key)
        end
        removed = CONJO_REMOVED.filter_map { |code, conj, onum| [ pos_ids[code], conj, onum ] if pos_ids[code] }
        table.reject { |(pos_id, conj, _neg, _fml, onum), _row| removed.include?([ pos_id, conj, onum ]) }.freeze
      end
    end

    CONJ = read("conj.csv").to_h { |r| [ r["id"].to_i, -r["name"] ] }.freeze
    POS_IDS = read("kwpos.csv").to_h { |r| [ -r["kw"], r["id"].to_i ] }.freeze
    CONJO = load_conjo(POS_IDS)
    private_constant :CONJ, :POS_IDS, :CONJO, :GODAN_I_ROW
  end
end
