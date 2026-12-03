class ReasonAdvice
  WINDOW = 60.days
  DISMISSED = "reason_advice_dismissed".freeze

  Suggestion = Data.define(:key, :question, :detail, :done, :change)

  def self.suggestions
    dismissed = JSON.parse(Setting.get(DISMISSED, "[]"))
    (words + allowed_words + countries + allowed_countries + limits).reject { |s| dismissed.include?(s.key) }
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

  def self.marked(*kinds) = recent.select { |p| kinds.include?(p.decision_reason["kind"]) }

  def self.applied = JobPosting.where(status: "applied").to_a

  def self.jobs(count) = "#{count} #{'job'.pluralize(count)}"

  def self.words
    marked(*DecisionReason::NEEDS_WORD).select { |p| p.saved_search && p.decision_reason["word"] }
          .group_by { |p| [ p.saved_search, p.decision_reason["kind"] == "my_work", p.decision_reason["word"] ] }
          .filter_map { |(search, wanted, word), postings| wanted ? term(search, word, postings.size) : exclusion(search, word, postings.size) }
  end

  def self.exclusion(search, word, count)
    return if search.excluded_keywords_list.include?(word) ||
              search.terms_list.any? { |t| TextMatch.includes?(TextMatch.normalize(t), word) }

    hit = applied.count { |p| TextMatch.includes?(TextMatch.haystack_for(p), word) }
    Suggestion.new(
      key: "exclude:#{search.id}:#{word}",
      question: "Skip jobs that mention “#{word}” in the #{search.name} search?",
      detail: [ "You marked #{jobs(count)} not interested because of it.",
                ("#{jobs(hit)} you applied to mention it too, so check before you skip it." if hit.positive?) ].compact.join(" "),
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

  def self.allowed_words
    marked("word_ok").filter_map { |p| (word = ScoreJobPosting.new(p).excluded_keyword) && [ p.saved_search, word ] }
                     .tally.map do |(search, word), count|
      Suggestion.new(
        key: "unexclude:#{search.id}:#{word}",
        question: "Stop skipping jobs that mention “#{word}” in the #{search.name} search?",
        detail: "You moved #{count} passed-over #{'job'.pluralize(count)} back because “#{word}” is fine for you.",
        done: "The #{search.name} search no longer skips jobs that mention “#{word}”.",
        change: -> { search.update!(excluded_keywords: search.excluded_keywords_list - [ word ]) }
      )
    end
  end

  def self.countries
    searches = SavedSearch.active.to_a
    marked("client_location").filter_map(&:client_country_name).compact_blank.tally.filter_map do |country, count|
      next if searches.all? { |s| s.excluded_countries_list.include?(country) }

      hit = applied.count { |p| p.client_country_name == country }
      Suggestion.new(
        key: "country:#{country}",
        question: "Skip clients in #{country}?",
        detail: [ "You passed on #{jobs(count)} because the client was there. This applies to every search, and you can undo it in Searches.",
                  ("#{jobs(hit)} you applied to came from there, so check before you skip it." if hit.positive?) ].compact.join(" "),
        done: "Radar now skips clients in #{country}.",
        change: -> { searches.each { |s| s.update!(excluded_countries: s.excluded_countries_list | [ country ]) } }
      )
    end
  end

  def self.allowed_countries
    marked("location_ok").filter_map { |p| ScoreJobPosting.new(p).excluded_country }.tally.map do |country, count|
      Suggestion.new(
        key: "uncountry:#{country}",
        question: "Stop skipping clients in #{country}?",
        detail: "You moved #{count} passed-over #{'job'.pluralize(count)} back because clients there are fine.",
        done: "Radar no longer skips clients in #{country}.",
        change: -> { SavedSearch.find_each { |s| s.update!(excluded_countries: s.excluded_countries_list - [ country ]) } }
      )
    end
  end

  def self.limits
    current = JobLimits.current
    tighter = recent.filter_map { |p| tighter_limit(p)&.push(false) }
    looser = marked("limit_ok").filter_map { |p| current.loosen_for(p)&.push(true) }
    (tighter + looser).group_by { |key, bound, _, loosen| [ key, bound, loosen ] }.filter_map do |(key, bound, loosen), picks|
      values = picks.map(&:third)
      value = (bound == "min") == loosen ? values.min : values.max
      now = current.bound(key, bound)
      next if !loosen && now.is_a?(Numeric) && (bound == "min" ? now >= value : now <= value)

      limit(key, bound, value, loosen, picks.size, current)
    end
  end

  def self.limit(key, bound, value, loosen, count, current)
    stat = JobLimits.stat(key)
    noun, shown = stat.noun.downcase, stat.format(value)
    rule = JobLimits.new(current.to_h.deep_merge(key => { bound => value }))
    hit = loosen ? 0 : applied.count { |p| rule.breach(p) }
    Suggestion.new(
      key: "limit:#{key}:#{bound}:#{value}",
      question: loosen ? "#{bound == 'min' ? 'Lower your minimum' : 'Raise your maximum'} #{noun} to #{shown}?"
                       : "Skip jobs where the #{noun} is #{bound == 'min' ? 'under' : 'over'} #{shown}?",
      detail: [ loosen ? "You moved #{jobs(count)} back that this limit passed over." : "You passed on #{jobs(count)} for this.",
                "It applies to every search, and you can change it in Limits.",
                ("#{jobs(hit)} you applied to would have been skipped too." if hit.positive?) ].compact.join(" "),
      done: "Your #{noun} #{bound == 'min' ? 'minimum' : 'maximum'} is now #{shown}.",
      change: -> { rule.save }
    )
  end

  def self.tighter_limit(posting)
    rate, rating, spent = posting.client_hire_rate, posting.client_rating.to_f, posting.client_total_spent.to_f
    case posting.decision_reason["kind"]
    when "low_pay"
      top = [ posting.hourly_min, posting.hourly_max ].compact.map(&:to_f).max
      if posting.fixed_amount.present? then [ "fixed_price", "min", round_up(posting.fixed_amount.to_f + 1, 50) ]
      elsif top.to_f.positive? then [ "hourly_rate", "min", round_up(top + 1, 5) ]
      end
    when "client_rating" then [ "client_rating", "min", (rating + 0.1).round(1) ] if rating.between?(0.1, 4.89)
    when "hire_rate" then [ "hire_rate", "min", [ round_up(rate + 1, 5), 100 ].min ] if rate && rate < 100
    when "low_spend" then [ "client_spent", "min", [ round_up(spent + 1, 500), 500 ].max ]
    when "new_client" then [ "client_jobs_posted", "min", posting.client_total_posted_jobs.to_i + 1 ]
    when "too_many_bids"
      most = (posting.total_applicants.to_i - 1) / 5 * 5
      [ "bids", "max", most ] if most >= 5
    end
  end

  def self.round_up(number, step) = ((number / step.to_f).ceil * step).to_i
end
