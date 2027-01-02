# frozen_string_literal: true

require "fileutils"
require "open3"

# Builds a tiny local Git source for fixture tests.
class FixtureTestSource
  def initialize(root, format: "sha1")
    @source = File.join(root, "source")
    create_repository(format)
  end

  def proof(id)
    { "id" => id, "known_bad" => target }
  end

  private

  def target
    { "repository" => "owner/project",
      "clone_url" => "file://#{@source}",
      "revision" => git("-C", @source, "rev-parse", "HEAD"),
      "build" => [["mkdir", "-p", "out"], ["touch", "out/app"],
                  ["chmod", "+x", "out/app"]],
      "artifact" => "out/app" }
  end

  def create_repository(format)
    FileUtils.mkdir_p(@source)
    git("init", "--object-format=#{format}", @source)
    configure_git
    File.write(File.join(@source, "marker"), "fixture")
    git("-C", @source, "add", "marker")
    git("-C", @source, "commit", "-m", "fixture")
  end

  def configure_git
    git("-C", @source, "config", "user.name", "Fixture")
    git("-C", @source, "config", "user.email", "fixture@example.test")
  end

  def git(*args)
    output, error, status = Open3.capture3("git", *args)
    raise error unless status.success?

    output.strip
  end
end
