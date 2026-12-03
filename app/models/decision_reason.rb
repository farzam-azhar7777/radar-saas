module DecisionReason
  NOT_INTERESTED = { "wrong_tech" => "Wrong tech", "not_my_work" => "Not my kind of work", "low_pay" => "Pays too little",
                     "risky_client" => "Client looks risky", "other" => "Other" }.freeze
  MOVE_BACK = { "my_work" => "My kind of work", "line_too_strict" => "Score line too strict", "other" => "Other" }.freeze
  NEEDS_WORD = %w[wrong_tech not_my_work my_work].freeze
  LABELS = NOT_INTERESTED.merge(MOVE_BACK).freeze

  module_function

  def from(params, kinds)
    kind = params&.dig(:kind).to_s
    return unless kinds.key?(kind)

    detail = params[:detail].to_s.squish.presence
    { "kind" => kind, "at" => Time.current.iso8601 }
      .merge(NEEDS_WORD.include?(kind) ? { "word" => detail&.downcase&.first(40) } : { "note" => detail&.first(200) }).compact
  end

  def label(reason) = [ LABELS[reason["kind"]], reason["word"] || reason["note"] ].compact.join(": ")
end
