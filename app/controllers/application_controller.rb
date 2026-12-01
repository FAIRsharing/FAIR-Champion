# app/controllers/application_controller.rb
require_relative 'configuration'
require 'sinatra/base'
require 'require_all'
require_relative 'routes'
require_rel '../../lib'
require_rel '../views'

module Champion
  class ChampionApp < Sinatra::Base
    # In app context only (the test suite sets its own configuration and
    # registers routes itself): refuse to start unless fully configured.
    unless ENV['RACK_ENV'] == 'test'
      begin
        Configuration.validate!
      rescue Configuration::MissingSetting => e
        warn e.message
        exit 1
      end
      unless Configuration.champion_base_url
        warn 'CHAMPION_BASE_URL is not set: algorithm identifiers and example commands ' \
             'will use the address each request arrives on (set it to this ' \
             "instance's public URL, e.g. a w3id, to keep identifiers stable)."
      end
      set_routes
    end
  end
end
