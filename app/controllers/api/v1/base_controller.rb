module Api
  module V1
    class BaseController < ActionController::API
      before_action :authenticate_api_token!

      private

      def authenticate_api_token!
        token = bearer_token
        @inventory = Inventory.find_by(api_token_digest: Inventory.digest_api_token(token)) if token.present?
        return if @inventory

        response.headers["WWW-Authenticate"] = 'Bearer realm="inventory-api"'
        render json: { error: "unauthorized" }, status: :unauthorized
      end

      def bearer_token
        scheme, token = request.authorization.to_s.split(" ", 2)
        return token if scheme&.casecmp("Bearer")&.zero? && token.present?

        request.headers["X-API-Token"].presence
      end
    end
  end
end
