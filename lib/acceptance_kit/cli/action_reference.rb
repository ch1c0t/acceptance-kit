# frozen_string_literal: true

module AcceptanceKit
  # Parses an Action uses: value and rewrites its scalar without losing comments.
  class ActionReference
    REFERENCE = %r{\A(?<path>[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)+)@(?<ref>[^ \t]+)\z}

    attr_reader :path, :repository, :ref, :major

    def self.parse(value, line, end_column)
      return if ignored?(value)

      path, ref = reference_parts(value)
      repository = repository_for(path)
      comment = line.byteslice(end_column..-1).to_s
      new(path, repository, ref, major_for(ref, comment, value))
    end

    def initialize(path, repository, ref, major)
      @path = path
      @repository = repository
      @ref = ref
      @major = major
    end

    def rewrite_line(line, node, release)
      raw = line.byteslice(
        node.start_column, node.end_column - node.start_column
      )
      value = "#{path}@#{release.revision}"
      scalar = quoted_scalar(raw, value)
      suffix = rewrite_suffix(line, node.end_column, release.version)
      line.byteslice(0, node.start_column) + scalar + suffix
    end

    private

    def self.ignored?(value)
      value.start_with?("./", "docker://", "${{")
    end

    def self.reference_parts(value)
      match = REFERENCE.match(value)
      raise Error, "unsupported Action reference: #{value}" unless match

      [match[:path], match[:ref]]
    end

    def self.repository_for(path)
      segments = path.split("/")
      Validation.repository(
        segments.take(2).join("/"), "GitHub Action repository"
      )
    end

    def self.major_for(ref, comment, value)
      match = if ref.match?(Validation::SHA)
                comment.match(/#\s*v?(\d+)\.\d+\.\d+\b/)
              else
                ref.match(/\Av?(\d+)(?:\.\d+)?(?:\.\d+)?\z/)
              end
      raise Error, "cannot infer Action major for #{value}; add a version comment" unless
        match

      match[1].to_i
    end

    private_class_method :ignored?, :reference_parts, :repository_for,
                         :major_for

    def quoted_scalar(raw, value)
      return %("#{value}") if raw.start_with?('"')
      return "'#{value}'" if raw.start_with?("'")

      value
    end

    def rewrite_suffix(line, end_column, version)
      suffix = line.byteslice(end_column..-1).to_s
      newline = suffix[/\r?\n\z/].to_s
      tail = suffix.byteslice(0, suffix.bytesize - newline.bytesize)
      spacing = tail[/\A[ \t]*/].to_s
      comment = tail.byteslice(spacing.bytesize..-1).to_s
      return " # #{version}#{newline}" unless comment.start_with?("#")

      "#{spacing}#{versioned_comment(comment, version)}#{newline}"
    end

    def versioned_comment(comment, version)
      current = comment.match(/\A#\s*v?\d+\.\d+\.\d+\b/)
      return comment.sub(current[0], "# #{version}") if current

      "# #{version}; #{comment.sub(/\A#\s*/, "")}"
    end
  end
end
