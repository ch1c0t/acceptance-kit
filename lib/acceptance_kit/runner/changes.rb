# frozen_string_literal: true

module AcceptanceKit
  # Determines the paths changed between the selected Git revisions.
  module Changes
    module_function

    def call(root, base, head)
      Validation.revision(base, "base revision")
      Validation.revision(head, "head revision")
      args = ["git", "diff", "--name-only", "--no-renames", base, head]
      result = Command.run(args, cwd: root)
      result.stdout.lines.map(&:strip).reject(&:empty?)
    end
  end
end
