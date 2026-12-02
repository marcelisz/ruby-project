module Api
  module V1
    class InventoryItemsController < BaseController
      def create
        item = @inventory.items.new(item_params.merge(created_by: nil))

        if item.save
          render json: { item: item_payload(item) }, status: :created
        else
          render_validation_errors(item)
        end
      rescue ActiveRecord::RecordNotUnique
        item.errors.add(:custom_id, :taken)
        render_validation_errors(item)
      rescue ActionController::ParameterMissing => error
        render json: { error: "bad_request", message: error.message }, status: :bad_request
      end

      private

      def item_params
        params.require(:item).permit(:custom_id, field_values: {})
      end

      def item_payload(item)
        {
          id: item.id,
          custom_id: item.custom_id,
          field_values: item.field_values,
          created_at: item.created_at.iso8601
        }
      end

      def render_validation_errors(item)
        render json: {
          error: "validation_failed",
          errors: item.errors.full_messages,
          field_errors: item.errors.to_hash
        }, status: :unprocessable_content
      end
    end
  end
end
