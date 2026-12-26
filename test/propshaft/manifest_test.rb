# frozen_string_literal: true

require "test_helper"
require "propshaft/manifest"

class Propshaft::ManifestTest < ActiveSupport::TestCase
  test "serializes to the extensible manifest format with integrity hash value" do
    manifest = create_manifest("sha384")
    parsed_manifest = JSON.parse(manifest.to_json)

    manifest_entry = parsed_manifest["one.txt"]
    assert_equal "one-f2e1ec14.txt", manifest_entry["digested_path"]
    assert_equal "sha384-LdS8l2QTAF8bD8WPb8QSQv0skTWHhmcnS2XU5LBkVQneGzqIqnDRskQtJvi7ADMe", manifest_entry["integrity"]

    manifest_entry = parsed_manifest["another.css"]
    assert_equal "another-c464b1ee.css", manifest_entry["digested_path"]
    assert_equal "sha384-jUiHGq2aPNACr4g68crM1I28TitXJKYhEgokcX6W5VYGwufEKQxfLpe4GakM84ex", manifest_entry["integrity"]
  end

  test "serializes to the extensible manifest format without integrity hash algorithm" do
    manifest = create_manifest
    parsed_manifest = JSON.parse(manifest.to_json)

    manifest_entry = parsed_manifest["one.txt"]
    assert_equal "one-f2e1ec14.txt", manifest_entry["digested_path"]
    assert_nil manifest_entry["integrity"]

    manifest_entry = parsed_manifest["another.css"]
    assert_equal "another-c464b1ee.css", manifest_entry["digested_path"]
    assert_nil manifest_entry["integrity"]
  end

  test "digest changes with the entries, but not with their order" do
    one = Propshaft::Manifest::ManifestEntry.new(logical_path: "one.css", digested_path: "one-1.css", integrity: nil)
    two = Propshaft::Manifest::ManifestEntry.new(logical_path: "two.css", digested_path: "two-1.css", integrity: nil)
    changed = Propshaft::Manifest::ManifestEntry.new(logical_path: "two.css", digested_path: "two-2.css", integrity: nil)
    with_integrity = Propshaft::Manifest::ManifestEntry.new(logical_path: "two.css", digested_path: "two-1.css", integrity: "sha256-abc")

    digest = manifest_with(one, two).digest

    assert_equal digest, manifest_with(two, one).digest
    assert_not_equal digest, manifest_with(one, changed).digest
    assert_not_equal digest, manifest_with(one, with_integrity).digest
    assert_not_equal digest, manifest_with(one).digest
  end

  test "loads from new extensible manifest format" do
    manifest_path = Pathname.new("#{__dir__}/../fixtures/new_manifest_format/.manifest.json")
    manifest = Propshaft::Manifest.from_path(manifest_path)

    entry = manifest["one.txt"]
    assert_not_nil entry
    assert_equal "one.txt", entry.logical_path
    assert_equal "one-f2e1ec14.txt", entry.digested_path
    assert_equal "sha384-LdS8l2QTAF8bD8WPb8QSQv0skTWHhmcnS2XU5LBkVQneGzqIqnDRskQtJvi7ADMe", entry.integrity
    assert_equal true, entry.app
    assert_equal false, manifest["another.css"].app
  end

  test "logical paths by content type only groups app assets when asked" do
    manifest_path = Pathname.new("#{__dir__}/../fixtures/new_manifest_format/.manifest.json")
    manifest = Propshaft::Manifest.from_path(manifest_path)

    assert_equal [ "another.css", "hello_world.css" ], manifest.logical_paths_by_content_type[Mime[:css]]
    assert_equal [ "hello_world.css" ], manifest.logical_paths_by_content_type(app: true)[Mime[:css]]
  end

  test "knows app assets when the manifest records them" do
    manifest_path = Pathname.new("#{__dir__}/../fixtures/new_manifest_format/.manifest.json")

    assert_predicate Propshaft::Manifest.from_path(manifest_path), :knows_app_assets?
  end

  test "does not know app assets for manifests written before they were recorded" do
    manifest_path = Pathname.new("#{__dir__}/../fixtures/output/.manifest.json")

    assert_not_predicate Propshaft::Manifest.from_path(manifest_path), :knows_app_assets?
  end

  test "does not know app assets when the manifest is empty" do
    assert_not_predicate Propshaft::Manifest.new, :knows_app_assets?
  end

  test "loads from old simple manifest format" do
    manifest_path = Pathname.new("#{__dir__}/../fixtures/output/.manifest.json")
    manifest = Propshaft::Manifest.from_path(manifest_path)

    entry = manifest["one.txt"]
    assert_not_nil entry
    assert_equal "one.txt", entry.logical_path
    assert_equal "one-f2e1ec14.txt", entry.digested_path
    assert_nil entry.integrity
  end

  test "push method adds entry to manifest" do
    manifest = Propshaft::Manifest.new
    entry = Propshaft::Manifest::ManifestEntry.new(
      logical_path: "test.js",
      digested_path: "test-abc123.js",
      integrity: "sha384-test"
    )

    manifest.push(entry)
    retrieved_entry = manifest["test.js"]

    assert_equal entry, retrieved_entry
    assert_equal "test.js", retrieved_entry.logical_path
    assert_equal "test-abc123.js", retrieved_entry.digested_path
    assert_equal "sha384-test", retrieved_entry.integrity
  end

  test "<< alias works for push method" do
    manifest = Propshaft::Manifest.new
    entry = Propshaft::Manifest::ManifestEntry.new(
      logical_path: "test.css",
      digested_path: "test-def456.css",
      integrity: nil
    )

    manifest << entry
    retrieved_entry = manifest["test.css"]

    assert_equal entry, retrieved_entry
    assert_equal "test.css", retrieved_entry.logical_path
    assert_equal "test-def456.css", retrieved_entry.digested_path
    assert_nil retrieved_entry.integrity
  end

  test "logical_paths_by_content_type groups sorted logical paths" do
    manifest = create_manifest
    manifest << css_entry("z.css")
    manifest << css_entry("a.css")
    manifest << css_entry("nested/m.css")

    grouped = manifest.logical_paths_by_content_type

    assert_equal [ "a.css", "another.css", "nested/m.css", "z.css" ], grouped[Mime::Type.lookup("text/css")]
    assert_equal [ "one.txt" ], grouped[Mime::Type.lookup("text/plain")]
    assert_nil grouped[Mime::Type.lookup("image/png")]
  end

  test "logical_paths_by_content_type groups unrecognized extensions under nil" do
    manifest = create_manifest
    manifest << Propshaft::Manifest::ManifestEntry.new(
      logical_path: "source.js.map", digested_path: "source-abc123.js.map", integrity: nil
    )

    assert_equal [ "source.js.map" ], manifest.logical_paths_by_content_type[nil]
  end

  test "logical_paths_by_content_type reflects entries at the time it is called" do
    manifest = create_manifest
    assert_equal [ "another.css" ], manifest.logical_paths_by_content_type[Mime::Type.lookup("text/css")]

    manifest.delete("another.css")
    assert_nil manifest.logical_paths_by_content_type[Mime::Type.lookup("text/css")]
  end

  test "[] accessor returns nil for missing entries" do
    manifest = Propshaft::Manifest.new
    assert_nil manifest["nonexistent.js"]
  end

  test "delete method removes entry and returns it" do
    manifest = Propshaft::Manifest.new
    entry = Propshaft::Manifest::ManifestEntry.new(
      logical_path: "test.js",
      digested_path: "test-abc123.js",
      integrity: "sha384-test"
    )

    manifest.push(entry)
    assert_equal entry, manifest["test.js"]

    deleted_entry = manifest.delete("test.js")
    assert_equal entry, deleted_entry
    assert_nil manifest["test.js"]
  end

  test "delete method returns nil for missing entries" do
    manifest = Propshaft::Manifest.new
    assert_nil manifest.delete("nonexistent.js")
  end

  test "delete method with multiple entries" do
    manifest = Propshaft::Manifest.new

    entry1 = Propshaft::Manifest::ManifestEntry.new(
      logical_path: "app.js",
      digested_path: "app-abc123.js",
      integrity: "sha384-test1"
    )

    entry2 = Propshaft::Manifest::ManifestEntry.new(
      logical_path: "style.css",
      digested_path: "style-def456.css",
      integrity: "sha384-test2"
    )

    manifest.push(entry1)
    manifest.push(entry2)

    assert_equal entry1, manifest["app.js"]
    assert_equal entry2, manifest["style.css"]

    deleted_entry = manifest.delete("app.js")
    assert_equal entry1, deleted_entry
    assert_nil manifest["app.js"]
    assert_equal entry2, manifest["style.css"]
  end

  test "push_asset method creates entry from asset" do
    manifest = Propshaft::Manifest.new(integrity_hash_algorithm: "sha384")
    asset = find_asset("one.txt")

    manifest.push_asset(asset)
    entry = manifest["one.txt"]

    assert_not_nil entry
    assert_equal "one.txt", entry.logical_path
    assert_equal "one-f2e1ec14.txt", entry.digested_path
    assert_not_nil entry.integrity
    assert entry.integrity.start_with?("sha384-")
    assert_equal false, entry.app
  end

  test "push_asset records assets from app paths" do
    manifest = Propshaft::Manifest.new
    manifest.push_asset(find_asset("one.txt", app: true))

    assert_equal true, manifest["one.txt"].app
    assert_predicate manifest, :knows_app_assets?
  end

  test "push_asset without integrity algorithm" do
    manifest = Propshaft::Manifest.new
    asset = find_asset("one.txt")

    manifest.push_asset(asset)
    entry = manifest["one.txt"]

    assert_not_nil entry
    assert_equal "one.txt", entry.logical_path
    assert_equal "one-f2e1ec14.txt", entry.digested_path
    assert_nil entry.integrity
  end

  test "transform_values applies block to all entries" do
    manifest = Propshaft::Manifest.new

    entry1 = Propshaft::Manifest::ManifestEntry.new(
      logical_path: "app.js",
      digested_path: "app-abc123.js",
      integrity: "sha384-test1"
    )

    entry2 = Propshaft::Manifest::ManifestEntry.new(
      logical_path: "style.css",
      digested_path: "style-def456.css",
      integrity: nil
    )

    manifest.push(entry1)
    manifest.push(entry2)

    # Transform to get digested_path
    hash = manifest.transform_values { |entry| entry.digested_path }
    assert_equal({ "app.js" => "app-abc123.js", "style.css" => "style-def456.css" }, hash)

    # Transform to get integrity
    hash = manifest.transform_values { |entry| entry.integrity }
    assert_equal({ "app.js" => "sha384-test1", "style.css" => nil }, hash)

    # Transform to get logical_path (for demonstration)
    hash = manifest.transform_values { |entry| entry.logical_path }
    assert_equal({ "app.js" => "app.js", "style.css" => "style.css" }, hash)
  end

  test "transform_values returns empty hash for empty manifest" do
    manifest = Propshaft::Manifest.new
    assert_equal({}, manifest.transform_values { |entry| entry.digested_path })
  end

  private
    def manifest_with(*entries)
      Propshaft::Manifest.new.tap { |manifest| entries.each { |entry| manifest << entry } }
    end

    def create_manifest(integrity_hash_algorithm = nil)
      Propshaft::Manifest.new(integrity_hash_algorithm: integrity_hash_algorithm).tap do |manifest|
        manifest.push_asset(find_asset("one.txt"))
        manifest.push_asset(find_asset("another.css"))
      end
    end

    def css_entry(logical_path, digested_path: "#{logical_path}-abc123.css")
      Propshaft::Manifest::ManifestEntry.new(
        logical_path: logical_path, digested_path: digested_path, integrity: nil
      )
    end

    def find_asset(logical_path, app: false)
      root_path = Pathname.new("#{__dir__}/../fixtures/assets/first_path")
      path = root_path.join(logical_path)

      assembly = Propshaft::Assembly.new(ActiveSupport::OrderedOptions.new.tap { |config|
        config.paths = [ root_path ]
        config.app_paths = app ? [ root_path ] : []
        config.compilers = [ [ "text/css", Propshaft::Compiler::CssAssetUrls ] ]
      })

      Propshaft::Asset.new(path, logical_path: logical_path, load_path: assembly.load_path)
    end
end
