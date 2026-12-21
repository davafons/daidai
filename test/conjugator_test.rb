# frozen_string_literal: true

require_relative "test_helper"

# Golden tests: linguistically-correct forms (external truth), exercised through
# the public Daidai.conjugate API across every supported word class.
class ConjugatorTest < Minitest::Test
  # Conjugate `word`/`pos` and return the primary form's displayed text.
  def text(word, pos, form, reading: nil, **mods)
    w = Daidai.conjugate(word, pos, reading: reading)
    refute_nil w, "#{word} (#{pos}) should be conjugatable"
    w.public_send(form, **mods)&.to_s
  end

  def test_godan_kaku_full_paradigm
    assert_equal "書く", text("書く", "v5k", :non_past)
    assert_equal "書かない",       text("書く", "v5k", :non_past, negative: true)
    assert_equal "書きます",       text("書く", "v5k", :non_past, polite: true)
    assert_equal "書きません",      text("書く", "v5k", :non_past, negative: true, polite: true)
    assert_equal "書いた", text("書く", "v5k", :past)
    assert_equal "書かなかった", text("書く", "v5k", :past, negative: true)
    assert_equal "書きました", text("書く", "v5k", :past, polite: true)
    assert_equal "書いて", text("書く", "v5k", :te)
    assert_equal "書ける", text("書く", "v5k", :potential)
    assert_equal "書かれる",       text("書く", "v5k", :passive)
    assert_equal "書かせる",       text("書く", "v5k", :causative)
    assert_equal "書かせられる", text("書く", "v5k", :causative_passive)
    assert_equal "書こう", text("書く", "v5k", :volitional)
    assert_equal "書け", text("書く", "v5k", :imperative)
    assert_equal "書けば", text("書く", "v5k", :provisional)
    assert_equal "書いたら", text("書く", "v5k", :conditional)
  end

  def test_godan_u_negative_conditional_upstream_errata
    # Upstream JMdictDB conjo.csv stores the v5u negative ~tara without the な
    # (買わかったら); Tables::CONJO_ERRATA corrects it. Every godan-u verb is affected.
    assert_equal "買わなかったら", text("買う", "v5u", :conditional, negative: true)
    assert_equal "使わなかったら", text("使う", "v5u", :conditional, negative: true)
    # Affirmative v5u and other classes were already correct — must stay so.
    assert_equal "買ったら", text("買う", "v5u", :conditional)
    assert_equal "読まなかったら", text("読む", "v5m", :conditional, negative: true)
    assert_equal "書かなかったら", text("書く", "v5k", :conditional, negative: true)
  end

  def test_godan_te_and_past_euphony_across_endings
    assert_equal "泳いで",  text("泳ぐ", "v5g", :te)
    assert_equal "泳いだ",  text("泳ぐ", "v5g", :past)
    assert_equal "話して",  text("話す", "v5s", :te)
    assert_equal "待って",  text("待つ", "v5t", :te)
    assert_equal "死んで",  text("死ぬ", "v5n", :te)
    assert_equal "遊んで",  text("遊ぶ", "v5b", :te)
    assert_equal "飲んで",  text("飲む", "v5m", :te)
    assert_equal "取って",  text("取る", "v5r", :te)
    assert_equal "買わない", text("買う", "v5u", :non_past, negative: true)
    assert_equal "買って", text("買う", "v5u", :te)
    assert_equal "買おう", text("買う", "v5u", :volitional)
  end

  def test_iku_irregular_euphony
    assert_equal "行って", text("行く", "v5k-s", :te) # not 行いて
    assert_equal "行った", text("行く", "v5k-s", :past)
  end

  # ゆく has no 促音便: its past and te-form are いった and いって (デジタル大辞泉).
  def test_yuku_has_no_geminate_past
    word = Daidai.conjugate("ゆく", "v5k-s")
    assert_nil word.past
    assert_nil word.te
    assert_nil word.conditional
    assert_nil word.alternative
    assert_nil Daidai.conjugate("ユク", "v5k-s", reading: "ゆく").past
    assert_equal "ゆかなかった", word.past(negative: true).text
    assert_equal "ゆきました", word.past(polite: true).text
    read = Daidai.conjugate("行く", "v5k-s", reading: "ゆく").past
    assert_equal [ "行った", nil ], [ read.kanji, read.reading ]
  end

  def test_aru_irregular_negative
    assert_equal "ない", text("ある", "v5r-i", :non_past, negative: true)
    assert_equal "あった", text("ある", "v5r-i", :past)
    assert_equal "なかった", text("ある", "v5r-i", :past, negative: true)
  end

  def test_aru_has_no_potential_or_short_causative
    word = Daidai.conjugate("ある", "v5r-i")
    assert_nil word.potential
    assert_equal %w[あらせる], word.variants(:causative).map(&:text)
    assert_equal %w[あらせられる], word.variants(:causative_passive).map(&:text)
    assert_equal "あられる", word.passive.text
  end

  # 田野村忠温 (2001, 2009): the stem keeps the サ変 negative when its reading
  # has a 促音, 撥音 or long vowel (察しない), and turns godan otherwise
  # (愛さない).
  def test_special_suru_negative_follows_the_reading_of_its_stem
    { %w[愛する あいする] => "愛さない", %w[略する りゃくする] => "略さない",
      %w[察する さっする] => "察しない", %w[反する はんする] => "反しない",
      %w[有する ゆうする] => "有しない", %w[要する ようする] => "要しない" }.each do |(word, reading), negative|
      assert_equal negative, text(word, "vs-s", :non_past, reading: reading, negative: true), word
    end
    assert_equal "察しなかった", text("察する", "vs-s", :past, reading: "さっする", negative: true)
    assert_equal "さっしなかった", Daidai.conjugate("察する", "vs-s", reading: "さっする").past(negative: true).reading
  end

  def test_special_suru_verbs_list_both_negatives
    word = Daidai.conjugate("愛する", "vs-s")
    assert_equal %w[愛さない 愛しない], word.variants(:non_past, negative: true).map(&:text)
    assert_equal %w[愛さなくて 愛さないで 愛しなくて 愛しないで], word.variants(:te, negative: true).map(&:text)
    assert_equal %w[愛さなかったら 愛しなかったら], word.variants(:conditional, negative: true).map(&:text)
    assert_equal %w[愛します], word.variants(:non_past, polite: true).map(&:text)
  end

  def test_special_suru_order_uses_the_sound_of_a_katakana_stem
    word = Daidai.conjugate("ダンする", "vs-s", reading: "だんする")
    assert_equal %w[ダンしない ダンさない], word.variants(:non_past, negative: true).map(&:text)
    assert_equal "ダンせられる", word.potential.text
    assert_equal "ポイさない", text("ポイする", "vs-s", :non_past, negative: true)
    assert_equal "察しない", text("察する", "vs-s", :non_past, reading: "サッスル", negative: true)
    assert_equal "要しない", text("要する", "vs-s", :non_past, reading: "ヨウスル", negative: true)
  end

  # A vs-s verb also conjugates as the godan す verb (ja.wiktionary 愛する: 五段動詞
  # 愛す のようにも活用する), and its potential is せられる, しられる or the godan
  # せる (Wikipedia, Japanese conjugation: aiseru, aise(ra)reru, aishi(ra)reru;
  # aisareru, aiserareru, aishirareru; aisaseru, aisesaseru, aishisaseru).
  def test_special_suru_verbs_also_take_the_godan_forms
    word = Daidai.conjugate("愛する", "vs-s", reading: "あいする")
    assert_equal %w[愛せる 愛せられる 愛しえる 愛しうる 愛しられる], word.variants(:potential).map(&:text)
    assert_equal %w[愛せない 愛せられない 愛しえない 愛しられない], word.variants(:potential, negative: true).map(&:text)
    assert_equal %w[愛しよう 愛そう], word.variants(:volitional).map(&:text)
    assert_equal %w[愛すれば 愛せば], word.variants(:provisional).map(&:text)
    assert_equal %w[愛しろ 愛せよ 愛せ], word.variants(:imperative).map(&:text)
    assert_equal %w[愛させる 愛さす 愛せさせる 愛しさせる], word.variants(:causative).map(&:text)
    assert_equal %w[愛される 愛せられる 愛しられる], word.variants(:passive).map(&:text)
  end

  # A stem that keeps the サ変 negative keeps the サ変 forms first: 察せられる
  # (ja.wiktionary 察する), 察せさせる (Wikipedia: sasserareru, sasshirareru;
  # sassesaseru, sasshisaseru).
  def test_special_suru_verbs_that_keep_sahen_lead_with_it
    word = Daidai.conjugate("察する", "vs-s", reading: "さっする")
    assert_equal "察せられる", word.potential.text
    assert_equal %w[察せられる 察しられる 察される], word.variants(:passive).map(&:text)
    assert_equal %w[察せさせる 察しさせる 察させる 察さす], word.variants(:causative).map(&:text)
    assert_equal "察しよう", word.volitional.text
  end

  # The -aru honorifics take い only before ます and as the imperative; their
  # continuative is also the regular り (おっしゃりたい, なさりながら).
  def test_aru_honorifics_list_both_continuatives
    assert_equal %w[おっしゃい おっしゃり], Daidai.conjugate("おっしゃる", "v5aru").variants(:stem).map(&:text)
    assert_equal "なさい", text("なさる", "v5aru", :stem)
  end

  # Their polite imperative is ませ (日本国語大辞典「ます」), not なさい after the
  # い stem (くださいなさい).
  def test_aru_honorifics_take_mase_as_their_polite_imperative
    assert_equal "くださいませ", text("くださる", "v5aru", :imperative, polite: true)
    assert_equal "いらっしゃいませ", text("いらっしゃる", "v5aru", :imperative, polite: true)
    assert_nil Daidai.conjugate("なさる", "v5aru").imperative(negative: true, polite: true)
    assert_equal "なさるな", text("なさる", "v5aru", :imperative, negative: true)
  end

  def test_suru_polite_provisional_ends_in_naraba_like_every_class
    { %w[する vs-i] => "しますならば", %w[愛する vs-s] => "愛しますならば", %w[勉強 vs] => "勉強しますならば" }.each do |(word, pos), form|
      variants = Daidai.conjugate(word, pos).variants(:provisional, polite: true).map(&:text)
      assert_equal [ form.delete_suffix("ば"), form ], variants
    end
  end

  def test_ichidan_taberu
    assert_equal "食べない", text("食べる", "v1", :non_past, negative: true)
    assert_equal "食べて", text("食べる", "v1", :te)
    assert_equal "食べられる", text("食べる", "v1", :potential)
    assert_equal "食べろ", text("食べる", "v1", :imperative)
    assert_equal "食べよう", text("食べる", "v1", :volitional)
  end

  def test_suru_irregular
    assert_equal "しない", text("する", "vs-i", :non_past, negative: true)
    assert_equal "できる", text("する", "vs-i", :potential)
    assert_equal "しろ", text("する", "vs-i", :imperative)
    assert_equal "して", text("する", "vs-i", :te)
  end

  # 来る exercises both the kanji form (constant 来) and the reading's vowel shift.
  def test_kuru_kanji_and_reading
    w = Daidai.conjugate("来る", "vk", reading: "くる")
    assert_equal "来ない", w.non_past(negative: true).kanji
    assert_equal "こない", w.non_past(negative: true).reading
    assert_equal "来ます", w.non_past(polite: true).kanji
    assert_equal "きます", w.non_past(polite: true).reading
    assert_equal "来て", w.te.kanji
    assert_equal "きて", w.te.reading
    assert_equal "来い", w.imperative.kanji
    assert_equal "こい", w.imperative.reading
  end

  def test_i_adjective
    assert_equal "高くない", text("高い", "adj-i", :non_past, negative: true)
    assert_equal "高かった", text("高い", "adj-i", :past)
    assert_equal "高くて", text("高い", "adj-i", :te)
    assert_equal "高いです", text("高い", "adj-i", :non_past, polite: true)
  end

  def test_ii_adjective_irregular_stem
    assert_equal "いい", text("いい", "adj-ix", :non_past)
    assert_equal "よくない", text("いい", "adj-ix", :non_past, negative: true)
    assert_equal "よかった", text("いい", "adj-ix", :past)
  end

  # A katakana adjective keeps its own spelling where a form repeats its
  # dictionary ending, and takes hiragana endings elsewhere, as it is usually
  # written (スゴかった, カッコよかった).
  def test_katakana_adjectives
    assert_equal "スゴイ", text("スゴイ", "adj-i", :non_past)
    assert_equal "スゴイです", text("スゴイ", "adj-i", :non_past, polite: true)
    assert_equal "スゴかった", text("スゴイ", "adj-i", :past)
    assert_equal "カッコイイ", text("カッコイイ", "adj-ix", :non_past)
    assert_equal "カッコよかった", text("カッコイイ", "adj-ix", :past)
    assert_equal "カッコよくない", text("カッコイイ", "adj-ix", :non_past, negative: true)
  end

  def test_na_adjective_via_copula
    assert_equal "静かだ", text("静か", "adj-na", :non_past)
    assert_equal "静かです", text("静か", "adj-na", :non_past, polite: true)
    assert_equal "静かではない", text("静か", "adj-na", :non_past, negative: true)
    assert_equal "静かだった", text("静か", "adj-na", :past)
  end

  def test_na_adjective_adverbial_form
    word = Daidai.conjugate("静か", "adj-na", reading: "しずか")
    form = word[:adverbial]
    refute_nil form
    assert_equal "静かに", form.text
    assert_equal "しずかに", form.reading
    assert_nil word[:adverbial, negative: true]
    assert_nil word[:adverbial, polite: true]
    assert_nil Daidai.conjugate("だ", "cop")[:adverbial]
  end

  # A copula word keeps what comes before its だ or です (ja.wiktionary ようだ:
  # ようだっ, ようで, ようなら), and である conjugates as ある.
  def test_copula_words_keep_their_own_head
    assert_equal "ようだった", text("ようだ", "cop", :past)
    assert_equal "ようで", text("ようだ", "cop", :te)
    assert_equal "ようなら", text("ようだ", "cop", :provisional)
    assert_equal "様だった", text("様だ", "cop", :past)
    assert_equal "みたいではない", text("みたいだ", "cop", :non_past, negative: true)
    assert_equal "ようでした", text("ようです", "cop", :past, polite: true)
    assert_equal "であった", text("である", "cop", :past)
    assert_equal "でない", text("である", "cop", :non_past, negative: true)
    assert_equal "であります", text("である", "cop", :non_past, polite: true)
    assert_equal "であれば", text("である", "cop", :provisional)
    assert_nil Daidai.conjugate("也", "cop")
  end

  # では contracts to じゃ in speech (Tae Kim: "Attach じゃない to the noun or
  # na-adjective"), so each では form has a じゃ variant; writing also drops the
  # は (静かでない).
  def test_copula_negatives_have_a_ja_variant
    assert_equal %w[ではない じゃない でない], Daidai.conjugate("だ", "cop").variants(:non_past, negative: true).map(&:text)
    assert_equal %w[静かではありません 静かではないです 静かじゃありません 静かじゃないです],
                 Daidai.conjugate("静か", "adj-na").variants(:non_past, negative: true, polite: true).map(&:text)
    assert_equal %w[静かではなかった 静かじゃなかった], Daidai.conjugate("静か", "adj-na").variants(:past, negative: true).map(&:text)
    assert_equal %w[ではなくて じゃなくて], Daidai.conjugate("だ", "cop").variants(:te, negative: true).map(&:text)
  end

  # じゃ is western Japan's だ: its table is だ's with じゃ for だ (en.wiktionary).
  def test_ja_conjugates_as_da_with_ja
    word = Daidai.conjugate("じゃ", "cop")
    assert_equal %w[じゃ じゃった じゃろう です], [ word.non_past, word.past, word.volitional, word.polite.non_past ].map(&:text)
    assert_includes word.variants(:non_past, negative: true).map(&:text), "じゃない"
  end

  # や is Kansai's だ: Wiktionary's table gives や, やった, やろう, やったら, で,
  # です, and the negatives やない and やなくて, with no ではない.
  def test_ya_conjugates_as_da_with_ya
    word = Daidai.conjugate("や", "cop")
    forms = [ word.non_past, word.past, word.volitional, word.conditional, word.te, word.polite.non_past ]
    assert_equal %w[や やった やろう やったら で です], forms.map(&:text)
    assert_equal %w[やない], word.variants(:non_past, negative: true).map(&:text)
    assert_equal %w[やなくて], word.variants(:te, negative: true).map(&:text)
    assert_nil Daidai.conjugate("也", "cop")
  end

  def test_standalone_copula
    assert_equal "だ", text("だ", "cop", :non_past)
    assert_equal "です", text("だ", "cop", :non_past, polite: true)
    assert_equal "だった", text("だ", "cop", :past)
    assert_equal "でした", text("だ", "cop", :past, polite: true)
    assert_equal "ではない", text("だ", "cop", :non_past, negative: true)
    assert_equal "で", text("だ", "cop", :te)
  end

  def test_vs_noun_appends_suru
    assert_equal "勉強する", text("勉強", "vs", :non_past)
    assert_equal "勉強しない", text("勉強", "vs", :non_past, negative: true)
    assert_equal "勉強した", text("勉強", "vs", :past)
  end

  def test_remaining_godan_forms
    assert_equal "書き", text("書く", "v5k", :stem) # continuative / masu-stem
    assert_equal "書いたり", text("書く", "v5k", :alternative)
    assert_equal "書こう", text("書く", "v5k", :volitional)
    assert_equal "書くな", text("書く", "v5k", :imperative, negative: true) # prohibitive
    assert_equal "書かれます", text("書く", "v5k", :passive, polite: true)
  end

  def test_irregular_subclasses_against_independent_forms
    [
      %w[くださる v5aru くださった くださらない くださいます くださって],
      %w[なさる v5aru なさった なさらない なさいます なさって],
      %w[いらっしゃる v5aru いらっしゃった いらっしゃらない いらっしゃいます いらっしゃって],
      %w[問う v5u-s 問うた 問わない 問います 問うて],
      %w[いい adj-ix よかった よくない いいです よくて],
      %w[勉強 vs 勉強した 勉強しない 勉強します 勉強して],
      %w[静か adj-na 静かだった 静かではない 静かです 静かで]
    ].each do |word, pos, past, negative, polite, te|
      assert_equal past, text(word, pos, :past), word
      assert_equal negative, text(word, pos, :non_past, negative: true), word
      assert_equal polite, text(word, pos, :non_past, polite: true), word
      assert_equal te, text(word, pos, :te), word
    end
  end

  def test_kuru_readings_change_with_each_form
    word = Daidai.conjugate("来る", "vk", reading: "くる")
    {
      past: %w[来た きた], potential: %w[来られる こられる],
      passive: %w[来られる こられる], causative: %w[来させる こさせる],
      causative_passive: %w[来させられる こさせられる],
      volitional: %w[来よう こよう], provisional: %w[来れば くれば], conditional: %w[来たら きたら]
    }.each do |name, (kanji, reading)|
      form = word.public_send(name)
      assert_equal kanji, form.kanji
      assert_equal reading, form.reading
    end
  end
end
