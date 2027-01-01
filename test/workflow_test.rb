# frozen_string_literal: true

require_relative "test_helper"

# Tests the reusable proof and publication GitHub Actions workflows.
class WorkflowTest < Minitest::Test
  def setup
    @paths = %w[red-proof.yml publish-red-proof.yml]
    @workflows = @paths.map { |path| load_workflow(path) }
  end

  def test_both_workflows_are_reusable
    @workflows.each do |workflow|
      trigger = workflow["on"] || workflow[true]
      assert_includes trigger.keys, "workflow_call"
    end
  end

  def test_expression_braces_are_balanced
    @paths.each do |name|
      source = File.read(workflow_path(name))
      openings = source.scan(/\$\{\{/).size
      expressions = source.scan(/\$\{\{.*?\}\}/m).size
      assert_equal openings, expressions, name
    end
  end

  def test_red_workflow_resolves_the_pr_manifest_revision
    assert_proposed_manifest_resolution
    assert_selected_kit_checkout
    assert_no_external_kit_ref(@workflows[0])
  end

  def assert_proposed_manifest_resolution
    steps = @workflows[0].fetch("jobs").fetch("prove").fetch("steps")
    resolve = steps.find { |step| step["id"] == "kit" }
    assert_includes resolve.fetch("name"), "proposed manifest"
  end

  def assert_selected_kit_checkout
    steps = @workflows[0].fetch("jobs").fetch("prove").fetch("steps")
    checkout = selected_kit_checkout(steps)
    assert_equal "${{ steps.kit.outputs.revision }}",
                 checkout.dig("with", "ref")
  end

  def selected_kit_checkout(steps)
    steps.find do |step|
      step["name"] == "Check out selected Acceptance Kit (SHA-256)"
    end
  end

  def assert_no_external_kit_ref(workflow)
    trigger = workflow["on"] || workflow[true]
    inputs = trigger.fetch("workflow_call").fetch("inputs")
    refute inputs.key?("kit-ref")
  end

  def test_publisher_uses_trusted_default_branch_configuration
    assert_trusted_configuration_checkout
    assert_trusted_kit_resolution
    assert_selected_publisher_kit_checkout
    assert_no_external_kit_ref(@workflows[1])
  end

  def assert_trusted_configuration_checkout
    steps = @workflows[1].fetch("jobs").fetch("publish").fetch("steps")
    config = steps.find do |step|
      step["name"] == "Check out trusted suite configuration (SHA-256)"
    end
    assert_equal "${{ inputs.suite-default-branch }}",
                 config.dig("with", "ref")
  end

  def assert_trusted_kit_resolution
    steps = @workflows[1].fetch("jobs").fetch("publish").fetch("steps")
    resolve = steps.find { |step| step["id"] == "kit" }
    assert_includes resolve.fetch("name"), "trusted configuration"
  end

  def assert_selected_publisher_kit_checkout
    steps = @workflows[1].fetch("jobs").fetch("publish").fetch("steps")
    checkout = selected_kit_checkout(steps)
    assert_equal "${{ steps.kit.outputs.revision }}",
                 checkout.dig("with", "ref")
  end

  def test_red_workflow_pins_the_runner_and_ruby
    trigger = @workflows[0]["on"] || @workflows[0][true]
    inputs = trigger.fetch("workflow_call").fetch("inputs")
    assert_equal "4.1.0", inputs.fetch("ruby-version").fetch("default")
    assert_equal "ubuntu-26.04",
                 @workflows[0].fetch("jobs").fetch("prove").fetch("runs-on")
  end

  def test_red_workflow_uploads_diagnostics
    steps = @workflows[0].fetch("jobs").fetch("prove").fetch("steps")
    upload = steps.find { |step| step["uses"] == "actions/upload-artifact@v7" }
    paths = upload.fetch("with").fetch("path")
    assert_includes paths, "build/acceptance.red-reproduce.rb"
    assert_includes paths, "build/acceptance.red-reproduce.sh"
    assert_includes paths, "build/acceptance-proof-work/logs/"
    assert_includes paths, "build/acceptance-proof-work/reports/"
    assert_equal 30, upload.fetch("with").fetch("retention-days")
  end

  def test_red_workflow_uploads_a_standalone_ruby_reproducer
    steps = @workflows[0].fetch("jobs").fetch("prove").fetch("steps")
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
    steps = @workflows[1].fetch("jobs").fetch("publish").fetch("steps")
    publish = steps.find { |step| step["name"] == "Publish or update the RED proof comment" }
    assert_includes publish.fetch("run"),
                    '--artifact-name "${{ inputs.artifact-name }}"'
  end

  def test_red_workflow_has_read_only_permissions
    assert_equal({ "contents" => "read" },
                 @workflows[0].fetch("permissions"))
    assert_equal "write",
                 @workflows[1].dig("jobs", "publish", "permissions", "issues")
  end

  private

  def load_workflow(name)
    YAML.safe_load_file(workflow_path(name), aliases: false)
  end

  def workflow_path(name)
    File.join(ROOT, ".github/workflows", name)
  end
end
