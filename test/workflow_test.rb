require_relative "test_helper"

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

  def test_red_workflow_records_its_pinned_kit_revision
    steps = @workflows[0].fetch("jobs").fetch("prove").fetch("steps")
    proof = steps.find { |step| step["id"] == "proof" }
    assert_equal "${{ inputs.kit-ref }}",
      proof.fetch("env").fetch("ACCEPTANCE_KIT_REVISION")
    assert_equal "${{ inputs.artifact-name }}",
      proof.fetch("env").fetch("ACCEPTANCE_ARTIFACT_NAME")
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
    assert_includes paths, "build/acceptance.red-reproduce.sh"
    assert_includes paths, "build/acceptance-proof-work/logs/"
    assert_includes paths, "build/acceptance-proof-work/reports/"
    assert_equal 30, upload.fetch("with").fetch("retention-days")
  end

  def test_red_workflow_has_read_only_permissions
    assert_equal({"contents" => "read"},
      @workflows[0].fetch("permissions"))
    steps = @workflows[0].fetch("jobs").fetch("prove").fetch("steps")
    uploads = steps.select do |step|
      step["uses"] == "actions/upload-artifact@v7"
    end
    assert_equal 1, uploads.size
  end

  def test_publisher_isolates_write_permissions
    permissions = @workflows[1].fetch("jobs").fetch("publish")
      .fetch("permissions")
    assert_equal "write", permissions.fetch("issues")
    assert_equal "read", permissions.fetch("actions")
    assert_equal "write", permissions.fetch("pull-requests")
    refute @workflows[0].fetch("permissions").key?("issues")
  end

  private

  def load_workflow(name)
    YAML.safe_load_file(workflow_path(name), aliases: false)
  end

  def workflow_path(name)
    File.join(ROOT, ".github/workflows", name)
  end
end
