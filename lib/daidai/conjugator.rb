# frozen_string_literal: true

require_relative "tables"
require_relative "word"

module Daidai
  # Turns a dictionary-form word + its JMdict part-of-speech into the full
  # conjugation paradigm. This is a Ruby port of jconj's table-driven algorithm
  # (Stuart McGraw / EDRDG; GPL): the vendored tables, with Tables' errata,
  # hold the grammar, and SAHEN_STEM orders a vs-s verb's サ変 and godan forms.
  module Conjugator
    # The four (negative?, polite?) quadrants every conjugation is generated in.
    QUADRANTS = [ [ false, false ], [ false, true ], [ true, false ], [ true, true ] ].freeze

    # JMdict codes whose full paradigm lives directly in conjo.csv, mapped to a
    # coarse kind for grouping. Archaic classes (v2*, v4*) and bare nouns are
    # deliberately absent — they simply aren't offered for conjugation.
    DIRECT = {
      "adj-i" => :i_adjective, "adj-ix" => :i_adjective,
      "v1" => :ichidan, "v1-s" => :ichidan,
      "v5aru" => :godan, "v5b" => :godan, "v5g" => :godan, "v5k" => :godan,
      "v5k-s" => :godan, "v5m" => :godan, "v5n" => :godan, "v5r" => :godan,
      "v5r-i" => :godan, "v5s" => :godan, "v5t" => :godan, "v5u" => :godan,
      "v5u-s" => :godan,
      "vk" => :kuru, "vs-i" => :suru, "vs-s" => :suru
    }.freeze

    COPULA_POS = 15  # the copula だ — na-adjectives conjugate through it
    COPULA_END = /(?:だ|です|じゃ|や)\z/
    SURU_POS   = 48  # vs-i (する) — `vs` nouns conjugate by appending する

    # A vs-s stem whose reading has a 促音, 撥音 or long vowel keeps the サ変
    # negative (察しない, 反しない, 有しない); any other takes the godan one
    # (愛さない, 略さない, 課さない), and its potential, passive and causative
    # follow it (察せられる and 察しさせる, 愛せる and 愛させる); its volitional,
    # provisional and imperative lead with サ変 either way (愛しよう before 愛そう).
    # 田野村忠温 measured the negatives in newspaper and web corpora (NINJAL
    # 国立国語研究所論集, 2001 and 2009). 対する breaks it: たい has none of the
    # three, yet nine in ten of its negatives are 対しない.
    SAHEN_STEM = /[っんー]|[うくすつぬふむゆるぐずづぶぷゅおこそとのほもよろごぞどぼぽょ]う|[えけせてねへめれげぜでべぺ]い/

    # JMdict code => how it conjugates: its conjo pos id and kind, and whether
    # its forms are whole suffixes on the citation form (adj-na), the copula's
    # own words (cop), or a vs noun with する appended.
    STRATEGIES = DIRECT.to_h { |code, kind| [ code, { pos_id: Tables.pos_ids.fetch(code), kind: kind }.freeze ] }.merge(
      "adj-na" => { pos_id: COPULA_POS, kind: :na_adjective, suffix: true }.freeze,
      "cop" => { pos_id: COPULA_POS, kind: :copula, copula: true }.freeze,
      "vs" => { pos_id: SURU_POS, kind: :suru, append: "する" }.freeze
    ).freeze

    # conjo pos id => its rows in paradigm order: each conjugation, then each
    # (negative?, polite?) quadrant, with the variants of that cell by onum.
    PARADIGMS = STRATEGIES.values.map { |strategy| strategy[:pos_id] }.uniq.to_h do |pos_id|
      cells = Tables.conj.keys.sort.flat_map do |conj_id|
        QUADRANTS.filter_map do |negative, polite|
          rows = (1..9).filter_map { |onum| Tables.conjo[[ pos_id, conj_id, negative, polite, onum ]] }
          [ FORM_BY_ID.fetch(conj_id), negative, polite, rows.freeze ].freeze if rows.any?
        end
      end
      [ pos_id, cells.freeze ]
    end.freeze
    private_constant :PARADIGMS

    class << self
      # True if any of `pos` (a JMdict code or array of codes) can be conjugated.
      def conjugatable?(pos)
        Array(pos).any? { |code| STRATEGIES.key?(code.to_s) }
      end

      # Conjugate `kanji`/`reading` (dictionary forms) according to `pos`. When
      # `pos` is an array the first conjugatable code wins. Returns a Word, or
      # nil when nothing is conjugatable.
      def conjugate(kanji:, reading:, pos:)
        code = Array(pos).map(&:to_s).find { |c| STRATEGIES.key?(c) }
        return nil unless code

        strat   = STRATEGIES.fetch(code)
        kanji   = nil if kanji.to_s.empty?
        reading = reading.to_s
        return nil if kanji.nil? && reading.empty?

        # である is で + ある, and conjugates as ある: であった, でない, であります.
        strat = STRATEGIES.fetch("v5r-i").merge(kind: :copula) if code == "cop" && (kanji || reading).end_with?("である")

        sahen_first = code == "vs-s" && reading.tr("ァ-ヴ", "ぁ-ゔ").delete_suffix("する").match?(SAHEN_STEM)
        forms = build(strat, kanji, reading, sahen_first: sahen_first)
        if strat[:kind] == :na_adjective
          forms << Form.new(name: :adverbial, negative: false, polite: false, onum: 1,
                            kanji: kanji && "#{kanji}に", reading: reading.empty? ? nil : "#{reading}に")
        end
        forms.empty? ? nil : Word.new(word: kanji || reading, pos: code, kind: strat[:kind], forms: forms)
      end

      private

      # Construct the inflected kanji + reading of every row defined for this
      # pos. `sahen_first` puts a vs-s verb's サ変 forms, on し or on せ before
      # られる or させる (察しない, 察せられる, 察せさせる), ahead of its godan
      # ones (察さない, 察せる, 察させる).
      def build(strat, kanji, reading, sahen_first: false)
        if strat[:append]
          kanji += strat[:append] if kanji
          reading += strat[:append] unless reading.empty?
        end

        PARADIGMS.fetch(strat[:pos_id]).flat_map do |name, negative, polite, rows|
          rows = rows.partition { |row| sahen?(row) }.sum([]) if sahen_first
          rows.each.with_index(1).filter_map do |row, onum|
            kf = inflect(strat, kanji, row)
            rf = inflect(strat, reading, row)
            next if kf.nil? && rf.nil?

            Form.new(name:, negative:, polite:, onum:, kanji: kf, reading: rf)
          end
        end
      end

      def sahen?(row)
        row.euphr&.start_with?("し") || row.okuri.start_with?("られ") || (row.euphr == "せ" && row.okuri.start_with?("させ"))
      end

      def inflect(strat, text, row)
        return nil if text.nil? || text.empty?

        if strat[:copula]
          # The rows are だ's own forms, so a copula word keeps what comes
          # before its だ or です (ようだった). じゃ is western Japan's だ and
          # puts itself where だ heads a form (じゃった, じゃろう; Wiktionary's
          # じゃ). や, Kansai's, also stands for the じゃ of じゃない and keeps
          # none of the では or でない forms its table leaves out (やない,
          # やなくて, and no ではない; Wiktionary's や). Any other copula (也) is not conjugated.
          head = text[COPULA_END] or return nil
          text.delete_suffix(head) + case head
                                     when "じゃ" then row.okuri.sub(/\Aだ/, head)
                                     when "や"
                                       return nil if row.okuri.start_with?("では", "でな", "じゃあ")

                                       row.okuri.sub(/\A(?:だ|じゃ(?=な))/, head)
                                     else row.okuri
                                     end
        elsif strat[:suffix]
          # Copula forms are whole suffixes appended to the citation form
          # (静か → 静かだ / 静かではない); no stem stripping or euphony.
          text + row.okuri
        elsif row.okuri.start_with?("っ") && text.match?(/[ゆユ][くク]\z/)
          # Only 行く's rows end in っ after く. Read ゆく it has no 促音便: its
          # past and te-form are いった and いって (デジタル大辞泉「行く」).
          nil
        else
          construct(text, row.stem, row.okuri, row.euphr, row.euphk)
        end
      end

      # Port of jconj `construct()`: drop `stem` trailing characters (plus one
      # more when a euphonic change applies to this script), then append the
      # euphonic stem char and the okurigana. Whether `text` is treated as kana
      # (euphr) or kanji (euphk) is decided by its next-to-last character, the
      # one that actually inflects. Katakana counts as kana, so カッコイイ takes
      # いい's よ (カッコよかった). The endings are hiragana, as a katakana word
      # is usually inflected (スゴかった), except where they repeat the word's
      # own ending: スゴイ stays スゴイ, and its polite form is スゴイです.
      def construct(text, stem, okuri, euphr, euphk)
        return nil if text.length < 2

        inflecting = text[-2]
        kana = (inflecting > "あ" && inflecting <= "ん") || (inflecting > "ア" && inflecting <= "ン")
        euph = kana ? euphr : euphk
        stem += 1 if euph
        cut = text.length - stem
        return nil if cut.negative?

        if euph.nil? && cut < text.length && text[cut].between?("ァ", "ン")
          own = text[cut..].tr("ァ-ン", "ぁ-ん")
          okuri = text[cut..] + okuri.delete_prefix(own) if okuri.start_with?(own)
        end
        text[0, cut] + (euph || "") + okuri
      end
    end
  end
end
