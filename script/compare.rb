# frozen_string_literal: true

# Asks daidai, Yomitan and 10ten Japanese Reader the same question of the same
# surfaces: does this surface reach this dictionary form, in this class? The
# engines name their inflections and word types differently, so only the lemma
# and a coarse class (v1, v5, vk, vs, vz, adj-i) are compared. `rake
# references:compare` fetches the peers at their pinned commits and runs this;
# script/peers.mjs runs them.
#
#   ruby -Ilib script/compare.rb YOMITAN_DIR TENTEN_DIR [COMMON_TSV]
#
# Prints a table per reference and bucket, how many surfaces only one engine
# gets right or wrong, and, given a list of common words (text, JMdict codes),
# how many of those headwords each engine reads as another of them. The full
# lists go to tmp/peers/compare/.
require "daidai"
require "fileutils"
require "json"
require "open3"
require_relative "../test/support/references"

module Compare
  ENGINES = %w[daidai Yomitan 10ten].freeze
  OUT = File.expand_path("../tmp/peers/compare", __dir__)

  # Classes only daidai models: a na-adjective and the copula conjugate
  # through だ, which neither peer deinflects. Left out of the totals.
  DAIDAI_ONLY = %w[adj-na cop].freeze
  DAIDAI_CLASSES = { "v1" => "v1", "v5" => "v5", "vk" => "vk", "vs" => "vs", "vs-s" => "vs", "vs-noun" => "vs",
                     "vz" => "vz", "adj-i" => "adj-i", "adj-na" => "adj-na", "copula" => "cop" }.freeze

  # One question: `surface` should (or, with reach false, should not) reach
  # one of `lemmas` in one of `classes` (nil: any class).
  Case = Data.define(:reference, :bucket, :detail, :surface, :lemmas, :classes, :reach)

  module_function

  # A JMdict code as the coarse class every engine can name.
  def coarse(code)
    case code.to_s
    when /\Av1/ then "v1"
    when /\Av[45]/, "vs-c" then "v5"
    when "vk", "vz", "adj-na", "cop" then code
    when "vs", "vs-i", "vs-s" then "vs"
    when "adj-i", "adj-ix" then "adj-i"
    end
  end

  # A noun that takes する is its own lemma to daidai and 10ten and the する
  # verb to Yomitan, so either counts.
  def lemmas(lemma, codes) = codes.include?("vs") ? [ lemma, "#{lemma}する" ] : [ lemma ]

  def classes(codes) = codes.filter_map { coarse(_1) }.uniq

  def junimorph_cases
    pos = References.rows("junimorph_pos.tsv").to_h { |lemma, codes| [ lemma, codes.split(",") ] }
    References.rows("junimorph.tsv").filter_map do |lemma, form, features|
      next if form == lemma

      heads = lemma == "する" ? %w[し さ せ す で] : [ lemma[0] ]
      kind = if heads.include?(form[0]) then "regular"
             elsif form.match?(/\A[おご御]/) && heads.include?(form[1]) then "honorific"
             else next
             end
      bundle = (features.split(";") - %w[V PRS IPFV PST PFV 1 3]).join(";")
      Case.new("J-UniMorph", kind, "#{kind} #{bundle.empty? ? "plain" : bundle}", form,
               lemmas(lemma, pos[lemma]), classes(pos[lemma]), true)
    end
  end

  # Every form daidai's conjugator writes for the words, so this reference
  # favours daidai: it asks whether a peer reads what daidai writes.
  def words_cases
    References.words.flat_map do |text, code, _reading|
      word = Daidai.conjugate(text, code) or next []
      word.forms.reject { _1.text == text }.uniq(&:text).map do |form|
        Case.new("words.tsv", code, "#{code} #{References.form_key(form)}", form.text,
                 lemmas(text, [ code ]), [ coarse(code) ], true)
      end
    end
  end

  def yomitan_cases
    References.rows("yomitan.tsv").filter_map do |category, valid, source, term, rule, _reasons|
      next if valid == "true" && source == term

      Case.new("Yomitan cases", valid == "true" ? category : "#{category} (must not reach)", category, source,
               [ term ], coarse(rule) && [ coarse(rule) ], valid == "true")
    end
  end

  def tenten_cases
    References.rows("tenten.tsv").filter_map do |title, source, term, must_not_reach|
      next if must_not_reach == "false" && source == term

      Case.new("10ten cases", must_not_reach == "true" ? "must not reach" : "must reach", title, source,
               [ term ], nil, must_not_reach == "false")
    end
  end

  # { term => coarse classes, or nil for any class } for each engine, by surface.
  def answers(surfaces, yomitan_dir, tenten_dir)
    out, status = Open3.capture2("bun", File.join(__dir__, "peers.mjs"), yomitan_dir, tenten_dir,
                                 stdin_data: "#{surfaces.join("\n")}\n")
    abort "script/peers.mjs failed" unless status.success?
    peers = out.each_line.to_h do |line|
      surface, *engines = JSON.parse(line)
      [ surface, engines.map { |reached| reached.to_h { |term, classes| [ term, classes ] } } ]
    end
    surfaces.to_h { |surface| [ surface, [ daidai(surface), *peers.fetch(surface) ] ] }
  end

  def daidai(surface)
    Daidai.deinflect(surface).select(&:dictionary_form?).each_with_object({ surface => nil }) do |c, reached|
      next if reached.key?(c.term) && reached[c.term].nil?

      classes = c.word_classes.filter_map { DAIDAI_CLASSES[_1] }
      reached[c.term] = (reached.fetch(c.term, nil) || []) | classes unless classes.empty?
    end
  end

  def reached?(reached, kase)
    kase.lemmas.any? do |lemma|
      next false unless reached.key?(lemma)

      classes = reached[lemma]
      kase.classes.nil? || classes.nil? || classes.intersect?(kase.classes)
    end
  end

  def report(cases, answers)
    results = cases.map { |kase| [ kase, answers[kase.surface].map { reached?(_1, kase) == kase.reach } ] }
    puts "Same surfaces, three engines: how many each answers as the reference does (reaches the lemma in"
    puts "its coarse class; for a must-not case, does not). #{DAIDAI_ONLY.join(" and ")} are classes only daidai"
    puts "models and are left out of the totals.\n\n"
    table(results)
    exclusive(results)
    FileUtils.mkdir_p(OUT)
    File.write(File.join(OUT, "buckets.tsv"), bucket_lines(results, &:detail).join("\n"))
  end

  def table(results)
    line = ->(label, *cells) { label.ljust(62) + cells.map { _1.to_s.rjust(8) }.join }
    row = ->(label, rs) { line.call(label, rs.size, *counts(rs)) }
    puts line.call("reference / bucket", "cases", *ENGINES)
    results.group_by { _1.first.reference }.each do |reference, rs|
      puts row.call("#{reference} (total)", rs.reject { DAIDAI_ONLY.include?(_1.first.bucket) })
      rs.group_by { _1.first.bucket }.each { |bucket, bs| puts row.call("  #{bucket}", bs) }
    end
    puts
  end

  def counts(results) = ENGINES.each_index.map { |i| results.count { _2[i] } }

  def bucket_lines(results, &key)
    results.group_by { [ _1.first.reference, key.call(_1.first) ] }.map do |(reference, bucket), rs|
      [ reference, bucket, rs.size, *counts(rs) ].join("\t")
    end
  end

  # The surfaces exactly one engine answers right, and exactly one wrong.
  def exclusive(results)
    ENGINES.each_with_index do |engine, i|
      only_right = results.select { |_, ok| ok[i] && ok.count(true) == 1 }
      only_wrong = results.select { |_, ok| !ok[i] && ok.count(false) == 1 }
      { "only #{engine} right" => only_right, "only #{engine} wrong" => only_wrong }.each do |title, rs|
        write_cases(title, rs)
        puts "#{title}: #{rs.size}"
        rs.group_by { _1.first.reference }.each do |reference, group|
          examples = group.first(8).map { |kase, _| "#{kase.surface}→#{kase.lemmas.first}" }
          puts "  #{reference} #{group.size}: #{examples.join(", ")}"
        end
      end
    end
    puts
  end

  def write_cases(title, results)
    FileUtils.mkdir_p(OUT)
    File.write(File.join(OUT, "#{title.tr(" ", "-")}.tsv"), results.map do |kase, _|
      [ kase.reference, kase.detail, kase.surface, kase.lemmas.first, kase.classes&.join(","), kase.reach ].join("\t")
    end.join("\n"))
  end

  # Each headword of `common` read as another headword of it, in that word's
  # class: もらう as 盛る's historical volitional. A derivation such as 生まれる
  # from 生む counts too, so this measures collisions, not errors; the
  # difference between engines is what to read.
  def readings(common, answers)
    words = common.each_with_object({}) do |(text, codes), index|
      index["#{text}する"] = [ text, [ "vs" ] ] if codes.include?("vs")
    end
    common.each do |text, codes|
      cs = classes(codes) - DAIDAI_ONLY
      words[text] = [ text, cs ] if cs.any?
    end
    found = ENGINES.each_index.map do |i|
      common.keys.flat_map do |surface|
        answers[surface][i].filter_map do |term, classes|
          word, cs = words[term]
          next if word.nil? || [ surface, "#{surface}する" ].include?(word) || surface == "#{word}する"
          next unless classes.nil? || classes.intersect?(cs)

          "#{surface}\t#{word}"
        end.uniq
      end
    end
    puts "Headwords of the word list read as another of them (#{common.size} headwords):"
    ENGINES.each_with_index do |engine, i|
      only = found[i] - found.values_at(*(ENGINES.each_index.to_a - [ i ])).flatten
      File.write(File.join(OUT, "readings-#{engine}.tsv"), found[i].join("\n"))
      headwords = found[i].map { _1.split("\t").first }.uniq.size
      puts "  #{engine}: #{headwords} headwords, #{found[i].size} readings, #{only.size} no other engine makes, " \
           "e.g. #{only.first(6).map { _1.sub("\t", "→") }.join(", ")}"
    end
  end

  def run(yomitan_dir, tenten_dir, common_path)
    cases = junimorph_cases + words_cases + yomitan_cases + tenten_cases
    common = common_path && File.exist?(common_path) ? load_common(common_path) : {}
    answers = answers((cases.map(&:surface) + common.keys).uniq, yomitan_dir, tenten_dir)
    report(cases, answers)
    return readings(common, answers) if common.any?

    puts "No common-word list at #{common_path.inspect}: skipping the wrong readings."
  end

  # { text => JMdict codes } from a TSV of text and comma-separated codes.
  def load_common(path)
    File.readlines(path, chomp: true).grep_v(/\A(#|\z)/).each_with_object(Hash.new { |h, k| h[k] = [] }) do |line, out|
      text, codes = line.split("\t")
      out[text] |= codes.to_s.split(",")
    end
  end
end

Compare.run(*ARGV.first(3)) if $PROGRAM_NAME == __FILE__
