# frozen_string_literal: true

require "English"

# Maintainer-only: fetch the outside test cases under test/references/ from the
# pinned upstream commits (Yomitan's is YOMITAN_COMMIT, in the Rakefile). Bump
# a commit, run the task, then review the diff of the case files and of the
# ledgers that UPDATE_REFERENCES=1 rake test rewrites.
REFERENCES_DIR = "test/references"
TENTEN_COMMIT = "0a8ab6b38262f9c3cc1bf30c28b094cf499c46f5"
JUNIMORPH_COMMIT = "e349905eb318471a3ddafd3faf9b3f96c227d425"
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

  desc "Fetch Yomitan's, 10ten's and J-UniMorph's cases from their pinned commits"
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
end

desc "Diff every deinflection and conjugation against another checkout: rake snapshot BASE=../daidai"
task :snapshot do
  base = ENV.fetch("BASE") { abort "Name the checkout to compare with: rake snapshot BASE=../daidai" }
  # Outside Bundler, so an older release can load the gems it needed (csv).
  before, after = [ File.join(base, "lib"), "lib" ].map do |lib|
    lines = Bundler.with_unbundled_env { IO.popen([ "ruby", "-I", lib, "script/snapshot.rb" ], &:readlines) }
    abort "script/snapshot.rb failed with #{lib}" unless $CHILD_STATUS.success?
    lines
  end
  changed = before.zip(after).reject { |old, new| old == new }
  puts "#{after.size} lines, #{changed.size} differ#{" (and the line counts differ)" if before.size != after.size}"
  changed.first(20).each { |old, new| puts "- #{old}+ #{new}" }
  abort if changed.any? || before.size != after.size
end
