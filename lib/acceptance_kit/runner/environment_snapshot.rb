# frozen_string_literal: true

require "fileutils"
require "open3"
require "rbconfig"

module AcceptanceKit
  # Records host, toolchain, and Git environment details for reproducibility.
  module EnvironmentSnapshot
    module_function

    COMMANDS = [
      ["git", "--version"], ["bundle", "--version"],
      ["bundle", "exec", "rspec", "--version"],
      ["cmake", "--version"], ["c++", "--version"], ["uname", "-a"]
    ].freeze

    def write(root, work)
      FileUtils.mkdir_p(work)
      lines = [
        "Runner OS: #{ENV.fetch("RUNNER_OS", "local")}",
        "Runner architecture: #{ENV.fetch("RUNNER_ARCH", RbConfig::CONFIG["arch"])}",
        "Runner image OS: #{ENV.fetch("ImageOS", "unknown")}",
        "Runner image version: #{ENV.fetch("ImageVersion", "unknown")}",
        "OS release: #{os_release}",
        "Ruby: #{RUBY_DESCRIPTION}",
        "Ruby executable: #{RbConfig.ruby}",
        "Ruby platform: #{RUBY_PLATFORM}",
        "Host: #{RbConfig::CONFIG["host"]}",
        "Kernel: #{RbConfig::CONFIG["host_os"]}",
        "Git object format: #{git_format(root)}",
        ""
      ]
      COMMANDS.each { |args| lines.concat(command(args, root)) }
      path = File.join(work, "environment.txt")
      File.write(path, "#{lines.join("\n")}\n")
      path
    end

    def os_release
      path = "/etc/os-release"
      return "unavailable" unless File.file?(path)

      File.readlines(path).filter do |line|
        line.match?(/\A(?:NAME|VERSION|VERSION_ID|ID|PRETTY_NAME)=/)
      end.map(&:strip).join("; ")
    end

    def git_format(root)
      Open3.capture2("git", "rev-parse", "--show-object-format",
                     chdir: root).first.strip
    end

    def command(args, root)
      out, err, status = Open3.capture3(*args, chdir: root)
      text = (out + err).lines.first(2).join.strip
      ["$ #{args.join(" ")}",
       "exit: #{status.exitstatus || "signal"}",
       text.empty? ? "(no version output)" : text, ""]
    rescue Errno::ENOENT
      ["$ #{args.join(" ")}", "not installed", ""]
    end
  end
end
