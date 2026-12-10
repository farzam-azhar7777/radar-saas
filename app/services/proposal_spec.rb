# config/proposal_spec.md, rendered for the person this install belongs to:
# Pitchsmith's writing rules, with their name and signature filled in.
module ProposalSpec
  PATH = Rails.root.join("config", "proposal_spec.md")

  # Pitchsmith's opening rule, for the callers that write only the opening.
  OPENING = "The first two lines carry the hardest concrete thing you have for this job: a real project and its " \
            "sharpest detail, tied to what the client needs. No framing sentence, no restating their post, not a CV line."

  module_function

  def render(profile = Profile.current)
    vars = { "name" => profile.first_name, "signature" => profile.signature_text.presence || profile.first_name }
    text = PATH.read.gsub(/\{\{(\w+)\}\}/) { vars.fetch(Regexp.last_match(1)) }
    personal_layout? ? with_layout(text, layout) : text
  end

  LAYOUT_FILE = "proposal-format.md".freeze
  SHARED_LAYOUT_SECTIONS = [ "Shape" ].freeze

  def layout = CareerFolder.read(LAYOUT_FILE).to_s.strip.presence

  def personal_layout? = layout.present?

  def with_layout(text, layout)
    shared = SHARED_LAYOUT_SECTIONS.reduce(text) { |t, heading| t.sub(/^## #{Regexp.escape(heading)}$.*?(?=^## |\z)/m, "") }
    "#{shared.rstrip}\n\n## Layout\n\n#{layout}\n\nWhere this layout disagrees with anything above, this layout wins.\n"
  end

  # Just the named section, for callers that only need part of the spec.
  def section(heading, profile = Profile.current)
    render(profile)[/^## #{Regexp.escape(heading)}$.*?(?=^## |\z)/m].to_s.strip
  end

  def opening_model = OPENING
end
