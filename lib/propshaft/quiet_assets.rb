# frozen_string_literal: true

class Propshaft::QuietAssets
  def initialize(app)
    @app = app
    @assets_regex = %r(\A/{0,2}#{::Rails.application.config.assets.prefix})
  end

  def call(env)
    if @assets_regex.match?(env["PATH_INFO"])
      ::Rails.logger.silence { @app.call(env) }
    else
      @app.call(env)
    end
  end
end
