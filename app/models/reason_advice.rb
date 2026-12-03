class ReasonAdvice
  WINDOW = 60.days
  DISMISSED = "reason_advice_dismissed".freeze

  Suggestion = Data.define(:key, :question, :detail, :done, :change)

  def self.suggestions
    dismissed = JSON.parse(Setting.get(DISMISSED, "[]"))
    (words + limits).reject { |s| dismissed.include?(s.key) }
  end

  def self.apply!(key)
    suggestion = suggestions.find { |s| s.key == key }
    suggestion&.change&.call
    suggestion
  end

  def self.dismiss!(key)
    Setting.set(DISMISSED, (JSON.parse(Setting.get(DISMISSED, "[]")) | [ key ]).to_json)
  end

  def self.recent
    JobPosting.where.not(decision_reason: nil).includes(:saved_search).to_a
              .select { |p| Time.zone.parse(p.decision_reason["at"].to_s)&.after?(WINDOW.ago) }
  end

  def self.words
    recent.select { |p| p.saved_search && p.decision_reason["word"] }
          .group_by { |p| [ p.saved_search, p.decision_reason["kind"] == "my_work", p.decision_reason["word"] ] }
          .filter_map { |(search, wanted, word), postings| wanted ? term(search, word, postings.size) : exclusion(search, word, postings.size) }
  end

  def self.exclusion(search, word, count)
    return if search.excluded_keywords_list.include?(word) ||
              search.terms_list.any? { |t| TextMatch.includes?(TextMatch.normalize(t), word) }

    applied = JobPosting.where(status: "applied").count { |p| TextMatch.includes?(TextMatch.haystack_for(p), word) }
    Suggestion.new(
      key: "exclude:#{search.id}:#{word}",
      question: "Skip jobs that mention “#{word}” in the #{search.name} search?",
      detail: [ "You marked #{count} #{'job'.pluralize(count)} not interested because of it.",
                ("#{applied} #{'job'.pluralize(applied)} you applied to mention it too, so check before you skip it." if applied.positive?) ].compact.join(" "),
      done: "The #{search.name} search now skips jobs that mention “#{word}”.",
      change: -> { search.update!(excluded_keywords: search.excluded_keywords_list | [ word ]) }
    )
  end

  def self.term(search, word, count)
    return if search.excluded_keywords_list.include?(word) ||
              search.terms_list.any? { |t| TextMatch.normalize(t) == TextMatch.normalize(word) }

    Suggestion.new(
      key: "term:#{search.id}:#{word}",
      question: "Add “#{word}” to the #{search.name} search?",
      detail: "You moved #{count} passed-over #{'job'.pluralize(count)} to the inbox because of it. " \
              "Radar will also search Upwork for it, and titles that say it score as a match.",
      done: "The #{search.name} search now looks for “#{word}”.",
      change: -> { search.update!(terms: search.terms_list | [ word ]) }
    )
  end

  def self.limits
    current = JobLimits.current
    recent.filter_map { |p| limit_for(p) }.group_by(&:first).filter_map do |key, picks|
      value = picks.map(&:last).max
      next if (now = current.bound(key, "min")).is_a?(Numeric) && now >= value

      stat = JobLimits.stat(key)
      Suggestion.new(
        key: "limit:#{key}:#{value}",
        question: "Skip jobs where the #{stat.noun.downcase} is under #{stat.format(value)}?",
        detail: "You passed on #{picks.size} #{'job'.pluralize(picks.size)} for #{stat.group == 'client' ? 'the client' : 'pay'}. " \
                "This applies to every search, and you can change it in Limits.",
        done: "Radar now passes over jobs where the #{stat.noun.downcase} is under #{stat.format(value)}.",
        change: -> { JobLimits.new(JobLimits.current.to_h.deep_merge(key => { "min" => value })).save }
      )
    end
  end

  def self.limit_for(posting)
    case posting.decision_reason["kind"]
    when "low_pay"
      top = [ posting.hourly_min, posting.hourly_max ].compact.map(&:to_f).max
      if posting.fixed_amount.present? then [ "fixed_price", round_up(posting.fixed_amount.to_f + 1, 50) ]
      elsif top.to_f.positive? then [ "hourly_rate", round_up(top + 1, 5) ]
      end
    when "risky_client"
      rate = posting.client_hire_rate
      if rate && rate < 50 then [ "hire_rate", round_up(rate + 1, 5) ]
      elsif posting.client_rating.to_f.between?(0.1, 4.49) then [ "client_rating", (posting.client_rating.to_f + 0.1).round(1) ]
      elsif posting.client_total_spent.to_f < 1_000 then [ "client_spent", 1_000 ]
      end
    end
  end

  def self.round_up(number, step) = ((number / step.to_f).ceil * step).to_i
end
