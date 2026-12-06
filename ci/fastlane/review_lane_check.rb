# Nicegram REL-02 (NCG-13556): release lane check for the baked Firebase Remote Config defaults.
#
# The release lane downloads the console defaults into Telegram/Telegram-iOS/FirebaseRemoteConfigDefaults.plist
# (lane update_remote_config_defaults). Those values become every offline user's defaults, so a console value of
# inReview=true when a build is cut, or a new feature flag left on, would ship baked into the binary.
# This check fails the lane when:
#   - inReview is true, or
#   - any flag listed in docs/release/flags.json (owned by REL-17) is on.
# A flag is "on" when its value is a true boolean string ("true", "1", "yes"), or a JSON object whose "enabled",
# "isEnabled" or "on" member is true. The flag list file must exist and parse: a missing list fails the lane.
#
# CLI dry run: ruby ci/fastlane/review_lane_check.rb <defaults.plist> [flags.json]
# Exit 0 when the defaults pass, 1 with a plain message per violation otherwise.

require "json"
require "rexml/document"

module ReviewLaneCheck
  TRUE_STRINGS = %w[true 1 yes].freeze
  REVIEW_KEY = "inReview".freeze

  module_function

  def plist_values(path)
    doc = REXML::Document.new(File.read(path))
    dict = doc.elements["plist/dict"]
    raise "#{path}: no top-level <dict>" unless dict
    values = {}
    key = nil
    dict.elements.each do |el|
      if el.name == "key"
        key = el.text.to_s
      elsif key
        values[key] = case el.name
                      when "true" then "true"
                      when "false" then "false"
                      else el.text.to_s
                      end
        key = nil
      end
    end
    values
  end

  def on?(raw)
    value = raw.to_s.strip
    return true if TRUE_STRINGS.include?(value.downcase)
    return false unless value.start_with?("{")
    parsed = JSON.parse(value)
    %w[enabled isEnabled on].any? { |k| parsed[k] == true || TRUE_STRINGS.include?(parsed[k].to_s.downcase) }
  rescue JSON::ParserError
    false
  end

  def flag_keys(flags_path)
    raise "flag list #{flags_path} is missing (owned by REL-17, seeded by REL-02)" unless File.exist?(flags_path)
    data = JSON.parse(File.read(flags_path))
    flags = data.is_a?(Hash) ? data.fetch("flags") : data
    flags.map { |f| f.is_a?(Hash) ? f.fetch("key") : f.to_s }
  end

  def violations(plist_path, flags_path)
    values = plist_values(plist_path)
    problems = []
    if on?(values[REVIEW_KEY])
      problems << "#{REVIEW_KEY} is true in the downloaded Remote Config defaults: every offline user of this build would start in review mode. Set the console default of #{REVIEW_KEY} to false (keep any review-build condition) and rebuild."
    end
    flag_keys(flags_path).each do |key|
      next unless values.key?(key) && on?(values[key])
      problems << "new feature flag #{key} is on in the downloaded Remote Config defaults; KD-01 needs every new block off in the baked defaults. Turn its console default off and rebuild."
    end
    problems
  end
end

if $PROGRAM_NAME == __FILE__
  plist = ARGV[0] or abort("usage: ruby #{$PROGRAM_NAME} <defaults.plist> [flags.json]")
  flags = ARGV[1] || File.expand_path("../../docs/release/flags.json", __dir__)
  begin
    problems = ReviewLaneCheck.violations(plist, flags)
  rescue StandardError => e
    warn "review lane check: #{e.message}"
    exit 1
  end
  if problems.empty?
    puts "review lane check: passed (#{plist})"
  else
    problems.each { |p| warn "review lane check: #{p}" }
    exit 1
  end
end
