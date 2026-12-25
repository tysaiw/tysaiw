module Admin
  class ShippingMethodsController < BaseController
    permission :settings
    before_action :load_method, only: %i[edit update destroy]

    def index
      @methods = ShippingMethod.ordered
    end

    def new
      @method = ShippingMethod.new(active: true)
    end

    def create
      @method = ShippingMethod.new(method_params)
      @method.position = ShippingMethod.maximum(:position).to_i + 1
      save("shipping_method.created", :new)
    end

    def edit
    end

    def update
      @method.assign_attributes(method_params)
      save("shipping_method.updated", :edit)
    end

    def destroy
      @method.destroy!
      audit("shipping_method.deleted", @method)
      redirect_to admin_shipping_methods_path, notice: "已刪除「#{@method.name}」，過去的訂單不受影響", status: :see_other
    end

    private
      def load_method = @method = ShippingMethod.find(params[:id])
      def method_params = params.expect(shipping_method: %i[name description fee free_over handles_art requires_address active position])

      def save(action, view)
        if @method.save
          audit(action, @method)
          redirect_to admin_shipping_methods_path, notice: "已儲存「#{@method.name}」", status: :see_other
        else
          render view, status: :unprocessable_content
        end
      end
  end
end
