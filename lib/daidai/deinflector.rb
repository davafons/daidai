# frozen_string_literal: true

require_relative "transforms"

module Daidai
  # A single deinflection candidate: a base-form `term` reached from the input by
  # applying `inflections` (transform names, ordered from the surface form inward
  # to the dictionary form). `dictionary_form?` is true when the rule chain lands
  # on a dictionary-form grammatical class. This does not establish that the
  # term exists; callers must check the spelling and part of speech in a dictionary.
  #
  #   Daidai.deinflect("食べてる")   # candidate base forms, each with named inflections;
  #                                  # one is #<Daidai::Deinflection 食べる [-いる, -て]>
  Deinflection = Data.define(:term, :inflections, :dictionary_form, :word_classes, :base_surface) do
    def initialize(term:, inflections:, dictionary_form:, word_classes: [], base_surface: nil)
      super(term: -term, inflections: inflections.map(&:-@).freeze, dictionary_form:,
            word_classes: word_classes.map(&:-@).freeze, base_surface: base_surface && -base_surface)
    end

    def dictionary_form? = dictionary_form

    def matches_pos?(pos_codes)
      Array(pos_codes).any? do |code|
        next true if code.to_s == "vs" && word_classes.include?("vs-noun")

        word_classes.intersect?(classes_for(code.to_s)) && compatible_irregular_form?(code.to_s)
      end
    end

    # The inflections as friendly English labels for display (e.g. "-いる" =>
    # "progressive", "-て" => "te-form"), via Deinflector.label. Localise these
    # downstream (i18n) if your app is multilingual.
    def labels = inflections.map { |name| Deinflector.label(name) }

    def to_s = inflections.empty? ? term : "#{term} [#{inflections.join(", ")}]"

    def inspect = "#<Daidai::Deinflection #{self}>"

    private

    # The deinflection classes a JMdict code accepts: every v1 and v5 subclass
    # (v5uru included) folds into v1 or v5, the other する classes into vs, and
    # codes the rules name alike (vk, vz, adj-i, adj-na, n) pass through. A vs
    # code also takes a vs-noun candidate, which matches_pos? accepts before
    # this runs. A vs-s verb also takes the godan negative (愛さない), but only
    # after its kanji: in kana, ださない is 出す and かさない is 貸す. A vs-c verb
    # is the classical す form of a する verb (屈す), which modern Japanese
    # conjugates as godan (屈さない, 屈した); its サ変 forms (屈しない) belong to
    # the する entry.
    def classes_for(code)
      case code
      when /\Av1(?:-|\z)/ then %w[v1]
      when /\Av5/, "vs-c" then %w[v5]
      when "vs-s" then term.match?(/\p{Han}する\z/) ? %w[vs vs-s] : %w[vs]
      when /\Avs(?:-|\z)/ then %w[vs]
      when "adj-ix" then %w[adj-i]
      when "cop" then %w[copula]
      else [ code ]
      end
    end

    # The paradigm decides an irregular word's base: a form it generates must be
    # one of its forms, and the base of any other ending must not start with a
    # stem only the regular class writes (行い, 問っ, いい's い).
    def compatible_irregular_form?(code)
      regular = Deinflector::IRREGULAR_POS[code]
      return true unless base_surface && regular

      word = Daidai.conjugate(term, code) or return false
      if Deinflector::GENERATED_RULES.include?(inflections.last)
        # The paradigm lists 良くありません, not the 良くあります the rules reach it through.
        bases = [ base_surface, base_surface.sub(/ます\z/, "ません") ]
        return word.any? { |form| bases.include?(form.text) }
      end

      # A base that starts with the whole word (いいだろう) uses no stem of the
      # regular class's, though it starts with one (い, from いかった).
      return true if base_surface.start_with?(term)

      regular_stems(word, regular).none? { |stem| base_surface.start_with?(stem) }
    end

    # What the regular class writes where the irregular one differs, cut back to
    # where the two part (行いた against 行った leaves 行い). A stem the
    # irregular class also writes outside its dictionary form is no evidence:
    # ある's passive あられる keeps あら, though あらない is wrong.
    def regular_stems(word, regular)
      irregular = word.group_by { |form| [ form.name, form.negative, form.polite ] }
      texts = word.map(&:text)
      stems = Daidai.conjugate(term, regular).to_a.flat_map do |form|
        cell = irregular.fetch([ form.name, form.negative, form.polite ], []).map(&:text)
        next [] if cell.include?(form.text)
        # A cell the irregular class leaves empty (ゆく has no ゆった or ゆいた,
        # デジタル大辞泉「行く」) rules out the regular form's stem, cut where
        # it leaves the word (ゆい), and the 促音便 its class writes elsewhere (ゆっ).
        next [ form.text[0, shared_start(form.text, term) + 1], "#{term[0...-1]}っ" ] if cell.empty?

        [ form.text[0, form.text.length - cell.map { |text| shared_ending(form.text, text) }.max.to_i] ]
      end
      stems.uniq.reject { |stem| stem.empty? || texts.any? { |t| !t.start_with?(term) && t.start_with?(stem) } }
    end

    def shared_start(one, other)
      (0...[ one.length, other.length ].min).take_while { |n| one[n] == other[n] }.size
    end

    def shared_ending(one, other)
      (1..[ one.length, other.length ].min).take_while { |n| one[-n] == other[-n] }.size
    end
  end

  # Rule-based Japanese deinflector: turns an inflected surface form back into its
  # dictionary form(s), naming each inflection along the way ("食べてる" is the
  # progressive of "食べる"). This is the inverse of Daidai's forward conjugation.
  #
  # The rule set is Yomitan's Japanese language transforms
  # (ext/js/language/ja/japanese-transforms.js) with daidai's own merged in (see
  # Daidai::Transforms); the algorithm is a port of Yomitan's LanguageTransformer.
  # Both are GPL-3.0; see NOTICE. Unlike Daidai's forward tables, these rules also
  # cover colloquial contractions (てる, ちゃう, とく, …).
  module Deinflector
    # The JMdict classes whose paradigm departs from a regular class's in a few
    # cells (行った, not 行いた), each mapped to that class. The rules cannot tell
    # the two apart, so matches_pos? holds these classes to the conjugator.
    # Shirabe exports this and GENERATED_RULES to its browser extension, which
    # runs the same check, so a change here changes that contract too.
    IRREGULAR_POS = { "v5k-s" => "v5k", "v5u-s" => "v5u", "v5r-i" => "v5r", "v5aru" => "v5r", "v1-s" => "v1",
                      "adj-ix" => "adj-i", "vs-s" => "vs-i" }.freeze
    # The rules whose base is a cell of the conjugator's paradigm (-た the past,
    # -ば the :provisional form, short causative its second causative), so for an
    # irregular class the base must be one of the word's forms.
    GENERATED_RULES = [ "-た", "-て", "-ます", "negative", "-ないで", "-ば", "-たら", "-たり", "potential", "passive",
                        "potential or passive", "causative", "short causative", "volitional", "imperative" ].freeze

    # English labels for the rule names #deinflect emits. The names come from
    # the rules, Yomitan's and daidai's own, and often spell a suffix ("-いる",
    # "-て", "-ます"); the labels name the grammar as the grammars do ("ongoing
    # or resulting state (-teiru)", "te-form", "polite"): ば, たら and なら are
    # each a conditional, told apart by the ending in parentheses, and ている is
    # not only progressive (死んでいる). A test fails on an emitted name without
    # one, and Deinflector.label falls back to the name. The label text is an
    # API: consumers key translations on it (Shirabe builds its i18n and legend
    # keys from it), so renaming a label is a breaking change.
    LABELS = {
      "suru" => "suru verb", "vs-s variant" => "suru verb variant",
      "copula" => "copula", "-である" => "formal copula (-dearu)", "-なら" => "conditional (-nara)",
      "-いる" => "ongoing or resulting state (-teiru)", "-て" => "te-form", "-た" => "past",
      "-ます" => "polite", "negative" => "negative", "passive" => "passive",
      "potential" => "potential", "potential or passive" => "potential / passive",
      "causative" => "causative", "short causative" => "short causative",
      "volitional" => "volitional", "volitional slang" => "volitional (slang)",
      "presumptive" => "presumptive (-darou)",
      "imperative" => "imperative", "continuative" => "continuative", "adverbial" => "adverbial (-ni)",
      "-たい" => "desiderative (-tai)", "-たら" => "conditional (-tara)",
      "-たり" => "listing (-tari)", "-たって" => "concessive (-tatte)", "-ば" => "conditional (-ba)",
      "-ゃ" => "conditional contraction (-ya)", "-ちゃ" => "-te wa contraction (-cha)",
      "-ちゃう" => "completive (-chau)", "-ちまう" => "completive (-chimau)",
      "-しまう" => "completive (-shimau)", "-おく" => "preparatory (-oku)",
      "-そう" => "looks like (-sou)", "-すぎる" => "excessive (-sugiru)",
      "-過ぎる" => "excessive (-sugiru)", "-なさい" => "polite imperative (-nasai)",
      "-さ" => "nominalization (-sa)", "-げ" => "appearance (-ge)",
      "-がる" => "showing signs (-garu)", "-やがる" => "contemptuous (-yagaru)",
      "-ないで" => "negative te-form (-naide)", "-やしない" => "emphatic negative (-yashinai)",
      "-やしません" => "emphatic negative, polite (-yashimasen)", "-ふ" => "historical kana (-fu)",
      "-ず" => "negative (-zu)", "-ぬ" => "negative (-nu)", "-ん" => "negative (-n)",
      "-ざる" => "negative (-zaru)", "-ねば" => "negative conditional (-neba)",
      "-まい" => "negative volitional (-mai)", "-く" => "adverbial (-ku)",
      "-き" => "attributive (-ki)", "-む" => "archaic volitional (-mu)",
      "-んばかり" => "on the verge (-nbakari)", "-んとする" => "intentive (-ntosuru)",
      "-え" => "slang (-e)", "n-slang" => "contracted (-n)",
      "imperative negative slang" => "negative imperative (slang)",
      "imperative negative" => "negative imperative (-na)", "-な" => "soft imperative (-na)",
      "kansai-ben" => "kansai dialect",
      # Opposites, despite looking alike: obligation negates the verb and then
      # negates the helper (行かなければならない, "there is no not-going"), while
      # prohibition leaves the verb plain (食べてはいけない, "eating won't do").
      "obligation" => "obligation (must)", "prohibition" => "prohibition (must not)",
      "permission" => "permission (may)", "exemption" => "exemption (need not)",
      "-てみる" => "attempt (-temiru)", "-てある" => "resultant state (-tearu)",
      "-ていく" => "progression away (-teiku)", "-てくる" => "progression toward (-tekuru)",
      "-べき" => "should (-beki)",
      "-ながら" => "simultaneous (-nagara)", "-つつ" => "simultaneous (-tsutsu)",
      "-やすい" => "easy to (-yasui)", "-にくい" => "hard to (-nikui)",
      "-はじめる" => "begin (-hajimeru)", "-始める" => "begin (-hajimeru)",
      "-つづける" => "continue (-tsuzukeru)", "-続ける" => "continue (-tsuzukeru)",
      "-おわる" => "finish (-owaru)", "-終わる" => "finish (-owaru)",
      "-てあげる" => "doing for someone (-teageru)", "-てやる" => "doing for someone, plain (-teyaru)",
      "-てさしあげる" => "doing for someone, humble (-tesashiageru)",
      "-てくれる" => "done for me (-tekureru)", "-てくださる" => "done for me, honorific (-tekudasaru)",
      "-ていらっしゃる" => "ongoing or resulting state, honorific (-teirassharu)",
      "-なさる" => "honorific (-nasaru)",
      "contracted いらっしゃる" => "contracted (irassharu)",
      "-てもらう" => "having someone do (-temorau)", "-ていただく" => "having someone do, humble (-teitadaku)",
      "-てください" => "polite request (-tekudasai)", "-てほしい" => "wanting someone to (-tehoshii)",
      "-がち" => "tends to (-gachi)", "-っぱなし" => "left as it is (-ppanashi)", "-かねる" => "unable to (-kaneru)",
      "-得る" => "can (-uru)", "お〜になる" => "honorific (o-...-ni naru)", "お〜する" => "humble (o-...-suru)",
      "お〜ください" => "honorific request (o-...-kudasai)", "お〜" => "honorific prefix (o-)",
      "-いたす" => "humble (-itasu)", "-ざるを得ない" => "cannot help but (-zaru o enai)",
      "-かねない" => "might well (-kanenai)"
    }.freeze

    # One rule of a transform: an inflected suffix (or whole word, or prefix)
    # and what replaces it, gated by the grammatical conditions on each side.
    # A rule with `kanji_stem` applies only where what it leaves has a kanji
    # and at least two characters ("stem": "kanji" in the rules); one with
    # `not_after` never applies right after a rule of those transforms
    # ("notAfter").
    Rule = Data.define(:type, :inflected, :deinflected, :conditions_in, :conditions_out, :kanji_stem, :not_after) do
      def apply(text)
        case type
        when :whole_word then deinflected
        when :prefix then deinflected + text[inflected.length..]
        else text[0, text.length - inflected.length] + deinflected
        end
      end
    end

    # A named group of rules (one grammatical transformation, e.g. "negative"),
    # at its place in the declaration order.
    Transform = Data.define(:id, :name, :rules, :position)

    # One step of a search path: the text a rule was applied to.
    Step = Data.define(:transform, :rule_index, :text)

    # A form reached during the search, with the steps that led to it, newest first.
    Reached = Data.define(:text, :conditions, :trace)

    DATA = Transforms::RULE_SET

    class << self
      # Every deinflection candidate for `text`: each term the rules can reach,
      # with its named inflection chain, in the order Yomitan's
      # LanguageTransformer reaches them. Excludes the zero-transform identity.
      # Callers with a dictionary look up each `term`; callers without one can
      # keep only `dictionary_form?` candidates.
      def deinflect(text)
        reach(-text.to_s)
          .reject { |form| form.trace.empty? || form.text.empty? || half_form?(form.conditions) }
          .map { |form| to_deinflection(form) }
          .uniq { |d| [ d.term, d.inflections, d.word_classes, d.base_surface ] }
      end

      # Friendly English label for a deinflection rule name (the strings in a
      # Deinflection's #inflections), e.g. "-いる" => "progressive". Falls back to
      # the name itself for anything not in LABELS, so it is always safe to call.
      def label(name)
        LABELS.fetch(name.to_s, name.to_s)
      end

      # The rules #deinflect applies, Yomitan's and daidai's merged, as a frozen
      # Hash in the shape of Yomitan's japanese-transforms: { "conditions" => …,
      # "transforms" => … }. JSON.generate it to give a Yomitan-style
      # transformer elsewhere the same rules.
      def rules = DATA

      private

      # A port of Yomitan's LanguageTransformer#transform: a breadth-first walk
      # from the surface form, applying every rule whose inflected end matches
      # and whose input conditions fit the conditions the last rule left.
      def reach(source)
        results = [ Reached.new(text: source, conditions: 0, trace: [].freeze) ]
        i = 0
        while i < results.length
          current = results[i]
          candidates(current.text).each do |transform, rule_index, rule|
            # A prefix rule waits for the condition its suffix left; it never
            # fires on the surface.
            next unless (current.conditions.zero? && rule.type != :prefix) ||
                        current.conditions.anybits?(rule.conditions_in)

            next if rule.not_after&.include?(current.trace.first&.transform)

            # The same rule on the same text again would loop.
            next if current.trace.any? do |seen|
              seen.rule_index == rule_index && seen.transform == transform.id && seen.text == current.text
            end

            text = rule.apply(current.text)
            next if rule.kanji_stem && !KANJI_STEM.match?(text)

            step = Step.new(transform: transform.id, rule_index:, text: current.text)
            results << Reached.new(text:, conditions: rule.conditions_out, trace: [ step, *current.trace ].freeze)
          end
          i += 1
        end
        results
      end

      # The rules whose inflected part `text` ends with (or equals), in the
      # order the transforms and their rules are declared, which is the order
      # Yomitan tries them in.
      def candidates(text)
        found = WHOLE_WORD.fetch(text, EMPTY).dup
        SUFFIX_LENGTHS.fetch(text[-1], EMPTY).each do |length|
          break if length > text.length

          found.concat(SUFFIXES.fetch(text[-length..], EMPTY))
        end
        prefixed = false
        (PREFIX_HEADS.include?(text[0]) ? PREFIX_RULES : EMPTY).each do |prefix, rules|
          next unless text.length > prefix.length && text.start_with?(prefix)

          prefixed = true
          found.concat(rules)
        end
        # The suffix half of a circumfix needs its prefix in front.
        if prefixed
          AWAITING_LENGTHS.fetch(text[-1], EMPTY).each do |length|
            break if length > text.length

            found.concat(AWAITING.fetch(text[-length..], EMPTY))
          end
        end
        found.sort_by!(&:last) if found.size > 1
        found
      end

      # A stem whose conditions are all ones a prefix waits for (待つ left by
      # お〜する from 待ちいたします) is half a form, not a candidate.
      def half_form?(conditions) = conditions.nonzero? && conditions.nobits?(NOT_AWAITING)

      def to_deinflection(form)
        Deinflection.new(
          term: form.text,
          # trace is newest-first (innermost rule first); reverse so the names
          # read from the surface form inward to the dictionary form. A prefix
          # step completes its suffix's name (お〜になる), so it adds none.
          inflections: form.trace.reverse.filter_map { |step| NAMES[step.transform] },
          dictionary_form: form.conditions.anybits?(DICTIONARY_MASK),
          base_surface: form.trace.first&.text,
          word_classes: WORD_CLASSES.fetch(form.conditions)
        )
      end

      # Assign each leaf condition a distinct bit; a condition with
      # subConditions gets the OR of theirs. Resolved iteratively since a parent
      # may precede its children (a port of LanguageTransformer#_getConditionFlagsMap).
      def condition_flags(conditions)
        flags = {}
        targets = conditions.keys
        until targets.empty?
          remaining = targets.reject do |type|
            sub = conditions[type]["subConditions"]
            if sub.nil?
              raise Error, "Too many deinflection conditions (max 32)" if flags.size >= 32

              flags[type] = 1 << flags.size
            elsif sub.all? { flags.key?(_1) }
              flags[type] = sub.sum { flags.fetch(_1) }
            end
          end
          raise Error, "Cycle in deinflection sub-conditions" if remaining.size == targets.size

          targets = remaining
        end
        flags.freeze
      end

      # The conditions a prefix rule waits for. A suffix rule that leaves only
      # those is the first half of a circumfix (:awaiting), tried only on text
      # that starts with a prefix.
      def awaiting_mask(flags)
        DATA["transforms"].values.flat_map { _1["rules"] }.select { _1["type"] == "prefix" }
                          .flat_map { _1["conditionsIn"] }.uniq.sum { flags.fetch(_1) }
      end

      def transform_id(id)
        DATA["transforms"].key?(id) or raise Error, "Unknown transform in notAfter: #{id}"
        -id
      end

      def build_transforms(flags)
        awaiting = awaiting_mask(flags)
        DATA["transforms"].each_with_index.map do |(id, transform), position|
          rules = transform["rules"].map do |rule|
            type = { "suffix" => :suffix, "wholeWord" => :whole_word, "prefix" => :prefix }.fetch(rule["type"]) do
              raise Error, "Unknown deinflection rule type: #{rule["type"]}"
            end
            out = rule["conditionsOut"].sum { flags.fetch(_1) }
            type = :awaiting if type == :suffix && out.nonzero? && out.nobits?(~awaiting)
            kanji_stem = case rule["stem"]
                         when nil then false
                         when "kanji" then true
                         else raise Error, "Unknown deinflection stem requirement: #{rule["stem"]}"
                         end
            Rule.new(type:, inflected: -rule["inflected"], deinflected: -rule["deinflected"],
                     conditions_in: rule["conditionsIn"].sum { flags.fetch(_1) },
                     conditions_out: out, kanji_stem:, not_after: rule["notAfter"]&.map { transform_id(_1) }&.freeze)
          end
          Transform.new(id: -id, name: -transform["name"], rules: rules.freeze, position:)
        end.freeze
      end

      def suffix_lengths(index)
        index.keys.group_by { _1[-1] }.transform_values { |keys| keys.map(&:length).uniq.sort.freeze }.freeze
      end

      def index(type)
        TRANSFORMS.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |transform, index|
          transform.rules.each_with_index do |rule, rule_index|
            next unless rule.type == type

            # The last element orders entries as Yomitan tries them: by transform, then rule.
            index[rule.inflected] << [ transform, rule_index, rule, (transform.position * 10_000) + rule_index ].freeze
          end
        end.transform_values(&:freeze).to_h.freeze
      end
    end

    private_constant :Rule, :Transform, :Step, :Reached

    CONDITION_FLAGS = condition_flags(DATA["conditions"])
    DICTIONARY_MASK = DATA["conditions"].sum do |type, condition|
      condition["isDictionaryForm"] ? CONDITION_FLAGS[type] : 0
    end
    TRANSFORMS = build_transforms(CONDITION_FLAGS)
    TRANSFORMS_BY_ID = TRANSFORMS.to_h { [ _1.id, _1 ] }.freeze
    SUFFIXES = index(:suffix)
    WHOLE_WORD = index(:whole_word)
    PREFIXES = index(:prefix)
    AWAITING = index(:awaiting)
    PREFIX_RULES = PREFIXES.to_a.freeze
    # The lengths of the suffixes ending in each character, shortest first, so
    # a lookup slices the text only at lengths some rule could match.
    SUFFIX_LENGTHS = suffix_lengths(SUFFIXES)
    AWAITING_LENGTHS = suffix_lengths(AWAITING)
    # The first characters of the prefixes, so text that cannot carry one
    # skips the scan.
    PREFIX_HEADS = PREFIXES.keys.to_set { _1[0] }.freeze
    # Every condition but those a prefix waits for.
    NOT_AWAITING = CONDITION_FLAGS.values.reduce(0, :|) & ~awaiting_mask(CONDITION_FLAGS)
    # Each transform's name, or nil for a transform of prefix rules, whose
    # step completes its suffix's name (お〜になる) and adds none.
    NAMES = TRANSFORMS.to_h do |transform|
      [ transform.id, (transform.name unless transform.rules.all? { _1.type == :prefix }) ]
    end.freeze
    EMPTY = [].freeze
    KANJI_STEM = /\A(?=.*\p{Han}).{2,}\z/
    # The dictionary-form word classes each reachable condition mask names. A
    # reached form carries the output conditions of the rule that made it.
    WORD_CLASSES = TRANSFORMS.flat_map { |transform| transform.rules.map(&:conditions_out) }.uniq.to_h do |mask|
      classes = DATA["conditions"].select do |name, condition|
        condition["isDictionaryForm"] && mask.anybits?(CONDITION_FLAGS.fetch(name))
      end
      [ mask, classes.keys.map(&:-@).freeze ]
    end.freeze
    private_constant :DATA, :CONDITION_FLAGS, :DICTIONARY_MASK, :TRANSFORMS, :TRANSFORMS_BY_ID, :SUFFIXES, :WHOLE_WORD,
                     :PREFIXES, :PREFIX_RULES, :AWAITING, :SUFFIX_LENGTHS, :AWAITING_LENGTHS, :PREFIX_HEADS,
                     :NOT_AWAITING, :NAMES, :EMPTY, :KANJI_STEM, :WORD_CLASSES
  end
end
