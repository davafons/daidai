# frozen_string_literal: true

require "test_helper"
require_relative "support/references"

# Holds daidai to the outside references of docs/verifying-rules.md. Each
# ledger under test/references/ledgers/ lists the disagreements daidai has
# today, so a new one fails and so does one that a fix removed. After a change
# that should move them, run UPDATE_REFERENCES=1 rake test and review the diff.
class ReferencesTest < Minitest::Test
  LEDGERS = File.join(References::DIR, "ledgers")

  def test_round_trip
    assert_ledger "round_trip", "forms of words.tsv that do not deinflect back to their word and class",
                  References.round_trip
  end

  def test_yomitan_cases
    assert_ledger "yomitan", "Yomitan's own deinflection cases (yomitan.tsv) that daidai answers differently",
                  References.yomitan
  end

  def test_tenten_cases
    assert_ledger "tenten", "10ten Japanese Reader's deinflection cases (tenten.tsv) that daidai answers differently",
                  References.tenten
  end

  def test_junimorph_forms
    assert_ledger "junimorph", "J-UniMorph forms (junimorph.tsv) daidai misses or labels differently",
                  References.junimorph
  end

  def test_junimorph_conjugations
    assert_ledger "junimorph_conjugations", "J-UniMorph forms of regular verbs daidai's conjugator does not produce",
                  References.junimorph_conjugations
  end

  def test_wiktionary_conjugations
    assert_ledger "wiktionary_conjugations",
                  "Wiktionary's forms of the irregular classes (wiktionary.tsv) daidai's conjugator does not produce",
                  References.wiktionary_conjugations
  end

  def test_conjugation_snapshot
    path = File.join(References::DIR, "conjugations.txt")
    lines = References.conjugation_snapshot
    return File.write(path, "#{lines.join("\n")}\n") if ENV["UPDATE_REFERENCES"]

    recorded = File.readlines(path, chomp: true)
    changed = (recorded - lines).first(10).map { "- #{_1}" } + (lines - recorded).first(10).map { "+ #{_1}" }

    assert_empty changed, "Conjugations changed (UPDATE_REFERENCES=1 rake test records them):\n#{changed.join("\n")}"
  end

  private

  def assert_ledger(name, subject, found)
    path = File.join(LEDGERS, "#{name}.txt")
    return write_ledger(path, subject, found) if ENV["UPDATE_REFERENCES"]

    recorded = File.readlines(path, chomp: true).grep_v(/\A(#|\z)/).map { _1.split("\t#").first }
    appeared = found.keys - recorded
    resolved = recorded - found.keys
    message = []
    message += [ "New disagreements:", *appeared.map { "  #{_1}  (#{found[_1]})" } ] if appeared.any?
    message += [ "No longer disagreeing:", *resolved.map { "  #{_1}" } ] if resolved.any?
    message << "Review them, then run UPDATE_REFERENCES=1 rake test to record the ledger."

    assert appeared.empty? && resolved.empty?, message.join("\n")
  end

  # A counted line ("v5k causative 1  3/100") keeps its verdict when a fix
  # changes the count.
  def bucket(key) = key.sub(%r{  \d+/\d+\z}, "")

  # The check's own note is rewritten; a verdict someone wrote stays with its line.
  def write_ledger(path, subject, found)
    lines = File.exist?(path) ? File.readlines(path, chomp: true) : []
    verdicts = lines.grep(/\t# verdict: /).to_h do |line|
      key, verdict = line.split("\t# ").values_at(0, -1)
      [ bucket(key), verdict ]
    end
    File.open(path, "w") do |out|
      out.puts "# Known disagreements: #{subject}."
      out.puts "# Written by UPDATE_REFERENCES=1 rake test, one disagreement a line. A disagreement is not a"
      out.puts "# finding until it has a verdict: append \"\\t# verdict: <who is wrong, and the source>\" by hand."
      found.sort.each do |key, note|
        out.puts [ key, "# #{note}", verdicts[bucket(key)]&.then { "# #{_1}" } ].compact.join("\t")
      end
    end
  end
end
