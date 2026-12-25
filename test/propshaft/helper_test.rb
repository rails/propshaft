# frozen_string_literal: true

require "test_helper"

class Propshaft::HelperTest < ActionView::TestCase
  test "asset_integrity returns SHA256 hash for existing asset" do
    integrity = asset_integrity("hello_world.js")
    assert_equal "sha384-BIr0kyMRq2sfytK/T0XlGjfav9ZZrWkSBC2yHVunCchnkpP83H28/UtHw+m9iNHO", integrity
  end

  test "asset_integrity with asset type option" do
    integrity = asset_integrity("hello_world", type: :stylesheet)
    assert_equal "sha384-ZSAt6UaTZ1OYvSB1fr2WXE8izMW4qnd17BZ1zaZ3TpAdIw3VEUmyupHd/k/cMCqM", integrity
  end

  test "compute_asset_path returns resolved path for existing asset" do
    path = compute_asset_path("hello_world.js")
    assert_equal "/assets/hello_world-888761f8.js", path
  end

  test "compute_asset_path raises MissingAssetError for nonexistent asset" do
    error = assert_raises(Propshaft::MissingAssetError) do
      compute_asset_path("nonexistent.txt")
    end
    assert_equal "The asset 'nonexistent.txt' was not found in the load path.", error.message
  end

  test "compute_asset_path falls back to the public path for nonexistent asset with unknown_asset_fallback" do
    with_unknown_asset_fallback do
      assert_equal "/nonexistent.txt", compute_asset_path("nonexistent.txt")
      assert_equal "/images/nonexistent.png", compute_asset_path("nonexistent.png", type: :image)
      assert_equal "/assets/hello_world-888761f8.js", compute_asset_path("hello_world.js")
    end
  end

  test "compute_asset_path reports nonexistent asset as handled with unknown_asset_fallback" do
    reports = []
    report = ->(error, **options) { reports << [ error, options ] }

    with_unknown_asset_fallback do
      Rails.error.stub(:report, report) do
        compute_asset_path("hello_world.js")
        assert_empty reports

        compute_asset_path("nonexistent.txt")
      end
    end

    assert_equal 1, reports.size
    error, options = reports.first
    assert_kind_of Propshaft::MissingAssetError, error
    assert_equal "The asset 'nonexistent.txt' was not found in the load path.", error.message
    assert_equal true, options[:handled]
  end

  test "compute_asset_path logs nonexistent asset with unknown_asset_fallback" do
    logger, Propshaft.logger = Propshaft.logger, Logger.new(output = StringIO.new)

    with_unknown_asset_fallback { compute_asset_path("nonexistent.txt") }

    assert_includes output.string, "The asset 'nonexistent.txt' was not found in the load path."
  ensure
    Propshaft.logger = logger
  end

  test "asset tags render the public path for nonexistent assets with unknown_asset_fallback" do
    request.headers["HTTPS"] = "on"

    with_unknown_asset_fallback do
      assert_dom_equal <<~HTML, image_tag("nonexistent.png")
        <img src="/images/nonexistent.png" />
      HTML

      assert_dom_equal <<~HTML, stylesheet_link_tag("nonexistent", integrity: true)
        <link rel="stylesheet" href="/stylesheets/nonexistent.css" />
      HTML

      assert_dom_equal <<~HTML, javascript_include_tag("nonexistent", integrity: true)
        <script src="/javascripts/nonexistent.js"></script>
      HTML
    end
  end

  test "stylesheet_link_tag with integrity in secure context" do
    request.headers["HTTPS"] = "on"

    result = stylesheet_link_tag("hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
        integrity="sha384-ZSAt6UaTZ1OYvSB1fr2WXE8izMW4qnd17BZ1zaZ3TpAdIw3VEUmyupHd/k/cMCqM"
      />
    HTML
  end

  test "stylesheet_link_tag with integrity in local context" do
    request.remote_addr = "127.0.0.1"

    result = stylesheet_link_tag("hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
        integrity="sha384-ZSAt6UaTZ1OYvSB1fr2WXE8izMW4qnd17BZ1zaZ3TpAdIw3VEUmyupHd/k/cMCqM"
      />
    HTML
  end

  test "stylesheet_link_tag without integrity in insecure context" do
    result = stylesheet_link_tag("hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
      />
    HTML
  end

  test "stylesheet_link_tag without request context" do
    request.remote_addr = "127.0.0.1"
    @request = nil

    result = stylesheet_link_tag("hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
      />
    HTML
  end

  test "stylesheet_link_tag with multiple sources and integrity" do
    request.headers["HTTPS"] = "on"

    result = stylesheet_link_tag("hello_world", "goodbye", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
        integrity="sha384-ZSAt6UaTZ1OYvSB1fr2WXE8izMW4qnd17BZ1zaZ3TpAdIw3VEUmyupHd/k/cMCqM"
      />
      <link
        rel="stylesheet"
        href="/assets/goodbye-b1dc9940.css"
        integrity="sha384-fdjPDIC6emuy5FFidLaq2BgRhq3H1f7Cukj0jMOA8yltqt7kFKylYD+MjrkdZ7Ji"
      />
    HTML
  end

  test "stylesheet_link_tag with :all option" do
    result = stylesheet_link_tag(:all)

    assert_dom_equal(<<~HTML, result)
      <link rel="stylesheet" href="/assets/goodbye-b1dc9940.css" />
      <link rel="stylesheet" href="/assets/hello_world-4137140a.css" />
      <link rel="stylesheet" href="/assets/library-86a3b7a9.css" />
    HTML
  end

  test "stylesheet_link_tag with :app option" do
    result = stylesheet_link_tag(:app)

    assert_dom_equal(<<~HTML, result)
      <link rel="stylesheet" href="/assets/goodbye-b1dc9940.css" />
      <link rel="stylesheet" href="/assets/hello_world-4137140a.css" />
    HTML
  end

  test "stylesheet_link_tag with additional options" do
    result = stylesheet_link_tag(
      "hello_world",
      media: "print",
      data: { turbo_track: "reload" }
    )

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
        media="print"
        data-turbo-track="reload"
      />
    HTML
  end

  test "stylesheet_link_tag should extract options from the sources" do
    result = stylesheet_link_tag(
      "hello_world",
      {
        media: "print",
        data: { turbo_track: "reload" }
      }
    )

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
        media="print"
        data-turbo-track="reload"
      />
    HTML
  end

  test "javascript_include_tag with integrity in secure context" do
    request.headers["HTTPS"] = "on"

    result = javascript_include_tag("hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <script
        src="/assets/hello_world-888761f8.js"
        integrity="sha384-BIr0kyMRq2sfytK/T0XlGjfav9ZZrWkSBC2yHVunCchnkpP83H28/UtHw+m9iNHO"
      ></script>
    HTML
  end

  test "javascript_include_tag with integrity in local context" do
    request.remote_addr = "127.0.0.1"

    result = javascript_include_tag("hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <script
        src="/assets/hello_world-888761f8.js"
        integrity="sha384-BIr0kyMRq2sfytK/T0XlGjfav9ZZrWkSBC2yHVunCchnkpP83H28/UtHw+m9iNHO"
      ></script>
    HTML
  end

  test "javascript_include_tag without integrity in insecure context" do
    result = javascript_include_tag("hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <script
        src="/assets/hello_world-888761f8.js"
      ></script>
    HTML
  end

  test "javascript_include_tag with multiple sources and integrity" do
    request.headers["HTTPS"] = "on"

    result = javascript_include_tag("hello_world", "hello_world", integrity: true)

    assert_dom_equal(<<~HTML, result)
      <script
        src="/assets/hello_world-888761f8.js"
        integrity="sha384-BIr0kyMRq2sfytK/T0XlGjfav9ZZrWkSBC2yHVunCchnkpP83H28/UtHw+m9iNHO"
      ></script>
      <script
        src="/assets/hello_world-888761f8.js"
        integrity="sha384-BIr0kyMRq2sfytK/T0XlGjfav9ZZrWkSBC2yHVunCchnkpP83H28/UtHw+m9iNHO"
      ></script>
    HTML
  end

  test "javascript_include_tag with additional options" do
    result = javascript_include_tag(
      "hello_world",
      defer: true,
      data: { turbo_track: "reload" }
    )

    assert_dom_equal(<<~HTML, result)
      <script
        src="/assets/hello_world-888761f8.js"
        defer="defer"
        data-turbo-track="reload"
      ></script>
    HTML
  end

  test "javascript_include_tag should extract options from the sources" do
    result = javascript_include_tag(
      "hello_world",
      {
        defer: true,
        data: { turbo_track: "reload" }
      }
    )

    assert_dom_equal(<<~HTML, result)
      <script
        src="/assets/hello_world-888761f8.js"
        defer="defer"
        data-turbo-track="reload"
      ></script>
    HTML
  end

  test "all_stylesheets_paths returns array of CSS asset paths" do
    paths = all_stylesheets_paths

    assert_equal(
      [
        "goodbye.css",
        "hello_world.css",
        "library.css"
      ],
      paths
    )
  end

  test "app_stylesheets_paths returns array of app CSS asset paths" do
    paths = app_stylesheets_paths

    assert_equal(
      [
        "goodbye.css",
        "hello_world.css"
      ],
      paths
    )
  end

  test "asset_integrity handles file extensions correctly" do
    integrity1 = asset_integrity("hello_world.css")

    integrity2 = asset_integrity("hello_world", type: :stylesheet)

    assert_equal integrity1, integrity2
  end

  test "integrity option false explicitly disables integrity" do
    request.headers["HTTPS"] = "on"

    result = stylesheet_link_tag("hello_world", integrity: false)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
      />
    HTML
  end

  test "integrity option nil does not enable integrity" do
    request.headers["HTTPS"] = "on"

    result = stylesheet_link_tag("hello_world", integrity: nil)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
      />
    HTML
  end

  test "stylesheet_link_tag with string integrity key in secure context" do
    request.headers["HTTPS"] = "on"

    result = stylesheet_link_tag("hello_world", "integrity" => true)

    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
        integrity="sha384-ZSAt6UaTZ1OYvSB1fr2WXE8izMW4qnd17BZ1zaZ3TpAdIw3VEUmyupHd/k/cMCqM"
      />
    HTML
  end

  test "stylesheet_link_tag with frozen options without integrity" do
    options = { media: "print" }.freeze
    result = stylesheet_link_tag("hello_world", options)

    assert_predicate result, :html_safe?
    assert_dom_equal(<<~HTML, result)
      <link
        rel="stylesheet"
        href="/assets/hello_world-4137140a.css"
        media="print"
      />
    HTML
  end

  private
    def with_unknown_asset_fallback
      config = Rails.application.assets.config
      original, config.unknown_asset_fallback = config.unknown_asset_fallback, true
      yield
    ensure
      config.unknown_asset_fallback = original
    end
end
