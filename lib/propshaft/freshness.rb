# frozen_string_literal: true

module Propshaft::Freshness
  # Adds the digest of all assets to the ETag of HTML responses, so browsers don't keep showing a page that links to
  # the assets of the previous deploy when nothing but the assets changed.
  #
  #   class ApplicationController < ActionController::Base
  #     stale_when_assets_change
  #   end
  def stale_when_assets_change
    etag { Rails.application.assets.digest if request.format.html? }
  end
end
