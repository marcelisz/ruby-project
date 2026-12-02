module Api
  module V1
    class InventoryAggregatesController < BaseController
      def show
        return render_not_found if params[:inventory_id].present? &&
                                   @inventory.id.to_s != params[:inventory_id].to_s

        response.headers["Cache-Control"] = "no-store"
        render json: InventoryAggregates.new(@inventory).as_json
      end

      private

      def render_not_found
        render json: { error: "not_found" }, status: :not_found
      end
    end
  end
end
