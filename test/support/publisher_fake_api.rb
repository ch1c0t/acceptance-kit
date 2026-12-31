# frozen_string_literal: true

# A recording GitHub API double for RED publisher behavior tests.
class PublisherFakeAPI
  attr_reader :created, :updated, :deleted, :items

  def initialize(head)
    @head = head
    @items = []
    @created = 0
    @updated = 0
    @deleted = []
  end

  def pull_request_head(_repository, _number)
    @head
  end

  def comments(_repository, _number)
    @items
  end

  def create_comment(_repository, _number, body)
    @created += 1
    @items << comment(7, body)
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
    { "id" => id, "body" => body,
      "user" => { "login" => "github-actions[bot]" } }
  end
end
