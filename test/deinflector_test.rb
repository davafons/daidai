# frozen_string_literal: true

require_relative "test_helper"

# The rule-based deinflector (ported from Yomitan). It is dictionary-free, so it
# returns every candidate the rules can reach — these tests assert that the
# *expected* base form appears with the right named inflection chain, not that it
# is the only candidate.
class DeinflectorTest < Minitest::Test
  # The inflection chain (surface -> dictionary) for `lemma` among the candidates
  # of `surface`, or nil when the deinflector never reaches `lemma`.
  def chain(surface, lemma)
    Daidai.deinflect(surface).find { |d| d.term == lemma }&.inflections
  end

  # Whether `surface` is accepted as a form of `base`, the dictionary word of
  # part of speech `pos`.
  def accepted?(surface, base, pos)
    Daidai.deinflect(surface).any? { |candidate| candidate.term == base && candidate.matches_pos?([ pos ]) }
  end

  def test_progressive_contraction
    assert_equal %w[-いる -て], chain("食べてる", "食べる")
  end

  def test_written_humble_benefactive_matches_kana_chain
    { "言って差し上げた" => "言う", "読んで差し上げた" => "読む" }.each do |surface, lemma|
      assert_equal [ "-た", "-てさしあげる", "-て" ], chain(surface, lemma), surface
    end
  end

  def test_na_adjective_adverbial_candidates_keep_their_word_class
    %w[静かに 確かに 上手に].each do |surface|
      candidate = Daidai.deinflect(surface).find do |form|
        form.term == surface.delete_suffix("に") && form.matches_pos?([ "adj-na" ])
      end
      refute_nil candidate, surface
      assert_equal [ "adverbial" ], candidate.inflections
      refute candidate.matches_pos?([ "n" ])
      refute candidate.matches_pos?([ "cop" ])
    end
    refute(Daidai.deinflect("に").any? { |form| form.term.empty? })
  end

  def test_copula_chains_describe_past_and_politeness_not_suru_verbs
    { "だった" => [ "だ", %w[-た] ], "でした" => [ "です", %w[-た] ] }.each do |surface, (base, expected)|
      candidate = Daidai.deinflect(surface).find { |form| form.term == base && form.matches_pos?([ "cop" ]) }
      assert_equal expected, candidate&.inflections, surface
    end
    candidate = Daidai.deinflect("でした").find { |form| form.term == "だ" && form.matches_pos?([ "cop" ]) }
    assert_equal %w[-た -ます], candidate&.inflections
    refute_includes candidate.inflections.map { |name| Daidai::Deinflector.label(name) }, "suru verb"
  end

  def test_progressive_full
    assert_equal %w[-いる -て], chain("食べている", "食べる")
  end

  def test_copula_te_form_does_not_conjugate_the_past_auxiliary
    forms = Daidai.deinflect("で").select { |candidate| candidate.term == "だ" }
    assert(forms.any? { |candidate| candidate.matches_pos?([ "cop" ]) && candidate.inflections == %w[-て] })
    refute(forms.any? { |candidate| candidate.matches_pos?([ "aux-v" ]) })
    refute(forms.any? { |candidate| candidate.matches_pos?([ "v5r" ]) })
  end

  def test_negative_past
    assert_equal %w[-た negative], chain("読まなかった", "読む")
  end

  def test_negative_conditional
    assert_equal %w[-ば negative], chain("飲まなければ", "飲む")
  end

  def test_suru_noun_is_a_dictionary_base_without_the_appended_verb
    %w[勉強する 勉強した 勉強しました 勉強しなかった].each do |surface|
      candidates = Daidai.deinflect(surface).select { |candidate| candidate.term == "勉強" }
      assert candidates.any? { |candidate| candidate.matches_pos?([ "vs" ]) }, surface
      refute candidates.any? { |candidate| candidate.matches_pos?([ "n" ]) }, surface
      refute candidates.any? { |candidate| candidate.matches_pos?([ "v5r" ]) }, surface
    end
  end

  def test_nominal_predicates_require_a_noun_or_na_adjective
    %w[静かだった 静かではない 静かじゃなかった 静かでした 静かではありませんでした 静かだったら 静かなら].each do |surface|
      candidates = Daidai.deinflect(surface).select { |candidate| candidate.term == "静か" }
      assert candidates.any? { |candidate| candidate.matches_pos?([ "adj-na" ]) }, surface
      assert candidates.any? { |candidate| candidate.matches_pos?([ "n" ]) }, surface
      refute candidates.any? { |candidate| candidate.matches_pos?([ "v1" ]) }, surface
    end
  end

  def test_standalone_copula_inflections_retain_the_copula_class
    %w[だった でした だったら なら].each do |surface|
      candidates = Daidai.deinflect(surface).select { |candidate| candidate.term == "だ" }
      assert candidates.any? { |candidate| candidate.matches_pos?([ "cop" ]) }, surface
      refute candidates.any? { |candidate| candidate.matches_pos?([ "v5r" ]) }, surface
    end
  end

  def test_polite_representative_forms_recover_the_verb_class
    { "しましたり" => %w[する vs-i], "読みましたり" => %w[読む v5m],
      "食べましたり" => %w[食べる v1], "来ましたり" => %w[来る vk] }.each do |surface, (base, pos)|
      candidates = Daidai.deinflect(surface)
      assert candidates.any? { |candidate|
        candidate.term == base && candidate.matches_pos?([ pos ]) && candidate.inflections == %w[-たり -ます]
      }, surface
    end
  end

  def test_negative_polite_imperative
    { "死になさるな" => %w[死ぬ v5n], "読みなさるな" => %w[読む v5m],
      "食べなさるな" => %w[食べる v1], "しなさるな" => %w[する vs-i] }.each do |surface, (base, pos)|
      candidates = Daidai.deinflect(surface)
      assert candidates.any? { |candidate|
        candidate.term == base && candidate.matches_pos?([ pos ]) && candidate.inflections == %w[negative -なさい]
      }, surface
    end
  end

  def test_adjective_negative
    assert_equal %w[negative], chain("高くない", "高い")
  end

  # Negative te-form (negative request / "without doing"). Yomitan has no rule for
  # 〜ないで; daidai adds it, resolving through the plain negative to the base across
  # every verb class. (〜なくて already resolves via the -て + negative chain.)
  def test_negative_te_naide
    assert_equal [ "-ないで" ], chain("食べないで", "食べる") # ichidan
    assert_equal [ "-ないで" ], chain("行かないで", "行く") # godan
    assert_equal [ "-ないで" ], chain("読まないで", "読む")
    assert_equal [ "-ないで" ], chain("しないで", "する")
    assert_equal [ "-ないで" ], chain("来ないで", "来る")
    assert_equal [ "-いる", "-ないで" ], chain("食べないでいる", "食べる")
  end

  def test_causative_passive_past
    assert_equal [ "-た", "potential or passive", "causative" ], chain("食べさせられた", "食べる")
  end

  def test_shimau_contraction
    assert_equal %w[-ちゃう], chain("食べちゃう", "食べる")
  end

  def test_kuru_past
    assert_equal %w[-た], chain("来た", "来る")
  end

  def test_polite_past
    assert_equal %w[-た -ます], chain("食べました", "食べる")
  end

  def test_combining_marks_in_the_stem_and_ending
    assert accepted?("食へ\u3099た", "食べる", "v1")
    assert accepted?("泳いた\u3099", "泳ぐ", "v5g")
    assert accepted?("泳き\u3099ます", "泳ぐ", "v5g")
    assert accepted?("コヒ\u309Aーした", "コピー", "vs")
    assert accepted?("ＲＯＭった", "ＲＯＭる", "v5r")
  end

  # A v5u-s verb's past keeps the う (問うた); upstream lists only some of them.
  def test_v5u_s_past_keeps_the_u
    { "厭うた" => "厭う", "給うて" => "給う", "賜うたり" => "賜う", "たもうたら" => "たもう" }.each do |surface, verb|
      assert accepted?(surface, verb, "v5u-s"), surface
    end
  end

  # 高くする is the adjective's く and する, and 高くさせる its causative.
  def test_adjective_ku_suru_and_its_causative
    assert_equal %w[suru -く], chain("高くする", "高い")
    assert_equal %w[causative suru -く], chain("高くさせる", "高い")
    assert_equal %w[-た causative suru -く], chain("良くさせた", "良い")
    assert accepted?("良くさせる", "良い", "adj-ix")
  end

  # A vs-s verb's godan and ichidan forms reach the する verb, as in 10ten.
  def test_vs_s_godan_and_ichidan_forms_reach_the_suru_verb
    { "愛せ" => "愛する", "愛せば" => "愛する", "発そう" => "発する", "発しさせる" => "発する",
      "発しられる" => "発する" }.each do |surface, verb|
      assert accepted?(surface, verb, "vs-s"), surface
    end
  end

  # ご座る, ござる's mixed spelling, takes its ます forms like 御座る.
  def test_go_za_ru
    %w[ご座います ご座いません ご座いませんでした].each do |surface|
      assert(Daidai.deinflect(surface).any? { _1.term == "ご座る" && _1.dictionary_form? }, surface)
    end
  end

  # ざるを得ない in each spelling, back to the verb in one step.
  def test_zaru_o_enai
    { "やらざるを得ぬ" => "やる", "やらざるえぬ" => "やる", "闘わざるをえなかった" => "闘う", "闘わざる得なかった" => "闘う",
      "せざるを得ない" => "する", "食べざるを得ない" => "食べる" }.each do |surface, verb|
      assert_equal "-ざるを得ない", shortest(surface, verb)&.inflections&.last, surface
    end
    assert_equal %w[-ます -ざるを得ない], chain("行かざるを得ません", "行く")
  end

  # 〜てくる never follows a bare continuative, so a kana word in てき is not
  # read as a て-form; its own forms still deinflect.
  def test_te_kuru_does_not_follow_a_bare_continuative
    { "こうてき" => "こう", "かいてき" => "かく", "してき" => "する" }.each do |surface, base|
      refute(Daidai.deinflect(surface).any? { _1.term == base && _1.inflections.include?("-てくる") }, surface)
    end
    assert_equal %w[-てくる -て], chain("持ってくる", "持つ")
    assert_equal %w[-ます -てくる -て], chain("行ってきます", "行く")
    assert_equal %w[-た -てくる -て], chain("帰ってきた", "帰る")
  end

  # てく, the spoken ていく, in its own forms and through 行く's っ (持ってった),
  # but never on the stem き, which is てくる's (行ってきます).
  def test_te_ku_is_spoken_te_iku
    { %w[持ってく 持つ] => %w[-ていく -て], %w[持ってった 持つ] => %w[-た -ていく -て],
      %w[飛んでって 飛ぶ] => %w[-て -ていく -て], %w[持ってかない 持つ] => %w[negative -ていく -て],
      %w[持ってっちゃう 持つ] => %w[-ちゃう -ていく -て], %w[持ってったって 持つ] => %w[-たって -ていく -て] }
      .each do |(surface, verb), steps|
      assert_includes Daidai.deinflect(surface).select { _1.term == verb }.map(&:inflections), steps, surface
    end
    assert_includes Daidai.deinflect("てった").map(&:term), "てく"
    %w[行ってきます 持ってきたい 帰ってきながら 食べていた ことになっていて 書いていちゃう].each do |surface|
      refute(Daidai.deinflect(surface).any? { _1.inflections.include?("-ていく") }, surface)
    end
  end

  # Transforms::KI_STEM and I_STEM name every transform that reads a godan stem
  # in き or い as く, the stems てく must not follow.
  def test_ki_and_i_stems_list_every_transform_reading_them_as_ku
    { "き" => Daidai::Transforms::KI_STEM, "い" => Daidai::Transforms::I_STEM }.each do |stem, listed|
      reads = lambda do |rule|
        rule["inflected"].start_with?(stem) && rule["deinflected"] == "く" &&
          rule["conditionsOut"].any? { |condition| condition.start_with?("v5") }
      end
      found = Daidai::Deinflector.rules["transforms"].select { |_id, transform| transform["rules"].any?(&reads) }
      assert_equal found.keys.sort, listed.sort, stem
    end
  end

  # The concessive たって: the past plus って, or an i-adjective's く plus たって.
  def test_concessive_tatte
    { "行ったって" => "行く", "読んだって" => "読む", "食べたって" => "食べる", "泳いだって" => "泳ぐ", "来たって" => "来る",
      "勉強したって" => "勉強する", "高くたって" => "高い" }.each do |surface, base|
      assert_equal %w[-たって], chain(surface, base), surface
    end
    assert_equal %w[-たって negative], chain("行かなくたって", "行く")
    assert_empty(Daidai.deinflect("子供だって").select { _1.inflections.include?("-たって") })
  end

  # お〜になる, お〜する (いたす) and お〜ください, with お, 御 or ご: the
  # suffix leaves a stem waiting for its prefix, and the prefix step adds no
  # name to the chain.
  def test_o_circumfixes
    { "お読みになる" => [ "読む", %w[お〜になる] ], "お読みになりました" => [ "読む", %w[-た -ます お〜になる] ],
      "お待ちします" => [ "待つ", %w[-ます お〜する] ], "お待ちいたしました" => [ "待つ", %w[-た -ます お〜する] ],
      "お待ちください" => [ "待つ", %w[お〜ください] ], "御待ちください" => [ "待つ", %w[お〜ください] ],
      "お食べになる" => [ "食べる", %w[お〜になる] ], "ご説明になります" => [ "説明", %w[-ます お〜になる] ],
      "ご説明します" => [ "説明", %w[-ます お〜する] ], "ご確認ください" => [ "確認", %w[お〜ください] ],
      "お洗いにならないでください" => [ "洗う", %w[-てください -ないで お〜になる] ] }.each do |surface, (base, chain)|
      assert_equal chain, shortest(surface, base)&.inflections, surface
    end
    assert_equal [ "honorific (o-...-ni naru)" ], shortest("お読みになる", "読む").labels
    assert accepted?("ご説明します", "説明", "vs")
  end

  # Neither half of a circumfix reads alone: a bare stem before になる is not
  # an honorific (頼りになる), and お never comes off the surface itself. Nor
  # does a bare continuative of する complete one (おかえし is not かえる).
  def test_o_circumfix_halves_do_not_read_alone
    refute(Daidai.deinflect("頼りになる").any? { _1.term == "頼る" })
    refute(Daidai.deinflect("読みになります").any? { _1.term == "読む" })
    refute(Daidai.deinflect("お茶").any? { _1.term == "茶" })
    refute(Daidai.deinflect("お読む").any? { _1.term == "読む" })
    refute(Daidai.deinflect("おかえし").any? { _1.term == "かえる" })
  end

  # いたす, humble する, after a continuative or a suru noun.
  def test_itasu_after_a_stem_or_a_suru_noun
    assert_equal %w[-ます -いたす], chain("待ちいたします", "待つ")
    assert_equal %w[-ます -いたす], chain("食べ致します", "食べる")
    assert accepted?("お願いいたします", "お願い", "vs")
    assert_equal [ "polite", "humble (-itasu)" ], shortest("待ちいたしました", "待つ").labels - [ "past" ]
  end

  # 〜うる and 〜得る, "can". The kana える is left out: it read 見える as 見る
  # and 教える as 押す.
  def test_uru_after_the_continuative
    { "起こりうる" => "起こる", "考えうる" => "考える", "しうる" => "する", "為し得る" => "為す",
      "考え得ない" => "考える", "考え得た" => "考える" }.each do |surface, verb|
      assert_includes shortest(surface, verb)&.labels.to_a, "can (-uru)", surface
    end
    refute(Daidai.deinflect("見える").any? { _1.term == "見る" && _1.inflections == %w[-得る] })
  end

  # ある's negative is ない, an adjective of its own, so its forms reach both.
  def test_aru_takes_nai_as_its_negative
    %w[ない なかった なければ なくて なく なかったら なかったり ないです なければならない].each do |surface|
      assert accepted?(surface, "ある", "v5r-i"), surface
    end
    assert_equal %w[negative], chain("ことがない", "ことがある")
    assert_equal %w[-た], shortest("なかった", "ない").inflections
    # ない's adjective forms that are not ある's stop at ない.
    %w[なき なげ なさ へん ひん のう ながれる].each do |surface|
      refute(Daidai.deinflect(surface).any? { _1.term == "ある" }, surface)
    end
  end

  # Rare but attested: ますなら stands in for the ば form ますれ, and ません
  # takes で, でしたら and でしたり as the copula does.
  def test_the_polite_forms_take_nara_te_tara_and_tari
    { "行きますなら" => %w[-なら -ます], "行きますならば" => %w[-なら -ます],
      "行きませんなら" => %w[-なら negative -ます], "行きませんならば" => %w[-なら negative -ます],
      "行きませんで" => %w[-て negative -ます], "行きませんでしたら" => %w[-たら negative -ます],
      "行きませんでしたり" => %w[-たり negative -ます] }.each do |surface, inflections|
      assert_equal inflections, shortest(surface, "行く")&.inflections, surface
      assert accepted?(surface, "行く", "v5k-s"), surface
    end
  end

  def test_dictionary_form_flag
    found = Daidai.deinflect("食べてる").find { |d| d.term == "食べる" }

    assert found.dictionary_form?, "食べる should be flagged as a dictionary form"
  end

  def test_dictionary_classes_reject_a_godan_homograph_of_an_ichidan_candidate
    candidates = Daidai.deinflect("かかなかった")
    spurious = candidates.find { |candidate| candidate.term == "かかる" }
    valid = candidates.find { |candidate| candidate.term == "かく" }

    assert_equal [ "v1" ], spurious.word_classes
    refute spurious.matches_pos?(%w[v5r vi])
    assert valid.matches_pos?(%w[v5k vt])
    refute valid.matches_pos?(%w[n])
  end

  def test_dictionary_classes_match_jmdict_subclasses
    {
      %w[行った 行く] => "v5k-s",
      %w[食べました 食べる] => "v1",
      %w[した する] => "vs-i",
      %w[来た 来る] => "vk",
      %w[よかった よい] => "adj-ix"
    }.each do |(surface, term), pos|
      candidates = Daidai.deinflect(surface).select { |candidate| candidate.term == term }
      assert candidates.any? { |candidate| candidate.matches_pos?([ pos ]) }, "#{surface} -> #{term} (#{pos})"
      refute(candidates.any? { |candidate| candidate.matches_pos?([ "n" ]) })
    end
  end

  def test_irregular_classes_reject_regularized_forms
    [
      %w[行いた 行く v5k-s],
      %w[問った 問う v5u-s],
      %w[あらない ある v5r-i],
      %w[くださります くださる v5aru]
    ].each do |surface, base, pos|
      candidates = Daidai.deinflect(surface).select { |candidate| candidate.term == base }
      refute_empty candidates, surface
      refute candidates.any? { |candidate| candidate.matches_pos?([ pos ]) }, surface
    end
    [
      %w[行った 行く v5k-s],
      %w[問うた 問う v5u-s],
      %w[くださいます くださる v5aru]
    ].each do |surface, base, pos|
      assert Daidai.deinflect(surface).any? { |candidate|
        candidate.term == base && candidate.matches_pos?([ pos ])
      }, surface
    end
  end

  # An irregular class differs from its regular one in the stem, so a regular
  # stem is wrong under any ending built on it: 行い before ちゃう as before た,
  # い for よ before every ending of いい but its plain non-past.
  def test_irregular_classes_reject_a_regular_stem_under_any_rule
    [
      %w[いく いい adj-ix], %w[いき いい adj-ix], %w[いさ いい adj-ix], %w[いそう いい adj-ix],
      %w[いすぎる いい adj-ix], %w[かっこいく かっこいい adj-ix], %w[かっこいそう かっこいい adj-ix],
      %w[行いちゃった 行く v5k-s], %w[行いちゃ 行く v5k-s], %w[行いちまう 行く v5k-s], %w[問っちゃう 問う v5u-s],
      %w[ゆいちゃう ゆく v5k-s], %w[ゆっちゃう ゆく v5k-s]
    ].each { |surface, base, pos| refute accepted?(surface, base, pos), surface }
    [
      %w[行っちゃう 行く v5k-s], %w[行っちゃった 行く v5k-s], %w[行きそう 行く v5k-s], %w[おっしゃりたい おっしゃる v5aru],
      %w[良さ 良い adj-ix], %w[良く 良い adj-ix], %w[かっこよく かっこよい adj-ix], %w[あらず ある v5r-i],
      %w[いいでしょう いい adj-ix], %w[いいだろう いい adj-ix], %w[方がいいでしょう 方がいい adj-ix],
      %w[ゆきそう ゆく v5k-s], %w[ゆかない ゆく v5k-s]
    ].each { |surface, base, pos| assert accepted?(surface, base, pos), surface }
  end

  # The paradigm lists an adjective's polite negative (良くありません) but not
  # the 良くあります the rules pass through to reach it.
  def test_ii_adjectives_accept_the_polite_negative
    %w[良くありません 良くありませんでした].each { |surface| assert accepted?(surface, "良い", "adj-ix"), surface }
    %w[いくありません いくありませんでした].each { |surface| refute accepted?(surface, "いい", "adj-ix"), surface }
  end

  # ある has no potential: あれる is 荒れる. The short causative the tables
  # also gave it, あらす, is 荒らす.
  def test_aru_rejects_the_forms_of_areru_and_arasu
    %w[あれる あれます あれない あれません 有れる あらす あらさない あらします あらされる].each do |surface|
      base = surface.start_with?("有") ? "有る" : "ある"
      refute accepted?(surface, base, "v5r-i"), surface
    end
    refute accepted?("気があれる", "気がある", "v5r-i")
    %w[あった ありません あって あれば あれ あろう あられる あらせる あらず].each do |surface|
      assert accepted?(surface, "ある", "v5r-i"), surface
    end
  end

  def test_honorific_aru_verbs_keep_their_potential
    assert accepted?("いらっしゃれる", "いらっしゃる", "v5aru")
  end

  # The negative of 一字漢語 + する depends on the verb: 愛さない but 察しない,
  # and 属する takes both. Both shapes are real forms of the class.
  def test_special_suru_verbs_accept_both_negatives
    %w[愛さない 愛さなかった 愛さなくて 愛さないで 愛さなければ 愛さなかったら 愛さなかったり 愛さず 愛しない].each do |surface|
      assert accepted?(surface, "愛する", "vs-s"), surface
    end
    { "察しない" => "察する", "達しなかった" => "達する", "属さない" => "属する", "属しない" => "属する" }.each do |surface, base|
      assert accepted?(surface, base, "vs-s"), surface
    end
    %w[愛します 愛した 愛して 愛される 愛させる 愛すれば 愛せず].each do |surface|
      assert accepted?(surface, "愛する", "vs-s"), surface
    end
    negative_past = Daidai.deinflect("愛さなかった").find { |form| form.term == "愛する" && form.matches_pos?([ "vs-s" ]) }
    assert_equal %w[-た negative], negative_past.inflections
  end

  # 察せられる is a cell of the vs-s paradigm, so the irregular check holds
  # "potential or passive" to it like any generated rule.
  def test_special_suru_verbs_accept_serareru
    %w[察せられる 察せられない 愛せられます].each do |surface|
      found = Daidai.deinflect(surface).any? { |c| c.term.end_with?("する") && c.matches_pos?(%w[vs-s]) }
      assert found, surface
    end
  end

  # A vs-c verb is the classical す form of a する verb (屈す beside 屈する).
  # Written with す it conjugates as a godan verb in modern Japanese.
  def test_classical_su_verbs_take_the_godan_forms
    %w[屈さない 屈した 屈して 屈せば 屈します].each { |surface| assert accepted?(surface, "屈す", "vs-c"), surface }
  end

  # The godan negative is read only after the kanji. In kana, ださない is 出す
  # and かさない is 貸す. する itself and the suru nouns never take it.
  def test_the_godan_negative_stays_with_special_suru_verbs_written_in_kanji
    refute accepted?("ださない", "だする", "vs-s")
    refute accepted?("かさない", "かする", "vs-s")
    refute accepted?("さない", "する", "vs-i")
    refute accepted?("勉強さない", "勉強", "vs")
    refute accepted?("着せる", "着する", "vs-s")
  end

  def test_honorific_imperatives_reach_their_irregular_base
    %w[くださる 下さる なさる 為さる いらっしゃる おっしゃる 仰る 仰有る ござる 御座る].each do |base|
      surface = "#{base.delete_suffix("る")}い"
      candidate = Daidai.deinflect(surface).find { |form| form.term == base && form.inflections == [ "imperative" ] }
      refute_nil candidate, surface
      assert candidate.matches_pos?([ "v5aru" ]), surface
    end
    refute(Daidai.deinflect("あい").any? { |form| form.term == "ある" && form.inflections == [ "imperative" ] })
  end

  def test_excludes_identity_and_dedupes
    results = Daidai.deinflect("読まなかった")

    refute(results.any? { |d| d.inflections.empty? }, "must not return the zero-transform identity")
    assert_equal results.size, results.uniq { |d| [ d.term, d.inflections ] }.size
  end

  def test_blank_input
    assert_empty Daidai.deinflect("")
    assert_empty Daidai.deinflect(nil)
  end

  def test_labels_name_the_grammar
    d = Daidai.deinflect("食べてる").find { |x| x.term == "食べる" }

    assert_equal %w[-いる -て], d.inflections
    assert_equal [ "ongoing or resulting state (-teiru)", "te-form" ], d.labels
  end

  def test_label_falls_back_to_the_name
    assert_equal "te-form", Daidai::Deinflector.label("-て")
    assert_equal "negative", Daidai::Deinflector.label("negative")
    assert_equal "future-rule", Daidai::Deinflector.label("future-rule")
  end

  def test_every_emitted_rule_name_has_a_curated_label
    names = Daidai::Deinflector.rules["transforms"].values.map { |t| t["name"] }.uniq
    uncurated = names.reject { |name| Daidai::Deinflector::LABELS.key?(name) }

    assert_empty uncurated, "rule names without a curated label: #{uncurated.inspect}"
  end

  def test_deinflections_are_frozen_and_share_nothing_with_the_input
    surface = +"食べた"
    candidates = Daidai.deinflect(surface)
    surface << "!"

    assert(candidates.all? { |candidate| candidate.frozen? && candidate.term.frozen? && candidate.inflections.frozen? })
    assert_equal %w[食べた], candidates.map(&:base_surface).uniq - %w[食べる]
  end

  def test_deinflection_to_s
    found = Daidai.deinflect("食べてる").find { |d| d.term == "食べる" }

    assert_equal "食べる [-いる, -て]", found.to_s
  end

  # Round-trip: the common plain forms Daidai conjugates should deinflect back to
  # the dictionary word, including the negative te-form (食べないで / 食べなくて) and
  # the negative imperative (食べるな), which daidai covers beyond Yomitan.
  def test_round_trip_plain_forms
    cases = { "食べる" => "v1", "書く" => "v5k", "飲む" => "v5m" }
    cases.each do |word, pos|
      Daidai.conjugate(word, pos).forms.each do |form|
        next if form.polite? || form.text == word

        terms = Daidai.deinflect(form.text).map(&:term)
        assert_includes terms, word, "#{form.text} (#{form.label}) should deinflect to #{word}"
      end
    end
  end

  # The obligation / prohibition constructions. Each strips only its helper and
  # hands the rest to a rule that already existed, so the chain shows the whole
  # derivation rather than a single opaque step.
  def test_obligation_via_provisional
    assert_equal %w[obligation -ば negative], chain("行かなければならない", "行く")
    assert_equal %w[obligation -ば negative], chain("行かなければなりません", "行く")
  end

  def test_obligation_via_te_form
    assert_equal %w[obligation negative], chain("行かなくてはいけない", "行く")
    assert_equal %w[obligation negative], chain("行かなくちゃいけない", "行く")
  end

  # The helper can be elided entirely and the obligation still reads.
  def test_obligation_with_the_helper_left_off
    assert_equal %w[obligation negative], chain("行かなくちゃ", "行く")
  end

  def test_obligation_via_to_and_neba
    assert_equal %w[obligation negative], chain("行かないといけない", "行く")
    assert_equal %w[obligation -ねば], chain("行かねばならない", "行く")
  end

  def test_obligation_reaches_irregular_verbs
    assert_equal %w[obligation -ば negative], chain("来なければならない", "来る")
    assert_equal %w[obligation -ば negative], chain("しなければならない", "する")
  end

  # Prohibition leaves the verb un-negated, which is what makes it the opposite
  # of obligation rather than another spelling of it.
  def test_prohibition
    assert_equal %w[prohibition -て], chain("食べてはいけない", "食べる")
    assert_equal %w[prohibition -て], chain("忘れてはならない", "忘れる")
  end

  def test_prohibition_after_a_voiced_te_form
    assert_equal %w[prohibition -て], chain("読んではいけない", "読む")
    assert_equal %w[prohibition -て], chain("遊んじゃだめ", "遊ぶ")
  end

  def test_obligation_and_prohibition_are_labelled_as_opposites
    assert_equal "obligation (must)", Daidai::Deinflector.label("obligation")
    assert_equal "prohibition (must not)", Daidai::Deinflector.label("prohibition")
  end

  # A shorter suffix shadows a longer one: てはいけない matches inside なくてはいけない
  # and てもいい inside なくてもいい, so both readings are reachable. Consumers pick by
  # chain length (Inflection.best), so the negated construction must come out
  # strictly shorter or the wrong label wins by accident.
  def shortest(surface, lemma)
    Daidai.deinflect(surface).select { |d| d.term == lemma }.min_by { |d| d.inflections.size }
  end

  def test_a_negated_construction_outranks_the_shorter_suffix_inside_it
    assert_equal "obligation", shortest("行かなくてはいけない", "行く").inflections.first
    assert_equal "obligation", shortest("行かなくちゃいけない", "行く").inflections.first
    assert_equal "exemption", shortest("行かなくてもいい", "行く").inflections.first
  end

  # The four-part set learners meet together: must / must not / may / need not.
  def test_permission
    assert_equal %w[permission -て], chain("行ってもいい", "行く")
    assert_equal %w[permission -て], chain("読んでもいい", "読む")
    assert_equal %w[permission -て], chain("食べてもかまわない", "食べる")
  end

  def test_exemption
    assert_equal %w[exemption negative], chain("行かなくてもいい", "行く")
    assert_equal %w[exemption negative], chain("食べなくてもいい", "食べる")
  end

  # The helper is an i-adjective, so gating on adj-i lets its own inflection
  # deinflect first and the construction still resolves in the past.
  def test_a_construction_still_resolves_when_its_helper_inflects
    assert_equal %w[-た obligation -ば negative], chain("行かなければならなかった", "行く")
    assert_equal %w[-た prohibition -て], chain("食べてはいけなかった", "食べる")
  end

  # The rest of the て-auxiliary family, alongside -おく and -しまう.
  def test_te_auxiliaries
    assert_equal %w[-てみる -て], chain("読んでみる", "読む")
    assert_equal %w[-てある -て], chain("置いてある", "置く")
    assert_equal %w[-ていく -て], chain("増えていく", "増える")
    assert_equal %w[-てくる -て], chain("増えてくる", "増える")
  end

  # conditionsIn is the AUXILIARY's own verb class, which is what lets the
  # auxiliary conjugate and the whole thing still reach the verb.
  def test_a_te_auxiliary_that_is_itself_inflected
    assert_equal %w[-た -てみる -て], chain("読んでみた", "読む")
    assert_equal %w[-たい -てみる -て], chain("読んでみたい", "読む")
  end

  def test_beki
    assert_equal %w[-べき], chain("行くべき", "行く")
    assert_equal %w[-べき], chain("食べるべき", "食べる")
    assert_equal %w[-べき], chain("すべき", "する")
  end

  # 連用形 suffixes with nothing to hand off to: one rule per verb class, derived
  # from -たい's rule set so the coverage is identical by construction.
  def test_simultaneous_action
    assert_equal %w[-ながら], chain("食べながら", "食べる")
    assert_equal %w[-ながら], chain("読みながら", "読む")
    assert_equal %w[-ながら], chain("しながら", "する")
    assert_equal %w[-ながら], chain("来ながら", "来る")
    assert_equal %w[-つつ], chain("読みつつ", "読む")
  end

  def test_easy_and_hard_to_do
    assert_equal %w[-やすい], chain("読みやすい", "読む")
    assert_equal %w[-やすい], chain("食べやすい", "食べる")
    assert_equal %w[-にくい], chain("読みにくい", "読む")
  end

  # They are i-adjectives, so they conjugate and the verb is still reachable.
  def test_easy_and_hard_to_do_when_themselves_inflected
    assert_equal %w[-た -やすい], chain("読みやすかった", "読む")
    assert_equal %w[negative -にくい], chain("書きにくくない", "書く")
  end

  # Aspectual compound verbs. The auxiliary is a verb, so conditionsIn is its own
  # class and it may conjugate; both the kana and kanji spellings are covered
  # because JMdict and real text use each.
  def test_aspectual_compound_verbs
    assert_equal %w[-始める], chain("読み始める", "読む")
    assert_equal %w[-はじめる], chain("読みはじめる", "読む")
    assert_equal %w[-続ける], chain("読み続ける", "読む")
    assert_equal %w[-終わる], chain("読み終わる", "読む")
  end

  def test_an_aspectual_auxiliary_that_is_itself_inflected
    assert_equal %w[-た -始める], chain("読み始めた", "読む")
  end

  # The benefactives: who the action is done for. Same handoff as -てみる, and safer
  # than a bare 連用形 suffix because the literal て is required.
  def test_benefactives
    assert_equal %w[-てあげる -て], chain("読んであげる", "読む")
    assert_equal %w[-てくれる -て], chain("読んでくれる", "読む")
    assert_equal %w[-てもらう -て], chain("読んでもらう", "読む")
    assert_equal %w[-ていただく -て], chain("教えていただく", "教える")
    assert_equal %w[-てくださる -て], chain("書いてくださる", "書く")
    assert_equal %w[-た -てもらう -て], chain("読んでもらった", "読む")
  end

  # 〜だす, 〜なおす and 〜きる are deliberately absent. Unlike begin/finish they
  # lexicalise, and the dictionary already carries them:
  # 見直す is "to review", not "to see again", and every 〜だす compound checked
  # (泣き出す, 降り出す, 言い出す, 走り出す, 笑い出す, 動き出す) is a JMdict entry already.
  # A rule would win nothing there while 出す as a main verb is everywhere: it read
  # 外に出す as に出す ("煮出す"). These stay the dictionary's job.
  def test_lexicalised_compounds_are_left_to_the_dictionary
    assert_nil chain("見直す", "見る")
    assert_nil chain("読み直す", "読む")
    assert_nil chain("泣き出す", "泣く")
  end

  # The commonest polite request there is. ください is くださる's irregular
  # imperative and does not conjugate further, so -てくださる never matched it.
  def test_polite_request
    assert_equal %w[-てください -て], chain("読んでください", "読む")
    assert_equal %w[-てください -て], chain("来てください", "来る")
    assert_equal %w[-てください -ないで], chain("食べないでください", "食べる")
  end

  # More 連用形 suffixes. Safe to add where the auxiliary is not also a common
  # standalone verb: 〜かける is not here for the same reason 〜だす is not, the
  # substring にかける strips to にる (煮る), a real word.
  def test_further_renyoukei_suffixes
    assert_equal %w[-がち], chain("忘れがち", "忘れる")
    assert_equal %w[-っぱなし], chain("出しっぱなし", "出す")
    assert_equal %w[-かねる], chain("分かりかねる", "分かる")
  end

  def test_kakeru_is_left_out_like_dasu
    assert_nil chain("気にかける", "にる")
    assert_nil chain("読みかける", "読む")
  end

  # ない and よい keep さ before そう and すぎる (Wiktionary, そう: "ない + -そう
  # becomes なさそう"), so the plain そう → い reading made なさい of them.
  def test_nai_and_yoi_take_sa_before_sou_and_sugiru
    { "なさそう" => %w[ない adj-i], "よさそう" => %w[よい adj-i], "良さそう" => %w[良い adj-i],
      "知らなさそう" => %w[知る v5r], "食べなさそう" => %w[食べる v1], "高くなさそう" => %w[高い adj-i],
      "なさすぎる" => %w[ない adj-i], "食べなさすぎる" => %w[食べる v1], "良さすぎる" => %w[良い adj-i] }.each do |surface, (base, pos)|
      assert accepted?(surface, base, pos), surface
    end
    assert_equal %w[-そう], shortest("よさそう", "よい").inflections
    assert_equal %w[-そう negative], shortest("知らなさそう", "知る").inflections
  end

  # The blunt negative imperative (Wiktionary, な: "行くな！ Don't go!") and the
  # casual imperative on the continuative (食べな), each one step from the verb.
  def test_negative_and_casual_imperative_na
    { "行くな" => %w[行く v5k-s], "食べるな" => %w[食べる v1], "するな" => %w[する vs-i], "来るな" => %w[来る vk],
      "急ぐな" => %w[急ぐ v5g], "死ぬな" => %w[死ぬ v5n] }.each do |surface, (base, pos)|
      assert_equal [ "imperative negative" ], shortest(surface, base)&.inflections, surface
      assert accepted?(surface, base, pos), surface
    end
    { "食べな" => %w[食べる v1], "行きな" => %w[行く v5k-s], "しな" => %w[する vs-i],
      "来な" => %w[来る vk] }.each do |surface, (base, pos)|
      assert_equal %w[-な], shortest(surface, base)&.inflections, surface
      assert accepted?(surface, base, pos), surface
    end
    assert_equal [ "negative imperative (-na)" ], Daidai.deinflect("行くな").find { _1.term == "行く" }.labels
    assert_equal [ "soft imperative (-na)" ], Daidai.deinflect("食べな").find { _1.term == "食べる" }.labels
    assert_equal %w[-な], shortest("見な", "見る")&.inflections
    { "みな" => "みる", "おかしな" => "おかす", "いな" => "いる", "よびな" => "よぶ" }.each do |surface, base|
      refute(Daidai.deinflect(surface).any? { _1.term == base && _1.inflections.include?("-な") }, surface)
    end
  end

  # な follows only a verb's dictionary form, so an adjective's な is not read as one.
  def test_negative_imperative_needs_a_verb_ending
    refute(Daidai.deinflect("きれいな").any? { _1.inflections == [ "imperative negative" ] })
  end

  # かねる is an ichidan verb (Wiktionary, 兼ねる: 負いかねます), so it conjugates
  # and the verb is still reached, as with -はじめる.
  def test_kaneru_conjugates_as_an_ichidan_verb
    assert_equal %w[-ます -かねる], chain("分かりかねます", "分かる")
    assert_equal %w[-た -かねる], chain("分かりかねた", "分かる")
    assert accepted?("いたしかねます", "いたす", "v5s")
  end

  # かねない is not the negative of "cannot": it says something unwelcome may
  # well happen (Wiktionary, 兼ねる: "Similar to かもしれない"), so it reads as
  # its own suffix, in its polite かねません too.
  def test_kanenai_is_might_well_not_the_negative_of_kaneru
    assert_equal %w[-かねない], shortest("言いかねない", "言う").inflections
    assert_equal %w[-た -かねない], shortest("起こりかねなかった", "起こる").inflections
    assert_equal %w[-かねない], shortest("なりかねません", "なる").inflections
    assert_equal [ "might well (-kanenai)" ], shortest("言いかねない", "言う").labels
  end

  # です after an i-adjective, or after ない and たい, which are i-adjectives too:
  # the polite form a learner meets first (高いです, 食べたいです).
  def test_desu_after_an_i_adjective
    { "高いです" => %w[高い adj-i], "高かったです" => %w[高い adj-i], "高くないです" => %w[高い adj-i],
      "食べないです" => %w[食べる v1], "食べなかったです" => %w[食べる v1], "食べたいです" => %w[食べる v1],
      "食べたかったです" => %w[食べる v1], "じゃないです" => %w[だ cop] }.each do |surface, (base, pos)|
      assert accepted?(surface, base, pos), surface
    end
    assert_equal %w[-ます], shortest("高いです", "高い").inflections
    assert_equal %w[-ます -た], shortest("高かったです", "高い").inflections
  end

  # The copula forms the conjugator generates read back to the copula.
  def test_copula_alternative_and_provisional_ba
    { "だったり" => %w[だ cop], "静かだったり" => %w[静か adj-na], "ならば" => %w[だ cop],
      "学生ならば" => %w[学生 n] }.each do |surface, (base, pos)|
      assert accepted?(surface, base, pos), surface
    end
  end

  # だろう and でしょう guess rather than will (Wikipedia, Japanese conjugation:
  # "Darō can be added to verbs and adjectives to form the modern tentative"),
  # so they are presumptive, never volitional, and so is an adjective's かろう.
  # でしょう is だろう made polite.
  def test_presumptive_darou_and_deshou
    { "だろう" => %w[だ cop], "でしょう" => %w[だ cop], "学生でしょう" => %w[学生 n], "静かだろう" => %w[静か adj-na],
      "会うだろう" => %w[会う v5u], "食べるでしょう" => %w[食べる v1], "来るだろう" => %w[来る vk],
      "会っただろう" => %w[会う v5u], "読んだでしょう" => %w[読む v5m], "会わないだろう" => %w[会う v5u],
      "高いでしょう" => %w[高い adj-i], "高かっただろう" => %w[高い adj-i],
      "静かだっただろう" => %w[静か adj-na] }.each do |surface, (base, pos)|
      assert accepted?(surface, base, pos), surface
    end
    assert_equal %w[presumptive], shortest("会うだろう", "会う").inflections
    assert_equal %w[-ます presumptive], shortest("会うでしょう", "会う").inflections
    assert_equal %w[presumptive -た], shortest("会っただろう", "会う").inflections
    assert_equal %w[presumptive], shortest("高かろう", "高い").inflections
    assert_equal [ "presumptive (-darou)" ], shortest("会うだろう", "会う").labels
  end

  # 〜ずに, "without doing" (Wiktionary, ず: "-ずに: without").
  def test_zu_ni
    { "食べずに" => %w[食べる v1], "行かずに" => %w[行く v5k-s], "せずに" => %w[する vs-i], "来ずに" => %w[来る vk],
      "読まずに" => %w[読む v5m], "愛さずに" => %w[愛する vs-s] }.each do |surface, (base, pos)|
      assert_equal %w[-ず], shortest(surface, base)&.inflections, surface
      assert accepted?(surface, base, pos), surface
    end
  end

  # The honorific verbs keep their irregular ます stem (くださいます) when they
  # follow another word, as auxiliaries or after で, and take the ませ
  # imperative (Wiktionary, ます: "only used with honorific verbs, e.g.
  # いらっしゃいませ, なさいませ, 下さいませ").
  def test_honorific_verbs_as_auxiliaries
    { "読んでくださいます" => %w[読む v5m], "読んでくださいました" => %w[読む v5m], "読んでくださいません" => %w[読む v5m],
      "待っていらっしゃる" => %w[待つ v5t], "待っていらっしゃいます" => %w[待つ v5t], "待ってらっしゃる" => %w[待つ v5t],
      "待っていらして" => %w[待つ v5t], "御座います" => %w[御座る v5aru], "でございます" => %w[でござる v5aru],
      "為さいます" => %w[為さる v5aru], "らっしゃいます" => %w[らっしゃる v5aru], "いらして" => %w[いらっしゃる v5aru],
      "いらした" => %w[いらっしゃる v5aru], "くださいませ" => %w[くださる v5aru], "いらっしゃいませ" => %w[いらっしゃる v5aru],
      "なさいませ" => %w[なさる v5aru], "帰りなさいませ" => %w[帰る v5r], "喜びなさった" => %w[喜ぶ v5b],
      "仕事なさる" => %w[仕事 vs] }.each do |surface, (base, pos)|
      assert accepted?(surface, base, pos), surface
    end
    assert_equal %w[-ていらっしゃる -て], shortest("待っていらっしゃる", "待つ").inflections
    refute accepted?("読みませ", "読む", "v5m")
  end

  # A そう, べき, がち or っぱなし form is a nominal (Wiktionary, べき: "Can be
  # followed by copula だ"), so it takes the copula, and そう and がち, being
  # na-adjectives, take に too.
  def test_nominal_suffixes_take_the_copula
    { "おいしそうです" => %w[おいしい adj-i], "降りそうだった" => %w[降る v5r], "おいしそうに" => %w[おいしい adj-i],
      "読むべきだ" => %w[読む v5m], "読むべきだった" => %w[読む v5m], "読むべきではない" => %w[読む v5m],
      "忘れがちだ" => %w[忘れる v1], "開けっぱなしだった" => %w[開ける v1] }.each do |surface, (base, pos)|
      assert accepted?(surface, base, pos), surface
    end
    refute accepted?("読むべきに", "読む", "v5m")
  end

  # A na-adjective takes すぎる on its bare stem, and そう on a stem of two
  # characters or more with a kanji. Its さ is left out.
  def test_na_adjectives_take_sugiru_and_sou
    { "静かすぎる" => %w[静か adj-na], "静か過ぎた" => %w[静か adj-na], "元気そう" => %w[元気 adj-na],
      "静かそう" => %w[静か adj-na], "便利そう" => %w[便利 adj-na], "元気そうだった" => %w[元気 adj-na] }.each do |surface, (base, pos)|
      assert accepted?(surface, base, pos), surface
    end
    %w[かんそう ありそう 楽そう].each do |surface|
      refute(Daidai.deinflect(surface).any? { _1.inflections == %w[-そう] && _1.word_classes == %w[adj-na] }, surface)
    end
    refute(Daidai.deinflect("けさ").any? { _1.term == "け" && _1.inflections == %w[-さ] })
  end

  # とる contracts ている (行っとる); どる is its voiced twin for でいる, as とく
  # and どく are for ておく and でおく.
  def test_voiced_toru_contraction
    assert_equal %w[-いる -て], chain("読んどる", "読む")
    assert_equal %w[-た -いる -て], chain("読んどった", "読む")
    assert accepted?("飲んどります", "飲む", "v5m")
  end

  # A helper in ません takes でした, so the polite past of each construction
  # resolves as the plain past does.
  def test_constructions_with_a_polite_past_helper
    assert_equal %w[-た obligation -ば negative], chain("行かなければなりませんでした", "行く")
    assert_equal %w[-た prohibition -て], chain("食べてはいけませんでした", "食べる")
  end

  # Permission and exemption also drop も (行っていい, 行かなくていい).
  def test_permission_and_exemption_without_mo
    assert_equal %w[permission -て], chain("行っていい", "行く")
    assert_equal %w[permission -て], chain("読んでいい", "読む")
    assert_equal %w[exemption negative], chain("行かなくていい", "行く")
  end

  # Wanting someone else to do something: ほしい after the て-form.
  def test_tehoshii
    assert_equal %w[-てほしい -て], chain("読んでほしい", "読む")
    assert_equal %w[-た -てほしい -て], chain("来てほしかった", "来る")
    assert_equal %w[-てほしい -ないで], chain("行かないでほしい", "行く")
    assert_equal [ "wanting someone to (-tehoshii)", "te-form" ], shortest("読んでほしい", "読む").labels
  end

  # である is the formal copula (Wiktionary, である: "the copula, with the same
  # function as だ"), not the resultant state of a て-form, and it conjugates as
  # ある does.
  def test_dearu_is_the_formal_copula
    assert_equal %w[-である], shortest("である", "だ").inflections
    assert_equal %w[-た -である copula], shortest("学生であった", "学生").inflections
    assert_equal %w[-ば -である copula], shortest("静かであれば", "静か").inflections
    assert_equal [ "formal copula (-dearu)" ], shortest("である", "だ").labels
  end

  # でない is the copula's negative without は, not the negative of でる (でいる).
  def test_negative_copula_without_wa
    { "でない" => %w[negative], "でなければ" => %w[-ば negative], "でなくて" => %w[-て negative] }.each do |surface, chain|
      assert_equal chain, shortest(surface, "だ").inflections, surface
    end
    assert accepted?("学生でなければ", "学生", "n")
  end

  # くれ is くれる's imperative, not its continuative (Wikipedia, Japanese
  # irregular verbs: "〜くれ rather than the expected ×くれろ"). Only the bare
  # verb and the て-form auxiliary take the rule: かくれ is still 隠れる's stem.
  def test_kure_is_the_imperative_of_kureru
    assert_equal %w[imperative], shortest("くれ", "くれる").inflections
    assert_equal %w[imperative -てくれる -て], shortest("読んでくれ", "読む").inflections
    assert_equal %w[imperative -てくれる -て], shortest("待ってくれ", "待つ").inflections
    refute(Daidai.deinflect("かくれ").any? { _1.term == "かくれる" && _1.inflections == %w[imperative] })
  end

  # Labels say what the grammar does. 食べないで is one negative te-form, not a
  # te-form after a negative; ている also names a state (知っている); ば is a conditional
  # wherever it appears; べき advises, which obligation (must) does not.
  def test_labels_that_name_the_grammar_not_the_shape
    assert_equal [ "negative te-form (-naide)" ], shortest("食べないで", "食べる").labels
    assert_equal [ "conditional contraction (-ya)", "conditional (-ba)" ], shortest("行きゃ", "行く").labels
    assert_equal [ "negative conditional (-neba)" ], shortest("行かねば", "行く").labels
    assert_equal [ "should (-beki)" ], shortest("行くべき", "行く").labels
    assert_equal [ "listing (-tari)" ], shortest("食べたり", "食べる").labels
    assert_equal [ "-te wa contraction (-cha)" ], shortest("食べちゃ", "食べる").labels
    assert_includes shortest("分かんない", "分かる").labels, "contracted (-n)"
  end
end
