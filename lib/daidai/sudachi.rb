# frozen_string_literal: true

module Daidai
  # Resolves a word to what Daidai.conjugate needs (its dictionary form, JMdict
  # part of speech and reading) with a Sudachi tokenizer you supply, so even an
  # inflected word conjugates without naming its part of speech:
  #
  #   tokenizer = Kabosu::Dictionary.new(system_dict: Kabosu::Dictionary.path).tokenizer(mode: :c)
  #   sudachi = Daidai::Sudachi.new(tokenizer)
  #   sudachi.resolve("食べている")    #=> #<data word="食べる", pos="v1", reading="たべる">
  #   sudachi.conjugate("行った")      #=> the paradigm of 行く (v5k-s)
  #
  # Daidai does not depend on kabosu. The tokenizer is anything whose #tokenize
  # returns morphemes answering surface, part_of_speech, dictionary_form and
  # dictionary_form_morpheme, as kabosu 0.7's do. A Sudachi holds nothing but
  # the tokenizer, so build one beside the tokenizer and share both.
  class Sudachi
    # A word's dictionary form, its JMdict part of speech, and the hiragana
    # reading of the dictionary form.
    Resolution = Data.define(:word, :pos, :reading)

    # Sudachi 活用型 (conjugation type) => JMdict POS code. Sudachi names the verb
    # row but not the JMdict subclass for a handful of irregulars, so
    # jmdict_pos checks their dictionary forms too.
    CONJUGATION_TYPE = {
      "五段-カ行" => "v5k", "五段-ガ行" => "v5g", "五段-サ行" => "v5s",
      "五段-タ行" => "v5t", "五段-ナ行" => "v5n", "五段-バ行" => "v5b",
      "五段-マ行" => "v5m", "五段-ラ行" => "v5r", "五段-ワア行" => "v5u",
      "カ行変格" => "vk", "サ行変格" => "vs-i"
    }.freeze

    # The honorific v5aru verbs by spelling, with the reading of each.
    HONORIFIC_READINGS = {
      "くださる" => "くださる", "下さる" => "くださる",
      "なさる" => "なさる", "為さる" => "なさる",
      "いらっしゃる" => "いらっしゃる",
      "おっしゃる" => "おっしゃる", "仰る" => "おっしゃる", "仰有る" => "おっしゃる",
      "ござる" => "ござる", "御座る" => "ござる"
    }.freeze

    # Dictionary-form overrides for verbs whose JMdict subclass Sudachi's 活用型
    # can't distinguish (irregular okurigana inside an otherwise-regular row).
    LEMMA_POS = {
      "有る" => "v5r-i", "在る" => "v5r-i", "ある" => "v5r-i",
      "いい" => "adj-ix"
    }.merge(HONORIFIC_READINGS.transform_values { "v5aru" }).freeze

    # A Sudachi part of speech (the six-level array) and dictionary form =>
    # JMdict POS code, or nil when the word does not conjugate.
    def self.jmdict_pos(pos, lemma)
      code = from_conjugation_type(pos)
      # The same endings occur outside these classes (引きずる is godan).
      # Check the whole ending so compounds such as 立ち行く use 行く's rows.
      return "vz" if code == "vs-i" && lemma.match?(/[ずズ][るル]\z/)
      return "v5k-s" if code == "v5k" && lemma.match?(/[行往逝いイゆユ][くク]\z/)
      return "v5u-s" if code == "v5u" && lemma.end_with?("問う", "請う", "乞う", "恋う")

      LEMMA_POS[lemma] || code
    end

    # Whether a morpheme with this Sudachi part of speech conjugates.
    def self.conjugates?(pos) = !from_conjugation_type(pos).nil?

    def self.from_conjugation_type(pos)
      case pos[0]
      when "動詞"
        CONJUGATION_TYPE[pos[4]] || (pos[4].to_s.start_with?("上一段", "下一段") ? "v1" : nil)
      when "形容詞" then "adj-i"
      when "形状詞" then "adj-na"
      when "助動詞" then "cop" if %w[助動詞-ダ 助動詞-デス].include?(pos[4])
      end
    end
    private_class_method :from_conjugation_type

    def initialize(tokenizer)
      @tokenizer = tokenizer
      freeze
    end

    # The Resolution for the first conjugating word of `text`, or nil when
    # nothing in it conjugates. A noun before する is the word (勉強した is 勉強,
    # vs).
    def resolve(text)
      honorific(text) || begin
        morphemes = @tokenizer.tokenize(text).to_a
        index = morphemes.index { |morpheme| self.class.conjugates?(morpheme.part_of_speech) }
        index && resolution(morphemes[index], index.positive? ? morphemes[index - 1] : nil)
      end
    end

    # The paradigm of the word `text` resolves to (a Daidai::Word), or nil.
    def conjugate(text)
      resolved = resolve(text) or return nil
      Daidai.conjugate(resolved.word, resolved.pos, reading: resolved.reading)
    end

    private

    def resolution(morpheme, preceding)
      lemma = morpheme.dictionary_form
      code = self.class.jmdict_pos(morpheme.part_of_speech, lemma)
      if code == "vs-i" && %w[する 為る].include?(lemma) && preceding&.part_of_speech&.values_at(0, 2) == %w[名詞 サ変可能]
        return entry(preceding, "vs")
      end

      code && entry(morpheme, code)
    end

    def entry(morpheme, pos)
      reading = morpheme.dictionary_form_morpheme.reading_form.tr("ァ-ヴ", "ぁ-ゔ")
      Resolution.new(word: morpheme.dictionary_form, pos:, reading:)
    end

    # Sudachi files the honorific v5aru verbs (くださる, おっしゃる) as plain
    # godan-ra, so they resolve from their own spellings first.
    def honorific(text)
      lemma = text if HONORIFIC_READINGS.key?(text)
      if !lemma && HONORIFIC_READINGS.keys.any? { |word| text.start_with?(word.delete_suffix("る")) }
        lemma = Daidai.deinflect(text).find do |candidate|
          HONORIFIC_READINGS.key?(candidate.term) && candidate.matches_pos?([ "v5aru" ])
        end&.term
      end
      Resolution.new(word: lemma, pos: "v5aru", reading: HONORIFIC_READINGS.fetch(lemma)) if lemma
    end
  end
end
