require_relative "test_helper"

class WorkflowTest < Minitest::Test
  def setup
    @red = load_workflow("red-proof.yml")
    @publisher = load_workflow("publish-red-proof.yml")
  end

  def test_both_workflows_are_reusable
    [@red, @publisher].each do |workflow|
      trigger = workflow["on"] || workflow[true]
      assert_includes trigger.keys, "workflow_call"
    end
  end

  def test_red_workflow_has_read_only_permissions
    assert_equal({"contents" => "read"}, @red.fetch("permissions"))
    steps = @red.fetch("jobs").fetch("prove").fetch("steps")
    uploads = steps.select do |step|
      step["uses"] == "actions/upload-artifact@v7"
    end
    assert_equal 1, uploads.size
  end

  def test_publisher_isolates_write_permissions
    permissions = @publisher.fetch("jobs").fetch("publish")
      .fetch("permissions")
    assert_equal "write", permissions.fetch("issues")
    assert_equal "read", permissions.fetch("actions")
    assert_equal "read", permissions.fetch("pull-requests")
    refute @red.fetch("permissions").key?("issues")
  end

  private

  def load_workflow(name)
    path = File.join(ROOT, ".github/workflows", name)
    YAML.safe_load_file(path, aliases: false)
  end
end
