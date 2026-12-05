# frozen_string_literal: true

# Analyzer agreement: the lemma Sudachi gives each J-UniMorph form, through
# Daidai::Sudachi#resolve and kabosu, against J-UniMorph's lemma and against
# whether daidai's deinflection reaches it (in one of the lemma's JMdict
# classes). Neither analyzer is ground truth, so this prints disagreements to
# read, not a ledger. kabosu is a development gem, not a dependency of daidai.
#
#   rake references:sudachi
require "daidai"
require_relative "compare"

# Ruby tries the rescued classes in order, so a missing kabosu matches
# LoadError before Kabosu:: is looked up.
begin
  require "kabosu"
  tokenizer = Kabosu::Dictionary.new(system_dict: Kabosu::Dictionary.path).tokenizer(mode: :c)
rescue LoadError, Kabosu::Error, Kabosu::DictManager::DictNotFound => e
  puts "Skipping the Sudachi agreement: kabosu or its dictionary is not available (#{e.class}: #{e.message})."
  exit
end

sudachi = Daidai::Sudachi.new(tokenizer)
pos = References.rows("junimorph_pos.tsv").to_h { |lemma, codes| [ lemma, codes.split(",") ] }
groups = Hash.new { |h, k| h[k] = Hash.new { |g, bundle| g[bundle] = [] } }
cases = Compare.junimorph_cases
cases.each do |kase|
  lemma = kase.lemmas.first
  resolved = sudachi.resolve(kase.surface)&.word
  daidai = Daidai.deinflect(kase.surface).any? do |c|
    c.term == lemma && c.dictionary_form? && c.matches_pos?(pos[lemma])
  end
  verdict = case [ resolved == lemma, daidai ]
            when [ true, true ] then "both"
            when [ true, false ] then "only Sudachi"
            when [ false, true ] then "only daidai"
            else "neither"
            end
  groups[verdict][kase.detail] << "#{kase.surface}→#{resolved || "-"}"
end

puts "J-UniMorph forms (#{cases.size}) whose lemma Sudachi (mode C) and daidai each reach:"
[ "both", "only Sudachi", "only daidai", "neither" ].each do |verdict|
  puts "  #{verdict}: #{groups[verdict].values.sum(&:size)}"
end
[ "only Sudachi", "only daidai", "neither" ].each do |verdict|
  puts "\n#{verdict}, by J-UniMorph bundle (form→Sudachi's lemma):"
  groups[verdict].sort_by { -_2.size }.each do |bundle, forms|
    puts "  #{bundle} #{forms.size}: #{forms.first(5).join(", ")}"
  end
end
