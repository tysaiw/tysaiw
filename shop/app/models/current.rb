class Current < ActiveSupport::CurrentAttributes
  attribute :user, :admin_session, :ip_address
end
