module AcceptanceKit
  module CLI
    module_function

    def call(args)
      command, path, extra = args
      valid = path && !extra
      raise Error, "usage: acceptance-kit validate-manifest|validate-evidence PATH" unless valid
      case command
      when "validate-manifest" then Manifest.load(path)
      when "validate-evidence" then Evidence.load(path)
      else raise Error, "unknown command: #{command}"
      end
      puts "VALID: #{path}"
      0
    rescue Error, Errno::ENOENT, KeyError => error
      warn "INVALID: #{error.message}"
      1
    end
  end
end
