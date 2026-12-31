# frozen_string_literal: true

require_relative "test_helper"

# Tests validation of manifest runner configuration.
class ManifestRunnerTest < Minitest::Test
  def setup
    @data = YAML.safe_load_file(
      File.join(ROOT, "examples/proof-manifest.yml")
    )
  end

  def test_accepts_runner_adapter
    assert_equal "rspec-json-v1",
                 AcceptanceKit::Manifest.validate(@data).fetch("runner").fetch("adapter")
  end

  def test_accepts_root_setup_commands
    @data["runner"]["setup"] = [%w[bundle install]]
    assert_equal [%w[bundle install]],
                 AcceptanceKit::Manifest.validate(@data).fetch("runner").fetch("setup")
  end

  def test_rejects_empty_setup_command
    @data["runner"]["setup"] = [[]]
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end

  def test_rejects_unknown_command_placeholder
    @data["runner"]["command"][0] = "{shell}"
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end

  def test_requires_fixture_artifact_binding
    @data["runner"]["environment"] = {}
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end

  def test_requires_report_placeholder
    @data["runner"]["command"].delete("{report}")
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::Manifest.validate(@data)
    end
  end
end
