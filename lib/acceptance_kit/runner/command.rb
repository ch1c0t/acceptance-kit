# frozen_string_literal: true

require "open3"

module AcceptanceKit
  module Command
    Result = Struct.new(:stdout, :stderr, :status)

    def self.capture(args, cwd:, env: {})
      out, err, status = Open3.capture3(env, *args, chdir: cwd)
      Result.new(out, err, status)
    end

    def self.run(args, cwd:, env: {})
      result = capture(args, cwd: cwd, env: env)
      return result if result.status.success?

      tail = (result.stdout + result.stderr).lines.last(12).join
      raise Error, "command failed: #{args.join(" ")}\n#{tail}"
    end

    def self.exit_code(status)
      status.exitstatus || (128 + (status.termsig || 0))
    end
  end
end
