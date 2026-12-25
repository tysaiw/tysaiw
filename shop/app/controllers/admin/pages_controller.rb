module Admin
  class PagesController < BaseController
    permission :content
    before_action :load_page, only: %i[edit update destroy]

    def index
      @pages = Page.order(:title)
    end

    def new
      @page = Page.new(published: true)
    end

    def create
      @page = Page.new(page_params)
      save("page.created", :new)
    end

    def edit
    end

    def update
      @page.assign_attributes(page_params)
      save("page.updated", :edit)
    end

    def destroy
      @page.destroy!
      audit("page.deleted", @page)
      redirect_to admin_pages_path, notice: "已刪除「#{@page.title}」。選單裡如果有連到這一頁，記得一起拿掉", status: :see_other
    end

    private
      def load_page = @page = Page.find_by!(slug: params[:slug])
      def page_params = params.expect(page: %i[title slug body published seo_title seo_description])

      def save(action, view)
        if @page.save
          audit(action, @page)
          redirect_to edit_admin_page_path(@page), notice: "已儲存", status: :see_other
        else
          render view, status: :unprocessable_content
        end
      end
  end
end
