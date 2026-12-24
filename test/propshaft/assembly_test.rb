# frozen_string_literal: true

require "test_helper"
require "propshaft/assembly"
require "active_support/ordered_options"

class Propshaft::AssemblyTest < ActiveSupport::TestCase
  test "uses static resolver when manifest is present" do
    assembly = Propshaft::Assembly.new(ActiveSupport::OrderedOptions.new.tap { |config|
      config.output_path = Pathname.new("#{__dir__}/../fixtures/output")
      config.manifest_path = config.output_path.join(".manifest.json")
      config.prefix = "/assets"
    })

    assert assembly.resolver.is_a?(Propshaft::Resolver::Static)
  end

  test "uses dynamic resolver when manifest is missing" do
    assembly = Propshaft::Assembly.new(ActiveSupport::OrderedOptions.new.tap { |config|
      config.output_path = Pathname.new("#{__dir__}/../fixtures/assets")
      config.manifest_path = config.output_path.join(".manifest.json")
      config.prefix = "/assets"
    })

    assert assembly.resolver.is_a?(Propshaft::Resolver::Dynamic)
  end

  test "costly methods are memoized" do
    assembly = Propshaft::Assembly.new(ActiveSupport::OrderedOptions.new.tap { |config|
      config.output_path = Pathname.new("#{__dir__}/../fixtures/assets")
      config.manifest_path = config.output_path.join(".manifest.json")
      config.prefix = "/assets"
    })

    assert_equal assembly.resolver.object_id, assembly.resolver.object_id
    assert_equal assembly.load_path.object_id, assembly.load_path.object_id
  end

  test "instantiates a valid processor" do
    assembly = Propshaft::Assembly.new(ActiveSupport::OrderedOptions.new.tap { |config|
      config.output_path = Pathname.new("#{__dir__}/../fixtures/assets")
      config.manifest_path = config.output_path.join(".manifest.json")
      config.prefix = "/assets"
    })

    assert assembly.processor.is_a?(Propshaft::Processor)
  end

  test "digest is the same with and without a manifest" do
    Dir.mktmpdir do |dir|
      config = ActiveSupport::OrderedOptions.new.tap do |config|
        config.paths = [ Pathname.new("#{__dir__}/../fixtures/assets/first_path") ]
        config.output_path = Pathname.new(dir)
        config.manifest_path = config.output_path.join(".manifest.json")
        config.prefix = "/assets"
      end

      dynamic = Propshaft::Assembly.new(config)
      digest = dynamic.digest
      dynamic.processor.process
      static = Propshaft::Assembly.new(config)

      assert static.resolver.is_a?(Propshaft::Resolver::Static)
      assert_equal digest, static.digest
    end
  end
end
