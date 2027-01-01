# frozen_string_literal: true

require_relative "test_helper"

# Tests standalone RED artifact uploads and publisher wiring.
class WorkflowArtifactTest < Minitest::Test
  def setup
    @red = load_workflow("red-proof.yml")
    @publisher = load_workflow("publish-red-proof.yml")
  end

  def test_red_workflow_uploads_a_standalone_ruby_reproducer
    steps = @red.fetch("jobs").fetch("prove").fetch("steps")
    upload = steps.find do |step|
      step["uses"] == "actions/upload-artifact@v7" &&
        step.dig("with", "archive") == false
    end
    refute_nil upload
    assert_equal "build/acceptance.red-reproduce.rb",
                 upload.dig("with", "path")
    assert_equal 30, upload.dig("with", "retention-days")
  end

  def test_publisher_passes_the_bundle_artifact_name
    steps = @publisher.fetch("jobs").fetch("publish").fetch("steps")
    publish = steps.find { |step| step["name"] == "Publish or update the RED proof comment" }
    assert_includes publish.fetch("run"),
                    '--artifact-name "${{ inputs.artifact-name }}"'
  end

  private

  def load_workflow(name)
    path = File.join(ROOT, ".github/workflows", name)
    YAML.safe_load_file(path, aliases: false)
  end
end
