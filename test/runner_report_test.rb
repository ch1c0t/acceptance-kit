# frozen_string_literal: true

require "tmpdir"

# Tests RSpec report parsing and Markdown proof reports.
class RunnerReportTest < Minitest::Test
  def test_parses_rspec_json_failure_messages
    result = parse_rspec_report
    assert_equal 2, result["tests_total"]
    assert_equal ["expected output"], result["failure_messages"]
    assert_equal 1, result["process_exit_code"]
  end

  def test_renders_pinned_fixture_results_and_reproduction
    report = render_local_report
    assert_pinned_proof(report)
    assert_local_reproduction(report)
  end

  def test_renders_download_instructions_for_ci_artifact
    report = render_artifact_report
    assert_includes report, "gh run download 52883051561"
    assert_includes report, "--repo ch1c0t/example.acceptance"
    assert_includes report, "--name red-proof-bundle"
    assert_includes report, "bash ./acceptance.red-reproduce.sh"
  end

  def test_rejects_missing_report
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::RSpecReport.call("/no/report.json", nil)
    end
  end

  private

  def parse_rspec_report
    Dir.mktmpdir do |dir|
      path = File.join(dir, "report.json")
      File.write(path, JSON.generate(rspec_data))
      AcceptanceKit::RSpecReport.call(path, failed_command)
    end
  end

  def rspec_data
    { "summary" => { "example_count" => 2, "failure_count" => 1 },
      "examples" => [{ "exception" => { "message" => "expected output" } }] }
  end

  def failed_command
    status = Struct.new(:exitstatus, :termsig).new(1, nil)
    AcceptanceKit::Command::Result.new("", "", status)
  end

  def render_local_report
    render_report(local_options, report_proof)
  end

  def render_artifact_report
    render_report(artifact_options, report_proof)
  end

  def render_report(options, proof)
    AcceptanceKit::MarkdownReport.render(
      report_context(options, proof)
    )
  end

  def report_context(options, proof)
    manifest = report_manifest
    AcceptanceKit::MarkdownReport::Context.new(
      base: "c" * 40, head: "d" * 40,
      changes: ["spec/acceptance/signals_spec.rb"],
      selected: manifest.fetch("proofs"), missing: [], results: [proof],
      manifest: manifest, options: options
    )
  end

  def local_options
    Struct.new(:kit_revision, :change_url, :manifest).new(
      "b" * 64, "https://github.com/ch1c0t/example.acceptance/pull/24",
      ".acceptance-kit.yml"
    )
  end

  def artifact_options
    Struct.new(:kit_revision, :change_url, :manifest,
               :run_id, :artifact_name).new(
      "b" * 64, "https://github.com/ch1c0t/example.acceptance/pull/24",
      ".acceptance-kit.yml", "52883051561", "red-proof-bundle"
    )
  end

  def assert_pinned_proof(report)
    url = "https://github.com/ch1c0t/example/commit/#{"a" * 40}"
    assert_includes report, url
    assert_includes report, "Observed: exit"
    assert_includes report, "expected failure"
  end

  def assert_local_reproduction(report)
    assert_includes report, "refs/pull/24/head"
    assert_includes report, "init.defaultObjectFormat=sha256"
    assert_includes report, "checkout --detach #{"b" * 64}"
    assert_includes report, "bundle install"
    assert_includes report, "make all"
    assert_includes report, "logs/signals.default-disposition.test.log"
  end

  def report_manifest
    {
      "suite" => { "repository" => "ch1c0t/example.acceptance" },
      "proofs" => [manifest_proof],
      "runner" => {
        "setup" => [%w[bundle install]],
        "command" => ["bundle", "exec", "rspec", "{tests}", "{report}"],
        "environment" => { "SUBJECT" => "{artifact}" }
      }
    }
  end

  def manifest_proof
    {
      "id" => "signals.default-disposition",
      "tests" => ["spec/acceptance/signals_spec.rb"],
      "known_bad" => {
        "repository" => "ch1c0t/example", "revision" => "a" * 40,
        "build" => [%w[make all]], "artifact" => "build/example"
      },
      "expected" => {
        "process_exit_code" => 1, "tests_total" => 1,
        "tests_failed" => 1, "failure_contains" => ["expected failure"]
      }
    }
  end

  def report_proof
    {
      "id" => "signals.default-disposition", "status" => "verified",
      "observed" => {
        "process_exit_code" => 1, "tests_total" => 1,
        "tests_failed" => 1, "failure_messages" => ["expected failure"]
      }
    }
  end
end
