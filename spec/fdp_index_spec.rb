# spec/fdp_index_spec.rb
require 'spec_helper'

# Issue #44: Index failures must surface as Champion::DownstreamServiceError
# (reported to clients as 503), not as an unhandled SPARQL::Client error (500).
RSpec.describe Champion::FDPIndex do
  let(:index_url) { 'https://tools.ostrails.eu/repositories/fdpindex-fdp' }
  let(:query) { 'SELECT ?s WHERE { ?s ?p ?o } LIMIT 1' }

  # The actual GraphDB response from the 2026-10-22 incident.
  let(:heap_error) do
    'Query evaluation error: Insufficient free Heap Memory 154Mb for group by and distinct, ' \
      'threshold:250Mb, reached 0Mb'
  end

  it 'raises DownstreamServiceError when the Index returns a server error' do
    stub_request(:post, index_url).to_return(status: 500, body: heap_error)
    expect { described_class.query(query) }.to raise_error(Champion::DownstreamServiceError) do |e|
      expect(e.service).to eq(Champion::FDPIndex::SERVICE_NAME)
      expect(e.service_endpoint).to eq(index_url)
      expect(e.detail).to eq(heap_error) # the appended query text is stripped
      expect(e.detail).not_to include('Processing query')
    end
  end

  it 'raises DownstreamServiceError when the Index cannot be reached' do
    stub_request(:post, index_url).to_raise(Errno::ECONNREFUSED)
    expect { described_class.query(query) }.to raise_error(Champion::DownstreamServiceError)
  end

  it 'raises DownstreamServiceError when the Index times out' do
    stub_request(:post, index_url).to_timeout
    expect { described_class.query(query) }.to raise_error(Champion::DownstreamServiceError)
  end

  it 'raises DownstreamServiceError when the Index repository is missing (404)' do
    stub_request(:post, index_url).to_return(status: 404, body: 'Unknown repository: fdpindex-fdp')
    expect { described_class.query(query) }.to raise_error(Champion::DownstreamServiceError)
  end

  it 'leaves a malformed query (a Champion bug) as a MalformedQuery, not a downstream failure' do
    stub_request(:post, index_url).to_return(status: 400, body: 'MALFORMED QUERY')
    expect { described_class.query(query) }.to raise_error(SPARQL::Client::MalformedQuery)
  end

  it 'routes Algorithm.list through the Index wrapper' do
    stub_request(:post, index_url).to_return(status: 500, body: heap_error)
    expect { Algorithm.list }.to raise_error(Champion::DownstreamServiceError)
  end

  it 'routes Champion::Core#get_tests through the Index wrapper' do
    stub_request(:post, index_url).to_return(status: 500, body: heap_error)
    expect { Champion::Core.new.get_tests }.to raise_error(Champion::DownstreamServiceError)
  end
end
