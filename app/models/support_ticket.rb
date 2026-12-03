class SupportTicket
  include ActiveModel::Model

  PRIORITIES = %w[High Average Low].freeze

  attr_accessor :summary, :priority, :reported_by, :inventory, :link, :admin_emails

  validates :summary, presence: true, length: { maximum: 5000 }
  validates :priority, inclusion: { in: PRIORITIES }
  validates :reported_by, presence: true
  validates :link, presence: true

  def initialize(attributes = {})
    super
    self.admin_emails = Array(admin_emails).compact_blank.uniq
  end

  def as_json
    {
      "Reported by" => "#{reported_by.name} <#{reported_by.email}>",
      "Inventory" => inventory&.title,
      "Link" => link,
      "Priority" => priority,
      "Summary" => summary,
      "Admins" => admin_emails
    }
  end

  def filename
    "support-ticket-#{Time.current.utc.strftime('%Y%m%dT%H%M%SZ')}-#{SecureRandom.hex(4)}.json"
  end
end
