# frozen_string_literal: true

require "shellwords"

# Renders small scripts used by downloaded-bundle replay tests.
module ReproductionBundleScripts
  module_function

  def ruby_copy(directory)
    source = File.join(directory, "acceptance.red-evidence.json")
    <<~RUBY
      #!/usr/bin/env ruby
      require "fileutils"
      root = ENV.fetch("ACCEPTANCE_REPRODUCE_DIR")
      target = File.join(root, "acceptance-suite", "build")
      FileUtils.mkdir_p(target)
      FileUtils.cp(#{source.inspect},
                   File.join(target, "acceptance.red-evidence.json"))
      File.write(File.join(root, "proof-filter"),
                 ENV.fetch("ACCEPTANCE_REPRODUCE_PROOF", ""))
    RUBY
  end

  def shell_copy(directory)
    source = Shellwords.escape(
      File.join(directory, "acceptance.red-evidence.json")
    )
    <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      target="$ACCEPTANCE_REPRODUCE_DIR/acceptance-suite/build"
      mkdir -p "$target"
      cp #{source} "$target/acceptance.red-evidence.json"
      printf '%s' "$ACCEPTANCE_REPRODUCE_PROOF" \
        > "$ACCEPTANCE_REPRODUCE_DIR/proof-filter"
    SH
  end
end
