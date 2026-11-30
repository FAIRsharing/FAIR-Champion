require 'http'
require 'json'

module Champion
  # Champion's single entry point for outbound HTTP, built on http.rb.
  #
  # Redirects are followed for every method. 307 and 308 keep the method and
  # body, so a POST to a test endpoint published behind a persistent
  # identifier (e.g. https://w3id.org/FAIR_Tests/...) reaches the real
  # service. A 303 after a POST is followed as a GET; a 301/302 after a POST
  # raises HTTP::StateError (http.rb's strict mode, the same outcome as
  # rest-client), since silently turning a POST into a GET would drop the
  # payload. Authorization and Cookie headers are dropped when a redirect
  # crosses to a different origin (done by http.rb itself).
  #
  # Unlike rest-client, a 4xx/5xx response is returned, not raised: callers
  # check +response.status.success?+. Transport failures (DNS, refused
  # connection, timeout, too many redirects) raise subclasses of HTTP::Error.
  module HTTPClient
    MAX_REDIRECTS = 10

    # Same limits rest-client applied by default, so slow tests behave as before.
    TIMEOUTS = { connect: 60, write: 60, read: 60 }.freeze

    LOG_REDIRECT = lambda do |response, request|
      warn "Following #{response.code} redirect: #{request.verb.to_s.upcase} #{request.uri}"
    end

    # @param verb [Symbol] :get, :post, ...
    # @param url [String]
    # @param headers [Hash]
    # @param json [Object, nil] serialized as a JSON body (sets Content-Type)
    # @param body [String, nil] raw body
    # @param form [Hash, nil] form fields; an HTTP::FormData::File value makes it multipart
    # @return [HTTP::Response]
    # @raise [HTTP::Error] on transport failure
    def self.request(verb, url, headers: {}, json: nil, body: nil, form: nil)
      unless json.nil?
        # http.rb's own json: option sends "application/json; charset=utf-8".
        # Several receivers (including Champion's own routes) compare the
        # Content-Type to exactly "application/json", as rest-client sent it,
        # so serialize here and send that exact value.
        body = JSON.generate(json)
        headers = { 'Content-Type' => 'application/json' }.merge(headers)
      end
      options = { body: body, form: form }.compact
      ::HTTP.follow(max_hops: MAX_REDIRECTS, on_redirect: LOG_REDIRECT)
            .timeout(**TIMEOUTS)
            .headers(headers)
            .request(verb, url.to_s, **options)
    end

    def self.get(url, headers: {})
      request(:get, url, headers: headers)
    end

    def self.post(url, headers: {}, json: nil, body: nil, form: nil)
      request(:post, url, headers: headers, json: json, body: body, form: form)
    end
  end
end
