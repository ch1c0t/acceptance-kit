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

  def test_rejects_missing_report
    assert_raises(AcceptanceKit::Error) do
      AcceptanceKit::RSpecReport.call("/no/report.json", nil)
    end
  end
end
