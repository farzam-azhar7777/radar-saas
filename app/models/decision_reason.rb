module DecisionReason
  NEEDS_WORD = %w[wrong_tech not_my_work my_work].freeze
  PROMPTS = { "wrong_tech" => "Which tech? e.g. WordPress", "not_my_work" => "What kind of work? e.g. data entry",
              "my_work" => "The word it should match, e.g. payments", "other" => "Tell Radar why, in your own words" }.freeze
  REQUIRED = (NEEDS_WORD + %w[other]).freeze

  module_function

  def not_interested_for(posting)
    rating, rate, posted, bids = posting.client_rating.to_f, posting.client_hire_rate, posting.client_total_posted_jobs, posting.total_applicants.to_i
    spent = posting.client_total_spent unless posting.client_financial_privacy
    {
      "wrong_tech" => "Wrong tech",
      "not_my_work" => "Not my kind of work",
      "vague" => "Unclear what they want",
      "too_junior" => ("Entry level" if posting.experience_level == "ENTRY_LEVEL"),
      "too_many_bids" => ("#{bids} bids already" if bids >= 10),
      "low_pay" => [ "Pays too little", (posting.budget_label if posting.budget_label != "Budget not stated") ].compact.join(", "),
      "client_location" => ("Client in #{posting.client_country_name}" if posting.client_country.present?),
      "client_rating" => ("Client rated #{rating.round(1)}★" if rating.between?(0.1, 4.89)),
      "hire_rate" => ("Hire rate #{rate}%" if rate && rate < 80),
      "low_spend" => (spent.to_f.zero? ? "Client never spent" : "Client spent #{JobLimits.stat('client_spent').format(spent)}" if spent && spent < 10_000),
      "new_client" => ("Only #{posted} #{'job'.pluralize(posted)} posted" if posted&.between?(1, 9)),
      "unverified" => ("Payment not verified" if posting.client_payment_verified == false),
      "other" => "Other"
    }.compact
  end

  def move_back_for(posting, limits = JobLimits.current)
    score = ScoreJobPosting.new(posting)
    word, country, limit = score.excluded_keyword, score.excluded_country, limits.loosen_for(posting)
    stat = limit && JobLimits.stat(limit.first)
    {
      "my_work" => "My kind of work",
      "word_ok" => ("“#{word}” is fine for me" if word),
      "location_ok" => ("Clients in #{country} are fine" if country),
      "limit_ok" => ("#{stat.noun} #{stat.format(limit.last)} is fine" if stat),
      "line_too_strict" => ("Score line too strict" if PassReason.for(posting).kind == "score" && !word && !country),
      "other" => "Other"
    }.compact
  end

  def from(params, kinds)
    kind = params&.dig(:kind).to_s
    return unless kinds.key?(kind)

    detail = params[:detail].to_s.squish.presence
    { "kind" => kind, "label" => kinds[kind], "at" => Time.current.iso8601 }
      .merge(NEEDS_WORD.include?(kind) ? { "word" => detail&.downcase&.first(40) } : { "note" => detail&.first(500) }).compact
  end

  def label(reason) = [ reason["label"], reason["word"] || reason["note"] ].compact.join(": ")
end
