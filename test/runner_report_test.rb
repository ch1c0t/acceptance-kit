# frozen_string_literal: true

require "tmpdir"

# Input fixtures shared by Markdown report tests.
module RunnerReportFixtures
  REPORT_MANIFEST = {
    "suite" => { "repository" => "ch1c0t/example.acceptance" },
    "proofs" => [{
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
    }],
    "runner" => {
      "setup" => [%w[bundle install]],
      "command" => ["bundle", "exec", "rspec", "{tests}", "{report}"],
      "environment" => { "SUBJECT" => "{artifact}" }
    }
  }.freeze

  REPORT_PROOF = {
    "id" => "signals.default-disposition", "status" => "verified",
    "observed" => {
      "process_exit_code" => 1, "tests_total" => 1,
      "tests_failed" => 1, "failure_messages" => ["expected failure"]
    }
  }.freeze

  def report_context(options, proof)
    AcceptanceKit::MarkdownReport::Context.new(
      base: "c" * 40, head: "d" * 40,
      changes: ["spec/acceptance/signals_spec.rb"],
      selected: REPORT_MANIFEST.fetch("proofs"), missing: [],
      results: [proof], manifest: REPORT_MANIFEST, options: options
    )
  end

  def local_options
    Struct.new(:kit_revision, :change_url, :manifest).new(
      "b" * 64,
      "https://github.com/ch1c0t/example.acceptance/pull/24",
      ".acceptance-kit.yml"
    )
  end

  def artifact_options
    options = Struct.new(
      :kit_revision, :change_url, :manifest, :run_id, :artifact_name
    )
    options.new(
      "b" * 64,
      "https://github.com/ch1c0t/example.acceptance/pull/24",
      ".acceptance-kit.yml", "52883051561", "red-proof-bundle"
    )
  end
end

# Tests RSpec JSON parsing of the proof runner output.
class RSpecReportTest < Minitest::Test
  def test_parses_rspec_json_failure_messages
    result = parse_rspec_report
    assert_equal 2, result["tests_total"]
    assert_equal ["expected output"], result["failure_messages"]
    assert_equal 1, result["process_exit_code"]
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
    {
      "summary" => { "example_count" => 2, "failure_count" => 1 },
      "examples" => [{ "exception" => { "message" => "expected output" } }]
    }
  end

  def failed_command
    status = Struct.new(:exitstatus, :termsig).new(1, nil)
    AcceptanceKit::Command::Result.new("", "", status)
  end
end

# Tests Markdown proof reports and reproduction instructions.
class MarkdownReportTest < Minitest::Test
  include RunnerReportFixtures

  def test_renders_pinned_fixture_results_and_reproduction
    report = render_report(local_options, REPORT_PROOF)
    assert_pinned_proof(report)
    assert_local_reproduction(report)
  end

  def test_renders_download_instructions_for_ci_artifact
    report = render_report(artifact_options, REPORT_PROOF)
    assert_includes report, "gh run download 52883051561"
    assert_includes report, "--repo ch1c0t/example.acceptance"
    assert_includes report, "--name red-proof-bundle"
    assert_includes report, "acceptance-kit reproduce --artifact-dir red-proof"
  end

  def test_initializes_sha256_when_cloning_sha256_suite
    context = report_context(local_options, REPORT_PROOF)
    context.base = "c" * 64
    context.head = "d" * 64
    report = AcceptanceKit::MarkdownReport.render(context)
    assert_includes report,
                    "git -c init.defaultObjectFormat=sha256 clone " \
                    "https://github.com/ch1c0t/example.acceptance.git"
  end

  private

  def render_report(options, proof)
    AcceptanceKit::MarkdownReport.render(report_context(options, proof))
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
    assert_includes report, "checkout --detach #{"b" * 40}"
    assert_includes report, "bundle install"
    assert_includes report, "make all"
    assert_includes report, "logs/signals.default-disposition.test.log"
  end
end
