# frozen_string_literal: true

require "cgi"

module SubstackPdf
  module Infrastructure
    # Reads and writes the small set of post identity tags embedded in saved
    # HTML. Title-based filenames need these tags to detect already-saved posts,
    # resolve duplicate titles, match --post references and keep chronological
    # order when combining PDFs.
    module HtmlMetadata
      FIELDS = {
        "substack-post-id" => :id,
        "substack-post-slug" => :slug,
        "substack-post-date" => :date,
        "substack-post-url" => :url
      }.freeze
      HEAD_BYTES = 16_384

      def self.tags(post)
        values = {
          "substack-post-id" => post.id,
          "substack-post-slug" => post.slug,
          "substack-post-date" => post.date_string,
          "substack-post-url" => post.canonical_url
        }

        FIELDS.keys.filter_map do |name|
          value = values[name].to_s
          next if value.empty?

          %(<meta name="#{name}" content="#{CGI.escapeHTML(value)}">)
        end.join("\n    ")
      end

      def self.read(path)
        head = File.open(path, "rb") { |file| file.read(HEAD_BYTES) }.to_s
        head = head.force_encoding("UTF-8").scrub

        FIELDS.each_with_object({}) do |(name, key), result|
          result[key] = extract(head, name)
        end
      end

      def self.extract(html, name)
        escaped = Regexp.escape(name)
        pattern = /<meta\s+(?=[^>]*\bname=["']#{escaped}["'])[^>]*>/i
        tag = html[pattern]
        return nil unless tag

        content = tag[/\bcontent=["']([^"']*)["']/i, 1]
        content && CGI.unescapeHTML(content)
      end
    end
  end
end
