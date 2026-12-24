# frozen_string_literal: true

class SampleController < ApplicationController
  stale_when_assets_change

  def load_real_assets
  end

  def load_nonexistent_assets
  end

  def cached
    render plain: "cached" if stale?(etag: "cached")
  end
end
