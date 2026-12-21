# frozen_string_literal: true

require_relative "test_helper"

# The Sudachi resolver. The 活用型 → JMdict POS mapping and the resolver's
# choices are tested with a stand-in tokenizer; the live path runs against
# kabosu and an installed Sudachi dictionary when there is one.
class SudachiTest < Minitest::Test
  # Ruby tries the rescued classes in order, so a missing kabosu matches
  # LoadError before Kabosu:: is looked up.
  LIVE = begin
    require "kabosu"
    Daidai::Sudachi.new(Kabosu::Dictionary.new(system_dict: Kabosu::Dictionary.path).tokenizer(mode: :c))
  rescue LoadError, Kabosu::Error, Kabosu::DictManager::DictNotFound
    nil
  end

  DICTIONARY_READINGS = { "勉強" => "ベンキョウ", "する" => "スル", "行く" => "イク", "猫" => "ネコ",
                          "コピー" => "コピー", "信ずる" => "シンズル" }.freeze
  Morpheme = Data.define(:surface, :part_of_speech, :dictionary_form, :reading_form) do
    def dictionary_form_morpheme
      with(surface: dictionary_form, reading_form: DICTIONARY_READINGS.fetch(dictionary_form))
    end
  end
  Tokenizer = Data.define(:morphemes) do
    def tokenize(_text) = morphemes
  end

  def map(pos, lemma)
    Daidai::Sudachi.jmdict_pos(pos, lemma)
  end

  def live
    LIVE or skip "kabosu / Sudachi dictionary not available"
  end

  def sudachi(*morphemes) = Daidai::Sudachi.new(Tokenizer.new(morphemes))

  def test_resolves_the_first_conjugating_word_with_its_dictionary_reading
    resolver = sudachi(Morpheme.new("猫", %w[名詞 普通名詞 一般 * * *], "猫", "ネコ"),
                       Morpheme.new("が", %w[助詞 格助詞 * * * *], "が", "ガ"),
                       Morpheme.new("行っ", %w[動詞 非自立可能 * * 五段-カ行 連用形-促音便], "行く", "イッ"),
                       Morpheme.new("た", %w[助動詞 * * * 助動詞-タ 終止形-一般], "た", "タ"))

    assert_equal Daidai::Sudachi::Resolution.new(word: "行く", pos: "v5k-s", reading: "いく"), resolver.resolve("猫が行った")
    assert_equal "行った", resolver.conjugate("猫が行った").past.text
  end

  def test_a_noun_before_suru_is_the_word
    resolver = sudachi(Morpheme.new("勉強", %w[名詞 普通名詞 サ変可能 * * *], "勉強", "ベンキョウ"),
                       Morpheme.new("し", %w[動詞 非自立可能 * * サ行変格 連用形-一般], "する", "シ"),
                       Morpheme.new("た", %w[助動詞 * * * 助動詞-タ 終止形-一般], "た", "タ"))

    assert_equal Daidai::Sudachi::Resolution.new(word: "勉強", pos: "vs", reading: "べんきょう"), resolver.resolve("勉強した")
  end

  def test_katakana_spelling_and_dictionary_pronunciation_stay_distinct
    resolver = sudachi(Morpheme.new("コピー", %w[名詞 普通名詞 サ変可能 * * *], "コピー", "コピー"),
                       Morpheme.new("し", %w[動詞 非自立可能 * * サ行変格 連用形-一般], "する", "シ"))

    assert_equal %w[コピー vs こぴー], resolver.resolve("コピーした").to_h.values
    word = resolver.conjugate("コピーした")
    assert_equal "コピー", word.word
    assert_equal "コピーした", word.past.text
  end

  def test_zuru_is_a_distinct_class_even_after_a_suru_noun
    verb = Morpheme.new("信じ", %w[動詞 一般 * * サ行変格 連用形-一般], "信ずる", "シンジ")
    noun = Morpheme.new("勉強", %w[名詞 普通名詞 サ変可能 * * *], "勉強", "ベンキョウ")

    [ sudachi(verb), sudachi(noun, verb) ].each do |resolver|
      assert_equal %w[信ずる vz しんずる], resolver.resolve("信じた").to_h.values
      assert_nil resolver.conjugate("信じた")
    end
    assert_equal "v5r", map(%w[動詞 一般 * * 五段-ラ行 終止形], "引きずる")
    assert_equal "v5r", map(%w[動詞 一般 * * 五段-ラ行 終止形], "ねじる")
    assert_equal "v1", map(%w[動詞 一般 * * 上一段-ザ行 終止形], "信じる")
    assert_equal "vs-i", map(%w[動詞 一般 * * サ行変格 終止形], "愛する")
  end

  def test_nothing_conjugating_resolves_to_nil
    resolver = sudachi(Morpheme.new("猫", %w[名詞 普通名詞 一般 * * *], "猫", "ネコ"))

    assert_nil resolver.resolve("猫")
    assert_nil resolver.conjugate("猫")
  end

  def test_honorifics_resolve_from_their_spelling_before_tokenizing
    resolver = sudachi

    assert_equal Daidai::Sudachi::Resolution.new(word: "おっしゃる", pos: "v5aru", reading: "おっしゃる"),
                 resolver.resolve("おっしゃった")
  end

  def test_godan_conjugation_types
    assert_equal "v5k", map(%w[動詞 一般 * * 五段-カ行 終止形], "書く")
    assert_equal "v5g", map(%w[動詞 一般 * * 五段-ガ行 終止形], "泳ぐ")
    assert_equal "v5s", map(%w[動詞 一般 * * 五段-サ行 終止形], "話す")
    assert_equal "v5m", map(%w[動詞 一般 * * 五段-マ行 終止形], "飲む")
    assert_equal "v5u", map(%w[動詞 一般 * * 五段-ワア行 終止形], "買う")
  end

  def test_ichidan_maps_to_v1
    assert_equal "v1", map(%w[動詞 一般 * * 下一段-バ行 終止形], "食べる")
    assert_equal "v1", map(%w[動詞 一般 * * 上一段-マ行 終止形], "見る")
  end

  def test_irregular_verbs
    assert_equal "vk",   map(%w[動詞 非自立可能 * * カ行変格 終止形], "来る")
    assert_equal "vs-i", map(%w[動詞 非自立可能 * * サ行変格 終止形], "する")
  end

  def test_lemma_overrides_for_subclass_irregulars
    # 行く is 五段-カ行 like 書く, but JMdict marks it v5k-s (行って, not 行いて).
    assert_equal "v5k-s", map(%w[動詞 非自立可能 * * 五段-カ行 終止形], "行く")
    # ある is 五段-ラ行, but its irregular negative (ない) makes it v5r-i.
    assert_equal "v5r-i", map(%w[動詞 非自立可能 * * 五段-ラ行 終止形], "ある")
  end

  def test_iku_and_yuku_compounds_take_the_special_class
    ka = %w[動詞 一般 * * 五段-カ行 終止形]
    %w[いく ゆく イク 行く 往く 逝く 立ち行く 持っていく 消えゆく].each do |lemma|
      assert_equal "v5k-s", map(ka, lemma), lemma
    end
    assert_equal "v5k", map(ka, "書く")
    assert_nil map(%w[名詞 普通名詞 一般 * * *], "いく")
  end

  def test_only_the_established_godan_u_exceptions_keep_the_u_in_the_past
    wa = %w[動詞 一般 * * 五段-ワア行 終止形]
    %w[問う 裏問う 乞う 請う 恋う].each { |lemma| assert_equal "v5u-s", map(wa, lemma), lemma }
    %w[買う 思う 行う].each { |lemma| assert_equal "v5u", map(wa, lemma), lemma }
  end

  def test_adjectives
    assert_equal "adj-i",  map(%w[形容詞 一般 * * 形容詞 終止形], "高い")
    assert_equal "adj-na", map(%w[形状詞 一般 * * * *], "静か")
  end

  def test_irregular_subclasses_not_expressed_by_the_conjugation_type
    {
      "問う" => %w[五段-ワア行 v5u-s],
      "くださる" => %w[五段-ラ行 v5aru],
      "なさる" => %w[五段-ラ行 v5aru],
      "いらっしゃる" => %w[五段-ラ行 v5aru]
    }.each do |lemma, (type, expected)|
      assert_equal expected, map([ "動詞", "一般", "*", "*", type, "終止形" ], lemma), lemma
    end
    assert_equal "adj-ix", map(%w[形容詞 一般 * * 形容詞 終止形], "いい")
  end

  def test_non_inflecting_pos_is_nil
    assert_nil map(%w[名詞 普通名詞 * * * *], "猫")
    assert_nil map(%w[助詞 格助詞 * * * *], "が")
    assert_nil map(%w[助動詞 * * * 助動詞-タ 終止形], "た")
    assert_nil map(%w[助動詞 * * * 助動詞-マス 終止形], "ます")
  end

  def test_honorific_spellings_keep_their_lemma_and_irregular_polite_form
    resolver = live

    {
      "くださる" => "くださいます", "下さる" => "下さいます",
      "なさる" => "なさいます", "為さる" => "為さいます",
      "いらっしゃる" => "いらっしゃいます",
      "おっしゃる" => "おっしゃいます", "仰る" => "仰います", "仰有る" => "仰有います",
      "ござる" => "ございます", "御座る" => "御座います"
    }.each do |lemma, polite|
      word = resolver.conjugate(lemma)
      assert_equal lemma, word.word, lemma
      assert_equal "v5aru", word.pos, lemma
      assert_includes word.map(&:text), polite, lemma
      resolved = resolver.conjugate(polite)
      assert_equal lemma, resolved.word, polite
      assert_equal "v5aru", resolved.pos, polite
    end
    assert_equal "おる", resolver.conjugate("おる").word
    assert_equal "v5r", resolver.conjugate("おる").pos
    %w[おっしゃった おっしゃらない おっしゃって おっしゃれば おっしゃい].each do |surface|
      assert_equal "おっしゃる", resolver.conjugate(surface).word, surface
    end
  end

  def test_copula_auxiliaries_have_their_own_paradigm
    assert_equal "cop", map(%w[助動詞 * * * 助動詞-ダ 終止形], "だ")
    assert_equal "cop", map(%w[助動詞 * * * 助動詞-デス 終止形], "です")
  end

  def test_automatic_copulas_preserve_the_first_inflecting_word
    resolver = live

    { "だ" => "だ", "だった" => "だ", "です" => "です", "でした" => "です" }.each do |input, lemma|
      word = resolver.conjugate(input)
      refute_nil word, input
      assert_equal lemma, word.word, input
      assert_equal "だった", word.past.to_s, input
    end
    assert_equal "静か", resolver.conjugate("静かだった").word
    assert_equal "食べる", resolver.conjugate("食べた").word
    assert_nil resolver.conjugate("た")
  end

  def test_resolve_inflected_words
    resolver = live

    # word omitted POS → Sudachi resolves the lemma + POS, even when inflected.
    { "食べている" => %w[食べる 食べた], # progressive → ichidan
      "行った" => %w[行く 行った], # past → v5k-s irregular
      "高くない" => %w[高い 高かった], # negative adj → adj-i
      "した" => %w[する した], # → する (vs-i)
      "勉強した" => %w[勉強 勉強した],
      "問う" => %w[問う 問うた],
      "いい" => %w[いい よかった] }.each do |input, (lemma, past)|
      word = resolver.conjugate(input)
      assert_equal lemma, word.word, "#{input} should resolve to #{lemma}"
      assert_equal past, word.past.to_s, "#{input} past form"
    end

    assert_nil resolver.conjugate("猫"), "a noun resolves to nil"
  end

  def test_live_readings_are_the_dictionary_form_readings
    resolver = live

    assert_equal %w[来る vk くる], resolver.resolve("来た").to_h.values
    assert_equal %w[行く v5k-s いく], resolver.resolve("行った").to_h.values
    assert_equal %w[食べる v1 たべる], resolver.resolve("食べている").to_h.values
  end

  def test_live_sudachi_preserves_irregular_classes_and_kana_spellings
    resolver = live
    { "いった" => %w[いく いった いって], "立ち行った" => %w[立ち行く 立ち行った 立ち行って],
      "チェックしてる" => %w[チェック チェックした チェックして], "サボった" => %w[サボる サボった サボって],
      "乞う" => %w[乞う 乞うた 乞うて], "書いた" => %w[書く 書いた 書いて] }.each do |surface, expected|
      word = resolver.conjugate(surface)
      assert_equal expected, [ word.word, word.past.text, word.te.text ], surface
    end
    assert_nil resolver.conjugate("ゆく").past
    assert_nil resolver.conjugate("立ち行く").past.reading
    %w[信じた 感じた 論じた].each do |surface|
      assert_equal "vz", resolver.resolve(surface).pos, surface
      assert_nil resolver.conjugate(surface), surface
    end
  end
end
