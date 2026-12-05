# frozen_string_literal: true

# Prints every deinflection and conjugation daidai gives for the words and
# cases under test/references/, one JSON line each, using only the API every
# release has had. `rake snapshot BASE=<checkout>` runs it against two lib
# directories and compares the output by key.
require "daidai"
require "json"

dir = File.expand_path("../test/references", __dir__)
rows = ->(file) { File.readlines(File.join(dir, file), chomp: true).grep_v(/\A(#|\z)/).map { _1.split("\t", -1) } }
words = rows.call("words.tsv")
# Every class words.tsv names, so a candidate records which of them it is a
# form of: matches_pos? is where the irregular-class checks act, and a change
# there leaves term and chain untouched.
# Each class is asked only of candidates of its own kind (v5k-s of a v5
# candidate), as matches_pos? answers false for any other.
codes = words.map { _2 }.uniq.sort.group_by { |code| code[/\Av5|\Av1|\Avs|\Aadj-i|\Avk|\Avz/] }

surfaces = []
words.each do |text, code, _reading|
  word = Daidai.conjugate(text, code) or next
  forms = word.map { |form| [ form.name, form.negative, form.polite, form.text ] }
  puts JSON.generate([ "conjugate", "#{text} #{code}", forms ])
  surfaces.concat(forms.map(&:last))
end
surfaces.concat(rows.call("yomitan.tsv").map { _1[2] })
surfaces.concat(rows.call("tenten.tsv").map { _1[1] })
surfaces.concat(rows.call("junimorph.tsv").map { _1[1] })

surfaces.uniq.each do |surface|
  candidates = Daidai.deinflect(surface).map do |c|
    asked = c.word_classes.flat_map { codes.fetch(_1, []) } + codes.fetch(nil, [])
    matches = c.dictionary_form? ? asked.select { c.matches_pos?([ _1 ]) }.sort : []
    [ c.term, c.inflections, c.word_classes, matches ]
  end
  puts JSON.generate([ "deinflect", surface, candidates.sort_by(&:to_s) ])
end
