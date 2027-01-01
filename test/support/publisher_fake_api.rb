# frozen_string_literal: true

# A recording GitHub API double for RED publisher behavior tests.
class PublisherFakeAPI
  attr_reader :created, :updated, :deleted, :items
  attr_accessor :artifact_ids

  def initialize(head)
    @head = head
    @items = []
    @artifact_ids = { "acceptance-kit-red-proof" => 41,
                      "acceptance.red-reproduce.rb" => 42 }
    @created = 0
    @updated = 0
    @deleted = []
    @next_id = 7
  end

  def pull_request_head(_repository, _number)
    @head
  end

  def comments(_repository, _number)
    @items
  end

  def artifact_download_urls(repository, run_id, names)
    names.each_with_object({}) do |name, urls|
      id = @artifact_ids[name]
      next unless id

      urls[name] = "https://github.com/#{repository}/actions/runs/#{run_id}/artifacts/#{id}"
    end
  end

  def create_comment(_repository, _number, body)
    @created += 1
    item = comment(@next_id, body)
    @next_id += 1
    @items << item
    item
  end

  def update_comment(_repository, id, body)
    @updated += 1
    @items.find { |item| item["id"] == id }["body"] = body
  end

  def delete_comment(_repository, id)
    @deleted << id
    @items.reject! { |item| item["id"] == id }
  end

  def comment(id, body)
    {
      "id" => id, "body" => body,
      "html_url" => "https://github.com/example/suite/pull/12#issuecomment-#{id}",
      "user" => { "login" => "github-actions[bot]" }
    }
  end
end
