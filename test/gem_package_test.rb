# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Verifies the built gem installs and runs outside its source checkout.
class GemPackageTest < Minitest::Test
  def test_builds_installs_and_runs_outside_the_checkout
    Dir.mktmpdir("acceptance-kit-gem") do |directory|
      gem_home = File.join(directory, "gems")
      suite = File.join(directory, "suite")
      package = File.join(directory, "acceptance-kit.gem")
      FileUtils.mkdir_p(suite)

      run_command("gem", "build", "acceptance-kit.gemspec",
                  "--output", package, chdir: ROOT)
      assert File.file?(package)

      env = { "GEM_HOME" => gem_home, "GEM_PATH" => gem_home }
      run_command(env, "gem", "install", "--local",
                  "--install-dir", gem_home, "--no-document", package,
                  chdir: directory)
      installed = File.join(
        gem_home, "gems", "acceptance-kit-#{AcceptanceKit::VERSION}"
      )
      assert File.file?(File.join(installed, "lib/acceptance_kit.rb"))
      assert File.file?(File.join(installed, "schemas/proof-manifest.v1.schema.json"))

      FileUtils.cp(
        File.join(ROOT, "examples/proof-manifest.yml"),
        File.join(suite, ".acceptance-kit.yml")
      )
      output = run_command(env, File.join(gem_home, "bin", "acceptance-kit"),
                           "validate-manifest", ".acceptance-kit.yml", chdir: suite)
      assert_includes output, "VALID: .acceptance-kit.yml"
    end
  end

  private

  def run_command(*args, chdir:)
    environment = args.first.is_a?(Hash) ? args.shift : {}
    output, error, status = Open3.capture3(
      environment, *args, chdir: chdir
    )
    assert status.success?, "#{args.join(" ")} failed: #{error}\n#{output}"
    output
  end
end
