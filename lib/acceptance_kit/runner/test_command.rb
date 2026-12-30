require "fileutils"

module AcceptanceKit
  module TestCommand
    module_function

    def call(root, config, tests, artifact, report)
      FileUtils.mkdir_p(File.dirname(report))
      FileUtils.rm_f(report)
      args = config.fetch("command").flat_map do |arg|
        expand(arg, tests, artifact, report)
      end
      env = config.fetch("environment", {}).transform_values do |value|
        value.gsub("{artifact}", artifact).gsub("{report}", report)
      end
      Command.capture(args, cwd: root, env: env)
    end

    def expand(arg, tests, artifact, report)
      return tests if arg == "{tests}"
      [arg.gsub("{artifact}", artifact).gsub("{report}", report)]
    end
  end
end
