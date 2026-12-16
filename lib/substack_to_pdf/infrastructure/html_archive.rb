# frozen_string_literal: true

module SubstackPdf
  module Infrastructure
    # File-system query object for the saved HTML articles.
    class HtmlArchive
      def initialize(html_dir)
        @html_dir = html_dir
      end

      def files
        Dir[File.join(@html_dir, "*.html")].sort
      end

      def matching(only: [])
        return files if only.empty?

        files.select { |path| only.any? { |value| matches?(path, value) } }
      end


      def ordered(only: [], first: [], order: "asc", limit: nil)
        all_files = files
        filtered = only.empty? ? all_files : all_files.select do |path|
          only.any? { |value| matches?(path, value) }
        end

        first_files = first.filter_map do |item|
          match = find(item, all_files)
          warn "Warning: --first #{item} did not match any HTML file." unless match
          match
        end.uniq

        remaining = (filtered | first_files) - first_files
        ordered = first_files + sort_files(remaining, order: order)
        limit ? ordered.first(limit) : ordered
      end

      def find(reference, candidates = files)
        candidates.find { |path| matches?(path, reference) }
      end

      def matches?(path, reference)
        basename = File.basename(path, ".html")
        normalized = normalize(reference)

        return true if File.basename(path) == reference.to_s ||
                       basename == reference.to_s ||
                       basename == normalized ||
                       basename.end_with?("-#{normalized}")

        metadata = metadata_for(path)
        slug = metadata[:slug].to_s
        url = metadata[:url].to_s
        return true if !slug.empty? && slug == normalized
        return true if !url.empty? && (url == reference.to_s || normalize(url) == normalized)

        false
      end

      private

      def normalize(reference)
        Domain::Post.normalize_reference(reference)
      end

      def metadata_for(path)
        @metadata ||= {}
        @metadata[path] ||= HtmlMetadata.read(path)
      end

      def sort_files(paths, order:)
        numbered, unnumbered = paths.partition { |path| number_from_filename(path) }

        ordered = numbered.sort_by do |path|
          number = number_from_filename(path)
          key = [number, date_from_filename(path), File.basename(path)]
          order == "desc" ? [-number, *key[1..]] : key
        end

        ordered + unnumbered.sort_by { |path| [date_from_filename(path), File.basename(path)] }
      end

      def date_from_filename(path)
        date = metadata_for(path)[:date].to_s
        return date unless date.empty?

        match = File.basename(path).match(/\A(\d{4}-\d{2}-\d{2})-/)
        match ? match[1] : ""
      end

      def number_from_filename(path)
        slug = metadata_for(path)[:slug].to_s
        slug = File.basename(path, ".html").sub(/\A\d{4}-\d{2}-\d{2}-/, "") if slug.empty?
        match = slug.match(/-(\d+)\z/)
        match && match[1].to_i
      end
    end
  end
end
