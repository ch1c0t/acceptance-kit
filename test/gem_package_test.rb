# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "tmpdir"

# Verifies the built gem installs and runs outside its source checkout.
class GemPackageTest < Minitest::Test
  def test_builds_installs_and_runs_outside_the_checkout
    Dir.mktmpdir("acceptance-kit-gem") do |directory|
      paths = package_paths(directory)
      build_package(paths)
      install_package(paths)
      verify_installed_files(paths)
      verify_installed_command(paths)
      verify_global_options(paths)
    end
  end

  private

  def package_paths(directory)
    {
      gem_home: File.join(directory, "gems"),
      suite: File.join(directory, "suite"),
      package: File.join(directory, "acceptance-kit.gem"),
      root: directory
    }
  end

  def build_package(paths)
    run_command("gem", "build", "acceptance-kit.gemspec",
                "--output", paths[:package], chdir: ROOT)
    assert File.file?(paths[:package])
    spec = Gem::Specification.load(File.join(ROOT, "acceptance-kit.gemspec"))
    assert_nil spec.licenses
  end

  def install_package(paths)
    FileUtils.mkdir_p(paths[:suite])
    run_command(gem_environment(paths), "gem", "install", "--local",
                "--install-dir", paths[:gem_home], "--no-document",
                paths[:package], chdir: paths[:root])
  end

  def gem_environment(paths)
    { "GEM_HOME" => paths[:gem_home], "GEM_PATH" => paths[:gem_home] }
  end

  def verify_installed_files(paths)
    installed = installed_path(paths)
    assert File.file?(File.join(installed, "lib/acceptance_kit.rb"))
    schema = "schemas/proof-manifest.v1.schema.json"
    assert File.file?(File.join(installed, schema))
  end

  def verify_installed_command(paths)
    source = File.join(ROOT, "examples/proof-manifest.yml")
    FileUtils.cp(source, File.join(paths[:suite], ".acceptance-kit.yml"))
    output = run_command(
      gem_environment(paths), File.join(paths[:gem_home], "bin/acceptance-kit"),
      "validate-manifest", ".acceptance-kit.yml", chdir: paths[:suite]
    )
    assert_includes output, "VALID: .acceptance-kit.yml"
  end

  def verify_global_options(paths)
    executable = File.join(paths[:gem_home], "bin/acceptance-kit")
    output = run_command(gem_environment(paths), executable, "--version",
                         chdir: paths[:root])
    assert_equal "acceptance-kit #{AcceptanceKit::VERSION}\n", output
    assert_equal output, run_command(
      gem_environment(paths), executable, "-v", chdir: paths[:root]
    )
    help = run_command(
      gem_environment(paths), executable, "--help", chdir: paths[:root]
    )
    assert_includes help, "Usage: acceptance-kit COMMAND [OPTIONS]"
    assert_includes help, "validate-manifest PATH"
  end

  def installed_path(paths)
    File.join(paths[:gem_home], "gems",
              "acceptance-kit-#{AcceptanceKit::VERSION}")
  end

  def run_command(*args, chdir:)
    environment = args.first.is_a?(Hash) ? args.shift : {}
    output, error, status = Open3.capture3(environment, *args, chdir: chdir)
    assert status.success?, "#{args.join(" ")} failed: #{error}\n#{output}"
    output
  end
end
