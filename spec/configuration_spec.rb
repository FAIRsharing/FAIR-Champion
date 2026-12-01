# spec/configuration_spec.rb
require 'spec_helper'

# Champion must never silently fall back to one project's servers, and must
# not be fooled by a setting still using a pre-1.2.0 name.
RSpec.describe Configuration do
  let(:names) { %w[FDP_INDEX_SPARQL FDP_INDEX_PROXY FDPINDEX_SPARQL FDPINDEXPROXY CHAMPION_BASE_URL] }

  around do |example|
    saved = names.to_h { |name| [name, ENV.fetch(name, nil)] }
    names.each { |name| ENV.delete(name) }
    example.run
  ensure
    saved.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end

  def configure(sparql: 'https://index.example.org/sparql', proxy: 'https://index.example.org/proxy')
    ENV['FDP_INDEX_SPARQL'] = sparql
    ENV['FDP_INDEX_PROXY'] = proxy
  end

  it 'passes validation and returns the values when both settings are present' do
    configure(sparql: ' https://index.example.org/sparql ')
    expect { described_class.validate! }.not_to raise_error
    expect(described_class.fdp_index_sparql).to eq('https://index.example.org/sparql')
    expect(described_class.fdp_index_proxy).to eq('https://index.example.org/proxy')
  end

  it 'reports every missing setting at once' do
    expect { described_class.validate! }.to raise_error(Configuration::MissingSetting) do |e|
      expect(e.message).to include('FDP_INDEX_SPARQL is not set', 'FDP_INDEX_PROXY is not set')
    end
  end

  it 'treats a blank value as missing' do
    configure(proxy: '   ')
    expect { described_class.validate! }.to raise_error(Configuration::MissingSetting, /FDP_INDEX_PROXY is not set/)
  end

  it 'has no fallback: an accessor raises when its setting is missing' do
    expect { described_class.fdp_index_sparql }.to raise_error(Configuration::MissingSetting, /FDP_INDEX_SPARQL/)
  end

  it 'refuses to start when an old setting name is still in use, and names the new one' do
    configure
    ENV['FDPINDEXPROXY'] = 'https://index.example.org/proxy'
    expect { described_class.validate! }
      .to raise_error(Configuration::MissingSetting, /FDPINDEXPROXY is no longer read; rename it to FDP_INDEX_PROXY/)
  end

  describe '.champion_base_url (optional)' do
    it 'is nil when unset or blank, and does not block startup' do
      configure
      expect(described_class.champion_base_url).to be_nil
      ENV['CHAMPION_BASE_URL'] = '  '
      expect(described_class.champion_base_url).to be_nil
      expect { described_class.validate! }.not_to raise_error
    end

    it 'returns the value without trailing slashes' do
      ENV['CHAMPION_BASE_URL'] = ' https://w3id.org/FAIR-Champion// '
      expect(described_class.champion_base_url).to eq('https://w3id.org/FAIR-Champion')
    end
  end

  it 'does not accept an old name in place of the new one' do
    ENV['FDPINDEX_SPARQL'] = 'https://index.example.org/sparql'
    ENV['FDP_INDEX_PROXY'] = 'https://index.example.org/proxy'
    expect { described_class.validate! }.to raise_error(Configuration::MissingSetting) do |e|
      expect(e.message).to include('rename it to FDP_INDEX_SPARQL', 'FDP_INDEX_SPARQL is not set')
    end
  end
end
