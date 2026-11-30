require 'net/http'
require 'openssl'
require 'socket'
require 'sparql/client'
require_relative '../app/controllers/configuration'

module Champion
  # Raised when a service Champion depends on fails to answer, so the failure
  # can be reported to the client as the downstream service's fault (HTTP 503)
  # rather than as a Champion internal error (HTTP 500).
  class DownstreamServiceError < StandardError
    # @return [String] human-readable name of the failed service
    attr_reader :service
    # @return [String] the URL Champion was calling
    attr_reader :service_endpoint
    # @return [String] the failed service's own error message (trimmed)
    attr_reader :detail

    def initialize(service:, service_endpoint:, detail:)
      @service = service
      @service_endpoint = service_endpoint
      @detail = detail
      super("#{service} (#{service_endpoint}) failed: #{detail}")
    end
  end

  # Single point of access to the FDP Index's SPARQL endpoint. Every Index
  # query goes through {.query} so that any Index failure — an error response
  # (e.g. GraphDB running out of heap, issue #44) or a connection failure —
  # surfaces uniformly as a {DownstreamServiceError}.
  module FDPIndex
    # Deliberately generic: Champion deployments use different FDP Indexes.
    SERVICE_NAME = 'FDP Index'.freeze

    # Failures attributable to the Index rather than to Champion.
    # SPARQL::Client::MalformedQuery (a 400 for a query Champion built) is
    # deliberately *not* listed: that is a Champion bug and should stay a 500.
    FAILURES = [
      SPARQL::Client::ServerError,
      Net::OpenTimeout, Net::ReadTimeout,
      Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, Errno::ENETUNREACH,
      SocketError, OpenSSL::SSL::SSLError, IOError
    ].tap { |list| list << Net::HTTP::Persistent::Error if defined?(Net::HTTP::Persistent::Error) }.freeze

    # Maximum length of the Index's own error text passed back to clients.
    DETAIL_LIMIT = 300

    # Runs +sparql+ against the configured FDP Index SPARQL endpoint.
    #
    # @param sparql [String] the SPARQL query
    # @return [Array<RDF::Query::Solution>, Object] whatever SPARQL::Client#query returns
    # @raise [DownstreamServiceError] if the Index errors or cannot be reached
    def self.query(sparql)
      endpoint = Configuration.fdp_index_sparql
      SPARQL::Client.new(endpoint).query(sparql)
    rescue SPARQL::Client::MalformedQuery
      raise
    rescue SPARQL::Client::ClientError, *FAILURES => e
      warn "FDP Index failure (#{e.class}) at #{endpoint}: #{e.message}"
      raise DownstreamServiceError.new(service: SERVICE_NAME, service_endpoint: endpoint, detail: trim(e.message))
    end

    # The SPARQL client appends the full query text to the server's message
    # ("... Processing query PREFIX ..."); clients only need the server's part.
    def self.trim(message)
      text = message.to_s.split(' Processing query').first.to_s.strip
      text.length > DETAIL_LIMIT ? "#{text[0, DETAIL_LIMIT]}…" : text
    end
    private_class_method :trim
  end
end
