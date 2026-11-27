# spec/champion_http_client_spec.rb
require 'spec_helper'

# Champion must be able to POST to test endpoints published behind
# persistent identifiers (e.g. w3id.org), which answer with 307/308.
RSpec.describe Champion::HTTPClient do
  let(:w3id) { 'https://w3id.org/FAIR_Tests/assess/test/fc_example' }
  let(:target) { 'https://tests.example.org/tests/assess/test/fc_example' }
  let(:payload) { { 'resource_identifier' => 'https://doi.org/10.1038/sdata.2016.18' } }

  it 'follows a 307 for a POST, keeping the method and body' do
    stub_request(:post, w3id).to_return(status: 307, headers: { 'Location' => target })
    stub_request(:post, target).with(body: payload.to_json).to_return(status: 200, body: '{"result":"pass"}')

    response = described_class.post(w3id, json: payload)

    expect(response.code).to eq(200)
    expect(response.to_s).to eq('{"result":"pass"}')
    expect(a_request(:post, target).with(body: payload.to_json)).to have_been_made.once
  end

  it 'sends JSON with Content-Type exactly "application/json" (no charset), as rest-client did' do
    stub_request(:post, target).to_return(status: 200, body: 'ok')

    described_class.post(target, json: payload)

    expect(a_request(:post, target).with { |req| req.headers['Content-Type'] == 'application/json' })
      .to have_been_made.once
  end

  it 'keeps the exact JSON Content-Type across a 307' do
    stub_request(:post, w3id).to_return(status: 307, headers: { 'Location' => target })
    stub_request(:post, target).to_return(status: 200, body: 'ok')

    described_class.post(w3id, json: payload)

    expect(a_request(:post, target).with { |req| req.headers['Content-Type'] == 'application/json' })
      .to have_been_made.once
  end

  it 'follows a 308 for a POST, keeping the method and body' do
    stub_request(:post, w3id).to_return(status: 308, headers: { 'Location' => target })
    stub_request(:post, target).with(body: payload.to_json).to_return(status: 200, body: 'ok')

    expect(described_class.post(w3id, json: payload).code).to eq(200)
  end

  it 'resolves a relative Location against the original URL' do
    stub_request(:post, w3id).to_return(status: 307, headers: { 'Location' => '/FAIR_Tests/v2/fc_example' })
    stub_request(:post, 'https://w3id.org/FAIR_Tests/v2/fc_example').to_return(status: 200, body: 'ok')

    expect(described_class.post(w3id, json: payload).code).to eq(200)
  end

  it 'drops the Authorization header when the redirect crosses to another origin' do
    stub_request(:post, w3id).to_return(status: 307, headers: { 'Location' => target })
    stub_request(:post, target).to_return(status: 200, body: 'ok')

    described_class.post(w3id, json: payload, headers: { 'Authorization' => 'Bearer secret' })

    expect(a_request(:post, w3id).with(headers: { 'Authorization' => 'Bearer secret' })).to have_been_made
    expect(a_request(:post, target).with { |req| !req.headers.key?('Authorization') }).to have_been_made
  end

  it 'returns (does not raise) a 4xx/5xx response' do
    stub_request(:post, target).to_return(status: 500, body: 'boom')

    response = described_class.post(target, json: payload)

    expect(response.status.success?).to be(false)
    expect(response.code).to eq(500)
  end

  it 'refuses to silently turn a POST into a GET on a 302' do
    stub_request(:post, w3id).to_return(status: 302, headers: { 'Location' => target })

    expect { described_class.post(w3id, json: payload) }.to raise_error(HTTP::StateError)
    expect(a_request(:get, target)).not_to have_been_made
  end

  it 'gives up after MAX_REDIRECTS hops' do
    hops = described_class::MAX_REDIRECTS + 1
    (0..hops).each do |i|
      stub_request(:post, "https://hop.example.org/#{i}")
        .to_return(status: 307, headers: { 'Location' => "https://hop.example.org/#{i + 1}" })
    end

    expect { described_class.post('https://hop.example.org/0', json: payload) }
      .to raise_error(HTTP::Redirector::TooManyRedirectsError)
  end

  describe 'Champion::Core#run_test' do
    let(:core) { Champion::Core.new }

    it 'runs a test whose endpoint is a w3id URL answering 307' do
      stub_request(:post, w3id).to_return(status: 307, headers: { 'Location' => target })
      stub_request(:post, target).with(body: payload.to_json)
                                 .to_return(status: 200, body: '{"result":"pass"}')

      expect(core.run_test(testapi: w3id, guid: payload['resource_identifier'])).to eq('result' => 'pass')
    end

    it 'reports a non-2xx test response as an error hash, as before' do
      stub_request(:post, target).to_return(status: 503, body: 'down')

      result = core.run_test(testapi: target, guid: payload['resource_identifier'])

      expect(result['error']).to include(target, '503')
    end
  end
end
