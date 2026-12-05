# frozen_string_literal: true

require "json"

# The checks of docs/verifying-rules.md that run offline. Each returns the
# disagreements it finds as { key => note }: a key names one disagreement so a
# ledger can record it, and the note says where to look.
module References
  DIR = File.expand_path("../references", __dir__)
  DICTIONARY_CLASSES = %w[v1 v5 vk vs vz adj-i].freeze
  TRANSFORM_NAMES = Daidai::Deinflector.rules["transforms"].transform_values { _1["name"] }

  # The rule names that negate what they attach to.
  NEGATIVES = [ "negative", "-ず", "-ぬ", "-ん", "-ざる", "-まい", "-ないで", "imperative negative",
                "imperative negative slang" ].freeze

  module_function

  def rows(file)
    File.readlines(File.join(DIR, file), chomp: true).grep_v(/\A(#|\z)/).map { _1.split("\t", -1) }
  end

  def words = rows("words.tsv")

  # Conjugates every word of words.tsv and deinflects each form back. A form
  # that never reaches its word in its class is a miss, counted per class and
  # form so that one wrong rule reads as one line.
  def round_trip
    buckets = Hash.new { |h, k| h[k] = { missed: 0, total: 0, examples: [] } }
    words.each do |text, code, _reading|
      word = Daidai.conjugate(text, code) or next
      word.forms.each do |form|
        next if form.text == word.word

        bucket = buckets[[ code, form_key(form) ].join(" ")]
        bucket[:total] += 1
        next if Daidai.deinflect(form.text).any? { |c| c.term == word.word && c.matches_pos?([ code ]) }

        bucket[:missed] += 1
        bucket[:examples] << form.text if bucket[:examples].size < 3
      end
    end
    tally(buckets)
  end

  # Yomitan's own cases: a valid case needs a candidate with the term, the
  # case's dictionary class and its reasons; an invalid one needs none.
  def yomitan
    rows("yomitan.tsv").each_with_object({}) do |(category, valid, source, term, rule, reasons), out|
      reasons = reasons == "null" ? nil : reasons.split(",").map { TRANSFORM_NAMES.fetch(_1, _1) }
      found = if reasons == [] then term == source
              else
                Daidai.deinflect(source).any? do |c|
                  c.term == term && (!DICTIONARY_CLASSES.include?(rule) || c.word_classes.include?(rule)) &&
                    (reasons.nil? || c.inflections.reverse == reasons)
                end
              end
      next if found == (valid == "true")

      out["#{valid == "true" ? "misses" : "reaches"} #{source} -> #{term} #{rule} [#{reasons&.join(" < ")}]"] = category
    end
  end

  # 10ten's cases: whether a surface reaches a dictionary form at all.
  def tenten
    rows("tenten.tsv").each_with_object({}) do |(test, source, term, must_not_reach), out|
      found = Daidai.deinflect(source).any? { |c| c.term == term && c.dictionary_form? }
      next if found == (must_not_reach == "false")

      out["#{found ? "reaches" : "misses"} #{source} -> #{term}"] = test
    end
  end

  # J-UniMorph's forms of the verbs it covers. A form must reach its lemma in
  # one of the lemma's JMdict classes, and some accepted chain must agree with
  # its features on negation, past, causative, voice and -たい. A suppletive
  # form (おっしゃる for 言う) is left out: deinflection cannot reach it.
  def junimorph
    classes = rows("junimorph_pos.tsv").to_h { |lemma, codes| [ lemma, codes.split(",") ] }
    buckets = Hash.new { |h, k| h[k] = { missed: 0, total: 0, examples: [] } }
    rows("junimorph.tsv").each do |lemma, form, features|
      next if form == lemma

      features = features.split(";")
      heads = lemma == "する" ? %w[し さ せ す で] : [ lemma[0] ]
      kind = if heads.include?(form[0]) then "regular"
             elsif form.match?(/\A[おご御]/) && heads.include?(form[1]) then "honorific"
             else next
             end
      candidates = Daidai.deinflect(form).select do |c|
        c.term == lemma && c.dictionary_form? && c.matches_pos?(classes[lemma])
      end
      verdict = if candidates.empty? then "misses"
                elsif candidates.none? { agrees?(_1.inflections, features) } then "disagrees"
                end
      bundle = (features - %w[V PRS IPFV PST PFV 1 3]).join(";")
      bucket = buckets["#{kind} #{bundle.empty? ? "plain" : bundle}"]
      bucket[:total] += 1
      next unless verdict

      bucket[:missed] += 1
      bucket[:examples] << "#{form} (#{verdict})" if bucket[:examples].size < 3
    end
    tally(buckets)
  end

  # The other direction: J-UniMorph's forms of a regular verb that daidai's
  # conjugator should produce. A bundle maps to a form of daidai's paradigm
  # (PASS, or ELEV alone, is the passive form: 言われる is both); a bundle
  # daidai has no form for (COL, OPT, PROSP, HUMB, FORM, PERM) is left out. Each
  # lemma is conjugated in whichever of its JMdict classes produces the most of
  # its forms, since 来る is also the archaic v5r きたる and する is 擦る.
  def junimorph_conjugations
    classes = rows("junimorph_pos.tsv").to_h { |lemma, codes| [ lemma, codes.split(",") ] }
    buckets = Hash.new { |h, k| h[k] = { missed: 0, total: 0, examples: [] } }
    rows("junimorph.tsv").group_by(&:first).each do |lemma, entries|
      paradigms = classes[lemma].filter_map { Daidai.conjugate(lemma, _1) }
      word = paradigms.max_by { |w| (w.forms.map(&:text) & entries.map { _2 }).size } or next
      heads = lemma == "する" ? %w[し さ せ す] : [ lemma[0] ]
      entries.each do |_lemma, form, features|
        key = paradigm_key(features.split(";")) or next
        next unless heads.include?(form[0])

        bucket = buckets["#{word.pos} #{key}"]
        bucket[:total] += 1
        next if word.forms.any? { |f| f.text == form && form_key(f).delete_suffix(" #{f.onum}") == key }

        bucket[:missed] += 1
        bucket[:examples] << form if bucket[:examples].size < 3
      end
    end
    tally(buckets)
  end

  # Wiktionary's modern conjugation tables (wiktionary.tsv) for the irregular
  # classes J-UniMorph leaves out: a form whose tags name a cell of daidai's
  # paradigm must be in that cell, written as the word or as one of its
  # readings. Stems, the attributive, and the negatives in ぬ, ん and ず have no
  # cell and are left out, and so is another spelling of a kana word (有った
  # for ある).
  def wiktionary_conjugations
    buckets = Hash.new { |h, k| h[k] = { missed: 0, total: 0, examples: [] } }
    rows("wiktionary.tsv").group_by { _1.first(2) }.each do |(lemma, code), entries|
      words = wiktionary_readings(lemma, code, entries).filter_map { Daidai.conjugate(lemma, code, reading: _1) }
      entries.each do |*, form, tags|
        next if form.match?(/\p{Han}/) && !lemma.match?(/\p{Han}/)

        key = wiktionary_cell(tags.split(","), form) or next
        bucket = buckets["#{code} #{key}"]
        bucket[:total] += 1
        next if words.flat_map(&:forms).any? do |f|
          [ f.kanji, f.reading ].include?(form) && form_key(f).delete_suffix(" #{f.onum}") == key
        end

        bucket[:missed] += 1
        bucket[:examples] << form if bucket[:examples].size < 3
      end
    end
    tally(buckets)
  end

  # A kanji word's readings are the kana forms its table gives for the
  # dictionary form (行く: いく and ゆく), less する for a noun that takes it.
  def wiktionary_readings(lemma, code, entries)
    readings = entries.filter_map do |*, form, tags|
      next unless %w[terminative stem,terminative].include?(tags) && lemma.match?(/\p{Han}/) && !form.match?(/\p{Han}/)

      code == "vs" ? form.delete_suffix("する") : form
    end
    readings.empty? ? [ nil ] : readings.uniq
  end

  # Wiktionary's tags, verb and adjective tables alike, as a form of daidai's
  # paradigm. A potential with another tag is a row wiktextract misreads
  # (馬鹿にしない as "negative potential"), so it has none.
  WIKTIONARY_CELLS = {
    %w[terminative] => "non_past", %w[negative] => "non_past negative", %w[formal] => "non_past polite",
    %w[perfective] => "past", %w[conjunctive] => "te", %w[continuative negative] => "te negative",
    %w[conditional hypothetical] => "provisional", %w[passive] => "passive", %w[causative] => "causative",
    %w[potential] => "potential", %w[volitional] => "volitional", %w[imperative] => "imperative",
    %w[imperative literary] => "imperative", %w[colloquial imperative] => "imperative",
    %w[colloquial contraction negative] => "non_past negative",
    %w[colloquial continuative contraction negative] => "te negative",
    %w[informal negative] => "non_past negative", %w[informal past] => "past",
    %w[informal negative past] => "past negative", %w[formal negative] => "non_past negative polite",
    %w[formal past] => "past polite", %w[formal negative past] => "past negative polite",
    %w[conditional] => "provisional", %w[conditional past] => "conditional"
  }.freeze

  def wiktionary_cell(tags, form)
    key = WIKTIONARY_CELLS[tags.sort] or return
    return if key == "non_past negative" && !form.end_with?("ない")
    return if key == "te negative" && !form.end_with?("くて", "ないで")

    key
  end

  # A J-UniMorph bundle, less negation and politeness, as the form of daidai's paradigm it names.
  CELLS = { [] => "non_past", %w[PST] => "past", %w[CAUS PASS] => "causative_passive", %w[CAUS] => "causative",
            %w[PASS] => "passive", %w[ELEV] => "passive", %w[POT] => "potential", %w[INTEN] => "volitional",
            %w[IMP OBLIG] => "imperative" }.freeze

  def paradigm_key(features)
    rest = features - %w[V PRS IPFV PFV 1 3]
    negative = rest.delete("NEG")
    polite = rest.delete("POL")
    rest.delete("FOREG")
    name = CELLS[rest.sort] or return
    [ name, ("negative" if negative), ("polite" if polite) ].compact.join(" ")
  end

  def agrees?(inflections, features)
    passive = inflections.intersect?([ "passive", "potential or passive" ])
    potential = inflections.intersect?([ "potential", "potential or passive" ])
    voice = if features.include?("PASS") || (features.include?("ELEV") && !features.include?("FORM")) then passive
            elsif features.include?("POT") then potential
            else !passive && !potential
            end
    voice &&
      features.include?("NEG") == inflections.intersect?(NEGATIVES) &&
      features.include?("PST") == inflections.include?("-た") &&
      features.include?("CAUS") == inflections.intersect?([ "causative", "short causative" ]) &&
      features.include?("OPT") == inflections.include?("-たい")
  end

  # Every form of the most frequent conjugatable word of each class, kanji and
  # reading, so a change to a table or to the conjugator shows as a readable diff.
  def conjugation_snapshot
    conjugated = words.filter_map do |text, code, reading|
      word = Daidai.conjugate(text, code, reading: reading.empty? ? nil : reading)
      [ text, code, reading, word ] if word
    end
    conjugated.uniq { _2 }.flat_map do |text, code, reading, word|
      [ "== #{text} #{code} #{reading}" ] + word.forms.map do |form|
        "#{form_key(form)}\t#{form.kanji}\t#{form.reading}"
      end
    end
  end

  def form_key(form)
    [ form.name, ("negative" if form.negative), ("polite" if form.polite), form.onum ].compact.join(" ")
  end

  def tally(buckets)
    buckets.reject { _2[:missed].zero? }.to_h do |key, bucket|
      [ "#{key}  #{bucket[:missed]}/#{bucket[:total]}", "e.g. #{bucket[:examples].join(", ")}" ]
    end
  end
end
