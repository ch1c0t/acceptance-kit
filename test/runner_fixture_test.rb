require_relative "test_helper"
require "fileutils"
require "tmpdir"

class RunnerFixtureTest < Minitest::Test
  def test_builds_and_caches_pinned_fixture
    Dir.mktmpdir do |dir|
      source = File.join(dir, "source")
      FileUtils.mkdir_p(source)
      git("init", source)
      git("-C", source, "config", "user.name", "Fixture")
      git("-C", source, "config", "user.email", "fixture@example.test")
      File.write(File.join(source, "marker"), "fixture")
      git("-C", source, "add", "marker")
      git("-C", source, "commit", "-m", "fixture")
      ref = IO.popen(["git", "-C", source, "rev-parse", "HEAD"],
        &:read).strip
      target = {"repository" => "owner/project",
        "clone_url" => "file://#{source}", "revision" => ref,
        "build" => [["mkdir", "-p", "out"], ["touch", "out/app"],
          ["chmod", "+x", "out/app"]], "artifact" => "out/app"}
      proof = {"known_bad" => target}
      fixture = AcceptanceKit::Fixture.new(File.join(dir, "work"))
      binary = fixture.build(proof)
      assert File.executable?(binary)
      assert_equal binary, fixture.build(proof)
    end
  end

  def git(*args)
    system("git", *args, exception: true, out: File::NULL)
  end
end
