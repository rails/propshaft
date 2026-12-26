# frozen_string_literal: true

require "test_helper"

class Propshaft::FreshnessTest < ActionDispatch::IntegrationTest
  test "HTML responses are fresh until the assets change" do
    get sample_cached_url
    assert_response :success
    etag = response.headers["ETag"]

    get sample_cached_url, headers: { "If-None-Match" => etag }
    assert_response :not_modified

    with_assets_digest("changed") do
      get sample_cached_url, headers: { "If-None-Match" => etag }
      assert_response :success
    end
  end

  test "responses in other formats ignore the assets" do
    get sample_cached_url(format: :json)
    etag = response.headers["ETag"]

    with_assets_digest("changed") do
      get sample_cached_url(format: :json), headers: { "If-None-Match" => etag }
      assert_response :not_modified
    end
  end

  private
    def with_assets_digest(digest, &block)
      Rails.application.assets.stub(:digest, digest, &block)
    end
end
