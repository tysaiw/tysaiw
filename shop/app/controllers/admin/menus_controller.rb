module Admin
  class MenusController < BaseController
    permission :content

    def index
      Menu.ensure_all!
      @menus = Menu.where(handle: Menu::HANDLES.keys).sort_by { |menu| Menu::HANDLES.keys.index(menu.handle) }
    end

    def edit
      @menu = Menu.find_by!(handle: params[:handle])
    end

    def update
      @menu = Menu.find_by!(handle: params[:handle])
      rows = parse(params.dig(:menu, :items))
      return redirect_to(edit_admin_menu_path(@menu), alert: "選單資料不完整，請重新整理後再試", status: :see_other) if rows.nil?

      dropped = count(rows) - count(Menu.clean(rows))
      @menu.update!(items: rows)
      audit("menu.updated", @menu)
      message = dropped.positive? ? { alert: "已儲存，但有 #{dropped} 個項目沒有文字或連結格式不對，沒有存進去" } : { notice: "已儲存" }
      redirect_to edit_admin_menu_path(@menu), message.merge(status: :see_other)
    end

    private
      def parse(json)
        rows = JSON.parse(json.to_s)
        rows if rows.is_a?(Array) && json.bytesize < 100_000
      rescue JSON::ParserError
        nil
      end

      def count(rows) = rows.sum { |row| row.is_a?(Hash) ? 1 + count(Array.wrap(row["children"])) : 1 }
  end
end
