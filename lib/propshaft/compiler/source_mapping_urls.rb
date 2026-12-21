# frozen_string_literal: true

require "propshaft/compiler"

class Propshaft::Compiler::SourceMappingUrls < Propshaft::Compiler
  SOURCE_MAPPING_PATTERN = %r{(//|/\*)# sourceMappingURL=(.+?\.map)([?#][^\s*]*)?(\s*?\*\/)?\s*?\Z}

  def compile(asset, input)
    input.gsub(SOURCE_MAPPING_PATTERN) do
      source_mapping_url(asset.logical_path, asset_path($2, asset.logical_path), $1, $4, $3)
    end
  end

  private
    def asset_path(source_mapping_url, logical_path)
      source_mapping_url = source_mapping_url.sub(%r{\A(?:https?:)?//[^/]+}i, "")
      rooted = source_mapping_url.start_with?("/")
      prefixed = source_mapping_url.sub!(/^(.+\/)?#{url_prefix}\//, "")
      rooted ||= !prefixed.nil?

      candidates =
        if logical_path.dirname.to_s == "."
          [ source_mapping_url ]
        elsif rooted
          [ source_mapping_url, logical_path.dirname.join(source_mapping_url).to_s ]
        else
          [ logical_path.dirname.join(source_mapping_url).to_s ]
        end

      candidates.find { |candidate| load_path.find(candidate) } || candidates.first
    end

    def source_mapping_url(logical_path, resolved_path, comment_start, comment_end, url_suffix = nil)
      if asset = load_path.find(resolved_path)
        "#{comment_start}# sourceMappingURL=#{url_prefix}/#{asset.digested_path}#{url_suffix}#{comment_end}"
      else
        Propshaft.logger.warn "Removed sourceMappingURL comment for missing asset '#{resolved_path}' from #{logical_path}"
        "#{comment_start}#{comment_end}"
      end
    end
end
