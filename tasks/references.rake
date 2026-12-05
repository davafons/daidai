# frozen_string_literal: true

# Maintainer-only: fetch the outside test cases under test/references/ from the
# pinned upstream commits (Yomitan's is YOMITAN_COMMIT, in the Rakefile). Bump
# a commit, run the task, then review the diff of the case files and of the
# ledgers that UPDATE_REFERENCES=1 rake test rewrites.
REFERENCES_DIR = "test/references"
TENTEN_COMMIT = "0a8ab6b38262f9c3cc1bf30c28b094cf499c46f5"
JUNIMORPH_COMMIT = "e349905eb318471a3ddafd3faf9b3f96c227d425"
# kaikki.org's pages are not dated: each holds wiktextract's latest extraction
# of English Wiktionary, so wiktionary.tsv records the day it was read and each
# download's sha256.
KAIKKI = "https://kaikki.org/dictionary/Japanese"
KAIKKI_FILES = %w[verb adj].to_h { [ _1, "#{KAIKKI}/pos-#{_1}/kaikki.org-dictionary-Japanese-by-pos-#{_1}.jsonl" ] }
YOMITAN_CASE = /\{term:\s'([^']*)',\s*source:\s'([^']*)',\s*rule:\s(?:'([^']*)'|null),\s*reasons:\s(\[[^\]]*\]|null)\}/x

namespace :references do
  def fetch(url)
    require "open-uri"
    URI.parse(url).open(&:read).force_encoding(Encoding::UTF_8)
  end

  def write_cases(file, source, columns, rows)
    File.open(File.join(REFERENCES_DIR, file), "w") do |out|
      out.puts "# #{source}"
      out.puts "# #{columns.join("\t")}"
      rows.each { |row| out.puts row.join("\t") }
    end
    puts "#{file}: #{rows.size} cases"
  end

  # Each case of Yomitan's testLanguageTransformer table, with its reasons as
  # transform ids in dictionary-to-surface order: "null" when the case names
  # none, empty when the surface is the term itself.
  def yomitan_cases(source)
    category = valid = nil
    source.each_line.filter_map do |line|
      category = Regexp.last_match(1) if line =~ /category: '(.*)',/
      valid = Regexp.last_match(1) if line =~ /valid: (true|false)/
      next unless line =~ YOMITAN_CASE

      term, surface, rule, reasons = Regexp.last_match.captures
      reasons = reasons == "null" ? "null" : reasons.scan(/'([^']*)'/).flatten.join(",")
      [ category, valid, surface, term, rule.to_s, reasons ]
    end
  end

  # The surface and dictionary form of each case in 10ten's deinflect.test.ts.
  # Its reason names and word-type bits are its own vocabulary, so only "does
  # this surface reach this word" is kept.
  def tenten_cases(source)
    source.split(/^  it\(/).drop(1).flat_map do |block|
      title = block[/\A\s*['"]([^'"]+)['"]/, 1]
      names = block[/for \(const \[([^\]]+)\] of cases\)/, 1]&.split(/,\s*/) || []
      fixed = block[/candidate\.word ===? '([^']+)'/, 1]
      negative = block.include?("toBeUndefined")
      pairs = block.lines.drop(1).filter_map do |line|
        if line =~ /^\s*\['([^']+)'(?:,\s*'([^']+)')?/
          a, b = Regexp.last_match.captures
          names.first == "plain" ? [ b, a ] : [ a, b || fixed ]
        elsif fixed && (line =~ /^\s*'([^']+)',/ || line =~ /deinflect\('([^']+)'\)/)
          [ Regexp.last_match(1), fixed ]
        end
      end
      pairs.uniq.select(&:all?).map { |surface, plain| [ title, surface, plain, negative ] }
    end
  end

  desc "Fetch Yomitan's, 10ten's and J-UniMorph's cases from their pinned commits, and Wiktionary's tables"
  task :refresh do
    yomitan = "https://raw.githubusercontent.com/yomidevs/yomitan/#{YOMITAN_COMMIT}/test/language/japanese-transforms.test.js"
    write_cases "yomitan.tsv", "Yomitan test/language/japanese-transforms.test.js at #{YOMITAN_COMMIT} (GPL-3.0)",
                %w[category valid source term rule reasons], yomitan_cases(fetch(yomitan))

    tenten = "https://raw.githubusercontent.com/birchill/10ten-ja-reader/#{TENTEN_COMMIT}/src/background/deinflect.test.ts"
    write_cases "tenten.tsv", "10ten Japanese Reader src/background/deinflect.test.ts at #{TENTEN_COMMIT} (GPL-3.0)",
                %w[test source term must_not_reach], tenten_cases(fetch(tenten))

    junimorph = fetch("https://raw.githubusercontent.com/cl-tohoku/J-UniMorph/#{JUNIMORPH_COMMIT}/jpn")
    File.write(File.join(REFERENCES_DIR, "junimorph.tsv"), junimorph)
    puts "junimorph.tsv: #{junimorph.lines.size} forms"

    Rake::Task["references:wiktionary"].invoke
  end

  # Whether a Wiktionary headword template is the entry daidai's class
  # conjugates: 来る is both kuru (vk) and the archaic godan きたる.
  def wiktionary_head?(code, head)
    name = head["name"]
    args = head["args"]
    case code
    when "vs" then name == "ja-verb-suru" || (name == "ja-verb" && args["type"] == "suru")
    when "vs-s", "vs-i" then name == "ja-verb" && args["type"] == "suru"
    when "vk" then name == "ja-verb" && args["type"] == "kuru"
    when /\Av5/ then name == "ja-verb" && %w[1 1s].include?(args["type"])
    when "adj-ix" then name == "ja-adj" && args["infl"] == "is"
    when "cop" then name == "ja-pos" && args["1"] == "aux"
    end
  end

  # An entry's modern conjugation table: its first, unless that is the
  # classical (ja-conj-bungo) or the extended one (ja-conj-ex, whose ruby
  # wiktextract runs into the forms: 来こない).
  def wiktionary_table(forms)
    start = forms.index { _1["tags"] == [ "table-tags" ] } or return []
    stop = forms.each_index.find { |i| i > start && forms[i]["tags"] == [ "table-tags" ] } || forms.size
    rows = forms[(start + 1)...stop]
    return [] if rows.any? { _1["tags"]&.include?("inflection-template") && _1["form"].start_with?("ja-conj-") }

    rows.select { _1["source"] && _1["tags"] && _1["form"].match?(/\A[\p{Han}\p{Hiragana}\p{Katakana}ー々]+\z/) }
  end

  desc "Re-read wiktionary.tsv's lemmas' conjugation tables from kaikki.org's current extraction of Wiktionary"
  task :wiktionary do
    require "digest"
    require "fileutils"
    require "json"

    path = File.join(REFERENCES_DIR, "wiktionary.tsv")
    lemmas = File.readlines(path, chomp: true).grep_v(/\A(#|\z)/).map { _1.split("\t").first(2) }.uniq
    wanted = lemmas.group_by(&:first)
    FileUtils.mkdir_p("tmp/kaikki")
    sums = KAIKKI_FILES.map do |pos, url|
      sh "curl", "-fsSL", "-o", "tmp/kaikki/#{pos}.jsonl", url
      "#{url} sha256 #{Digest::SHA256.file("tmp/kaikki/#{pos}.jsonl").hexdigest}"
    end
    tables = Hash.new { |h, k| h[k] = [] }
    KAIKKI_FILES.each_key do |pos|
      File.foreach("tmp/kaikki/#{pos}.jsonl") do |line|
        entry = JSON.parse(line)
        wanted.fetch(entry["word"], []).each do |lemma, code|
          next unless (entry["head_templates"] || []).any? { wiktionary_head?(code, _1) }

          tables[[ lemma, code ]].concat(wiktionary_table(entry["forms"] || []))
        end
      end
    end
    extraction = fetch("#{KAIKKI}/index.html")[/\d{4}-\d\d-\d\d from the enwiktionary dump dated \d{4}-\d\d-\d\d/]
    File.open(path, "w") do |out|
      out.puts "# Wiktionary's conjugation tables (CC BY-SA 4.0) as wiktextract extracts them, from kaikki.org"
      out.puts "# (extracted #{extraction}), read on #{Time.now.utc.strftime("%F")}:"
      sums.each { out.puts "#   #{_1}" }
      out.puts "# Lemmas, by JMdict class (EDRDG, CC BY-SA 4.0): words.tsv's words with a table, then JMdict's"
      out.puts "# common writings, then the rest, up to 40 a class. `rake references:wiktionary` keeps the lemmas."
      out.puts "# lemma\tclass\tform\ttags"
      lemmas.each do |key|
        rows = tables[key].map { [ _1["form"], _1["tags"].sort.join(",") ] }.uniq
        warn "No Wiktionary table for #{key.join(" ")}" if rows.empty?
        rows.each { |form, tags| out.puts [ *key, form, tags ].join("\t") }
      end
    end
    puts "wiktionary.tsv: #{lemmas.size} lemmas"
  end

  # Yomitan's LanguageTransformer and Japanese transforms, and 10ten's
  # deinflect.ts, at the pinned commits, under tmp/peers/. Each file is read as
  # published but for its one import outside these files, which the runner has
  # no use for: Yomitan's logger and 10ten's katakana-to-hiragana helper.
  def fetch_peers
    yomitan = "tmp/peers/yomitan-#{YOMITAN_COMMIT}"
    tenten = "tmp/peers/tenten-#{TENTEN_COMMIT}"
    yomitan_raw = "https://raw.githubusercontent.com/yomidevs/yomitan/#{YOMITAN_COMMIT}"
    tenten_raw = "https://raw.githubusercontent.com/birchill/10ten-ja-reader/#{TENTEN_COMMIT}"
    fetch_peer(yomitan, "ext/js/language/language-transformer.js", yomitan_raw,
               "import {log} from '../core/log.js';" => "const log = {warn() {}};")
    fetch_peer(yomitan, "ext/js/language/language-transforms.js", yomitan_raw)
    fetch_peer(yomitan, "ext/js/language/ja/japanese-transforms.js", yomitan_raw)
    fetch_peer(tenten, "deinflect.ts", "#{tenten_raw}/src/background",
               "import { kanaToHiragana } from '@birchill/normal-jp';" =>
                 "const kanaToHiragana = (text: string) => text.replace(/[\\u30a1-\\u30f6]/g, " \
                 "(c) => String.fromCharCode(c.charCodeAt(0) - 0x60));")
    [ yomitan, tenten ]
  end

  def fetch_peer(dir, path, base, replacements = {})
    dest = File.join(dir, path)
    return if File.exist?(dest)

    source = fetch("#{base}/#{path}")
    replacements.each do |from, to|
      abort "#{base}/#{path} no longer has #{from}" unless source.include?(from)
      source = source.sub(from, to)
    end
    FileUtils.mkdir_p(File.dirname(dest))
    File.write(dest, source)
  end

  desc "Ask daidai, Yomitan and 10ten the same deinflection questions (needs bun and the network) " \
       "[COMMON=tsv of words and JMdict codes]"
  task :compare do
    require "fileutils"

    abort "Install bun: it runs Yomitan's and 10ten's code." unless system("bun", "--version", out: File::NULL)
    sh "ruby", "-Ilib", "script/compare.rb", *fetch_peers,
       ENV.fetch("COMMON", File.join(REFERENCES_DIR, "words.tsv"))
  end

  desc "Compare the lemma Sudachi gives each J-UniMorph form with daidai's (needs kabosu and a Sudachi dictionary)"
  task :sudachi do
    sh "ruby", "-Ilib", "script/sudachi_agreement.rb"
  end
end

desc "Compare every deinflection and conjugation with another checkout's: rake snapshot BASE=../daidai"
task :snapshot do
  require "json"
  require "open3"
  base = ENV.fetch("BASE") { abort "Name the checkout to compare with: rake snapshot BASE=../daidai" }
  # Outside Bundler, so an older release can load the gems it needed (csv).
  before, after = [ File.join(base, "lib"), "lib" ].map do |lib|
    Thread.new do
      lines, status = Bundler.with_unbundled_env { Open3.capture2("ruby", "-I", lib, "script/snapshot.rb") }
      abort "script/snapshot.rb failed with #{lib}" unless status.success?
      lines.lines.to_h { |line| JSON.parse(line).then { |kind, key, value| [ "#{kind} #{key}", value ] } }
    end
  end.map(&:value)
  # By key, so a word or surface that appears or goes does not shift the rest.
  gone = before.keys - after.keys
  new = after.keys - before.keys
  changed = (before.keys & after.keys).reject { before[_1] == after[_1] }
  lost = changed.sum { (before[_1] - after[_1]).size }
  added = changed.sum { (after[_1] - before[_1]).size }
  puts "#{after.size} keys: #{changed.size} changed (#{lost} entries lost, #{added} added), " \
       "#{new.size} new, #{gone.size} gone"
  changed.first(20).each do |key|
    puts key
    (before[key] - after[key]).first(3).each { puts "  - #{JSON.generate(_1)}" }
    (after[key] - before[key]).first(3).each { puts "  + #{JSON.generate(_1)}" }
  end
  (new.first(5).map { "+ #{_1}" } + gone.first(5).map { "- #{_1}" }).each { puts _1 }
  abort if changed.any? || new.any? || gone.any?
end
