require "tmpdir"

class RunnerReportTest < Minitest::Test
  def test_parses_rspec_json_failure_messages
    Dir.mktmpdir do |dir|
      path = File.join(dir, "report.json")
      data = {"summary" => {"example_count" => 2, "failure_count" => 1},
        "examples" => [{"exception" => {"message" => "expected output"}}]}
      File.write(path, JSON.generate(data))
      status = Struct.new(:exitstatus, :termsig).new(1, nil)
      command = AcceptanceKit::Command::Result.new("", "", status)
      result = AcceptanceKit::RSpecReport.call(path, command)
      assert_equal 2, result["tests_total"]
      assert_equal ["expected output"], result["failure_messages"]
      assert_equal 1, result["process_exit_code"]
    end
  end

  def test_renders_pinned_fixture_results_and_reproduction
    manifest = {
      "suite" => {"repository" => "ch1c0t/example.acceptance"},
      "proofs" => [{
        "id" => "signals.default-disposition",
        "tests" => ["spec/acceptance/signals_spec.rb"],
        "known_bad" => {"repository" => "ch1c0t/example",
          "revision" => "a" * 40, "build" => [["make", "all"]],
          "artifact" => "build/example"},
        "expected" => {"process_exit_code" => 1, "tests_total" => 1,
          "tests_failed" => 1, "failure_contains" => ["expected failure"]}
      }],
      "runner" => {"setup" => [["bundle", "install"]],
        "command" => ["bundle", "exec", "rspec", "{tests}"],
        "environment" => {"SUBJECT" => "{artifact}"}}
    }
    proof = {"id" => "signals.default-disposition", "status" => "verified",
      "observed" => {"process_exit_code" => 1, "tests_total" => 1,
        "tests_failed" => 1, "failure_messages" => ["expected failure"]}}
    options = Struct.new(:kit_revision, :change_url, :manifest).new(
      "b" * 40, "https://github.com/ch1c0t/example.acceptance/pull/24",
      ".acceptance-kit.yml")
    report = AcceptanceKit::MarkdownReport.render(
      "c" * 40, "d" * 40, ["spec/acceptance/signals_spec.rb"],
      manifest.fetch("proofs"), [], [proof],
      manifest: manifest, options: options)
    assert_includes report,
      "https://github.com/ch1c0t/example/commit/#{"a" * 40}"
    assert_includes report, "Observed: exit"
    assert_includes report, "expected failure"
    assert_includes report, "refs/pull/24/head"
    assert_includes report, "checkout --detach #{"b" * 40}"
    assert_includes report, "bundle install"
    assert_includes report, "make all"
  end

  def test_rejects_missing_report
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::RSpecReport.call("/no/report.json", nil)
    end
  end
end
