# 後台操作紀錄，只新增不修改
class AuditLog < ApplicationRecord
  belongs_to :user, optional: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def self.record!(action, subject: nil, details: {}, user: Current.user)
    create!(
      user:, actor_name: user&.name || "系統", action:,
      subject_type: subject&.class&.name, subject_id: subject&.id, subject_label: label_for(subject),
      details:, ip_address: Current.ip_address, created_at: Time.current
    )
  end

  def self.label_for(subject)
    return unless subject

    %i[number title name filename code].each do |attribute|
      return subject.public_send(attribute).to_s.first(120) if subject.respond_to?(attribute)
    end
    nil
  end

  def readonly? = persisted?
end
