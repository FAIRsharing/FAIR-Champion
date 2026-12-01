# configuration.rb
require 'dotenv/load' # Loads .env file in development

# Deployment settings, all from environment variables (a .env file is honoured
# in development). There are deliberately no defaults: Champion is deployed
# against different FDP Indexes, and a silent fallback to one particular
# project's servers is exactly the mistake this prevents.
module Configuration
  # Raised when a required setting is missing, or an old name is still in use.
  class MissingSetting < StandardError; end

  # Required settings and what each one is for.
  REQUIRED = {
    'FDP_INDEX_SPARQL' => 'SPARQL endpoint of the FDP Index that tests and algorithms are read from',
    'FDP_INDEX_PROXY' => 'FDP Index proxy URL that tests and algorithms are registered through'
  }.freeze

  # Names read by Champion before 1.2.0. Setting one of these now stops
  # startup, so a deployment cannot quietly run without the value it meant.
  RENAMED = {
    'FDPINDEX_SPARQL' => 'FDP_INDEX_SPARQL',
    'FDPINDEXPROXY' => 'FDP_INDEX_PROXY'
  }.freeze

  def self.env
    ENV['RACK_ENV'] || 'development'
  end

  # @return [String] SPARQL endpoint of the FDP Index
  def self.fdp_index_sparql
    required('FDP_INDEX_SPARQL')
  end

  # @return [String] FDP Index proxy registration URL
  def self.fdp_index_proxy
    required('FDP_INDEX_PROXY')
  end

  # Optional: the public base URL of this Champion, i.e. the address that
  # corresponds to <host>/champion (for the public instance,
  # https://w3id.org/FAIR-Champion). Used to mint algorithm identifiers and
  # in the example commands shown on pages. When unset, the routes fall back
  # to the address each request arrived on.
  #
  # @return [String, nil] without a trailing slash, or nil when unset
  def self.champion_base_url
    value = ENV.fetch('CHAMPION_BASE_URL', nil)
    blank?(value) ? nil : value.strip.sub(%r{/+\z}, '')
  end

  # Checks every required setting at once, so a misconfigured deployment
  # fails at startup with the whole list rather than on its first request.
  #
  # @raise [MissingSetting] listing every problem found
  def self.validate!
    problems = RENAMED.select { |old_name, _| ENV.key?(old_name) }.map do |old_name, new_name|
      "#{old_name} is no longer read; rename it to #{new_name}"
    end
    REQUIRED.each do |name, purpose|
      problems << "#{name} is not set (#{purpose})" if blank?(ENV.fetch(name, nil))
    end
    return if problems.empty?

    raise MissingSetting, "FAIR Champion is not configured:\n  - #{problems.join("\n  - ")}"
  end

  def self.required(name)
    value = ENV.fetch(name, nil)
    raise MissingSetting, "#{name} is not set (#{REQUIRED.fetch(name)})" if blank?(value)

    value.strip
  end
  private_class_method :required

  def self.blank?(value)
    value.to_s.strip.empty?
  end
  private_class_method :blank?
end
