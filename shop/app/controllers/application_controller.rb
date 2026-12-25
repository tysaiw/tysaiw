class ApplicationController < ActionController::Base
  # 不擋舊瀏覽器：台灣很多客人從 LINE、Facebook 的內建瀏覽器進來，版本判斷常常失準
  before_action { Current.ip_address = request.remote_ip }
end
