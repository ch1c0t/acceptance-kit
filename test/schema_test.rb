# frozen_string_literal: true

require_relative "test_helper"

# Tests that published JSON schemas describe the supported evidence contracts.
class SchemaTest < Minitest::Test
  def test_schemas_are_valid_json_documents
    Dir[File.join(ROOT, "schemas/*.schema.json")].each do |path|
      schema = JSON.parse(File.read(path))
      assert_equal "https://json-schema.org/draft/2020-12/schema",
                   schema.fetch("$schema")
      assert schema.key?("$id")
    end
  end
end
