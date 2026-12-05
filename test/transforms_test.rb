# frozen_string_literal: true

require "test_helper"

class TransformsTest < Minitest::Test
  def test_rules_export_yomitans_and_daidais_together
    rules = JSON.parse(JSON.generate(Daidai::Deinflector.rules))

    assert_includes rules["transforms"].keys, "-ば"
    assert_includes rules["transforms"].keys, "obligation"
    assert_includes rules["conditions"]["v"]["subConditions"], "vs-s"
    assert_predicate Daidai::Deinflector.rules, :frozen?
  end

  def test_an_anchor_upstream_no_longer_has_fails_the_merge
    upstream = JSON.parse(File.read(Daidai::Transforms::FILE))
    upstream["transforms"]["-ず"]["rules"].reject! { _1["inflected"] == "さず" }

    error = assert_raises(Daidai::Error) { Daidai::Transforms.merge(upstream) }
    assert_includes error.message, "さず"
  end

  def test_a_godan_u_verb_is_not_read_as_a_historical_volitional
    { "もらう" => "もる", "しまう" => "しむ", "つかう" => "つく", "向かう" => "向く" }.each do |surface, term|
      misread = Daidai.deinflect(surface).select { _1.term == term && _1.matches_pos?(%w[v5]) }

      assert_empty misread, "#{surface} read as #{term}"
    end
    assert(Daidai.deinflect("思はう").any? { _1.term == "思う" && _1.inflections == %w[volitional] })
    assert(Daidai.deinflect("買はう").any? { _1.term == "買う" && _1.matches_pos?(%w[v5]) })
  end

  # Daidai::Deinflector.rules hands the gate on, for a transformer elsewhere.
  def test_a_kanji_stem_rule_carries_its_gate
    rule = Daidai::Deinflector.rules["transforms"]["-そう"]["rules"].find { _1["inflected"] == "そう" && _1["deinflected"] == "" }

    assert_equal "kanji", rule["stem"]
    assert_nil Daidai::Deinflector.rules["transforms"]["-た"]["rules"].first["stem"]
  end

  # The prefix rules wait for a condition, so a transformer elsewhere can tell
  # them from suffix rules and gate them the same way.
  def test_prefix_rules_wait_for_their_suffix
    rules = Daidai::Deinflector.rules["transforms"]["お〜"]["rules"]

    assert(rules.all? { _1["type"] == "prefix" && _1["conditionsIn"].all? { |c| c.start_with?("o-") } })
  end

  def test_withdrawing_a_rule_upstream_no_longer_has_fails_the_merge
    upstream = JSON.parse(File.read(Daidai::Transforms::FILE))
    upstream["transforms"]["volitional"]["rules"].reject! { _1["inflected"] == "らう" }

    error = assert_raises(Daidai::Error) { Daidai::Transforms.merge(upstream) }
    assert_includes error.message, "らう"
  end
end
