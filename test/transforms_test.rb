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
    refute(Daidai.deinflect("もらう").any? { _1.term == "もる" })
    assert(Daidai.deinflect("思はう").any? { _1.term == "思う" && _1.inflections == %w[volitional] })
  end

  def test_withdrawing_a_rule_upstream_no_longer_has_fails_the_merge
    upstream = JSON.parse(File.read(Daidai::Transforms::FILE))
    upstream["transforms"]["volitional"]["rules"].reject! { _1["inflected"] == "らう" }

    error = assert_raises(Daidai::Error) { Daidai::Transforms.merge(upstream) }
    assert_includes error.message, "らう"
  end
end
