# frozen_string_literal: true

# Prints every deinflection and conjugation daidai gives for the words and
# cases under test/references/, one line each, using only the API every
# release has had. `rake snapshot BASE=<checkout>` runs it against two lib
# directories and diffs the output.
require "daidai"
require "json"

dir = File.expand_path("../test/references", __dir__)
rows = ->(file) { File.readlines(File.join(dir, file), chomp: true).grep_v(/\A(#|\z)/).map { _1.split("\t", -1) } }

surfaces = []
rows.call("words.tsv").each do |text, code, _reading|
  word = Daidai.conjugate(text, code) or next
  forms = word.map { |form| [ form.name, form.negative, form.polite, form.text ] }
  puts JSON.generate([ "conjugate", text, code, forms ])
  surfaces.concat(forms.map(&:last))
end
surfaces.concat(rows.call("yomitan.tsv").map { _1[2] })
surfaces.concat(rows.call("tenten.tsv").map { _1[1] })
surfaces.concat(rows.call("junimorph.tsv").map { _1[1] })

surfaces.uniq.each do |surface|
  candidates = Daidai.deinflect(surface).map { |c| [ c.term, c.inflections, c.word_classes, c.dictionary_form? ] }
  puts JSON.generate([ "deinflect", surface, candidates ])
end
