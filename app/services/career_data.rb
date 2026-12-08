# Read-only view over the career folder. CareerFolder writes it during setup,
# and ApplicationArchiver adds to it on "Mark applied". Nothing else does.
class CareerData
  ALIASES = {
    "ruby on rails" => %w[rails ror ruby-on-rails],
    "hotwire (turbo + stimulus)" => %w[hotwire turbo stimulus],
    "next.js" => %w[nextjs next],
    "postgresql" => %w[postgres psql],
    "react native (expo)" => %w[react-native expo],
    "stripe (checkout, subscriptions, connect)" => %w[stripe],
    "ionic / angular" => %w[ionic angular]
  }.freeze

  # Rebuilt whenever a career file changes on disk. The setup wizard writes
  # these from the web process while the poller scores jobs in the worker
  # process, and a memo that never expired left the worker scoring against an
  # empty folder until someone restarted it.
  WATCHED = %w[profile.yml skills.yml projects/_index.yml templates/_index.yml].freeze

  def self.instance
    stamp = WATCHED.map { |f| File.mtime(Radar.career_path.join(f)).to_f rescue nil } + [ Radar.career_path.to_s ]
    @instance = nil if stamp != @stamp
    @stamp = stamp
    @instance ||= new
  end

  def self.reload!
    @instance = nil
    @stamp = nil
  end

  def root = Radar.career_path

  # Every skill name from skills.yml, lowercased, plus useful aliases.
  def skill_terms
    @skill_terms ||= begin
      path = root.join("skills.yml")
      return [] unless path.exist?

      raw = YAML.safe_load_file(path, permitted_classes: [ Date, Time ], aliases: true) || {}
      names = raw.values.flatten.filter_map { |e| e.is_a?(Hash) ? e["name"] : e }
      names.flat_map { |n|
        key = n.to_s.downcase.strip
        [ key, key.sub(/\s*\(.*\)\z/, "").strip ] + ALIASES.fetch(key, [])
      }.map(&:strip).reject(&:blank?).uniq
    end
  end

  # Tags and relevance markers across every project. These are load-bearing
  # for matching, per CLAUDE.md.
  def project_terms
    @project_terms ||= begin
      path = root.join("projects", "_index.yml")
      return [] unless path.exist?

      raw = YAML.safe_load_file(path, permitted_classes: [ Date, Time ], aliases: true) || {}
      Array(raw["projects"]).flat_map { |p|
        Array(p["tags"]) + Array(p["relevance"])
      }.map { |t| t.to_s.downcase.tr("-", " ").strip }.reject(&:blank?).uniq
    end
  end

  # The career files, verbatim, for inlining into a prompt.
  #
  # Telling the model to go and read these costs a tool call and a full round
  # trip each, and the planning call spent more than five minutes exploring the
  # repo before writing a word. Handing it the index up front leaves it only
  # the two or three individual project files it actually chose to open, which
  # is the part worth paying for.
  INLINE_LIMIT = 24_000

  def briefing
    @briefing ||= [
      file_section("profile.yml"),
      file_section("skills.yml"),
      file_section("projects/_index.yml")
    ].compact.join("\n\n")
  end

  # The projects most worth reading for THIS job, in full.
  #
  # Radar already knows which of his projects a posting overlaps; it scores
  # every job against their tags. Handing the planner those files removes the
  # last reason for it to go exploring the repo, which is what the planning
  # call was spending most of its time doing.
  RELEVANT_PROJECTS = 6

  def projects_for(posting, shown: [], random: Random.new)
    ranked = ranked_for(posting, shown: shown, random: random)
    picked = ranked.select { |_, score| score.positive? }.first(RELEVANT_PROJECTS)
    picked = ranked.first(3) if picked.empty?

    picked.filter_map { |entry, _| file_section("projects/#{entry['file']}") if entry["file"].present? }.join("\n\n")
  end

  # The linked projects Examples of My Work should draw on, in the order to
  # prefer. The same fixed order sent the same four projects to every similar
  # job, so close matches are shuffled and recently shown ones move back.
  def example_candidates(posting, shown: [], random: Random.new)
    linked = project_links.select(&:url).index_by(&:name)
    ranked_for(posting, shown: shown, random: random)
      .filter_map { |entry, score| linked[entry["name"]] if score.positive? }.first(RELEVANT_PROJECTS)
  end

  # Fit first: a tag most projects share ("rails") says little, one only two
  # share says a lot. Then a shuffle of up to 20% either way, so near ties
  # change order, and a step back for each recent proposal that showed it, so
  # a clear best match stays but repeats stop.
  def ranked_for(posting, shown:, random:)
    wanted = "#{posting.title} #{posting.description} #{Array(posting.skills).join(' ')}".downcase
    terms = index_entries.to_h { |e| [ e, (Array(e["tags"]) + Array(e["relevance"])).map { |t| t.to_s.downcase.tr("-", " ") }.compact_blank.uniq ] }
    spread = terms.values.flatten.tally
    times_shown = shown.tally

    terms.map { |entry, list|
      fit = list.sum { |t| wanted.match?(/(?<![a-z0-9])#{Regexp.escape(t)}(?![a-z0-9])/) ? 1.0 / spread[t] : 0 }
      [ entry, fit * random.rand(0.8..1.2) / (1 + 0.25 * times_shown[entry["name"]].to_i) ]
    }.sort_by { |_, score| -score }
  end

  ProjectLink = Data.define(:name, :aliases, :url, :access, :link_type)

  # What a project's url points at, so a proposal can say what the client will
  # find there. Never guessed past the two cases a url settles on its own.
  LINK_TYPES = { "product" => "Live product", "company" => "Company website", "case_study" => "Case study",
                 "repository" => "Code", "portfolio" => "Portfolio" }.freeze

  def self.link_type_for(url, stated)
    return stated if LINK_TYPES.key?(stated)
    return "repository" if url.to_s.match?(%r{\Ahttps?://(www\.)?(github|gitlab|bitbucket)\.(com|org)/}i)

    "portfolio" if url.present? && url.include?(URI(Profile.current.website_url.presence || "https://none.invalid").host.to_s)
  rescue URI::InvalidURIError
    nil
  end

  def project_links
    @project_links ||= index_entries.filter_map do |entry|
      next if entry["name"].blank?

      data = project_file(entry["file"])
      url = data["url"].to_s.strip.presence
      ProjectLink.new(name: entry["name"], aliases: aliases_for(entry["name"]), url: url, access: data["access"].to_s.strip.presence,
                      link_type: url && self.class.link_type_for(url, data["link_type"].to_s.strip))
    end
  end

  def aliases_for(name)
    [ name, name.sub(/\s*\(.*\)\z/, ""), name[/\(([^)\s]+)\)\z/, 1] ].compact.map(&:strip).uniq
  end

  def project_file(file)
    path = file.present? && root.join("projects", file)
    data = path && path.exist? ? YAML.safe_load_file(path, permitted_classes: [ Date, Time ], aliases: true) : {}
    data.is_a?(Hash) ? data : {}
  rescue StandardError
    {}
  end

  def index_entries
    @index_entries ||= begin
      path = root.join("projects", "_index.yml")
      path.exist? ? Array(YAML.safe_load_file(path, permitted_classes: [ Date, Time ], aliases: true)&.dig("projects")) : []
    end
  rescue StandardError
    []
  end

  def file_section(relative)
    path = root.join(relative)
    return nil unless path.exist?

    "--- #{relative} ---\n#{path.read.truncate(INLINE_LIMIT)}"
  rescue StandardError
    nil
  end

  def templates
    path = root.join("templates", "_index.yml")
    return [] unless path.exist?

    raw = YAML.safe_load_file(path, permitted_classes: [ Date, Time ], aliases: true) || {}
    Array(raw["templates"]).map { |t| t["name"] }.compact
  end

  # A few real tool and library names from their own skills, most specific
  # groups first, for the spec's example of what "specific" means.
  SPECIFIC_GROUPS = %w[libraries integrations frameworks infra_and_tools infrastructure].freeze

  def example_tools(limit)
    path = root.join("skills.yml")
    return [] unless path.exist?

    raw = YAML.safe_load_file(path, permitted_classes: [ Date, Time ], aliases: true) || {}
    groups = SPECIFIC_GROUPS.filter_map { |g| raw[g] } + (raw.keys - SPECIFIC_GROUPS).map { |g| raw[g] }
    groups.flat_map { |g| Array(g) }
          .filter_map { |e| e.is_a?(Hash) ? e["name"] : e }
          .map(&:to_s).reject(&:blank?).uniq.first(limit)
  rescue StandardError
    []
  end

  def present?
    root.join("CLAUDE.md").exist?
  end
end
