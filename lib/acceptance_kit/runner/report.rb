require "fileutils"
require "shellwords"
require "uri"

module AcceptanceKit
  module MarkdownReport
    module_function

    def write(path, base, head, changes, selected, missing, results,
      manifest:, options:)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, render(base, head, changes, selected, missing,
        results, manifest: manifest, options: options))
    end

    def render(base, head, changes, selected, missing, results,
      manifest:, options:)
      lines = ["# RED proof report", "", "Base: #{inline(base)}",
        "Head: #{inline(head)}", "", "Changed paths: #{changes.size}", ""]
      lines.concat(selection(selected, missing))
      definitions = manifest.fetch("proofs").to_h do |proof|
        [proof.fetch("id"), proof]
      end
      results.each do |proof|
        spec = definitions.fetch(proof.fetch("id"))
        lines.concat(proof_lines(proof, spec, manifest.fetch("runner")))
      end
      unless results.empty?
        lines.concat(commands("Runner setup",
          manifest.fetch("runner").fetch("setup", [])))
        lines.concat(reproduction(base, head, manifest, options))
      end
      lines.join("\n") + "\n"
    end

    def selection(selected, missing)
      return ["No registered acceptance tests changed.", ""] if
        selected.empty? && missing.empty?
      lines = ["Selected proofs: #{selected.size}"]
      missing.each { |path| lines << "- FAIL: no proof for #{inline(path)}" }
      lines << ""
      lines
    end

    def proof_lines(proof, spec, runner)
      target = spec.fetch("known_bad")
      repo = target.fetch("repository")
      revision = target.fetch("revision")
      url = "https://github.com/#{repo}/commit/#{revision}"
      lines = ["## #{proof.fetch("id")}", "",
        "**#{proof.fetch("status").upcase}**", "",
        "Known-bad implementation: [#{repo}@#{revision}](#{url})", "",
        "Test paths:"]
      spec.fetch("tests").each { |path| lines << "- #{inline(path)}" }
      expected(lines, spec.fetch("expected"))
      observed(lines, proof["observed"])
      lines.concat(commands("Fixture prepare", target.fetch("prepare", [])))
      lines.concat(commands("Fixture build", target.fetch("build")))
      lines << "Fixture artifact: #{inline(target.fetch("artifact"))}"
      argv = runner.fetch("command").flat_map do |arg|
        arg == "{tests}" ? spec.fetch("tests") : [arg]
      end
      lines << "Test argv: #{inline(Shellwords.join(argv))}"
      environment = runner.fetch("environment", {}).map do |key, value|
        inline(Shellwords.join(["#{key}=#{value}"]))
      end
      lines << "Test environment: #{environment.join(", ")}" unless
        environment.empty?
      lines << "Error: #{proof["error"]}" if proof["error"]
      lines << ""
      lines
    end

    def expected(lines, data)
      lines << ""
      lines << "Expected: exit #{inline(data.fetch("process_exit_code"))};"
      lines << "RSpec #{data.fetch("tests_total")} examples,"
      lines << "#{data.fetch("tests_failed")} failures."
      lines << "Required failure fragments:"
      data.fetch("failure_contains").each do |part|
        lines << "- #{inline(part)}"
      end
    end

    def observed(lines, data)
      return unless data
      lines << ""
      lines << "Observed: exit #{inline(data.fetch("process_exit_code"))};"
      lines << "RSpec #{data.fetch("tests_total")} examples,"
      lines << "#{data.fetch("tests_failed")} failures."
      lines << "Observed failure messages:"
      data.fetch("failure_messages").each do |message|
        lines << "- #{inline(message)}"
      end
    end

    def commands(label, list)
      return [] if list.empty?
      lines = ["", "#{label} commands:"]
      list.each { |args| lines << "- #{inline(Shellwords.join(args))}" }
      lines
    end

    def reproduction(base, head, manifest, options)
      kit = options.kit_revision
      number = pull_request_number(options.change_url)
      return [] unless kit && number
      Validation.revision(kit, "Acceptance Kit revision")
      suite = manifest.fetch("suite").fetch("repository")
      manifest_path = Shellwords.escape(options.manifest)
      lines = ["", "## Reproduce locally", "",
        "Requires Git and Ruby #{RUBY_VERSION}. The proof command runs",
        "the fixture prepare/build and runner setup commands above.",
        "It uses Acceptance Kit revision #{inline(kit)}.", "", "~~~sh",
        "git clone https://github.com/ch1c0t/acceptance-kit.git acceptance-kit",
        "git -C acceptance-kit fetch origin #{kit}",
        "git -C acceptance-kit checkout --detach #{kit}",
        "git clone https://github.com/#{suite}.git acceptance-suite",
        "git -C acceptance-suite fetch origin refs/pull/#{number}/head",
        "git -C acceptance-suite fetch origin #{base}",
        "git -C acceptance-suite checkout --detach #{head}",
        "cd acceptance-suite",
        "ACCEPTANCE_KIT_REVISION=#{kit} ruby ../acceptance-kit/bin/acceptance-kit prove --root \"$PWD\" --manifest #{manifest_path} --base #{base} --head #{head}",
        "~~~", ""]
      lines
    end

    def pull_request_number(url)
      uri = URI.parse(url.to_s)
      match = uri.path.match(%r{\A/[^/]+/[^/]+/pull/(\d+)\z})
      match[1] if uri.host == "github.com" && match
    rescue URI::InvalidURIError
      nil
    end

    def inline(value)
      mark = 96.chr
      "#{mark}#{value.to_s.gsub(mark, "\\#{mark}").gsub("\n", " ")}#{mark}"
    end
  end
end
