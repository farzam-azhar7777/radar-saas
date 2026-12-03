# One screenful of a long list. A page renders the first one, and each ends in a
# lazy frame that fetches the next when the reader scrolls to it.
ScrollPage = Data.define(:records, :number, :more, :id, :partial, :as, :locals) do
  def self.of(scope, page:, id:, partial:, as:, locals: {}, per: 50)
    number = [ page.to_i, 1 ].max
    rows = scope.offset((number - 1) * per).limit(per + 1).to_a
    new(records: rows.first(per), number:, more: rows.size > per, id:, partial:, as:, locals:)
  end

  def empty? = records.empty?

  def frame_id(at = number) = "#{id}-page-#{at}"
end
