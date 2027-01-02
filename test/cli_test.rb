# frozen_string_literal: true

require_relative "test_helper"

# Tests global command-line options independently of command handlers.
class CLITest < Minitest::Test
  def test_prints_the_installed_version
    assert_output("acceptance-kit #{AcceptanceKit::VERSION}\n") do
      assert_equal 0, AcceptanceKit::CLI.call(["--version"])
    end
  end

  def test_supports_the_short_version_option
    assert_output("acceptance-kit #{AcceptanceKit::VERSION}\n") do
      assert_equal 0, AcceptanceKit::CLI.call(["-v"])
    end
  end

  def test_prints_command_help
    output, error = capture_io do
      assert_equal 0, AcceptanceKit::CLI.call(["--help"])
    end

    assert_empty error
    assert_includes output, "Usage: acceptance-kit COMMAND [OPTIONS]"
    assert_includes output, "validate-manifest PATH"
    assert_includes output, "--record URL"
    assert_includes output, "--head SHA"
    assert_includes output, "-v, --version"
  end

  def test_supports_the_short_help_option
    output, = capture_io do
      assert_equal 0, AcceptanceKit::CLI.call(["-h"])
    end

    assert_includes output, "Usage: acceptance-kit COMMAND [OPTIONS]"
  end
end
