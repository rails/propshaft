# frozen_string_literal: true

module Propshaft
  # Helper module that provides asset path resolution and integrity support for Rails applications.
  #
  # This module extends Rails' built-in asset helpers with additional functionality:
  # - Subresource Integrity (SRI) support for enhanced security
  # - Bulk stylesheet inclusion with :all and :app options
  # - Asset path resolution with proper error handling
  #
  # == Subresource Integrity (SRI) Support
  #
  # SRI helps protect against malicious modifications of assets by ensuring that
  # resources fetched from CDNs or other sources haven't been tampered with.
  #
  # SRI is automatically enabled in secure contexts (HTTPS or local development)
  # when the 'integrity' option is set to true:
  #
  #   <%= stylesheet_link_tag "application", integrity: true %>
  #   <%= javascript_include_tag "application", integrity: true %>
  #
  # This will generate integrity hashes and include them in the HTML:
  #
  #   <link rel="stylesheet" href="/assets/application-abc123.css"
  #         integrity="sha256-xyz789...">
  #   <script src="/assets/application-def456.js"
  #           integrity="sha256-uvw012..."></script>
  #
  # == Bulk Stylesheet Inclusion
  #
  # The stylesheet_link_tag helper supports special symbols for bulk inclusion:
  # - :all - includes all CSS files known to the asset resolver
  # - :app - includes only CSS files from the application's app/assets
  #
  #   <%= stylesheet_link_tag :all %>  # All stylesheets
  #   <%= stylesheet_link_tag :app %>  # Only app stylesheets
  module Helper
    # Computes the Subresource Integrity (SRI) hash for the given asset path.
    #
    # This method generates a cryptographic hash of the asset content that can be used
    # to verify the integrity of the resource when it's loaded by the browser.
    #
    #   asset_integrity("application.css")
    #   # => "sha256-xyz789abcdef..."
    def asset_integrity(path, options = {})
      path = _path_with_extname(path, options)
      Rails.application.assets.resolver.integrity(path)
    end

    # Resolves the full path for an asset, raising an error if not found.
    #
    # When <tt>config.assets.unknown_asset_fallback</tt> is enabled, a missing asset is
    # logged and reported to the Rails error reporter as handled instead, and the path
    # Rails would compute without an asset pipeline is returned (as with <tt>skip_pipeline: true</tt>).
    def compute_asset_path(path, options = {})
      Rails.application.assets.resolver.resolve(path) || raise(MissingAssetError.new(path))
    rescue MissingAssetError => error
      raise unless Rails.application.assets.config.unknown_asset_fallback

      Propshaft.logger.warn(error.message)
      Rails.error.report(error, handled: true)
      public_compute_asset_path(path, options)
    end

    # Enhanced +stylesheet_link_tag+ with integrity support and bulk inclusion options.
    #
    # In addition to the standard Rails functionality, this method supports:
    # * Automatic SRI (Subresource Integrity) hash generation in secure contexts
    # * Add an option to call +stylesheet_link_tag+ with +:all+ to include every css
    #   file known to the asset resolver or +:app+ to include css files found in the
    #   application's <tt>app/assets</tt>, which will exclude lib/ and plugins.
    #
    # ==== Options
    #
    # * <tt>:integrity</tt> - Enable SRI hash generation
    #
    # ==== Examples
    #
    #   stylesheet_link_tag "application", integrity: true
    #   # => <link rel="stylesheet" href="/assets/application-abc123.css"
    #   #          integrity="sha256-xyz789...">
    #
    #   stylesheet_link_tag :all    # All stylesheets known to the resolver
    #   stylesheet_link_tag :app    # Only app/assets stylesheets
    def stylesheet_link_tag(*sources)
      options = sources.extract_options!

      case sources.first
      when :all
        sources = all_stylesheets_paths
      when :app
        sources = app_stylesheets_paths
      end

      _build_asset_tags(sources, options, :stylesheet) { |source, opts| super(source, opts) }
    end

    # Enhanced +javascript_include_tag+ with automatic SRI (Subresource Integrity) support.
    #
    # This method extends Rails' built-in +javascript_include_tag+ to automatically
    # generate and include integrity hashes when running in secure contexts.
    #
    # ==== Options
    #
    # * <tt>:integrity</tt> - Enable SRI hash generation
    #
    # ==== Examples
    #
    #   javascript_include_tag "application", integrity: true
    #   # => <script src="/assets/application-abc123.js"
    #   #           integrity="sha256-xyz789..."></script>
    def javascript_include_tag(*sources)
      options = sources.extract_options!

      _build_asset_tags(sources, options, :javascript) { |source, opts| super(source, opts) }
    end

    # Returns a sorted and unique array of logical paths for all stylesheets known to the resolver.
    def all_stylesheets_paths
      Rails.application.assets.resolver.asset_paths_by_type("css")
    end

    # Returns a sorted and unique array of logical paths for all stylesheets in the application's app/assets.
    def app_stylesheets_paths
      assets = Rails.application.assets

      assets.resolver.app_asset_paths_by_type("css") || assets.load_path.app_asset_paths_by_type("css")
    end

    private
      # Core method that builds asset tags with optional integrity support.
      #
      # This method handles the common logic for both +stylesheet_link_tag+ and
      # +javascript_include_tag+, including SRI hash generation and HTML tag creation.
      def _build_asset_tags(sources, options, asset_type)
        if options.key?(:integrity) || options.key?("integrity")
          options = options.stringify_keys
          integrity = _compute_integrity?(options)
        else
          integrity = false
        end

        if sources.size == 1
          source = sources.first
          options["integrity"] = asset_integrity(source, type: asset_type) if integrity
          return yield(source, options).html_safe
        end

        sources.map { |source|
          options["integrity"] = asset_integrity(source, type: asset_type) if integrity
          yield(source, options)
        }.join("\n").html_safe
      end

      # Determines whether integrity hashes should be computed for assets.
      #
      # Integrity is only computed in secure contexts (HTTPS or local development)
      # and when explicitly requested via the +integrity+ option.
      def _compute_integrity?(options)
        if _secure_subresource_integrity_context?
          case options["integrity"]
          when nil, false, true
            options.delete("integrity") == true
          end
        else
          options.delete "integrity"
          false
        end
      end

      # Checks if the current context is secure enough for Subresource Integrity.
      #
      # SRI is only beneficial in secure contexts. Returns true when:
      # * The request is made over HTTPS (SSL), OR
      # * The request is local (development environment)
      def _secure_subresource_integrity_context?
        respond_to?(:request) && self.request && (self.request.local? || self.request.ssl?)
      end

      # Ensures the asset path includes the appropriate file extension.
      def _path_with_extname(path, options)
        "#{path}#{compute_asset_extname(path, options)}"
      end
  end
end
