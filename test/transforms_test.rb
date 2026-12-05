# frozen_string_literal: true

require "test_helper"

class TransformsTest < Minitest::Test
  def test_an_anchor_upstream_no_longer_has_fails_the_merge
    upstream = JSON.parse(File.read(Daidai::Transforms::FILE))
    upstream["transforms"]["-ず"]["rules"].reject! { _1["inflected"] == "さず" }

    error = assert_raises(Daidai::Error) { Daidai::Transforms.merge(upstream) }
    assert_includes error.message, "さず"
  end
end
