# frozen_string_literal: true

require_relative "daidai/version"
require_relative "daidai/error"
require_relative "daidai/conjugator"
require_relative "daidai/sudachi"
require_relative "daidai/deinflector"

# Daidai (橙) — Japanese verb and adjective conjugation in pure Ruby.
#
# The conjugation knowledge comes from the JMdictDB tables developed by Jim
# Breen's EDRDG project (via jconj); Daidai ports the table-driven algorithm and
# exposes a small, app-friendly API. Named after the bitter orange, a sibling of
# sudachi and kabosu.
#
#   Daidai.conjugate("書く", "v5k").past.to_s  #=> "書いた"
#
#   Daidai.conjugatable?("n")   #=> false
#   Daidai.conjugatable?("v1")  #=> true
module Daidai
  class << self
    # Conjugate a dictionary-form word.
    #
    #   Daidai.conjugate("書く", "v5k")                 # kanji surface forms
    #   Daidai.conjugate("書く", "v5k", reading: "かく")  # + the kana of each form
    #   Daidai.conjugate("する", "vs-i")                # kana word (is its own reading)
    #
    # `word` is the dictionary form (kanji surface or kana). `pos` is a JMdict
    # part-of-speech code ("v5k", "adj-i", …) or an array of them; the first
    # conjugatable one wins. `reading` fills in each form's kana. The kanji
    # forms need none, since conjugation rewrites only the okurigana, except for
    # a vs-s verb: its reading decides whether the サ変 or the godan forms come
    # first (察しない for さっする, 愛さない for あいする or no reading). Returns a
    # Daidai::Word, or nil when nothing is conjugatable. To conjugate a word whose part of
    # speech you don't know, or an inflected one, see Daidai::Sudachi.
    def conjugate(word, pos, reading: nil)
      return nil if word.nil? || word.to_s.empty?

      kanji = word.match?(/\p{Han}/) ? word : nil
      reading ||= kanji ? nil : word
      Conjugator.conjugate(kanji: kanji, reading: reading, pos: pos)
    end

    # Whether `pos` (a code or array of codes) describes a conjugatable word.
    def conjugatable?(pos)
      Conjugator.conjugatable?(pos)
    end

    # Deinflect an inflected surface form back to its dictionary form(s), naming
    # each inflection along the way (the inverse of #conjugate):
    #
    #   # each result has a `term` and its named `inflections` (surface -> dictionary):
    #   Daidai.deinflect("食べてる")    # includes #<Daidai::Deinflection 食べる [-いる, -て]>
    #   Daidai.deinflect("読まなかった") # includes #<Daidai::Deinflection 読む [-た, negative]>
    #
    # Returns every candidate the rules can reach (each a Daidai::Deinflection);
    # the rules are string-based and dictionary-free, so many candidates are not
    # real words. A caller with a dictionary looks up each `term`; one without can
    # keep only `dictionary_form?` candidates. Pure and offline.
    def deinflect(text)
      return [] if text.nil? || text.to_s.empty?

      Deinflector.deinflect(text)
    end
  end
end
