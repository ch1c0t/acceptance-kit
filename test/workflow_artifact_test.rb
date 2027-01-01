# frozen_string_literal: true

require_relative "test_helper"

# Tests durable RED archives and publisher workflow wiring.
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
    assert_equal "acceptance.red-reproduce.rb", upload.dig("with", "name")
    assert_equal "build/acceptance.red-reproduce.rb",
                 upload.dig("with", "path")
    assert_equal 30, upload.dig("with", "retention-days")
  end

  def test_red_workflow_builds_and_uploads_the_pinned_sources
    steps = @red.fetch("jobs").fetch("prove").fetch("steps")
    archive = steps.find { |step| step["name"] == "Create pinned source archive" }
    refute_nil archive
    assert_includes archive.fetch("run"), "archive-sources"
    upload = steps.find do |step|
      step["uses"] == "actions/upload-artifact@v7" &&
        step.dig("with", "name") == "\${{ inputs.artifact-name }}"
    end
    assert_includes upload.dig("with", "path"),
                    "build/acceptance.red-source-archive.tar.gz"
  end

  def test_publisher_creates_a_per_head_release_and_embeds_the_script
    job = @publisher.fetch("jobs").fetch("publish")
    assert_equal "write", job.dig("permissions", "contents")
    steps = job.fetch("steps")
    release = steps.find do |step|
      step["name"] == "Publish immutable source archive release"
    end
    refute_nil release
    assert_includes release.fetch("run"), "acceptance-red-pr-$PR_NUMBER-$HEAD_SHA"
    assert_includes release.fetch("run"), "sha256sum"
    assert_includes release.fetch("run"), '--target "$HEAD_SHA"'
    assert_includes release.fetch("run"), '.run.attempt'
    publish = publisher_comment_step(steps)
    assert_includes publish.fetch("run"), "--reproducer red-proof/acceptance.red-reproduce.rb"
    assert_includes publish.fetch("run"), "--source-archive-url"
  end

  private

  def publisher_comment_step(steps)
    steps.find do |step|
      step["name"] == "Publish or update the RED proof comment"
    end
  end

  def load_workflow(name)
    path = File.join(ROOT, ".github/workflows", name)
    YAML.safe_load_file(path, aliases: false)
  end
end
